extends Node3D
## Windmühle, Wassermühle, Räucherei und Bienenstöcke (Kind "Works" des Bauwerks) verarbeiten, was in ihren Fächern (s.inv) liegt.
## Gefüllt und geleert werden sie vom Spieler (E) oder von ihrem Arbeiter: Bäcker, Räucherer, Imker (worker.gd _haul).
## Merkmal "work" ({"fuel", "half", "on", "n", "flow"}): gespeichert und bei allen gleich, nur der Host lässt arbeiten.

const Small := preload("res://scripts/small_look.gd")
const GOODS := {"windmill": {"wheat": "flour"}, "watermill": {"wheat": "flour"}, "smokehouse": {"meat": "smoked_meat", "fish": "smoked_fish"}, "beehives": {}}
const SECS := {"windmill": 16.0, "watermill": 16.0, "smokehouse": 10.0, "beehives": 75.0}   # Mühle nährt rund 10 Bewohner (tests/check_supply); so lange dauert ein Stück
const ENOUGH := 30   # so viel davon im Lager: dann bringt der Arbeiter nichts mehr
const LOAD := 20     # so viel bringt der Arbeiter auf einmal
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


## Was in die Fächer dieses Bauwerks passt (auch Sägewerk, Steinmetz ...).
static func fits(id: String) -> Array:
	var out := []
	for k in GOODS.get(id, {}):
		out += [k, GOODS[id][k]]
	if id == "smokehouse":
		out.append("wood")
	elif id == "beehives":
		out = ["honey", "wax"]
	elif id.ends_with("mill") and id in GOODS:
		out = ["wheat", "flour"]
	for rc in preload("res://scripts/worker.gd").RECIPES.get(id, []):
		for k in rc[2].keys() + rc[3].keys():
			if not k in out:
				out.append(k)
	return out


## Spielstände vor dem 23. Dez 2026: Vorrat lag im Merkmal statt in Fächern.
func old_stock() -> void:
	var w := work().duplicate(true)
	for part in ["in", "out"]:
		for k in w.get(part, {}):
			s.inv.add(k, int(w[part][k]))
		w.erase(part)
	s.set_meta("work", w)


## Ein Stück fertigstellen (nur Host).
func _step() -> void:
	var w := work().duplicate(true)
	var did := ""
	var raw := ""
	if s.id == "beehives":
		var next := "wax" if (int(w.get("n", 0)) + 1) % 3 == 0 else "honey"
		if _bees_out() and s.inv.room(next) > 0 and (_stock("honey") < ENOUGH or _stock("wax") < ENOUGH):
			w.n = int(w.get("n", 0)) + 1
			did = next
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
	if did != "":
		s.inv.add(did, 1)
	w.on = did != "" or raw != ""
	if w != work():
		_store(w)


func _stock(id: String) -> int:
	var n: int = s.inv.count(id)
	for g in ["food_storages", "storages"]:
		for st in get_tree().get_nodes_in_group(g):
			n += st.inv.count(id)
	return n


## Ein Stück Rohware aus den Fächern nehmen. "" = nichts da, kein Holz oder kein Platz für die Ware.
func _take_raw(w: Dictionary) -> String:
	for k in GOODS[s.id]:
		if s.inv.count(k) <= 0 or s.inv.room(GOODS[s.id][k]) <= 0 and s.inv.count(k) > 1:
			continue
		if s.id == "smokehouse":   # ein Holz räuchert vier Stücke
			if int(w.get("fuel", 0)) <= 0 and s.inv.take("wood", 1) > 0:
				w.fuel = 4
			if int(w.get("fuel", 0)) <= 0:
				return ""
			w.fuel = int(w.fuel) - 1
		s.inv.take(k, 1)
		return k
	return ""


# ---------------------------------------------------------------- Arbeiter
## Was der Arbeiter als Nächstes herbringen soll: [Lagergruppe, Gegenstand, Menge], [] = nichts.
func wants() -> Array:
	for k in GOODS[s.id]:
		if s.inv.count(k) < LOAD / 2 and s.inv.room(k) > 0 and _stock(GOODS[s.id][k]) < ENOUGH and _spare("food_storages", k):
			return ["food_storages", k, LOAD]
	if s.id == "smokehouse" and s.inv.count("wood") < 2 and s.inv.room("wood") > 0 and _spare("storages", "wood"):
		return ["storages", "wood", 6]
	return []


func _spare(group: String, id: String) -> bool:
	return get_tree().get_nodes_in_group(group).any(func(st): return st.spare(id) > 0)


## Fertige Ware in den Fächern: Gegenstand -> Menge.
func goods() -> Dictionary:
	var out := {}
	for k in ["honey", "wax"] if s.id == "beehives" else GOODS[s.id].values():
		if s.inv.count(k) > 0:
			out[k] = s.inv.count(k)
	return out


# ---------------------------------------------------------------- Spieler
func prompt() -> String:
	return "[E] %s: %s" % [tr(Game.BLUEPRINTS[s.id].name), tr(state())]


## Was gerade los ist, eine Zeile (Aufschrift und Fenster).
func state() -> String:
	if s.id == "beehives":
		return "The bees are out gathering" if _bees_out() else "The bees stay inside"
	if wheel and work().get("flow", 0.0) == 0.0:
		return "The wheel stands still: no flowing water"
	if work().get("on", false):
		return "At work"
	if GOODS[s.id].keys().any(func(k): return s.inv.count(k) > 1 and s.inv.room(GOODS[s.id][k]) <= 0):
		return "Everything is full – take the goods out"
	if s.id == "smokehouse":
		if s.inv.count("meat") + s.inv.count("fish") <= 0:
			return "Needs raw meat or fish"
		return "Needs wood for the smoke" if s.inv.count("wood") <= 0 else "At work"
	return "Needs wheat" if s.inv.count("wheat") <= 0 else "At work"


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
			Small.sail(cloth, turn)
		_bar(wood, Basis(), Vector3(0.42, 0.42, 0.3), Vector3.ZERO)
		_sail_mesh = ArrayMesh.new()
		wood.generate_normals()
		cloth.generate_normals()
		wood.commit(_sail_mesh)
		cloth.commit(_sail_mesh)
		for e in [[0, Color(0.3, 0.2, 0.12)], [1, Color(0.5, 0.43, 0.32)]]:
			var m := StandardMaterial3D.new()
			m.albedo_color = e[1]
			m.roughness = 0.95
			m.albedo_texture = preload("res://assets/textures/wood_grain.jpg") if e[0] == 0 else preload("res://assets/textures/plaster_grain.jpg")
			m.albedo_color = e[1] * 1.28
			if e[0] == 0:
				m.uv1_triplanar = true
			else:
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.backlight_enabled = true
				m.backlight = Color(0.3, 0.27, 0.2)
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
