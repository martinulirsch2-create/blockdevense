extends RefCounted
## Formen kleiner Bauteile: krumme Äste, Dauben, Kessel, gespaltene Zaunlatten. Farbe und Maserung macht world._part_mat.


## Drehkörper: prof = [Halbmesser, Höhe] von unten nach oben. bend = Krümmung, rough = Unrundheit.
static func lathe(prof: Array, seg := 12, bend := 0.0, rough := 0.0, seed_ := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: float = prof[-1][1]
	var p := func(k: int, r: int) -> Vector3:
		var a := TAU * (k % seg) / seg
		var y: float = prof[r][1]
		var w: float = prof[r][0] * (1.0 + rough * (sin(a * 2.0 + y * 7.0 + seed_) + 0.7 * sin(a * 3.0 - y * 13.0 + seed_ * 2.0)))
		var off := Vector3(sin(y * 3.1 + seed_), 0, cos(y * 2.3 + seed_ * 1.7) - cos(seed_ * 1.7)) * bend * (y / maxf(top, 0.01))
		return Vector3(cos(a) * w, y, sin(a) * w) + off
	for r in prof.size() - 1:
		for k in seg:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_smooth_group(0)
				st.add_vertex(p.call(k + q[0], r + q[1]))
	st.index()
	st.generate_normals()
	return st.commit()


## Kübel aus Dauben, oben offen, mit Innenwand und Boden.
static func tub(bottom: float, top: float, h: float, n := 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for k in n:
		var y := h + 0.016 * sin(k * 2.7)
		var e := [(k + 0.03) * TAU / n, (k + 0.97) * TAU / n]
		var at := func(s: int, r: float, hy: float) -> Vector3:
			return Vector3(cos(e[s]) * r, hy, sin(e[s]) * r)
		var o0: Vector3 = at.call(0, bottom, 0.0)
		var o1: Vector3 = at.call(1, bottom, 0.0)
		var t0: Vector3 = at.call(0, top, y)
		var t1: Vector3 = at.call(1, top, y)
		var i0: Vector3 = at.call(0, top - 0.035, y)
		var i1: Vector3 = at.call(1, top - 0.035, y)
		var b0: Vector3 = at.call(0, bottom - 0.035, 0.04)
		var b1: Vector3 = at.call(1, bottom - 0.035, 0.04)
		for q in [[o0, o1, t1, t0], [t0, t1, i1, i0], [i0, i1, b1, b0], [o0, t0, i0, b0], [o1, b1, i1, t1]]:
			for j in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[j])
		for v in [Vector3(0, 0.05, 0), b0, b1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Gespaltene Latte längs x: unregelmäßiger Querschnitt, leicht krumm, Enden angeschrägt.
static func rail(l: float, thick: float, seed_: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring := func(t: float) -> Array:
		var o := []
		var w := thick * (1.0 + 0.16 * sin(t * 7.0 + seed_ * 5.0))
		for c in [Vector2(-0.42, -0.2), Vector2(0.0, -0.5), Vector2(0.4, -0.16), Vector2(0.24, 0.46), Vector2(-0.3, 0.4)]:
			var v: Vector2 = c.rotated(seed_ * 1.3) * w
			o.append(Vector3((t - 0.5) * l, v.y + sin(t * PI) * 0.014 * sin(seed_ * 9.0), v.x))
		return o
	for i in 3:
		var a: Array = ring.call(i / 3.0)
		var b: Array = ring.call((i + 1) / 3.0)
		for k in 5:
			var n := (k + 1) % 5
			for v in [a[k], a[n], b[n], a[k], b[n], b[k]]:
				st.add_vertex(v)
	var z: Array = ring.call(0.0)
	var y: Array = ring.call(1.0)
	for k in [1, 2, 3]:
		for v in [z[0], z[k + 1], z[k], y[0], y[k], y[k + 1]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Feldstein mit gebrochenen Flächen, Halbmesser 1; Farbe: oben Moos und Flechten, unten erdig.
static func boulder(seed_: int, near := 0.62, far := 0.88) -> ArrayMesh:   # kleiner = kantigere Bruchstücke
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var cuts := []
	for i in 9:
		cuts.append([Vector3(r.randf_range(-1, 1), r.randf_range(-0.4, 1), r.randf_range(-1, 1)).normalized(), r.randf_range(near, far)])
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 14
	s.rings = 8
	var a := s.get_mesh_arrays()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in a[Mesh.ARRAY_INDEX]:
		var p: Vector3 = a[Mesh.ARRAY_VERTEX][i]
		for c in cuts:
			p -= c[0] * maxf(0.0, p.dot(c[0]) - c[1])
		p *= 1.0 + 0.035 * sin(p.x * 9.0 + seed_) * sin(p.z * 8.0 + p.y * 7.0)
		var moss := clampf((p.y - 0.25) * 1.6 + 0.6 * sin(p.x * 5.0 + seed_ * 1.7) * sin(p.z * 4.0 + 1.0), 0.0, 1.0)
		var col := Color(0.78, 0.76, 0.72).lerp(Color(0.42, 0.52, 0.2), moss * 0.75)
		st.set_color(col.lerp(Color(0.3, 0.24, 0.17), clampf(-p.y * 1.4, 0.0, 0.9)))
		st.set_smooth_group(0)
		st.add_vertex(p)
	st.index()
	st.generate_normals()
	return st.commit()


static func post(h: float, r: float, seed_: float) -> ArrayMesh:   # Pfosten mit zugehauener Spitze
	return lathe([[r * 1.12, 0.0], [r, h * 0.3], [r * 0.94, h * 0.7], [r * 0.9, h - r * 1.5], [0.004, h]], 8, 0.02, 0.05, seed_)


static func ring(r: float, thick: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - thick * 0.5
	t.outer_radius = r + thick * 0.5
	t.rings = 18
	t.ring_segments = 6
	return t


## Bogen von a nach b über Höhe up (Henkel, Seil).
static func arc(a: Vector3, b: Vector3, up: float, r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := (b - a).cross(Vector3.UP).normalized()
	var p := func(i: int, k: int) -> Vector3:
		var t := i / 10.0
		var c := a.lerp(b, t) + Vector3.UP * up * sin(t * PI)
		var d := ((b - a) + Vector3.UP * up * PI * cos(t * PI)).normalized()
		var n := d.cross(side)
		var g := TAU * (k % 6) / 6.0
		return c + (side * cos(g) + n * sin(g)) * r
	for i in 10:
		for k in 6:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_smooth_group(0)
				st.add_vertex(p.call(i + q[0], k + q[1]))
	st.index()
	st.generate_normals()
	return st.commit()


## Windmühlensegel: gebauchtes Tuch über dem Gatter, Rand umgeschlagen. x quer, y längs.
static func sail(st: SurfaceTool, turn: Basis) -> void:
	const NX := 6
	const NY := 16
	var p := func(i: int, k: int) -> Vector3:
		var u := float(i) / NX
		var v := float(k) / NY
		var belly := 0.13 * sin(u * PI) * (0.55 + 0.45 * sin(v * PI)) + 0.018 * sin(v * PI * 14.0)   # zwischen den Sprossen gespannt
		return turn * Vector3(0.1 + u * (0.7 + 0.02 * sin(v * 19.0)), 1.45 + v * 2.42 - 0.05 * sin(u * PI) * (1.0 - v), 0.075 + belly)
	for i in NX:
		for k in NY:
			for q in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				st.set_smooth_group(0)
				st.set_uv(Vector2((i + q[0]) / float(NX) * 0.7, (k + q[1]) / float(NY) * 2.4))
				st.add_vertex(p.call(i + q[0], k + q[1]))


static var _page: ImageTexture
## Aufgeschlagenes Buch: zwei gewölbte Seiten aus Pergament mit Tintenzeilen und einer Zeichnung.
static func book(w: float, d: float) -> MeshInstance3D:
	if _page == null:
		var img := Image.create(256, 160, false, Image.FORMAT_RGB8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		for x in 256:
			for y in 160:
				var fold := absf(x - 127.5) / 128.0
				var c := Color(0.74, 0.64, 0.46) * (0.72 + 0.28 * smoothstep(0.0, 0.16, fold)) * (1.0 - 0.18 * smoothstep(0.86, 1.0, maxf(fold, absf(y - 80.0) / 80.0)))
				img.set_pixel(x, y, c * rng.randf_range(0.95, 1.03))
		var ink := Color(0.16, 0.1, 0.06)
		for side in 2:
			for row in 13:
				if side == 1 and row > 2 and row < 9:
					continue
				var x := 14 + side * 126
				var end := x + (100 if row % 5 != 4 else rng.randi_range(40, 70))
				while x < end:
					for k in rng.randi_range(3, 10):   # ein Wort
						if x < end:
							img.set_pixel(x, 14 + row * 10 + rng.randi_range(-1, 1), ink)
							img.set_pixel(x, 15 + row * 10, ink)
							x += 1
					x += 3
		for a in 220:   # Skizze: Kreis mit Strahlen
			var g := a * TAU / 220.0
			for r in [14.0, 22.0] + ([25.0, 26.0, 27.0, 28.0] if a % 22 < 2 else []):
				img.set_pixel(190 + int(cos(g) * r), 74 + int(sin(g) * r), Color(0.45, 0.1, 0.07))
		img.generate_mipmaps()
		_page = ImageTexture.create_from_image(img)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := func(i: int, k: int) -> void:
		var u := i / 12.0
		var f := absf(u - 0.5) * 2.0
		st.set_smooth_group(0)
		st.set_uv(Vector2(u, k))
		st.add_vertex(Vector3((u - 0.5) * w, 0.008 + 0.036 * sin(pow(f, 0.55) * PI * 0.86), (k - 0.5) * d))
	for i in 12:
		for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			p.call(i + q[0], q[1])
	st.index()
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.albedo_texture = _page
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "Book"
	mi.mesh = st.commit()
	mi.material_override = m
	return mi
