extends RefCounted
## Aussehen der einfachen Bauteile (world._part_box/_part_cyl): nach der Farbe Holz mit Maserung längs zum Teil, Stein, Eisen oder Gold.
## Beim Verschmelzen (world.merge_parts) bekommen Kästen dazu gebrochene Kanten.

const LIFT := 1.28   # die Maserungen sind grau (Mittel 0,58): Farbe entsprechend heller
const GRAIN := {"wood": preload("res://assets/textures/wood_grain.jpg"), "stone": preload("res://assets/textures/stone_grain.jpg"),
	"iron": preload("res://assets/textures/stone_grain.jpg"), "gold": preload("res://assets/textures/stone_grain.jpg"),
	"soft": preload("res://assets/textures/plaster_grain.jpg")}   # Erde, Brot, Stoff, Fell
static var _upright: ImageTexture


static func kind(c: Color) -> String:
	if c.a < 1.0:
		return ""
	if c.h > 0.03 and c.h < 0.135 and c.s > 0.28 and c.v < 0.86 and not (c.s > 0.85 and c.v > 0.7):
		return "wood"
	if c.h > 0.09 and c.h < 0.16 and c.s > 0.5 and c.v >= 0.7:
		return "gold"
	if c.s < 0.24:
		return "iron" if c.v < 0.42 else ("stone" if c.v < 0.8 else "")
	return ""


## Maserung hochkant für stehende Teile.
static func _up() -> ImageTexture:
	if _upright == null:
		var img: Image = GRAIN.wood.get_image()
		if img.is_compressed():
			img.decompress()
		img.rotate_90(CLOCKWISE)
		img.generate_mipmaps()
		_upright = ImageTexture.create_from_image(img)
	return _upright


static func _finish(m: StandardMaterial3D, k: String) -> void:
	m.roughness = {"iron": 0.5, "gold": 0.35}.get(k, 0.92)
	m.metallic = {"iron": 0.45, "gold": 0.7}.get(k, 0.0)


## Abgebrochenes Holzstück längs z: Stamm (round) oder Brett, beide Enden gezackt, Bruchflächen hell.
static func splinter(size: Vector3, round_ := false) -> ArrayMesh:
	var ring := []
	if round_:
		for i in 10:
			ring.append(Vector2(cos(i * TAU / 10.0), sin(i * TAU / 10.0)) * Vector2(size.x, size.y) * 0.5)
	else:
		for c in [Vector2(-1, -1), Vector2(-0.4, -1), Vector2(0.3, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0.35, 1), Vector2(-0.3, 1), Vector2(-1, 1)]:
			ring.append(c * Vector2(size.x, size.y) * 0.5)
	var n := ring.size()
	var jag := minf(size.z * 0.22, maxf(size.x, size.y) * 0.9)
	var ends := [[], []]
	for e in 2:
		for i in n:
			ends[e].append(Vector3(ring[i].x, ring[i].y, (size.z * 0.5 - randf() * jag) * (1.0 if e == 1 else -1.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in n:
		var j := (i + 1) % n
		st.set_color(Color.WHITE)
		for p in [ends[0][i], ends[1][j], ends[1][i], ends[0][i], ends[0][j], ends[1][j]]:
			st.add_vertex(p)
		st.set_color(Color(1.9, 1.75, 1.5))   # frisches Holz
		for e in 2:
			var mid := Vector3(0, 0, (size.z * 0.5 - jag * 0.75) * (1.0 if e == 1 else -1.0))
			for p in ([mid, ends[1][i], ends[1][j]] if e == 1 else [mid, ends[0][j], ends[0][i]]):
				st.add_vertex(p)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	_finish(m, "wood")
	m.albedo_texture = GRAIN.wood
	m.albedo_color = Color(0.42, 0.28, 0.14) * LIFT
	m.vertex_color_use_as_albedo = true
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.3
	st.set_material(m)
	return st.commit()


## Material eines Einzelteils. Liefert die Grundfarbe, von der Schäden abdunkeln.
static func dress(mi: MeshInstance3D, col: Color, k := "?") -> Color:
	var m := StandardMaterial3D.new()
	if k == "?":
		k = kind(col)
	_finish(m, k)
	if k != "":
		var s := mi.mesh.get_aabb().size
		m.albedo_texture = _up() if k == "wood" and (s.y >= maxf(s.x, s.z) or mi.mesh is CylinderMesh) else GRAIN[k]
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * (1.3 if k == "wood" else 1.8)
		var o := absf(fposmod(mi.position.dot(Vector3(3.1, 7.7, 5.3)), 1.0))   # nicht jedes Brett dieselbe Stelle
		m.uv1_offset = Vector3(o, o * 1.7, o * 2.3)
		mi.set_meta("kind", k)
		col = Color(col.r * LIFT, col.g * LIFT, col.b * LIFT)
	m.albedo_color = col
	mi.material_override = m
	return col


static func merged_mat(k: String, dark: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	_finish(m, k)
	var l := LIFT if k != "" else 1.0
	if k != "":
		m.albedo_texture = GRAIN[k]
	m.albedo_color = Color(l * dark, l * dark, l * dark)
	return m


## Dreiecke eines Teils mit UV in Metern, u längs zur Maserung: [Ecken, Normalen, UV]. Kästen mit gebrochenen Kanten.
static func geo(mesh: Mesh, seed_: float) -> Array:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	if mesh is BoxMesh:
		var h: Vector3 = mesh.size * 0.5
		var b := minf(0.014, minf(h.x, minf(h.y, h.z)) * 0.3)
		var i := h - Vector3.ONE * b
		for ax in 3:
			for s in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[ax] = s
				var u := Vector3.ZERO
				var v := Vector3.ZERO
				u[(ax + 1) % 3] = 1.0
				v[(ax + 2) % 3] = s
				var c := n * h[ax]
				_quad(vs, ns, [c - u * i - v * i, c - u * i + v * i, c + u * i + v * i, c + u * i - v * i], n)
				var t := (ax + 1) % 3   # Fasen: jede Kante einmal, zwischen Achse ax und der nächsten
				for s2 in [-1.0, 1.0]:
					var n2 := Vector3.ZERO
					n2[t] = s2
					var w := Vector3.ZERO
					w[(ax + 2) % 3] = i[(ax + 2) % 3]
					var p := n * h[ax] + n2 * i[t]
					var q := n * i[ax] + n2 * h[t]
					var nn := (n + n2).normalized()
					if s * s2 > 0.0:
						_quad(vs, ns, [p - w, p + w, q + w, q - w], nn)
					else:
						_quad(vs, ns, [p - w, q - w, q + w, p + w], nn)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var g := Vector3(sx, sy, sz)
					var t := [Vector3(h.x, i.y, i.z) * g, Vector3(i.x, h.y, i.z) * g, Vector3(i.x, i.y, h.z) * g]
					if sx * sy * sz > 0.0:
						t.reverse()
					for p in t:
						vs.append(p)
						ns.append(g.normalized())
	else:
		var a := mesh.surface_get_arrays(0)
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix = a[Mesh.ARRAY_INDEX]
		for j in (ix if ix != null and not ix.is_empty() else range(pv.size())):
			vs.append(pv[j])
			ns.append(pn[j])
	var s := mesh.get_aabb().size
	var l := 1 if s.y >= maxf(s.x, s.z) or mesh is CylinderMesh else (0 if s.x >= s.z else 2)
	for j in vs.size():
		var p := vs[j]
		var n := ns[j].abs()
		n[l] = 0.0
		var o := (l + 1) % 3 if n[(l + 1) % 3] < n[(l + 2) % 3] else (l + 2) % 3
		uv.append(Vector2(p[l] * 0.9 + seed_, p[o] * 1.6 + seed_ * 3.7))
	return [vs, ns, uv]


static func _quad(vs: PackedVector3Array, ns: PackedVector3Array, q: Array, n: Vector3) -> void:
	for j in [0, 1, 2, 0, 2, 3]:
		vs.append(q[j])
		ns.append(n)
