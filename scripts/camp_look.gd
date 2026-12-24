extends RefCounted
## Einrichtung der Orklager: Jagdlager (gespannte Felle, Fleischgestell), Kriegslager (Banner, Waffenständer, Schilde),
## Räuberlager (Holzstapel, Käfig, Totempfahl). Überall Kessel über dem Feuer, Fässer, Kisten, Knochen und Schädelpfähle am Tor.
## Achsen der Wurzel: z zeigt zum Tor, x quer dazu.

const Deco := preload("res://scripts/cave_deco.gd")
const Small := preload("res://scripts/small_look.gd")
const Dg := preload("res://scripts/dungeon_deco.gd")
const Parts := preload("res://scripts/parts.gd")
static var _m := {}


static func dress(w: Node3D, variant: int, c: Vector2, h: int, gate_a: float, R: int, seed_: int) -> void:
	Deco._materials()
	var fwd := Vector3(cos(gate_a), 0, sin(gate_a))
	var root := Node3D.new()
	root.name = "CampDeco"
	root.add_to_group("camp_deco")
	root.transform = Transform3D(Basis(Vector3.UP.cross(fwd), Vector3.UP, fwd), Vector3(c.x, h, c.y))
	w.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var lots := {}
	for s in [-1.0, 1.0]:   # Schädelpfähle am Tor
		var at := Vector3(s * 1.9, 0, R - 0.2)
		_add(root, _mesh("stake", func(): return Small.post(2.1, 0.07, 3.0)), Dg.timber(1), at, Vector3(0, s, s * 0.06))
		_lot(lots, "skull", at + Vector3(-s * 0.12, 1.86, 0), 1.5, 0.2 * s)
	if variant != 1:
		_kettle(root)
	var n := 0
	for k in 60:   # Kram am Rand: Fässer, Kisten, Knochen, nie im Weg
		if n >= 11:
			break
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0, sin(a)) * (R - rng.randf_range(1.6, 2.4))
		if absf(p.x) < 2.6 and p.z > 0.0 or absf(p.x) < 1.6 and p.z < 0.0:   # Tor und Truhe frei
			continue
		n += 1
		_lot(lots, ["barrel", "crate", "bones", "bones", "rock"][n % 5], p, rng.randf_range(0.95, 1.25), rng.randf() * TAU)
	for k in 4:
		_lot(lots, "bones", Vector3(rng.randf_range(-3, 3), 0.0, rng.randf_range(-2.5, 3.0)).normalized() * rng.randf_range(1.7, 2.8), rng.randf_range(0.6, 0.9), rng.randf() * TAU)
	match variant:
		0:
			for s in [-1.0, 1.0]:
				_pelt(root, Vector3(s * 4.0, 0, 2.2), s * -1.9, rng)
			_meat(root, Vector3(3.1, 0, 3.6), 0.5)
		1:
			for s in [-1.0, 1.0]:
				var at := Vector3(s * 2.5, 0, R - 1.6)
				_add(root, _mesh("pole", func(): return Small.post(4.2, 0.075, 5.0)), Dg.timber(1), at)
				_add(root, _mesh("yard", func(): return Small.lathe([[0.03, -0.6], [0.04, 0.0], [0.03, 0.6]], 7, 0.02, 0.05, 1.0)), Dg.timber(1), at + Vector3(0, 3.6, 0.09), Vector3(0, 0, PI / 2))
				var cloth: MeshInstance3D = w._flag(Vector2(2.1, 1.0), Color(0.42, 0.05, 0.035), at + Vector3(0, 3.58, 0.13))
				cloth.basis = Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, PI / 2)
				cloth.material_override.set_shader_parameter("sway", 0.35)
				root.add_child(cloth)
				_lot(lots, "skull", at + Vector3(0, 4.02, 0.02), 1.7, 0.0)
				_rack(root, Vector3(s * 3.6, 0, -0.8), s * -PI / 2, rng)
		2:
			var g: Node3D = load("res://assets/models/log_rack.glb").instantiate()
			g.position = Vector3(4.2, 0, 1.0)
			g.rotation.y = -PI / 2
			root.add_child(g)
			_cage(root, Vector3(-4.0, 0, 1.0), lots)
			_totem(root, w, Vector3(-2.4, 0, R - 2.2), lots)
	Deco._emit(root, lots, Deco.rock(), 95.0)


static func _mesh(k: String, make: Callable) -> Mesh:
	if not _m.has(k):
		_m[k] = make.call()
	return _m[k]


static func _add(root: Node3D, mesh: Mesh, m: Material, at: Vector3, turn := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = Transform3D(Basis.from_euler(turn).scaled_local(size), at)
	mi.visibility_range_end = 95.0
	root.add_child(mi)
	return mi


static func _lot(lots: Dictionary, kind: String, at: Vector3, k: float, turn: float) -> void:
	Deco._add(lots, "nest", kind, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * k), at))


static func _iron() -> StandardMaterial3D:
	if not _m.has("iron"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.11, 0.11)
		m.metallic = 0.55
		m.roughness = 0.55
		_m.iron = m
	return _m.iron


static func _soft() -> StandardMaterial3D:
	if not _m.has("soft"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = Parts.GRAIN.soft
		m.vertex_color_is_srgb = true
		m.albedo_color = Color(1.35, 1.35, 1.35)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 2.5
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_m.soft = m
	return _m.soft


## Seil oder Stange zwischen zwei Punkten.
static func _line(root: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	_add(root, Small.arc(a, b, -0.02, r), m, Vector3.ZERO)


## Dreibein mit Kette und Kessel über dem Lagerfeuer.
static func _kettle(root: Node3D) -> void:
	for k in 3:
		var a := k * TAU / 3.0 + 0.5
		var foot := Vector3(cos(a), 0, sin(a)) * 1.05
		var top := Vector3(cos(a + 2.8), 0, sin(a + 2.8)) * 0.12 + Vector3.UP * 2.3
		var d := top - foot
		_add(root, _mesh("leg", func(): return Small.lathe([[0.05, 0.0], [0.042, 1.2], [0.034, 2.55]], 7, 0.03, 0.06, 2.0)), Dg.timber(1), foot, Basis(Quaternion(Vector3.UP, d.normalized())).get_euler())
	_add(root, _mesh("tie", func(): return Small.ring(0.09, 0.05)), Deco._mat.frame, Vector3(0, 2.08, 0))
	_add(root, Deco.mesh("chain"), Deco._mat.chain, Vector3(0, 2.05, 0), Vector3.ZERO, Vector3(0.7, 0.62, 0.7))
	_add(root, _mesh("kettle", func(): return Small.lathe([[0.0, 0.0], [0.16, 0.02], [0.27, 0.12], [0.31, 0.26], [0.27, 0.4], [0.24, 0.44], [0.28, 0.48], [0.25, 0.48], [0.2, 0.42], [0.22, 0.36], [0.0, 0.36]], 18)), _iron(), Vector3(0, 0.92, 0))
	_add(root, _mesh("handle", func(): return Small.arc(Vector3(-0.27, 0, 0), Vector3(0.27, 0, 0), 0.26, 0.012)), _iron(), Vector3(0, 1.36, 0))


## Aufgespanntes Fell im Rahmen.
static func _pelt(root: Node3D, at: Vector3, turn: float, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = turn
	root.add_child(n)
	for s in [-1.0, 1.0]:
		_add(n, _mesh("frame", func(): return Small.post(2.15, 0.055, 7.0)), Dg.timber(1), Vector3(s * 0.95, 0, 0), Vector3(0, s, 0))
	for y in [0.28, 1.95]:
		_add(n, _mesh("rung", func(): return Small.lathe([[0.035, -1.1], [0.042, 0.0], [0.033, 1.1]], 7, 0.02, 0.06, 4.0)), Dg.timber(1), Vector3(0, y, 0.05), Vector3(0, 0, PI / 2))
	var base: Color = [Color(0.3, 0.19, 0.11), Color(0.36, 0.3, 0.24), Color(0.22, 0.14, 0.09)][rng.randi() % 3]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 40
	const RINGS := 4
	var edge := func(i: int) -> Vector2:   # vier Beine, Hals oben, Schwanz unten
		var a := TAU * (i % N) / N
		var r := 0.52 + 0.2 * pow(absf(sin(a * 2.0)), 3.0) + 0.1 * pow(maxf(sin(a), 0.0), 8.0) + 0.02 * sin(a * 13.0)
		return Vector2(cos(a) * r * 0.95, sin(a) * r * 1.12)
	for i in N:
		for k in RINGS:
			for v in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var q: Vector2 = edge.call(i + v[1])
				var f: float = float(k + v[0]) / RINGS
				st.set_color(base.lerp(base.lightened(0.32), smoothstep(0.7, 1.0, f)))
				st.set_smooth_group(0)
				st.add_vertex(Vector3(q.x * f, 1.12 + q.y * f, 0.05 + 0.07 * (1.0 - f * f) + 0.012 * sin(q.x * f * 14.0)))
	st.generate_normals()
	_add(n, st.commit(), _soft(), Vector3.ZERO)
	for i in [5, 15, 25, 35, 10]:   # Schnüre zum Rahmen
		var q: Vector2 = edge.call(i)
		var end := Vector3(signf(q.x) * 0.93, 1.12 + q.y * 1.35, 0.03) if i != 10 else Vector3(0, 1.95, 0.05)
		_line(n, Vector3(q.x * 0.96, 1.12 + q.y * 0.96, 0.05), end, 0.009, Deco._mat.frame)


## Gestell mit Fleisch zum Räuchern.
static func _meat(root: Node3D, at: Vector3, turn: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = turn
	root.add_child(n)
	for s in [-1.0, 1.0]:
		for t in [-0.28, 0.28]:
			_add(n, _mesh("cross", func(): return Small.lathe([[0.04, 0.0], [0.035, 1.0], [0.03, 1.9]], 7, 0.02, 0.05, 8.0)), Dg.timber(1), Vector3(s * 0.8, 0, t * 1.5), Vector3(-t * 0.95, 0, 0))
	_add(n, _mesh("spit", func(): return Small.lathe([[0.03, -1.05], [0.035, 0.0], [0.03, 1.05]], 7, 0.02, 0.05, 9.0)), Dg.timber(1), Vector3(0, 1.58, 0), Vector3(0, 0, PI / 2))
	for k in 5:
		var x := -0.6 + k * 0.3
		_line(n, Vector3(x, 1.58, 0), Vector3(x, 1.36, 0), 0.008, Deco._mat.frame)
		var g: Node3D = load("res://assets/models/meat_leg.glb").instantiate()
		var hold := Node3D.new()
		hold.position = Vector3(x, 1.12, 0)
		hold.rotation = Vector3(0, k * 1.3, PI)
		n.add_child(hold)
		hold.add_child(g)
		var b := _bounds(g)
		var f := 0.48 / maxf(b.size.y, maxf(b.size.x, b.size.z))
		g.scale = Vector3.ONE * f
		g.position = -b.get_center() * f


static func _bounds(g: Node3D) -> AABB:
	var out := AABB()
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		var t := mi.transform
		var p := mi.get_parent()
		while p is Node3D and p != g:
			t = p.transform * t
			p = p.get_parent()
		out = t * mi.get_aabb() if out.size == Vector3.ZERO else out.merge(t * mi.get_aabb())
	return out


## Waffenständer mit Speeren und Schilden.
static func _rack(root: Node3D, at: Vector3, turn: float, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = turn
	root.add_child(n)
	for s in [-1.0, 1.0]:
		_add(n, _mesh("rackpost", func(): return Small.post(1.25, 0.06, 11.0)), Dg.timber(1), Vector3(s * 0.85, 0, 0))
	for y in [0.45, 1.05]:
		_add(n, _mesh("rackbar", func(): return Small.lathe([[0.035, -0.98], [0.04, 0.0], [0.035, 0.98]], 7, 0.015, 0.05, 12.0)), Dg.timber(1), Vector3(0, y, 0.06), Vector3(0, 0, PI / 2))
	for k in 5:
		var turn_ := Vector3(-0.2, 0, rng.randf_range(-0.05, 0.05))
		var foot := Vector3(-0.66 + k * 0.33, 0, 0.36)
		_add(n, _mesh("shaft", func(): return Small.lathe([[0.022, 0.0], [0.024, 1.0], [0.019, 2.0]], 7, 0.01, 0.03, 13.0)), Dg.timber(1), foot, turn_)
		_add(n, _mesh("blade", _blade), _iron(), foot + Basis.from_euler(turn_) * Vector3(0, 1.95, 0), turn_)
	for s in [-1.0, 1.0]:
		_add(n, _mesh("disc", func(): return Small.lathe([[0.0, 0.05], [0.2, 0.045], [0.4, 0.015], [0.43, 0.0], [0.4, -0.012], [0.0, 0.02]], 22)), Deco._mat.frame, Vector3(s * 0.45, 0.44, 0.52), Vector3(PI / 2 - 0.22, 0, 0))
		_add(n, _mesh("boss", func(): return Small.lathe([[0.0, 0.13], [0.06, 0.12], [0.1, 0.08], [0.13, 0.045], [0.13, 0.03], [0.0, 0.03]], 14)), _iron(), Vector3(s * 0.45, 0.44, 0.52), Vector3(PI / 2 - 0.22, 0, 0))
		_add(n, _mesh("band", func(): return Small.ring(0.425, 0.03)), _iron(), Vector3(s * 0.45, 0.44, 0.52), Vector3(PI / 2 - 0.22, 0, 0))


## Speerblatt mit Mittelgrat.
static func _blade() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var out := [Vector2(0.018, 0.0), Vector2(0.022, 0.07), Vector2(0.065, 0.13), Vector2(0.05, 0.24), Vector2(0.0, 0.42)]
	for i in out.size() - 1:
		for s in [-1.0, 1.0]:
			for f in [-1.0, 1.0]:
				var a := Vector3(out[i].x * s, out[i].y, 0)
				var b := Vector3(out[i + 1].x * s, out[i + 1].y, 0)
				var ma := Vector3(0, out[i].y, 0.016 * f)
				var mb := Vector3(0, out[i + 1].y, 0.016 * f * (0.0 if i == out.size() - 2 else 1.0))
				var tri := [ma, a, b, ma, b, mb]
				if s * f > 0.0:
					tri = [ma, b, a, ma, mb, b]
				for v in tri:
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Käfig aus Knüppeln, darin liegen Reste.
static func _cage(root: Node3D, at: Vector3, lots: Dictionary) -> void:
	for k in 16:
		var side := k / 4
		var o := Vector3(-0.75 + (k % 4) * 0.5, 0, -0.75)
		var p := at + o.rotated(Vector3.UP, side * PI / 2)
		_add(root, _mesh("bar", func(): return Small.post(1.95, 0.038, 15.0)), Dg.timber(1), p, Vector3(0, k, 0))
	for y in [0.16, 1.62]:
		for side in 4:
			var o := Vector3(0, y, -0.79).rotated(Vector3.UP, side * PI / 2)
			_add(root, _mesh("rail", func(): return Small.lathe([[0.04, -0.95], [0.045, 0.0], [0.04, 0.95]], 7, 0.015, 0.05, 16.0)), Dg.timber(1), at + o, Vector3(0, side * PI / 2, 0) + Vector3(0, 0, PI / 2))
	for k in 7:
		_add(root, _mesh("rail", func(): return null), Dg.timber(1), at + Vector3(0, 1.68, -0.72 + k * 0.24), Vector3(0, 0, PI / 2), Vector3(0.7, 0.9, 0.7))
	_lot(lots, "bones", at + Vector3(0.2, 0.02, 0.1), 1.0, 0.4)
	_lot(lots, "skull", at + Vector3(-0.35, 0.02, -0.2), 0.9, 2.0)
	_add(root, Deco.mesh("chain"), Deco._mat.chain, at + Vector3(0.25, 1.62, 0.84), Vector3.ZERO, Vector3(1.0, 0.7, 1.0))


## Geschnitzter Pfahl mit Schädeln, Querholz und Fetzen.
static func _totem(root: Node3D, w: Node3D, at: Vector3, lots: Dictionary) -> void:
	_add(root, _mesh("totem", func(): return Small.lathe([[0.24, 0.0], [0.22, 0.35], [0.15, 0.42], [0.15, 0.5], [0.23, 0.6], [0.25, 0.85], [0.21, 1.1], [0.13, 1.18], [0.13, 1.28], [0.2, 1.36], [0.22, 1.6], [0.18, 1.82], [0.11, 1.9], [0.11, 2.0], [0.17, 2.08], [0.16, 2.5], [0.1, 2.75], [0.08, 3.1]], 14, 0.02, 0.06, 20.0)), Dg.timber(1), at)
	for y in [0.46, 1.23, 1.95]:   # rote Wickel
		_add(root, _mesh("wrap", func(): return Small.ring(0.15, 0.06)), Dg._velvet(), at + Vector3(0, y, 0), Vector3.ZERO, Vector3.ONE * (1.05 if y < 1.0 else (0.92 if y < 1.5 else 0.8)))
	_add(root, _mesh("arm", func(): return Small.lathe([[0.03, -0.85], [0.05, 0.0], [0.03, 0.85]], 8, 0.03, 0.06, 21.0)), Dg.timber(1), at + Vector3(0, 2.62, 0.05), Vector3(0, 0, PI / 2))
	_lot(lots, "skull", at + Vector3(0, 2.98, 0.05), 2.6, 0.0)
	_lot(lots, "skull", at + Vector3(0, 0.62, 0.2), 1.2, 0.0)
	for s in [-1.0, 1.0]:
		_line(root, at + Vector3(s * 0.7, 2.6, 0.05), at + Vector3(s * 0.7, 2.28, 0.05), 0.008, Deco._mat.frame)
		_lot(lots, "skull", at + Vector3(s * 0.7, 2.02, 0.05), 1.1, s * 0.3)
		var rag: MeshInstance3D = w._flag(Vector2(0.9, 0.22), Color(0.3, 0.05, 0.04), at + Vector3(s * 0.38, 2.6, 0.08))
		rag.basis = Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, PI / 2)
		rag.material_override.set_shader_parameter("trim", Vector3(0.12, 0.03, 0.025))
		rag.material_override.set_shader_parameter("sway", 0.4)
		rag.visibility_range_end = 95.0
		root.add_child(rag)


## Verwittertes Holz für die Palisade (shaders/camp_logs.gdshader); ground = Höhe des Bodens.
static func weather(logs: Node3D, ground: float) -> void:
	var made := {}
	for mi: MeshInstance3D in logs.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var o := mi.get_active_material(s) as BaseMaterial3D
			if o == null or o.albedo_texture == null:
				continue
			if not made.has(o):
				var m := ShaderMaterial.new()
				m.shader = preload("res://shaders/camp_logs.gdshader")
				m.set_shader_parameter("paint", o.albedo_texture)
				m.set_shader_parameter("relief", o.normal_texture)
				m.set_shader_parameter("ground", ground)
				made[o] = m
			if mi.material_override:
				mi.material_override = made[o]
			else:
				mi.set_surface_override_material(s, made[o])
