extends RefCounted
## Gänge der großen Höhlen: jeder kündigt den Raum an, zu dem er führt. Fäden und Kokons zum Nest, Wurzeln, Pilze und Saftadern zum Hain,
## gemauerte Bögen mit Totenlichtern um die Gruft, Kristalladern zum See, glühende Risse zur Glutkammer.
## Wände werden per Strahl gesucht; nichts hat Kollision, alles liegt an Wand und Decke, der Weg bleibt frei. Bei allen gleich (fester Samen).

const Deco := preload("res://scripts/cave_deco.gd")
const Tomb := preload("res://scripts/cave_tomb.gd")
const Works := preload("res://scripts/cave_works.gd")
const EYE := 1.35      # Strahlen gehen von hier aus (über dem Boden)
const WAYS := [["nest", ["n0", "n1", "n2", "n3"]], ["wood", ["f0", "f1", "f2"]], ["wood", ["u0", "u1"]], ["crypt", ["u1", "u2"]],
	["crypt", ["t0", "t1", "t2", "t3", "t4"]], ["lake", ["b1", "b0", "shore"]], ["lake", ["lk1", "lk0"]], ["lava", ["v0", "v1", "v2"]]]
static var _m := {}


static func furnish(cave: Node3D, i: int, root: Node3D) -> void:
	var s: Dictionary = cave.sites[i]
	var lots := {}
	var ribs := []       # Quader aller Bögen
	var silk := []       # Fäden: [a, b]
	var veins := {}      # Raum -> Netz
	for w in WAYS.size():
		var kind: String = WAYS[w][0]
		var rng := RandomNumberGenerator.new()
		rng.seed = 900 + i * 50 + w
		var line := _line(root, s, WAYS[w][1])
		for n in line.size():
			var c: Vector3 = line[n][0]
			var dir: Vector3 = line[n][1]
			match kind:
				"nest":
					_nest(root, lots, silk, c, dir, n, rng)
				"wood":
					_dress(root, lots, kind, c, dir, {"root": 5, "shelf": 6, "fern": 4}, 3, rng)
				"crypt":
					if n % 3 == 1:
						_rib(cave, root, ribs, c, dir, n % 6 == 1)
					else:
						_dress(root, lots, kind, c, dir, {"web": 2, "root": 2}, 1, rng)
				"lake":
					_dress(root, lots, kind, c, dir, {"gem": 4, "shelf": 2, "spike": 2}, 2, rng)
				"lava":
					_foot(root, lots, kind, c, dir, "basalt", rng)
			if n % 5 == 2 and kind != "crypt":
				Deco._light(cave, root, c + Vector3.UP * 0.4, {"nest": Color(0.75, 0.85, 0.7), "wood": Color(0.35, 1.0, 0.65),
					"lake": Color(0.4, 0.75, 1.0), "lava": Color(1.0, 0.42, 0.14)}[kind], 6.5, 0.9 if kind != "nest" else 0.45)
		if kind in ["wood", "lake", "lava"]:
			if not veins.has(kind):
				veins[kind] = _st()
			for k in (6 if kind == "lava" else 3):
				_vein(root, veins[kind], line, rng, 0.34 if kind == "lava" else 0.24)
	Deco._emit(root, lots, s.rock, 45.0)
	if not ribs.is_empty():
		_show(root, Tomb._boxes(ribs), Tomb._hewn())
	if not silk.is_empty():
		_show(root, _threads(silk), Deco._mat.silk)
	for k: String in veins:
		_show(root, veins[k].commit(), _glow(k)).name = "Ways_" + k
	root.set_meta("ways", [ribs.size(), silk.size(), lots.size()])


## Mittellinie eines Gangs alle 1,3 m: [Punkt in Augenhöhe, Richtung]; nur wo wirklich ein Gang ist (Wände nah).
static func _line(root: Node3D, s: Dictionary, names: Array) -> Array:
	var out := []
	for q in names.size() - 1:
		if not s.pts.has("P_" + names[q]) or not s.pts.has("P_" + names[q + 1]):
			continue
		var a: Vector3 = root.to_local(s.pts["P_" + names[q]])
		var b: Vector3 = root.to_local(s.pts["P_" + names[q + 1]])
		var steps := maxi(1, roundi(a.distance_to(b) / 1.3))
		var dir := ((b - a) * Vector3(1, 0, 1)).normalized()
		for k in steps:
			var fl := Works._floor(root, a.lerp(b, float(k) / steps))
			if fl.is_empty():
				continue
			var c: Vector3 = fl.at + Vector3.UP * EYE
			var side := Vector3.UP.cross(dir)
			var l := _hit(root, c, side, 4.5)
			var r := _hit(root, c, -side, 4.5)
			if l.is_empty() or r.is_empty() or _hit(root, c, Vector3.UP, 5.0).is_empty():
				continue
			var mid: Vector3 = (l.at + r.at) * 0.5   # in die Mitte rücken
			fl = Works._floor(root, mid)
			if not fl.is_empty():
				out.append([fl.at + Vector3.UP * EYE, dir])
	return out


static func _hit(root: Node3D, from: Vector3, d: Vector3, far: float) -> Dictionary:
	var h := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(root.to_global(from), root.to_global(from + d * far), 1))
	if h.is_empty():
		return {}
	return {"at": root.to_local(h.position), "n": (root.global_basis.inverse() * h.normal).normalized()}


## Lage auf einer Fläche: y zeigt aus dem Fels heraus.
static func _on(h: Dictionary, k: float) -> Transform3D:
	var y: Vector3 = h.n
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, y, x.cross(y)).scaled(Vector3.ONE * k), h.at - y * 0.03)


## Bewuchs an beiden Wänden.
static func _dress(root: Node3D, lots: Dictionary, room: String, c: Vector3, dir: Vector3, mix: Dictionary, most: int, rng: RandomNumberGenerator) -> void:
	var side := Vector3.UP.cross(dir)
	for n in most:
		var a := rng.randf_range(-0.45, 0.75)
		var h := _hit(root, c + dir * rng.randf_range(-0.6, 0.6), (side * (1.0 if rng.randf() < 0.5 else -1.0) * cos(a) + Vector3.UP * sin(a)).normalized(), 4.5)
		if h.is_empty() or absf(h.n.y) > 0.75:
			continue
		Deco._place(lots, room, Deco._pick(mix, rng), "W", _on(h, rng.randf_range(0.6, 1.1)), rng)


## Basalt am Fuß der Wände.
static func _foot(root: Node3D, lots: Dictionary, room: String, c: Vector3, dir: Vector3, kind: String, rng: RandomNumberGenerator) -> void:
	for s in [-1.0, 1.0]:
		if rng.randf() < 0.45:
			continue
		var h := _hit(root, c + Vector3.DOWN * 0.7, Vector3.UP.cross(dir) * s, 4.5)
		if h.is_empty():
			continue
		var fl := Works._floor(root, h.at - Vector3.UP.cross(dir) * s * 0.12)
		if not fl.is_empty():
			Deco._place(lots, room, kind, "D", Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.5, 0.8)), fl.at), rng)


## Zum Nest hin immer dichter: Netze in den Ecken, Kokons und Fäden unter der Decke, Knochen am Rand.
static func _nest(root: Node3D, lots: Dictionary, silk: Array, c: Vector3, dir: Vector3, n: int, rng: RandomNumberGenerator) -> void:
	var side := Vector3.UP.cross(dir)
	_dress(root, lots, "nest", c, dir, {"web": 3, "spike": 1}, 1, rng)
	var up := _hit(root, c, Vector3.UP, 5.0)
	if n % 2 == 0 and not up.is_empty() and up.at.y - c.y > 1.0:
		Deco._place(lots, "nest", "silk" if n % 4 == 0 else "cocoon", "C", Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.5, 0.75)), up.at), rng)
	for k in 2 + n / 3:   # Fäden quer durch den Gang, alle über Kopfhöhe
		var l := _hit(root, c + dir * rng.randf_range(-0.7, 0.7), (side + Vector3.UP * rng.randf_range(0.55, 1.6)).normalized(), 5.0)
		var r := _hit(root, c + dir * rng.randf_range(-0.7, 0.7), (-side + Vector3.UP * rng.randf_range(0.55, 1.6)).normalized(), 5.0)
		if not l.is_empty() and not r.is_empty() and minf(l.at.y, r.at.y) > c.y + 0.75:
			silk.append([l.at, r.at])


## Gemauerter Bogen, der dem Querschnitt des Gangs folgt; an jedem zweiten brennt ein Totenlicht.
static func _rib(cave: Node3D, root: Node3D, ribs: Array, c: Vector3, dir: Vector3, lit: bool) -> void:
	var side := Vector3.UP.cross(dir)
	const N := 15
	var step := (PI + 1.5) / (N - 1)
	var hits := []
	for k in N:
		var a := -0.75 + k * step
		var d := side * cos(a) + Vector3.UP * sin(a)
		var h := _hit(root, c, d, 5.0)
		if h.is_empty() or c.distance_to(h.at) < 1.0:
			return   # zu eng oder offen: hier kein Bogen
		hits.append([c.distance_to(h.at), d, h.n.y])
	for k in N:
		if hits[k][2] > 0.65 and hits[k][1].y < 0.0:
			continue   # das ist schon der Boden
		# glatter Bogen: Mittel mit den Nachbarn, aber nie weiter draußen als der Fels
		var r: float = minf(hits[k][0], (hits[maxi(k - 1, 0)][0] + hits[k][0] + hits[mini(k + 1, N - 1)][0]) / 3.0)
		var d: Vector3 = hits[k][1]
		var top := k == N / 2
		var size := Vector3(r * step * 0.97, 0.5 if not top else 0.62, 0.52 + 0.05 * (k % 2) + (0.1 if top else 0.0))
		ribs.append([size, Transform3D(Basis(d.cross(dir), d, dir), c + d * (r - 0.02))])
	if not lit:
		return
	for s in [-1.0, 1.0]:
		var h := _hit(root, c + Vector3.UP * 0.35, side * s, 5.0)
		if h.is_empty():
			continue
		var at: Vector3 = h.at - side * s * 0.36
		ribs.append([Vector3(0.24, 0.1, 0.26), Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), at)])   # Konsole
		if s < 0.0:
			cave.world._torch_light(root.to_global(at + Vector3.UP * 0.08), Tomb.SOUL, 6.5)
		else:
			ribs.append([Vector3(0.13, 0.14, 0.13), Transform3D(Basis(side, 0.5), at + Vector3.UP * 0.1)])


## Ader: Band, das auf Wand und Decke den Gang entlangläuft und dort endet, wo der Fels wegspringt.
static func _vein(root: Node3D, st: SurfaceTool, line: Array, rng: RandomNumberGenerator, wide: float) -> void:
	if line.size() < 3:
		return
	var a := rng.randf_range(-0.5, 0.9)
	if rng.randf() < 0.5:
		a = PI - a
	var pts := []
	var from := rng.randi_range(0, line.size() / 3)
	for n in range(from, line.size()):
		for q in 3:
			var c: Vector3 = line[n][0]
			if n + 1 < line.size():
				if c.distance_to(line[n + 1][0]) > 2.6:
					break
				c = c.lerp(line[n + 1][0], q / 3.0)
			a += rng.randf_range(-0.16, 0.16)
			var dir: Vector3 = line[n][1]
			var h := _hit(root, c, Vector3.UP.cross(dir) * cos(a) + Vector3.UP * sin(a), 5.0)
			if h.is_empty() or (not pts.is_empty() and pts[-1][0].distance_to(h.at) > 1.1):
				_ribbon(st, pts, wide)
				pts = []
				continue
			pts.append([h.at + h.n * 0.035, h.n])
	_ribbon(st, pts, wide)


static func _ribbon(st: SurfaceTool, pts: Array, wide: float) -> void:
	if pts.size() < 4:
		return
	var far := 0.0
	var last := []
	for n in pts.size():
		var d: Vector3 = (pts[mini(n + 1, pts.size() - 1)][0] - pts[maxi(n - 1, 0)][0]).normalized()
		var x: Vector3 = d.cross(pts[n][1]).normalized() * wide * 0.5
		if n > 0:
			far += pts[n][0].distance_to(pts[n - 1][0])
		var k := clampf(minf(n, pts.size() - 1 - n) / 3.0, 0.0, 1.0)
		var row := [pts[n][0] - x, pts[n][0] + x, far, k]
		if n > 0:
			for v in [[last, 0], [row, 0], [row, 1], [last, 0], [row, 1], [last, 1]]:
				st.set_uv(Vector2(v[0][2], v[1]))
				st.set_color(Color(v[0][3], 0, 0))
				st.set_normal(pts[n][1])
				st.add_vertex(v[0][v[1]])
		last = row


## Durchhängende Fäden als dünne Kreuzbänder.
static func _threads(l: Array) -> Mesh:
	var st := _st()
	for t in l:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var x := (b - a).normalized().cross(Vector3.UP).normalized()
		var p := []
		for n in 7:
			p.append(a.lerp(b, n / 6.0) + Vector3.DOWN * sin(n / 6.0 * PI) * a.distance_to(b) * 0.07)
		for w: Vector3 in [x * 0.0035, Vector3.UP * 0.0035]:
			for n in 6:
				for v: Vector3 in [p[n] - w, p[n] + w, p[n + 1] + w, p[n] - w, p[n + 1] + w, p[n + 1] - w]:
					st.set_color(Color(0.5, 0.5, 0.47))
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
	return st.commit()


static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _glow(k: String) -> ShaderMaterial:
	if not _m.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/cave_vein.gdshader")
		m.set_shader_parameter("tone", {"lava": Color(1.0, 0.24, 0.02), "lake": Color(0.12, 0.45, 1.0), "wood": Color(0.15, 0.9, 0.4)}[k])
		m.set_shader_parameter("power", 0.95 if k == "lava" else 0.4)
		_m[k] = m
	return _m[k]


static func _show(root: Node3D, mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi
