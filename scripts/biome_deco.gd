extends RefCounted
## Schmuck für Wüste und Schneeland: Säulenreste, Krüge, Felsen, Gerippe und Dornbüsche im Sand,
## verschneite Felsen, Eis, umgestürzte Stämme und gefrorene Sträucher im Schnee, dazu Grasbüschel.
## Feste Plätze aus dem Hash (kein Welt-Zufall, bei allen Spielern gleich). Jede Form einmal gebaut, je Feld ein MultiMesh.

const P := preload("res://scripts/pitch_deco.gd")
const Parts := preload("res://scripts/parts.gd")
const DESERT := [["rocks", 0.3], ["shrub", 0.3], ["column", 0.13], ["jars", 0.09], ["bones", 0.07], ["drums", 0.11]]
const SNOW := [["snowrocks", 0.36], ["log", 0.2], ["ice", 0.17], ["frost_shrub", 0.23], ["bones", 0.04]]
const SOLID := {"rocks": [0.75, 1.0], "snowrocks": [0.85, 1.2], "column": [0.42, 2.4], "ice": [0.5, 1.2], "log": [0.3, 0.5], "drums": [0.4, 0.6]}   # Halbmesser, Höhe
const CHUNK := 40.0


static func _mat(col: Color, kind := "stone", rough := 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/bark_oak.png") if kind == "bark" else Parts.GRAIN[kind]
	var k := 2.4 if kind == "bark" else 1.25
	m.albedo_color = Color(col.r * k, col.g * k, col.b * k)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * (0.9 if kind != "soft" else 1.6)
	m.roughness = rough
	return m


## Drehkörper aus [Halbmesser, Höhe]-Punkten (Krüge, Säulentrommeln).
static func _lathe(parent: Node3D, prof: Array, mat: Material, at := Vector3.ZERO, rot := Vector3.ZERO, seg := 18, flute := 0.0) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in prof.size() - 1:
		var a: Array = prof[i]
		var b: Array = prof[i + 1]
		var slope := Vector2(b[1] - a[1], a[0] - b[0]).normalized()
		for k in seg:
			var q := []
			for c in [[a, k], [a, k + 1], [b, k + 1], [b, k]]:
				var w: float = c[1] * TAU / seg
				var r: float = c[0][0] * (1.0 - flute * float(int(c[1]) % 2))   # Kannelur: jede zweite Kante weiter innen
				q.append([Vector3(cos(w) * r, c[0][1], sin(w) * r), Vector3(cos(w) * slope.x, slope.y, sin(w) * slope.x)])
			for j in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[j][1])
				st.add_vertex(q[j][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)


static func _rock(root: Node3D, mesh: Mesh, size: Vector3, at: Vector3, mat: Material, r: RandomNumberGenerator) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.basis = Basis.from_euler(Vector3(r.randf_range(-0.4, 0.4), r.randf() * TAU, r.randf_range(-0.4, 0.4))).scaled_local(size)
	root.add_child(mi)


static func _shrub(root: Node3D, mat: Material, r: RandomNumberGenerator) -> void:
	for b in 9:
		var a := b * 2.4
		var d := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.25, 0.6)
		var h := r.randf_range(0.35, 0.85)
		var mid := d * 0.45 + Vector3(0, h * 0.6, 0)
		var top := d + Vector3(r.randf_range(-0.1, 0.1), h, r.randf_range(-0.1, 0.1))
		P._tube(root, [Vector3.ZERO, mid, top], 0.024, 0.006, mat, 5)
		for q in 4:
			var o := mid.lerp(top, q * 0.25)
			var s := Vector3(r.randf_range(-1, 1), r.randf_range(0.2, 0.9), r.randf_range(-1, 1)).normalized() * r.randf_range(0.14, 0.3)
			P._tube(root, [o, o + s * 0.6 + Vector3(0, 0.02, 0), o + s], 0.01, 0.002, mat, 4)


## Eine Form bauen: [[Netz, Material], ...]
static func _make(kind: String, v: int, world: Node3D, mats: Dictionary) -> Array:
	var root := Node3D.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind) + v * 977
	var rm: Mesh = world.high.rock_mesh()
	match kind:
		"rocks", "snowrocks":
			var m: Material = mats.sandstone if kind == "rocks" else mats.greystone
			var s := r.randf_range(0.8, 1.15)
			_rock(root, rm, Vector3(1.7, 1.5, 1.4) * s, Vector3(0, 0.25, 0), m, r)
			_rock(root, rm, Vector3(1.0, 0.8, 1.1) * s, Vector3(0.75, 0.12, 0.35) * s, m, r)
			for i in 5:
				var a := r.randf() * TAU
				_rock(root, rm, Vector3.ONE * r.randf_range(0.16, 0.42), Vector3(cos(a), 0.0, sin(a)) * r.randf_range(0.9, 1.6) + Vector3(0, 0.05, 0), m, r)
		"shrub":
			_shrub(root, mats.dry, r)
		"frost_shrub":
			_shrub(root, mats.frost, r)
		"bones":
			P.skeleton(root, r, mats.bone, mats.dark)
		"column":   # Säulenstumpf auf Sockel, oben abgebrochen
			var h := [1.1, 1.9, 2.5][v % 3] as float
			var tilt := Vector3(r.randf_range(-0.1, 0.1), 0, r.randf_range(-0.12, 0.12))
			var sock := Node3D.new()
			sock.rotation = tilt
			root.add_child(sock)
			P._box(sock, Vector3(1.0, 0.3, 1.0), Vector3(0, 0.0, 0), mats.sandstone)
			_lathe(sock, [[0.44, 0.12], [0.47, 0.2], [0.44, 0.28], [0.37, 0.33]], mats.sandstone)
			_lathe(sock, [[0.36, 0.3], [0.34, h * 0.5], [0.32, h]], mats.sandstone, Vector3.ZERO, Vector3.ZERO, 28, 0.09)
			_rock(sock, rm, Vector3(0.66, 0.3, 0.66), Vector3(0, h, 0), mats.sandstone, r)
			for i in 4:
				var a := r.randf() * TAU
				_rock(root, rm, Vector3.ONE * r.randf_range(0.12, 0.35), Vector3(cos(a), 0.03, sin(a)) * r.randf_range(0.6, 1.3), mats.sandstone, r)
		"drums":   # umgefallene Säulentrommeln, halb im Sand
			for i in 3:
				var l := r.randf_range(0.5, 0.95)
				var prof := [[0.0, 0.0], [0.33, 0.0], [0.34, 0.03], [0.34, l], [0.0, l]]
				_lathe(root, prof, mats.sandstone, Vector3(-0.9 + i * 0.95, 0.12 + 0.05 * i, r.randf_range(-0.2, 0.2)), Vector3(r.randf_range(-0.15, 0.15), r.randf_range(-0.4, 0.4), PI / 2 + r.randf_range(-0.15, 0.15)), 28, 0.09)
		"jars":
			for i in 2 + v % 2:
				var s := r.randf_range(0.8, 1.15)
				var prof := [[0.03, 0.0], [0.09, 0.02], [0.2, 0.2], [0.24, 0.38], [0.2, 0.55], [0.09, 0.66], [0.075, 0.76], [0.11, 0.82], [0.085, 0.82], [0.06, 0.7], [0.0, 0.62]]
				var one := Node3D.new()
				one.scale = Vector3.ONE * s
				one.position = Vector3(i * 0.55 - 0.4, -0.12, r.randf_range(-0.2, 0.2))
				one.rotation = Vector3(r.randf_range(-0.35, 0.35), r.randf() * TAU, r.randf_range(0.0, 0.3)) if i > 0 else Vector3(0.1, 0, 1.35)
				if i == 0:
					one.position.y = 0.1
				root.add_child(one)
				_lathe(one, prof, mats.clay)
				_lathe(one, [[0.243, 0.36], [0.25, 0.375], [0.25, 0.4], [0.24, 0.42]], mats.dark)   # gemaltes Band
				for side in [-1.0, 1.0]:
					P._tube(one, [Vector3(side * 0.08, 0.73, 0), Vector3(side * 0.2, 0.72, 0), Vector3(side * 0.22, 0.6, 0), Vector3(side * 0.18, 0.54, 0)], 0.018, 0.018, mats.clay)
		"ice":
			for i in 8:
				var a := i * 2.4
				var d := Vector3(cos(a), 0, sin(a))
				var h := r.randf_range(0.5, 1.5) * (1.0 if i > 2 else 1.25)
				var b := d * (0.12 + 0.05 * i)
				var top := b + d * h * 0.28 + Vector3(0, h, 0)
				var w := r.randf_range(0.1, 0.2)
				P._tube(root, [b + Vector3(0, -0.1, 0), b.lerp(top, 0.75), top], w, 0.012, mats.ice, 6)
		"log":
			var l := r.randf_range(1.5, 2.2)
			P._tube(root, [Vector3(-l, 0.16, 0), Vector3(-l * 0.3, 0.22, 0.08), Vector3(l * 0.4, 0.2, 0.02), Vector3(l, 0.15, -0.1)], 0.3, 0.2, mats.bark, 11)
			_lathe(root, [[0.27, 0.0], [0.24, 0.015], [0.0, 0.02]], mats.cut, Vector3(-l - 0.002, 0.16, 0), Vector3(0, 0, PI / 2), 12)
			for i in 3:   # abgebrochene Äste
				var x := r.randf_range(-l * 0.7, l * 0.9)
				var d := Vector3(r.randf_range(-0.3, 0.6), r.randf_range(0.5, 1), r.randf_range(-1, 1)).normalized()
				P._tube(root, [Vector3(x, 0.25, 0), Vector3(x, 0.25, 0) + d * 0.35, Vector3(x, 0.25, 0) + d * r.randf_range(0.5, 0.9)], 0.05, 0.015, mats.bark, 6)
			for i in 6:   # Wurzelteller
				var a := i * TAU / 6.0
				P._tube(root, [Vector3(l * 0.95, 0.15, -0.1), Vector3(l + 0.12, 0.15 + sin(a) * 0.3, -0.1 + cos(a) * 0.3), Vector3(l + 0.1, 0.15 + sin(a) * 0.55, -0.1 + cos(a) * 0.6)], 0.09, 0.015, mats.bark, 6)
		"tuft", "frost_tuft":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 26:
				var a := i * 2.4
				var d := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-d.z, 0, d.x) * 0.012
				var b := d * r.randf() * 0.09
				var h := r.randf_range(0.2, 0.5)
				var mid := b + d * h * 0.2 + Vector3(0, h * 0.6, 0)
				var top := b + d * h * 0.55 + Vector3(0, h, 0)
				for t in [[b - side, b + side, mid + side * 0.7], [b - side, mid + side * 0.7, mid - side * 0.7], [mid - side * 0.7, mid + side * 0.7, top]]:
					for q in t:
						st.set_normal((d * 0.4 + Vector3.UP).normalized())
						st.add_vertex(q)
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mats.straw if kind == "tuft" else mats.frost_straw
			root.add_child(mi)
	P._merge(root)
	var out := []
	for mi in root.get_children():
		if mi is MeshInstance3D:
			out.append([mi.mesh, mi.material_override])
	root.free()
	return out


static func build(world: Node3D, taken: Dictionary, built: Array) -> void:
	var mats := {"sandstone": _mat(Color(0.7, 0.58, 0.4)), "greystone": _mat(Color(0.36, 0.37, 0.39)), "dry": _mat(Color(0.38, 0.27, 0.16), "bark"),
		"frost": _mat(Color(0.5, 0.52, 0.55), "bark"), "bone": _mat(Color(0.8, 0.75, 0.63)), "dark": _mat(Color(0.12, 0.07, 0.05)), "clay": _mat(Color(0.44, 0.3, 0.2)),
		"bark": _mat(Color(0.4, 0.31, 0.23), "bark"), "cut": _mat(Color(0.6, 0.45, 0.28), "wood")}
	var ice := ShaderMaterial.new()
	ice.shader = preload("res://shaders/ice_spike.gdshader")
	mats.ice = ice
	for k in [["straw", Color(0.62, 0.5, 0.26)], ["frost_straw", Color(0.62, 0.6, 0.5)]]:
		var m := _mat(k[1], "soft")
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats[k[0]] = m
	var cap := ShaderMaterial.new()   # Schnee obendrauf, wo gerade Winter liegt (Jahreszeit inbegriffen)
	cap.shader = preload("res://shaders/snow_cap.gdshader")
	var holder := Node3D.new()
	holder.name = "BiomeDeco"
	world.add_child(holder)
	var shapes := {}
	for k in SOLID:
		var s := CylinderShape3D.new()
		s.radius = SOLID[k][0]
		s.height = SOLID[k][1]
		shapes[k] = s
	var made := {}
	var fields := {}   # [Art, Feld] -> Lagen
	var H: int = world.HALF
	for z in range(-H + 8, H - 8, 4):
		for x in range(-H + 8, H - 8, 4):
			var cx: int = x + int(world._hash01(x, 311, z) * 4.0)
			var cz: int = z + int(world._hash01(x, 312, z) * 4.0)
			var bio: int = world.biome(cx, cz)
			if bio == world.BIOME_MEADOW:
				continue
			var roll: float = world._hash01(cx, 313, cz)
			if roll > 0.42 or not world.is_grass(cx, cz) or world._near_water(cx, cz, 2):
				continue
			var desert: bool = bio == world.BIOME_DESERT
			var kind := "tuft" if desert else "frost_tuft"
			if roll < 0.1:   # ein größeres Stück
				var pick: float = world._hash01(cx, 314, cz)
				for e in (DESERT if desert else SNOW):
					pick -= e[1]
					if pick <= 0.0:
						kind = e[0]
						break
				if world._near_ruin(cx, cz, 6) or world._near_site(cx, cz) or world.road_cells.has(Vector2i(cx, cz)):
					continue
				if range(-2, 3).any(func(a): return range(-2, 3).any(func(b): return taken.has(Vector2i(cx + a, cz + b)))):
					continue
				if built.any(func(s): return Vector2(s.cell.x - cx, s.cell.z - cz).length() < 5.0):
					continue
				taken[Vector2i(cx, cz)] = true
			elif taken.has(Vector2i(cx, cz)):
				continue
			var y: float = world.top_y(cx + 0.5, cz + 0.5)
			var v := int(world._hash01(cx, 315, cz) * 3.0) % 3
			var turn: float = world._hash01(cx, 316, cz) * TAU
			var k: float = 0.8 + 0.45 * world._hash01(cx, 317, cz)
			var tilt := Basis()
			if roll < 0.1:   # liegt am Hang an (sonst schwebt eine Seite)
				var west: float = world.top_y(cx - 0.5, cz + 0.5)
				var east: float = world.top_y(cx + 1.5, cz + 0.5)
				var north: float = world.top_y(cx + 0.5, cz - 0.5)
				var south: float = world.top_y(cx + 0.5, cz + 1.5)
				var n := Vector3(west - east, 2.0, north - south).normalized()
				tilt = Basis(Quaternion(Vector3.UP, n.slerp(Vector3.UP, 0.7 if kind == "column" else 0.0)))
				y -= 0.35 * (1.0 - n.y) + 0.03 + maxf(0.0, y - minf(west + east, north + south) * 0.5)   # auf einer Kuppe um die Wölbung tiefer
			var xf := Transform3D(tilt * Basis(Vector3.UP, turn).scaled(Vector3.ONE * k), Vector3(cx + 0.5, y - 0.04, cz + 0.5))
			var key := [kind, v, floori(cx / CHUNK), floori(cz / CHUNK)]
			if not fields.has(key):
				fields[key] = []
			fields[key].append(xf)
			first[kind + str(v)] = xf.origin
			if SOLID.has(kind):
				var body := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				cs.shape = shapes[kind]
				cs.position.y = SOLID[kind][1] * 0.5 - 0.1
				if kind == "log":   # der Länge nach liegend
					var bx := BoxShape3D.new()
					bx.size = Vector3(3.4, 0.45, 0.5)
					cs.shape = bx
					cs.position.y = 0.2
				body.add_child(cs)
				holder.add_child(body)
				body.transform = Transform3D(tilt * Basis(Vector3.UP, turn), xf.origin)
	for key in fields:
		var id := "%s%d" % [key[0], key[1]]
		if not made.has(id):
			made[id] = _make(key[0], key[1], world, mats)
		var list: Array = fields[key]
		var org := Vector3((key[2] + 0.5) * CHUNK, 0, (key[3] + 0.5) * CHUNK)
		for part in made[id]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i].translated(-org))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = part[1]
			mi.position = org
			var small: bool = key[0] in ["tuft", "frost_tuft"]
			mi.visibility_range_end = 75.0 if small else 170.0
			mi.visibility_range_end_margin = 12.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if small:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if key[0] in ["snowrocks", "log", "ice", "bones", "frost_shrub"]:
				mi.material_overlay = cap
			holder.add_child(mi)
	count = fields.values().reduce(func(a, l): return a + l.size(), 0)


static var count := 0
static var first := {}   # Art -> eine Stelle (für die Bildtests)
