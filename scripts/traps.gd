extends Node3D
## Fallgrube (nur die Decke über einem selbst gegrabenen Loch), Fangnetz und Stammfalle (Kind "Trap" des Bauwerks). Der Host löst aus, alle sehen es (Ereignis "trap").
## Merkmal "sprung": ausgelöst, muss mit E neu gestellt werden (gespeichert).

const FxLib := preload("res://scripts/fx.gd")
const RESET := {"pit_trap": {"stick": 6}, "net_trap": {"stick": 2}, "log_trap": {"wood": 8}}
const HOLD := {"net_trap": 9.0}   # so lange sitzt ein Gegner fest (Anführer und Riesen ein Drittel)
const PIT_FALL := 14.0     # Sturzschaden je Meter Tiefe, der erste Meter tut nicht weh
const FILL_TIME := 14.0    # so lange dauert es, bis alle Stämme wieder liegen
const RACK := "res://assets/models/log_rack.glb"
const STACK := [Vector2(0.33, 0.375), Vector2(0.7, 0.4), Vector2(0.98, 0.37), Vector2(1.31, 0.3), Vector2(1.65, 0.2)]   # Mitte der Stämme im Gestell (y, z)
const NET_MAX := 5         # so viele fängt ein Netz
const LOGS := 5
const LOG_R := 0.165
const LOG_LEN := 2.0
const LOG_DPV := 8.0       # Schaden je m/s Rolltempo
const SIGHT := 10.0        # so weit vor den Stämmen löst ein Gegner die Falle aus

var s: Node3D
var world: Node
var _t := 0.0
var _fill := -1.0          # >= 0: das Gestell wird gerade wieder bestückt
var _bits: Node3D          # was von der Decke der Grube in der Tiefe liegt
var _logs: Array = []      # {"n", "v", "dir", "wait", "hit", "rest"}


func _ready() -> void:
	s = get_parent()
	world = s.get_parent()
	_show()
	if sprung() and s.id == "pit_trap":
		_crumble(false)


func sprung() -> bool:
	return s.get_meta("sprung", false)


## Aussehen: gestellt oder ausgelöst.
func _show() -> void:
	for e in [["Cover", not sprung()], ["Hole", sprung()], ["Logs", not sprung()]]:
		var n := s.find_child(e[0], true, false)
		if n:
			n.visible = e[1]
	if s.id == "pit_trap":
		s.collision_layer = 2 if sprung() else 1   # heil trägt sie, zerbrochen kann man sie nur noch anschauen
		world.enemy_nav.clear()
		world.nav_rev += 1


func _set_sprung(on: bool) -> void:
	s.set_meta("sprung", on)
	_fill = -1.0
	for n in get_children():
		n.queue_free()
	_bits = null
	_show()


func prompt() -> String:
	var t: String = Game.BLUEPRINTS[s.id].name
	if _fill >= 0.0:
		return "The logs are being stacked again ..."
	if sprung():
		var need: Dictionary = RESET[s.id]
		return ("[E] Set the trap again  (%s)" if Game.has_items(need) else "Set the trap again: %s") % Game.cost_text(need)
	return "[E] Cut the rope" if s.id == "log_trap" else t


func use() -> void:
	if sprung():
		if _fill < 0.0 and Game.has_items(RESET[s.id]) and _logs.all(func(l): return l.rest > 0.0):
			Game.remove_items(RESET[s.id])
			if s.id == "log_trap":   # Stamm für Stamm, erst danach ist sie scharf
				_fill = 0.0
				Net.send("trap", [s.cells[0], "fill"])
				return
			_set_sprung(false)
			Net.send("trap", [s.cells[0], "set"])
			Sfx.play("hit_wood", s.global_position + Vector3.UP * 0.5, -8.0)
	elif s.id == "log_trap":
		fire()


func fire() -> void:
	Net.send("trap", [s.cells[0], "fire"])
	_go()


func net(what: String) -> void:
	if what == "set":
		_set_sprung(false)
	elif what == "fill":
		_fill = 0.0
	else:
		_go()


## Auslösen: Bild und Ton bei allen.
func _go() -> void:
	if sprung():
		return
	_set_sprung(true)
	var at := s.global_position
	match s.id:
		"pit_trap":
			Sfx.play("chop", at, -2.0, 0.1, 0.05)
			_crumble(true)
		"net_trap":
			Sfx.play("bow", at + Vector3.UP, -3.0, 0.1, 0.05)
		"log_trap":
			Sfx.play("logs", at + Vector3.UP, 2.0)
			_release()


func _process(delta: float) -> void:
	if not _logs.is_empty():
		_roll(delta)
	if _fill >= 0.0:
		_stack(delta)
	if s.id == "pit_trap" and not sprung():   # jeder Spieler merkt selbst, dass er einbricht
		var pl = world.player
		if is_instance_valid(pl) and pl.hp > 0.0 and _on_cover(pl.global_position):
			fire()
			return
	if sprung() or Net.is_client() or s.has_meta("rival"):
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.12
	if s.id == "pit_trap":
		for g in ["enemies", "animals"]:
			for e in get_tree().get_nodes_in_group(g):
				if e.hp > 0 and not (g == "enemies" and (e.puppet or e.kind == "wraith")) and _on_cover(e.global_position):
					fire()
					_hurt()
					return
		return
	var got := []
	var inv := s.global_transform.affine_inverse()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp <= 0 or e.puppet or e.kind == "wraith":
			continue
		var p: Vector3 = inv * e.global_position
		if s.id == "log_trap":
			if p.z > 0.6 and p.z < SIGHT and absf(p.x) < 1.3 and p.y < 1.0 and p.y > -9.0:
				fire()
				return
		elif absf(p.x) < 0.85 and absf(p.z) < 0.85 and absf(p.y) < 0.8:
			got.append(e)
	if got.is_empty():
		return
	for e in get_tree().get_nodes_in_group("enemies"):   # wer dicht daneben geht, wird mit erwischt
		if e.hp > 0 and not e in got and not e.puppet and e.kind != "wraith" and e.global_position.distance_to(s.global_position) < 2.6:
			got.append(e)
	Net.send("trap", [s.cells[0], "fire"])
	_go()
	for e in got.slice(0, NET_MAX):
		var big: bool = e.is_in_group("bosses") or e.STATS[e.kind].get("heavy", false) or not e.leader.is_empty()
		var secs: float = HOLD[s.id] * (0.33 if big else 1.0)
		if e.engine == null:
			hold(e, secs, true, big)
			Net.send("held", [e.net_id, secs, true, big])
	take(got.size())


# ---------------------------------------------------------------- Fallgrube
func _on_cover(p: Vector3) -> bool:
	var d := p - s.global_position
	return absf(d.x) < 0.95 and absf(d.z) < 0.95 and d.y > -0.6 and d.y < 0.45


func _floor() -> float:
	return world.ground_y(s.global_position.x, s.global_position.z)


## Wer eingebrochen ist, stürzt so tief, wie das Loch gegraben wurde.
func _hurt() -> void:
	var deep := s.global_position.y - _floor()
	await get_tree().create_timer(sqrt(maxf(0.1, deep) * 0.09) + 0.1, false).timeout
	for g in ["enemies", "animals"]:
		for e in get_tree().get_nodes_in_group(g):
			var d: Vector3 = e.global_position - s.global_position
			if e.hp > 0 and absf(d.x) < 1.2 and absf(d.z) < 1.2 and d.y < -0.5 and d.y > -deep - 1.0:
				if g == "enemies":
					e.take_damage((deep - 1.0) * PIT_FALL, true)
				else:
					e.take_damage((deep - 1.0) * PIT_FALL)
				Sfx.play("land", e.global_position, -2.0, 0.1, 0.05)


## Die Decke bricht: Äste und Laub fallen ins Loch und bleiben unten liegen.
func _crumble(fall: bool) -> void:
	_bits = Node3D.new()
	add_child(_bits)
	var rng := RandomNumberGenerator.new()
	rng.seed = s.cells[0].x * 7 + s.cells[0].z
	var down := _floor() - s.global_position.y + 0.06
	var t := sqrt(maxf(0.1, -down) * 0.21)
	for i in 34:
		var mi := MeshInstance3D.new()
		var leaf := i >= 14
		if leaf:
			mi.mesh = _leaf_mesh(1, i % 4)
			mi.scale = Vector3.ONE * rng.randf_range(0.45, 0.8)
		else:
			mi.mesh = _stick_mesh()
			mi.scale = Vector3(1, rng.randf_range(0.3, 0.75), 1)
		var from := Vector3(rng.randf_range(-0.85, 0.85), 0.05, rng.randf_range(-0.85, 0.85))
		var to := Vector3(from.x * 0.75, down + rng.randf_range(0.0, 0.12), from.z * 0.75)
		var r0 := Vector3(0, rng.randf() * TAU, 0.0 if leaf else PI / 2)
		var r1 := Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * TAU, 0.0 if leaf else PI / 2 + rng.randf_range(-0.2, 0.2))
		mi.position = from if fall else to
		mi.rotation = r0 if fall else r1
		_bits.add_child(mi)
		if fall:
			var tw := mi.create_tween().set_parallel()
			var tt := t * (rng.randf_range(1.6, 3.0) if leaf else rng.randf_range(1.0, 1.25))
			tw.tween_property(mi, "position", to, tt).set_trans(Tween.TRANS_SINE if leaf else Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(mi, "rotation", r1 + (Vector3(TAU, 0, 0) if rng.randf() < 0.4 else Vector3.ZERO), tt)
	for i in 9:   # abgebrochene Enden stehen am Rand noch über
		var mi := MeshInstance3D.new()
		mi.mesh = _stick_mesh()
		mi.scale = Vector3(1, rng.randf_range(0.14, 0.3), 1)
		var a := TAU * i / 9.0
		var out := Vector3(cos(a), 0, sin(a))
		out /= maxf(absf(out.x), absf(out.z))
		mi.position = out * 1.0 + Vector3.UP * 0.04
		mi.rotation = Vector3(0, -a + rng.randf_range(-0.4, 0.4), PI / 2 - rng.randf_range(0.05, 0.5))
		_bits.add_child(mi)
	if fall:
		FxLib.burst(world, s.global_position + Vector3.UP * 0.1, Color(0.3, 0.24, 0.15), 16, 2.0, 0.045)


# ---------------------------------------------------------------- Stammfalle nachfüllen
func _stack(delta: float) -> void:
	var was := int(_fill / FILL_TIME * LOGS)
	_fill += delta
	var now := mini(int(_fill / FILL_TIME * LOGS), LOGS)
	for i in range(was, now):
		var mi := _log()
		add_child(mi)
		mi.position = Vector3(0, STACK[i].x + 0.25, STACK[i].y + 0.15)
		mi.create_tween().tween_property(mi, "position", Vector3(0, STACK[i].x, STACK[i].y), 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		Sfx.play("hit_wood", s.global_position + Vector3.UP, -6.0, 0.1, 0.05)
	if _fill >= FILL_TIME and not Net.is_client():
		_set_sprung(false)
		Net.send("trap", [s.cells[0], "set"])


## Jede Auslösung nutzt die Falle etwas ab.
func take(_n: int) -> void:
	s.take_damage(s.max_hp * 0.08)


# ---------------------------------------------------------------- festsitzende Gegner
## Gegner steckt fest: in der Grube bis zur Brust im Boden, sonst unter einem Netz. Läuft bei allen (Bild), hält nur beim Host auf.
static func hold(e: Node3D, secs: float, in_net: bool, big := false) -> void:
	var old := e.get_node_or_null("Held")
	if old:
		old.free()
	var h := Node3D.new()
	h.name = "Held"
	h.set_script(load("res://scripts/held.gd"))
	h.left = secs
	h.tall = e.STATS[e.kind].height
	h.wide = e.STATS[e.kind].radius
	h.in_net = in_net
	h.sink = 0.0 if in_net else h.tall * (0.25 if big else 0.55)
	e.add_child(h)


# ---------------------------------------------------------------- rollende Stämme
static var _log_mesh: Mesh


## Ein Stamm aus dem Gestell herausgelöst, damit er rollend genauso aussieht wie gestapelt: die freie obere Hälfte des
## obersten Stamms und dieselbe Hälfte noch einmal für unten.
static func _cut_log() -> Mesh:
	var scene: Node3D = load(RACK).instantiate()
	var mi := scene.find_child("Logs", true, false) as MeshInstance3D
	var to := Transform3D.IDENTITY
	var up: Node = mi
	while up is Node3D:
		to = (up as Node3D).transform * to
		up = up.get_parent()
	to = Transform3D(Basis(), -Vector3(0, STACK[4].x, STACK[4].y)) * to
	var arr := mi.mesh.surface_get_arrays(0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for flip in [Basis(), Basis(Vector3.RIGHT, PI)]:
		for i in range(0, arr[Mesh.ARRAY_INDEX].size(), 3):
			var tri := []
			for k in 3:
				tri.append(arr[Mesh.ARRAY_INDEX][i + k])
			var mid: Vector3 = to * ((arr[Mesh.ARRAY_VERTEX][tri[0]] + arr[Mesh.ARRAY_VERTEX][tri[1]] + arr[Mesh.ARRAY_VERTEX][tri[2]]) / 3.0)
			if mid.y < -0.02 or Vector2(mid.y, mid.z).length() > 0.24:
				continue
			for v in tri:
				var p: Vector3 = to * arr[Mesh.ARRAY_VERTEX][v]
				st.set_uv(arr[Mesh.ARRAY_TEX_UV][v])
				st.set_normal(flip * (to.basis * arr[Mesh.ARRAY_NORMAL][v]).normalized())
				st.add_vertex(flip * p)
	st.generate_tangents()
	var m := mi.get_active_material(0)
	scene.free()
	var out := st.commit()
	out.surface_set_material(0, m)
	return out


static func _log() -> MeshInstance3D:
	if _log_mesh == null:
		_log_mesh = _cut_log()
	var mi := MeshInstance3D.new()
	mi.mesh = _log_mesh
	return mi


func _release() -> void:
	for i in LOGS:
		var n := Node3D.new()
		world.add_child(n)
		n.add_child(_log())
		n.global_transform = Transform3D(s.global_transform.basis, s.global_transform * Vector3(0, 0.35 + i * 0.32, 0.45))
		var dir := s.global_transform.basis.z.rotated(Vector3.UP, (posmod(i * 37 + s.cells[0].x, 7) - 3) * 0.035)
		_logs.append({"n": n, "v": 4.5 + i * 0.35, "dir": dir, "wait": i * 0.14, "hit": {}, "rest": 0.0, "vy": 0.0})


func _roll(delta: float) -> void:
	for l in _logs.duplicate():
		var n: Node3D = l.n
		if l.wait > 0.0:
			l.wait -= delta
			continue
		var p := n.global_position
		if l.v <= 0.0:   # liegt still, versinkt später
			l.rest += delta
			if l.rest > 14.0:
				n.global_position.y -= delta * 0.25
				if l.rest > 16.0:
					n.queue_free()
					_logs.erase(l)
			continue
		var next: Vector3 = p + l.dir * l.v * delta
		var g: float = world.ground_y(next.x, next.z)
		var ahead: float = world.ground_y(p.x + l.dir.x * 0.7, p.z + l.dir.z * 0.7)
		var slope: float = clampf((world.ground_y(p.x, p.z) - ahead) / 0.7, -1.2, 1.2)
		l.v += (slope * 9.0 - 0.9 - (5.0 if world.water_level(next.x, next.z) > g + 0.2 else 0.0)) * delta
		l.v = minf(l.v, 14.0)
		var c := Vector3i(floori(next.x + l.dir.x * 0.3), floori(g + 0.3), floori(next.z + l.dir.z * 0.3))
		var st = world.structures.get(c)
		if st != null and is_instance_valid(st) and st != s and not st.id in ["path", "spikes", "pit_trap", "net_trap", "torch"]:
			if not Net.is_client():
				st.take_damage(l.v * 1.5)
			l.v = 0.0
		l.vy -= 14.0 * delta
		var y: float = p.y + l.vy * delta
		if y <= g + LOG_R:
			y = g + LOG_R
			l.vy = maxf((g + LOG_R - p.y) / maxf(delta, 0.001) * 0.3, 0.0) if g + LOG_R > p.y else 0.0
		n.global_position = Vector3(next.x, y, next.z)
		n.get_child(0).rotate_x(l.v * delta / LOG_R)
		if l.v < 0.4:
			l.v = 0.0
		if Net.is_client():
			continue
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.hp <= 0 or l.hit.has(e.get_instance_id()) or e.kind == "wraith":
				continue
			var d: Vector3 = e.global_position - n.global_position
			var side: float = absf(d.dot(n.global_transform.basis.x))
			if side < LOG_LEN / 2.0 + 0.3 and absf(d.dot(l.dir)) < 0.35 + e.STATS[e.kind].radius and absf(d.y) < 1.4:
				l.hit[e.get_instance_id()] = true
				var big: bool = e.STATS[e.kind].get("heavy", false) or e.is_in_group("bosses") or e.engine != null
				e.knock = l.dir * l.v * (0.5 if big else 1.3)
				e.take_damage(l.v * LOG_DPV, true)
				Sfx.play("hit_wood", e.global_position + Vector3.UP * 0.5, -2.0, 0.15, 0.05)
				l.v *= 0.55 if big else 0.85


func _exit_tree() -> void:
	for l in _logs:
		if is_instance_valid(l.n):
			l.n.queue_free()


# ---------------------------------------------------------------- Aussehen
static var _cache := {}


## Netz aus Seil: gerechnetes Bild mit Löchern.
static func net_material() -> StandardMaterial3D:
	if not _cache.has("net"):
		var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var a := absf(fposmod((x + y) / 16.0, 1.0) - 0.5)   # schräge Maschen
				var b := absf(fposmod((x - y) / 16.0, 1.0) - 0.5)
				var k := maxf(a, b)
				var twist := 0.85 + 0.15 * sin((x if a > b else y) * 1.6)
				img.set_pixel(x, y, Color(0.62 * twist, 0.52 * twist, 0.36 * twist, 1.0 if k > 0.41 else 0.0))
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.35
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		_cache.net = m
	return _cache.net


static func visual(root: Node3D, id: String, box: Callable, cyl: Callable) -> void:
	if id == "log_trap":
		return   # Modell log_rack.glb (world.gd)
	var cover := Node3D.new()
	cover.name = "Cover"
	root.add_child(cover)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	if id == "pit_trap":
		for i in 20:   # Äste kreuz und quer, die Enden liegen auf dem Rand, darauf Laub
			var long := i < 9
			var st := MeshInstance3D.new()
			st.mesh = _stick_mesh()
			st.scale = Vector3(1.15, rng.randf_range(0.98, 1.12), 1.15) if long else Vector3(0.8, rng.randf_range(0.75, 1.0), 0.8)
			var off := -0.9 + (i / 8.0 if long else (i - 9) / 10.0) * 1.8 + rng.randf_range(-0.06, 0.06)
			st.rotation = Vector3(0, (0.0 if long else PI / 2) + rng.randf_range(-0.12, 0.12), PI / 2 + rng.randf_range(-0.015, 0.015))
			st.position = Vector3(0, 0.02, off) if long else Vector3(off, 0.055, rng.randf_range(-0.12, 0.12))
			cover.add_child(st)
		var lm := MeshInstance3D.new()
		lm.mesh = _leaf_mesh(34, 5)
		cover.add_child(lm)
	else:
		var pm := PlaneMesh.new()
		pm.size = Vector2.ONE * 1.8
		pm.subdivide_width = 10
		pm.subdivide_depth = 10
		var am := ArrayMesh.new()
		var arr := pm.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			vs[i].y = 0.05 + 0.035 * sin(vs[i].x * 7.0) * cos(vs[i].z * 6.0)
		arr[Mesh.ARRAY_VERTEX] = vs
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var nm := net_material().duplicate()
		nm.uv1_scale = Vector3(1.6, 1.6, 1)
		am.surface_set_material(0, nm)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		cover.add_child(mi)
		cover.add_child(_litter(rng, 45))
		for sx in [-1, 1]:
			for sz in [-1, 1]:   # Pflöcke mit Seilwicklung
				var peg: Node3D = cyl.call(0.03, 0.045, 0.42, Color(0.4, 0.29, 0.17), Vector3(sx * 0.92, 0.16, sz * 0.92))
				peg.rotation = Vector3(sz * 0.25, 0, -sx * 0.25)
				root.add_child(peg)
				root.add_child(cyl.call(0.055, 0.055, 0.06, Color(0.66, 0.56, 0.38), Vector3(sx * 0.91, 0.2, sz * 0.91)))


## Ast, 2,4 m lang, leicht krumm und zum Ende dünner.
static func _stick_mesh() -> Mesh:
	if not _cache.has("stick"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ring := func(k: int, q: int) -> Vector3:
			var u := k / 8.0
			var r := lerpf(0.024, 0.011, u) * (1.0 + 0.25 * sin(k * 2.3))
			return Vector3(0.05 * sin(u * 5.0) + cos(TAU * q / 6.0) * r, (u - 0.5) * 2.4, 0.03 * sin(u * 8.0 + 1.0) + sin(TAU * q / 6.0) * r)
		for k in 8:
			for q in 6:
				for v in [[k, q], [k + 1, q], [k, q + 1], [k, q + 1], [k + 1, q], [k + 1, q + 1]]:
					st.set_uv(Vector2(v[1] / 6.0, v[0] * 0.35))
					st.set_normal(Vector3(cos(TAU * v[1] / 6.0), 0, sin(TAU * v[1] / 6.0)))
					st.add_vertex(ring.call(v[0], v[1]))
		var m := StandardMaterial3D.new()
		m.albedo_texture = preload("res://assets/textures/bark_oak.png")
		m.albedo_color = Color(1.0, 0.86, 0.7)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		var out := st.commit()
		out.surface_set_material(0, m)
		_cache.stick = out
	return _cache.stick


## Welke Eichenzweige, flach übereinander (Blattbild der Eichen, bräunlich eingefärbt). n = 1: ein Zweig um den Ursprung.
static func _leaf_mesh(n: int, seed_: int) -> Mesh:
	var key := "leaf%d_%d" % [n, seed_]
	if not _cache.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_ + 40
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in n:
			var c := Vector3.ZERO
			if n > 1:   # gleichmäßig verteilt, die äußeren überlappen den Rand unregelmäßig
				var a := i * 2.4
				c = Vector3(cos(a), 0, sin(a)) * 1.04 * sqrt((i + 0.5) / n)
				c /= lerpf(1.0, maxf(absf(cos(a)), absf(sin(a))), 1.0)   # bis in die Ecken
				c.y = 0.075 + 0.004 * i
			var half := rng.randf_range(0.36, 0.5)
			var turn := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_euler(Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1)))
			var col: Color = [Color(0.75, 0.5, 0.42), Color(0.6, 0.46, 0.4), Color(0.44, 0.6, 0.42), Color(0.9, 0.56, 0.36), Color(0.5, 0.4, 0.4)][rng.randi() % 5]
			for x in 4:
				for z in 4:
					for q in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
						var u := Vector2(x + q[0], z + q[1]) / 4.0
						var o := u * 2.0 - Vector2.ONE
						var y := 0.05 * sin(o.x * 4.0 + i) * cos(o.y * 3.0 + i * 1.7) - 0.05 * o.length_squared()
						st.set_uv(u)
						st.set_color(col)
						st.set_normal((turn * Vector3(o.x * 0.25, 1, o.y * 0.25)).normalized())
						st.add_vertex(c + turn * Vector3(o.x * half, y, o.y * half))
		var m := StandardMaterial3D.new()
		m.albedo_texture = preload("res://assets/models/tree_oak_0_leaf_oak.png")
		m.albedo_color = Color(1.25, 0.8, 0.75)
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.4
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		var out := st.commit()
		out.surface_set_material(0, m)
		_cache[key] = out
	return _cache[key]


## Laub zum Tarnen: ein Netz aus kleinen liegenden Blättern.
static func _litter(rng: RandomNumberGenerator, n: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var c := Vector3(rng.randf_range(-0.88, 0.88), rng.randf_range(0.1, 0.16), rng.randf_range(-0.88, 0.88))
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
		var col: Color = [Color(0.42, 0.27, 0.1), Color(0.32, 0.22, 0.1), Color(0.28, 0.32, 0.12), Color(0.5, 0.36, 0.14)][i % 4]
		var r := rng.randf_range(0.06, 0.11)
		var pts := [Vector3(0, 0, -r * 1.5), Vector3(r * 0.7, 0.01, 0), Vector3(0, 0, r * 1.5), Vector3(-r * 0.7, 0.01, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(b * Vector3.UP)
			st.add_vertex(c + b * pts[k])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	return mi
