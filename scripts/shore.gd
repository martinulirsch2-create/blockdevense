extends Node3D
## Strand: Treibholz, Muscheln und Seesterne, angespülter Tang, Uferfelsen und hin und wieder das Gerippe eines Bootes;
## dazu die Brandung, die mit dem Abstand zur Küste leiser wird. Feste Plätze aus dem Hash (bei allen Spielern gleich).

const Bio := preload("res://scripts/biome_deco.gd")
const P := preload("res://scripts/pitch_deco.gd")
const CHUNK := 40.0
var world: Node
var _surf: AudioStreamPlayer
var _t := 0.0
static var spots := {}   # Art -> eine Stelle (für die Bildtests)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or world.player == null:
		return
	_t = 0.1
	var p: Vector3 = world.player.global_position
	var out: float = world.HALF - 18.0 - world.sea_d(p.x, p.z)   # Meter bis zur Wasserlinie, im Wasser negativ
	var k := clampf(1.0 - maxf(out, 0.0) / 45.0, 0.0, 1.0)
	k = k * k * (1.0 - world.cave_dim) if absf(p.x) < world.HALF + 100.0 else 0.0
	_surf.volume_db = linear_to_db(maxf(k, 0.0001)) + 1.0
	if (k > 0.01) != _surf.playing:
		_surf.playing = k > 0.01


func build(w: Node3D, taken: Dictionary, built: Array) -> void:
	world = w
	_surf = AudioStreamPlayer.new()
	_surf.stream = Sfx.get_stream("surf_loop")
	_surf.bus = "Ambience"
	add_child(_surf)
	var life := preload("res://scripts/shore_life.gd").new()
	life.world = w
	add_child(life)
	var mats := {"wood": Bio._mat(Color(0.5, 0.46, 0.4), "wood"), "rock": Bio._mat(Color(0.85, 0.83, 0.8)), "shell": Bio._mat(Color(0.62, 0.42, 0.34), "soft", 0.45),
		"star": Bio._mat(Color(0.75, 0.27, 0.14), "soft"), "kelp": Bio._mat(Color(0.13, 0.14, 0.05), "soft", 0.35), "tar": Bio._mat(Color(0.31, 0.26, 0.21), "wood")}
	mats.rock.albedo_texture = preload("res://assets/ground/rock_c.webp")
	mats.rock.normal_enabled = true
	mats.rock.normal_texture = preload("res://assets/ground/rock_n.webp")
	mats.rock.roughness = 0.75
	mats.kelp.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats.shell.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fields := {}
	var H: int = w.HALF
	for z in range(-H + 2, H - 2, 3):
		for x in range(-H + 2, H - 2, 3):
			var cx: int = x + int(w._hash01(x, 411, z) * 3.0)
			var cz: int = z + int(w._hash01(x, 412, z) * 3.0)
			var d: float = w.sea_d(cx, cz)
			if d < H - 24 or d > H - 13:
				continue
			var y: float = w.top_y(cx + 0.5, cz + 0.5)
			var roll: float = w._hash01(cx, 413, cz)
			var kind := ""
			if y < 0.75:   # im flachen Wasser nur Felsen
				kind = "rock" if roll < 0.035 and y > -0.9 else ""
			elif y < 2.3:
				for e in [["rock", 0.05], ["wood", 0.12], ["kelp", 0.28 if y < 1.5 else 0.12], ["shell" if y < 1.7 else "", 0.62], ["wreck", 0.624]]:
					if roll < e[1]:
						kind = e[0]
						break
			if kind == "" or taken.has(Vector2i(cx, cz)) or w._near_site(cx, cz):
				continue
			if built.any(func(s): return Vector2(s.cell.x - cx, s.cell.z - cz).length() < (7.0 if kind == "wreck" else 3.0)):
				continue
			var n := Vector3(w.top_y(cx - 0.5, cz + 0.5) - w.top_y(cx + 1.5, cz + 0.5), 2.0, w.top_y(cx + 0.5, cz - 0.5) - w.top_y(cx + 0.5, cz + 1.5)).normalized()
			var turn: float = w._hash01(cx, 416, cz) * TAU
			var xf := Transform3D(Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, turn).scaled(Vector3.ONE * (0.75 + 0.5 * w._hash01(cx, 417, cz))), Vector3(cx + 0.5, y - 0.02, cz + 0.5))
			spots[kind] = xf.origin
			var key := [kind, int(w._hash01(cx, 415, cz) * 4.0) % 4, floori(cx / CHUNK), floori(cz / CHUNK)]
			if not fields.has(key):
				fields[key] = []
			fields[key].append(xf)
			if kind in ["rock", "wreck"]:
				taken[Vector2i(cx, cz)] = true
				if kind == "wreck":   # halb im Sand versunken
					xf.origin.y -= 0.22
					fields[key][-1] = xf
				var body := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				var s := SphereShape3D.new()
				s.radius = 0.75
				cs.shape = s
				body.add_child(cs)
				if kind == "wreck":
					s.radius = 0.55
					for q in [-1.3, 1.3]:
						var c2 := cs.duplicate()
						c2.position.x = q
						body.add_child(c2)
				add_child(body)
				body.transform = xf
	var made := {}
	for key in fields:
		var id := "%s%d" % [key[0], key[1]]
		if not made.has(id):
			made[id] = _make(key[0], key[1], mats)
		var org := Vector3((key[2] + 0.5) * CHUNK, 0, (key[3] + 0.5) * CHUNK)
		for part in made[id]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = fields[key].size()
			for i in fields[key].size():
				mm.set_instance_transform(i, fields[key][i].translated(-org))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = part[1]
			mi.position = org
			mi.visibility_range_end = {"shell": 45.0, "kelp": 70.0}.get(key[0], 150.0)
			if key[0] in ["shell", "kelp"]:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


func _make(kind: String, v: int, mats: Dictionary) -> Array:
	var root := Node3D.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind) + v * 131
	match kind:
		"rock":
			for i in 4 + v:
				var a := r.randf() * TAU
				var s := r.randf_range(0.25, 0.7) if i > 1 else r.randf_range(0.9, 1.5)
				Bio._rock(root, _stone(i % 2 + v * 2), Vector3(s, s * r.randf_range(0.55, 0.8), s * r.randf_range(0.8, 1.2)), Vector3(cos(a), 0.0, sin(a)) * (0.35 if i < 2 else r.randf_range(0.8, 1.6)), mats.rock, r)
		"wood":   # ausgebleichter Ast mit Stummeln, daneben ein paar Stöcke
			var l := r.randf_range(0.8, 1.7)
			P._tube(root, [Vector3(-l, 0.08, 0), Vector3(-l * 0.4, 0.14, r.randf_range(-0.2, 0.2)), Vector3(l * 0.3, 0.12, r.randf_range(-0.2, 0.2)), Vector3(l, 0.2, 0.1)], 0.13, 0.035, mats.wood, 9)
			for i in 3:
				var x := r.randf_range(-l * 0.6, l * 0.6)
				var d := Vector3(r.randf_range(0.2, 0.8), r.randf_range(0.3, 0.9), r.randf_range(-1, 1)).normalized() * r.randf_range(0.25, 0.6)
				P._tube(root, [Vector3(x, 0.12, 0), Vector3(x, 0.14, 0) + d * 0.5, Vector3(x, 0.1, 0) + d], 0.045, 0.012, mats.wood, 6)
			for i in 3:
				var o := Vector3(r.randf_range(-l, l), 0.03, r.randf_range(0.3, 0.8) * (1 if i % 2 else -1))
				var d := Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized() * r.randf_range(0.15, 0.4)
				P._tube(root, [o - d, o + Vector3(0, 0.02, 0), o + d], 0.018, 0.01, mats.wood, 5)
		"kelp":   # flache, gewellte Bänder übereinander
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for b in 26:
				var at := Vector2(r.randf_range(-0.3, 0.3), r.randf_range(-0.13, 0.13))
				var dir := r.randf() * TAU
				var pts := []
				for i in 7:
					pts.append([at, dir])
					dir += r.randf_range(-0.6, 0.6)
					at += Vector2(cos(dir), sin(dir)) * 0.055
				for i in 6:
					var q := []
					for j in [i, i + 1]:
						var wide: float = 0.02 * sin(PI * (j + 0.6) / 7.2)
						var s := Vector2(-sin(pts[j][1]), cos(pts[j][1])) * wide
						var y: float = 0.015 + 0.0022 * b + 0.018 * absf(sin(j * 1.9 + b))
						q.append(Vector3(pts[j][0].x - s.x, y, pts[j][0].y - s.y))
						q.append(Vector3(pts[j][0].x + s.x, y + 0.01, pts[j][0].y + s.y))
					for t in [0, 2, 1, 1, 2, 3]:
						st.set_normal(Vector3.UP)
						st.add_vertex(q[t])
			_mesh(root, st.commit(), mats.kelp)
		"shell":
			for i in 5 + v:
				var a := r.randf() * TAU
				var at := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.1, 0.7) + Vector3(0, 0.012, 0)
				if i == 0 and v % 2 == 0:
					_mesh(root, _star(), mats.star, at, Vector3(0, a, 0), Vector3.ONE * r.randf_range(0.09, 0.14))
				else:
					_mesh(root, _fan(), mats.shell, at, Vector3(r.randf_range(-0.2, 0.2), a, 0), Vector3.ONE * r.randf_range(0.04, 0.085))
		"wreck":   # Kiel und Spanten, eine Seite eingesunken
			# (längs x: _tube verdreht Röhren, die genau längs z laufen)
			var keel := []
			for i in 15:
				var u := i / 7.0 - 1.0
				keel.append(Vector3(u * 2.3, pow(absf(u), 5.0) * (0.95 if u > 0.0 else 0.6), 0))
			_beam(root, keel, Vector3(0, 0, 0.08), 0.11, mats.tar)
			for i in 9:
				var x := -1.8 + i * 0.45
				var wide := 0.85 * sqrt(maxf(1.0 - pow(x / 2.4, 2.0), 0.05))
				for s in [-1.0, 1.0]:
					var h: float = r.randf_range(0.45, 0.95) * (0.55 if s > 0.0 else 1.0)
					_beam(root, [Vector3(x, 0.02, 0), Vector3(x, 0.06, s * wide * 0.45), Vector3(x, 0.18, s * wide * 0.8), Vector3(x, 0.18 + h * 0.5, s * wide), Vector3(x, 0.18 + h, s * wide * 1.03)], Vector3(0.055, 0, 0), 0.05, mats.tar)
			for i in 5:   # Reste der Planken, außen auf den Spanten
				var y := 0.2 + i * 0.13
				var to := r.randf_range(0.0, 1.7)
				var pts := []
				for k in 8:
					var x := lerpf(-2.0, to, k / 7.0)
					pts.append(Vector3(x, y, -0.93 * sqrt(maxf(1.0 - pow(x / 2.35, 2.0), 0.02)) * (0.9 + 0.03 * i)))
				_beam(root, pts, Vector3(0, 0.062, -0.012), 0.016, mats.wood)
	P._merge(root)
	var out := []
	for mi in root.get_children():
		if mi is MeshInstance3D:
			out.append([mi.mesh, mi.material_override])
	root.free()
	return out


## Vierkantiger Balken entlang einer Linie: side = halbe Breite (Richtung und Maß), thick = halbe Dicke quer dazu; das Ende ist abgewittert.
func _beam(root: Node3D, pts: Array, side: Vector3, thick: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rings := []
	for i in pts.size():
		var along: Vector3 = pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		var out := along.cross(side).normalized() * thick
		var k := 0.6 if i == pts.size() - 1 else 1.0
		rings.append([pts[i] + (side + out) * k, pts[i] + (out - side) * k, pts[i] - (side + out) * k, pts[i] + (side - out) * k])
	for i in rings.size() - 1:
		for e in 4:
			for q in [rings[i][e], rings[i + 1][e], rings[i][(e + 1) % 4], rings[i + 1][e], rings[i + 1][(e + 1) % 4], rings[i][(e + 1) % 4]]:
				st.add_vertex(q)
	for c in [[rings[0], [0, 1, 2, 0, 2, 3]], [rings[-1], [0, 2, 1, 0, 3, 2]]]:
		for i in c[1]:
			st.add_vertex(c[0][i])
	st.generate_normals()
	_mesh(root, st.commit(), mat)


## Vom Wasser rund geschliffener Brocken mit Buckeln (Durchmesser 1).
func _stone(v: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 70 + v
	noise.frequency = 1.3
	noise.fractal_octaves = 2
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 20
	sm.rings = 11
	var a := sm.get_mesh_arrays()
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in p.size():
		p[i] *= 1.0 + noise.get_noise_3dv(p[i].snapped(Vector3.ONE * 0.001) * 1.6) * 0.42
	a[Mesh.ARRAY_VERTEX] = p
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	b[Mesh.ARRAY_VERTEX] = p
	b[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	st.deindex()
	st.set_smooth_group(0)
	st.generate_normals()
	return st.commit()


func _mesh(root: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, turn := Vector3.ZERO, size := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(Basis.from_euler(turn).scaled_local(size), at)
	root.add_child(mi)


## Seestern: fünf runde Arme, in der Mitte gewölbt.
func _star() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 30
	for i in N:
		for f in [[0.0, 0.5, 0.22, 0.17], [0.5, 1.0, 0.17, 0.02]]:
			var q := []
			for k in [i, i + 1]:
				var a: float = TAU * k / N
				var rad := 0.38 + 0.62 * pow(absf(cos(a * 2.5)), 3.0)
				q.append(Vector3(cos(a) * rad * f[0], f[2], sin(a) * rad * f[0]))
				q.append(Vector3(cos(a) * rad * f[1], f[3], sin(a) * rad * f[1]))
			for t in [0, 1, 3, 0, 3, 2]:
				st.add_vertex(q[t])
	st.generate_normals()
	return st.commit()


## Muschelschale: gerippter, gewölbter Fächer.
func _fan() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, f: float) -> Vector3:
		var a := lerpf(-1.25, 1.25, i / 14.0)
		return Vector3(sin(a) * f, sin(f * PI * 0.55) * 0.42 * cos(a * 0.8) * (1.0 - f * 0.55) + 0.03 * (i % 2) * f, cos(a) * f)
	for i in 14:
		for k in 4:
			var q := [at.call(i, k / 4.0), at.call(i + 1, k / 4.0), at.call(i, (k + 1) / 4.0), at.call(i + 1, (k + 1) / 4.0)]
			for t in [0, 2, 3, 0, 3, 1]:
				st.add_vertex(q[t])
	st.generate_normals()
	return st.commit()
