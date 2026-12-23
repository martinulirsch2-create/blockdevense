extends Node3D
## Windmühle, Wassermühle, Räucherei und Bienenstöcke arbeiten von selbst (Kind "Works" des Bauwerks). Rohware kommt aus dem
## Lebensmittellager oder vom Spieler (E), die Ware geht ins Lager; ohne Lager bleibt sie liegen, bis jemand sie holt.
## Bestand im Merkmal "work" ({"in", "out", "fuel", "on", "n"}): gespeichert und bei allen gleich, nur der Host lässt arbeiten.

const GOODS := {"windmill": {"wheat": "flour"}, "watermill": {"wheat": "flour"}, "smokehouse": {"meat": "smoked_meat", "fish": "smoked_fish"}, "beehives": {}}
const SECS := {"windmill": 16.0, "watermill": 16.0, "smokehouse": 10.0, "beehives": 75.0}   # Mühle nährt rund 10 Bewohner (tests/check_supply); so lange dauert ein Stück
const ENOUGH := 30   # so viel davon im Lager: dann holt sich das Bauwerk nichts mehr
const LOAD := 20     # so viel legt der Spieler auf einmal hinein
const AXLE := Vector3(-0.37, 5.43, 2.72)   # Mühle: hier sitzen die Flügel

var s: Node3D
var world: Node
var sails: Node3D
var wheel: Node3D        # Mühlrad der Wassermühle
var spray: CPUParticles3D
var hum: AudioStreamPlayer3D
var _flow_t := 0.0
var puff: CPUParticles3D
var _t := 0.0
var _spin := 0.0


func _ready() -> void:
	s = get_parent()
	world = s.get_parent()
	sails = s.find_child("Sails", true, false)
	wheel = s.find_child("Wheel", true, false)
	if wheel:
		_fit_wheel()
	if s.id == "smokehouse":
		puff = _dots(Vector3(0, 3.9, 0), Vector3(0.12, 0.05, 0.12), 14, 5.0, 0.55, Color(0.7, 0.68, 0.66, 0.34))
		puff.direction = Vector3(0.3, 1, 0)
		puff.gravity = Vector3(0.12, 0.1, 0)
		puff.initial_velocity_max = 0.6
		puff.initial_velocity_min = 0.35
		var glow := OmniLight3D.new()
		glow.name = "Glow"
		glow.light_color = Color(1, 0.5, 0.18)
		glow.omni_range = 3.0
		glow.position = Vector3(0, 0.5, 1.0)
		glow.visible = false
		add_child(glow)
	elif s.id == "beehives":
		puff = _dots(Vector3(0, 1.2, 0.5), Vector3(1.6, 0.7, 0.9), 26, 2.4, 0.035, Color(0.25, 0.17, 0.04))
		puff.initial_velocity_min = 0.5
		puff.initial_velocity_max = 1.3
		puff.spread = 180.0
		puff.gravity = Vector3.ZERO
		puff.orbit_velocity_min = 0.0


func _dots(at: Vector3, box: Vector3, n: int, life: float, size: float, col: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = n
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.emitting = false
	p.visibility_range_end = 90.0 if size > 0.1 else 25.0
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if size > 0.1:   # Rauch: weiche runde Wolke
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		g.gradient = Gradient.new()
		g.gradient.set_color(0, Color.WHITE)
		g.gradient.set_color(1, Color(1, 1, 1, 0))
		m.albedo_texture = g
		p.scale_amount_curve = Curve.new()
		p.scale_amount_curve.add_point(Vector2(0, 0.4))
		p.scale_amount_curve.add_point(Vector2(1, 1.0))
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0))
		ramp.add_point(0.15, Color.WHITE)
		ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
		p.color_ramp = ramp
	q.material = m
	p.mesh = q
	p.color = col
	add_child(p)
	return p


func work() -> Dictionary:
	return s.get_meta("work", {})


func _store(w: Dictionary) -> void:
	s.set_meta("work", w)
	Net.send("meta", [s.cells[0], "work", w])


func _process(delta: float) -> void:
	if s.hp <= 0 or s.has_meta("rival"):
		return
	var on: bool = work().get("on", false)
	if sails:   # im Sturm schneller, ohne Korn trudeln sie nur
		var wind: float = {"storm": 1.7, "rain": 1.2}.get(world.weather, 1.0)
		_spin = lerpf(_spin, (0.9 if on else 0.18) * wind, minf(1.0, delta * 0.4))
		sails.rotation.z -= _spin * delta
	var pace := 1.0
	if wheel:   # dreht sich genau so schnell, wie das Wasser fließt; ohne Strömung steht es
		var fl: float = work().get("flow", 0.0)
		_spin = lerpf(_spin, clampf(absf(fl) * 2.2, 0.35, 1.7) * signf(fl) if fl != 0.0 else 0.0, minf(1.0, delta * 0.6))
		wheel.rotation.x += _spin * delta
		spray.emitting = absf(_spin) > 0.15
		hum.stream_paused = absf(_spin) < 0.1
		hum.pitch_scale = clampf(0.8 + absf(_spin) * 0.25, 0.8, 1.2)
		pace = 0.0 if fl == 0.0 else clampf(absf(fl) / 0.3, 0.6, 2.0)
		_flow_t -= delta
		if _flow_t <= 0.0 and not Net.is_client():
			_flow_t = 2.0
			_measure()
	if puff:
		puff.emitting = on
	if has_node("Glow"):
		$Glow.visible = on
	if Net.is_client():
		return
	_t += delta * pace
	if _t >= SECS[s.id]:
		_t = 0.0
		_step()


## Fliegen die Bienen? Nur bei Tag, trockenem Wetter und wenn etwas blüht.
func _bees_out() -> bool:
	return world.hour > 7.0 and world.hour < 19.5 and world.weather == "clear" and world.winter_k < 0.2


# ---------------------------------------------------------------- Wassermühle
const HUB := Vector3(2.79, 1.5, 0)   # hier endet die Welle am Haus
const WHEEL_R := 2.2                 # Holz des Rads; die Schaufeln tauchen 30 cm ein
const STILL := 0.03                  # schwächere Strömung dreht nichts


## Fließendes Wasser neben der Welle: {"x": Abstand der Radmitte vom Haus, "flow": Durchfluss je Meter, Vorzeichen = Drehsinn,
## "y": Wasserspiegel}. Leer = kein fließendes Wasser. at = Lage des Hauses (Mitte, Drehung).
static func current(w: Node, at: Transform3D) -> Dictionary:
	var lw = w.live_water
	for x in [3.5, 4.5]:
		var best := {}
		var sunk := false
		for z in [-1.5, -0.5, 0.5, 1.5]:
			var p: Vector3 = at * Vector3(x, 0, z)
			var c := Vector2i(floori(p.x), floori(p.z))
			var y: float = w.water_level(p.x, p.z)
			sunk = sunk or y > at.origin.y + 0.05
			if y == -INF or y < at.origin.y - 1.3:   # Rad passt nur zu Wasser knapp unter der Hauskante
				continue
			var f := 0.0
			if lw.running and lw.depth(c) > 0.05:   # hier rechnet das Wasser wirklich
				var i: int = lw._idx(c)
				var v := Vector3(lw.fx[i], 0, lw.fz[i])
				f = v.length() * (1.0 if v.dot(at.basis.z) >= 0.0 else -1.0)
			elif w.stream_cells.has(c):   # Bach, an dem noch niemand gegraben hat
				f = lw.FLOW / 3.0
			if absf(f) > absf(best.get("flow", STILL)):
				best = {"x": x, "flow": f, "y": y}
		if not best.is_empty() and not sunk:
			return best
	return {}


func _measure() -> void:
	var f: float = snappedf(current(world, s.global_transform).get("flow", 0.0), 0.05)
	if f != work().get("flow", 0.0):
		var w := work().duplicate(true)
		w.flow = f
		if f == 0.0:
			w.on = false
		_store(w)


## Rad ans Wasser schieben (Welle so lang wie nötig), Spritzer und Geräusch.
func _fit_wheel() -> void:
	var c := current(world, s.global_transform)
	var x: float = c.get("x", s.get_meta("work", {}).get("x", 3.5))
	if not c.is_empty() and not Net.is_client() and not s.get_meta("work", {}).has("x"):
		s.set_meta("work", {"x": x, "flow": snappedf(c.flow, 0.05)})
	wheel.position.x = x
	if x > 3.6:
		var ax := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.13
		cm.bottom_radius = 0.13
		cm.height = x - HUB.x
		cm.radial_segments = 10
		cm.material = _wood(0.75)
		ax.mesh = cm
		ax.rotation.z = PI / 2
		ax.position = Vector3((x + HUB.x) / 2.0, HUB.y, 0)
		s.add_child(ax)
	spray = _dots(Vector3(x, HUB.y - WHEEL_R + 0.45, 0), Vector3(0.3, 0.05, 0.9), 22, 0.7, 0.09, Color(0.85, 0.93, 1.0, 0.7))
	spray.direction = Vector3.UP
	spray.spread = 40.0
	spray.initial_velocity_min = 0.8
	spray.initial_velocity_max = 1.8
	spray.gravity = Vector3(0, -6, 0)
	spray.visibility_range_end = 50.0
	hum = Sfx.loop(wheel, "mill_loop", -8.0, 4.0)


static var _wheel_mesh: ArrayMesh
static var _woods := {}


static func _wood(k: float) -> StandardMaterial3D:
	if not _woods.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_texture = preload("res://assets/textures/wood_planks.jpg")
		m.albedo_color = Color(k, k * 0.9, k * 0.8)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.7
		m.roughness = 0.95
		_woods[k] = m
	return _woods[k]


## Mühlrad: zwei Kränze, acht Speichenpaare, sechzehn Schaufeln, Nabe. Dreht sich um x.
static func make_wheel() -> Node3D:
	if _wheel_mesh == null:
		var frame := SurfaceTool.new()
		var pads := SurfaceTool.new()
		frame.begin(Mesh.PRIMITIVE_TRIANGLES)
		pads.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 16:
			var turn := Basis(Vector3.RIGHT, i * TAU / 16)
			for x in [-0.33, 0.33]:
				_bar(frame, turn, Vector3(0.09, 0.2, 0.82), Vector3(x, WHEEL_R - 0.35, 0))   # Kranz aus 16 Bohlen
				if i % 2 == 0:
					_bar(frame, turn, Vector3(0.08, WHEEL_R - 0.4, 0.12), Vector3(x, (WHEEL_R - 0.4) / 2.0, 0))
			_bar(pads, turn, Vector3(0.6, 0.55, 0.06), Vector3(0, WHEEL_R - 0.27, 0))
		_bar(frame, Basis(), Vector3(0.95, 0.42, 0.42), Vector3.ZERO)
		_bar(frame, Basis(Vector3.RIGHT, PI / 4), Vector3(0.93, 0.42, 0.42), Vector3.ZERO)
		_wheel_mesh = ArrayMesh.new()
		for st in [frame, pads]:
			st.generate_normals()
			st.commit(_wheel_mesh)
		_wheel_mesh.surface_set_material(0, _wood(0.62))
		_wheel_mesh.surface_set_material(1, _wood(0.85))
	var root := MeshInstance3D.new()
	root.name = "Wheel"
	root.mesh = _wheel_mesh
	root.position = Vector3(3.5, HUB.y, 0)
	return root


## Ein Stück fertigstellen (nur Host).
func _step() -> void:
	var w := work().duplicate(true)
	var did := ""
	var raw := ""
	if s.id == "beehives":
		if _bees_out() and (_stock("honey") < ENOUGH or _stock("wax") < ENOUGH):
			w.n = int(w.get("n", 0)) + 1
			did = "wax" if int(w.n) % 3 == 0 else "honey"
	else:
		raw = _take_raw(w)
		if raw != "":
			did = GOODS[s.id][raw]
			if s.id == "smokehouse":   # zwei rohe Stücke geben eines, wie in der Küche
				if not w.has("half"):
					w.half = {}
				w.half[raw] = (int(w.half.get(raw, 0)) + 1) % 2
				if w.half[raw] == 1:
					did = ""
	if did != "" and not _deliver(did):
		if not w.has("out"):
			w.out = {}
		w.out[did] = mini(int(w.out.get(did, 0)) + 1, 99)
	w.on = did != "" or raw != ""
	if w != work():
		_store(w)


func _stock(id: String) -> int:
	var n: int = work().get("out", {}).get(id, 0)
	for g in ["food_storages", "storages"]:
		for st in get_tree().get_nodes_in_group(g):
			n += st.inv.count(id)
	return n


## Ein Stück Rohware nehmen: erst was der Spieler hineingelegt hat, sonst aus dem Lebensmittellager. "" = nichts da.
func _take_raw(w: Dictionary) -> String:
	if s.id == "smokehouse" and int(w.get("fuel", 0)) <= 0:   # ein Holz räuchert vier Stücke
		for st in get_tree().get_nodes_in_group("storages"):
			if st.spare("wood") > 0:
				st.inv.take("wood", 1)
				w.fuel = 4
				break
		if int(w.get("fuel", 0)) <= 0:
			return ""
	var got := ""
	for k in GOODS[s.id]:
		if int(w.get("in", {}).get(k, 0)) > 0:
			w["in"][k] -= 1
			if w["in"][k] <= 0:
				w["in"].erase(k)
			got = k
			break
	if got == "":
		for k in GOODS[s.id]:
			if _stock(GOODS[s.id][k]) >= ENOUGH:
				continue
			for st in get_tree().get_nodes_in_group("food_storages"):
				if st.spare(k) > 0:
					st.inv.take(k, 1)
					got = k
					break
			if got != "":
				break
	if got != "" and s.id == "smokehouse":
		w.fuel = int(w.fuel) - 1
	return got


func _deliver(id: String) -> bool:
	for st in get_tree().get_nodes_in_group("food_storages" if id in Game.FOOD_ITEMS else "storages"):
		if st.inv.room(id) > 0:
			st.inv.add(id, 1)
			return true
	return false


# ---------------------------------------------------------------- Spieler
## Was der Spieler gerade hineinlegen könnte: Gegenstand -> Menge.
func _mine() -> Dictionary:
	var out := {}
	var free := LOAD
	for k in work().get("in", {}):
		free -= int(work()["in"][k])
	for k in GOODS[s.id]:
		var n := mini(free, Game.count(k))
		if n > 0:
			out[k] = n
			free -= n
	return out


func prompt() -> String:
	var t: String = Game.BLUEPRINTS[s.id].name
	var ready: Dictionary = work().get("out", {})
	if not ready.is_empty():
		return "[E] Take %s" % _list(ready)
	var mine := _mine()
	if s.id == "smokehouse" and not mine.is_empty() and int(work().get("fuel", 0)) <= 0 and Game.count("wood") <= 0 and _no_wood():
		return t + "\nNeeds wood for the smoke"
	if not mine.is_empty():
		return "[E] Put in %s" % _list(mine)
	if s.id == "beehives":
		return t + ("\nThe bees are out gathering" if _bees_out() else "\nThe bees stay inside")
	if wheel and work().get("flow", 0.0) == 0.0:
		return t + "\nThe wheel stands still: no flowing water"
	if work().get("on", false):
		return t + "\nAt work"
	return t + ("\nWaits for wheat in the food storage" if s.id.ends_with("mill") else "\nWaits for meat or fish in the food storage")


func _no_wood() -> bool:
	return get_tree().get_nodes_in_group("storages").all(func(st): return st.spare("wood") <= 0)


func _list(d: Dictionary) -> String:
	return ", ".join(PackedStringArray(d.keys().map(func(k): return "%d %s" % [d[k], tr(Game.item_name(k))])))


func use() -> void:
	var w := work().duplicate(true)
	if not w.get("out", {}).is_empty():
		for k in w.out:
			Game.add_item(k, w.out[k])
		w.erase("out")
		_store(w)
		Sfx.ui("ui_click")
		return
	var mine := _mine()
	if mine.is_empty():
		return
	if s.id == "smokehouse" and int(w.get("fuel", 0)) <= 0:
		if Game.count("wood") > 0:
			Game.remove_items({"wood": 1})
			w.fuel = 4
		elif _no_wood():
			return
	Game.remove_items(mine)
	if not w.has("in"):
		w["in"] = {}
	for k in mine:
		w["in"][k] = int(w["in"].get(k, 0)) + mine[k]
	w.on = true
	_store(w)
	Sfx.play("hit_wood", s.global_position + Vector3.UP, -10.0)


# ---------------------------------------------------------------- Mühlenflügel
static var _sail_mesh: ArrayMesh


## Vier Flügel: Holm, Gitter und Leinwand (ein Netz mit zwei Flächen).
static func make_sails() -> Node3D:
	if _sail_mesh == null:
		var wood := SurfaceTool.new()
		var cloth := SurfaceTool.new()
		for st in [wood, cloth]:
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for a in 4:
			var turn := Basis(Vector3.BACK, a * PI / 2)
			_bar(wood, turn, Vector3(0.14, 4.0, 0.14), Vector3(0, 2.0, 0))
			for x in [0.36, 0.78]:
				_bar(wood, turn, Vector3(0.05, 2.9, 0.05), Vector3(x, 2.5, 0.05))
			for i in 8:
				_bar(wood, turn, Vector3(0.95, 0.05, 0.05), Vector3(0.36, 1.08 + i * 0.4, 0.03))
			_bar(cloth, turn, Vector3(0.7, 2.75, 0.02), Vector3(0.44, 2.5, 0.09))
		_bar(wood, Basis(), Vector3(0.42, 0.42, 0.3), Vector3.ZERO)
		_sail_mesh = ArrayMesh.new()
		wood.generate_normals()
		cloth.generate_normals()
		wood.commit(_sail_mesh)
		cloth.commit(_sail_mesh)
		for e in [[0, Color(0.3, 0.2, 0.12)], [1, Color(0.78, 0.72, 0.6)]]:
			var m := StandardMaterial3D.new()
			m.albedo_color = e[1]
			m.roughness = 0.95
			_sail_mesh.surface_set_material(e[0], m)
	var root := MeshInstance3D.new()
	root.name = "Sails"
	root.mesh = _sail_mesh
	root.position = AXLE
	root.rotation.z = 0.35
	return root


static func _bar(st: SurfaceTool, turn: Basis, size: Vector3, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(turn, turn * at))
