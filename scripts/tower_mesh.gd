extends RefCounted
## Netz des Rundturms: Mauerwerk wie bei Stein- und Wehrmauer (wall.gdshader, UV in Metern) um den Zylinder gelegt,
## dazu behauene Steine für Sockel, Kranz, Schießscharten und Abdeckung.

const WallMesh := preload("res://scripts/wall_mesh.gd")
const SEG := 12          # Stücke der Brüstung, wie high_build.gd TOWER_SEG
const COLS := 132        # Punktspalten rundum
const ROW := 0.09
const LAP := 12.0        # so viele Meter Mauerbild rundum (Vielfaches von 4, sonst Naht)
const DEEP := 0.03       # Tiefe der Fugen
const THICK := 0.3       # Brüstung
const PARAPET := 6.3     # Oberkante der Brüstung
const MERLON := 7.05     # Oberkante der Zinnen
const MERLON_W := 0.54   # Anteil eines Stücks

static var _walls := {}   # offene Stücke (Bits) -> Mesh
static var _trims := {}
static var _body: ArrayMesh
static var _heights: Image


static func _dir(a: float) -> Vector3:
	return Vector3(sin(a), 0, cos(a))


static func _joint(u: float, y: float) -> float:
	if _heights == null:
		_heights = preload("res://assets/textures/wall_stone.png").get_image()
		if _heights.is_compressed():
			_heights.decompress()
		_heights.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	return 1.0 - _heights.get_pixel(posmod(int(u * 64.0), 256), posmod(int(-y * 128.0), 256)).a


static func _tri_quad(st: SurfaceTool, p: Array, n: Array, uv: Array) -> void:
	for k in [0, 2, 1, 0, 3, 2]:
		st.set_normal(n[k])
		st.set_uv(uv[k])
		st.set_color(Color(0, 0, 0))
		st.add_vertex(p[k])


## Gebogenes Mauerstück: Radius r, Winkel a0 bis a1, Höhe y0 bis y1; out = 1 außen, -1 innen.
static func _arc(st: SurfaceTool, r: float, a0: float, a1: float, y0: float, y1: float, out: float, deep: float) -> void:
	var nc := maxi(1, roundi((a1 - a0) / TAU * COLS))
	var nr := maxi(1, roundi((y1 - y0) / ROW))
	for c in nc:
		for row in nr:
			var p := []
			var n := []
			var uv := []
			for k in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var a := lerpf(a0, a1, (c + (k[0] if out > 0.0 else 1 - k[0])) / float(nc))
				var y := lerpf(y0, y1, (row + k[1]) / float(nr))
				var u := a / TAU * LAP
				n.append(_dir(a) * out)
				uv.append(Vector2(u, y))
				p.append(_dir(a) * (r - deep * _joint(u, y)) + Vector3.UP * y)
			_tri_quad(st, p, n, uv)


## Waagrechter Ring (Oberseite) von Radius r0 bis r1.
static func _ring(st: SurfaceTool, r0: float, r1: float, a0: float, a1: float, y: float) -> void:
	var nc := maxi(1, roundi((a1 - a0) / TAU * 48.0))
	for c in nc:
		var a := lerpf(a0, a1, c / float(nc))
		var b := lerpf(a0, a1, (c + 1) / float(nc))
		var p := [_dir(a) * r1, _dir(b) * r1, _dir(b) * r0, _dir(a) * r0]
		_tri_quad(st, p.map(func(q): return q + Vector3.UP * y), [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], p.map(func(q): return Vector2(q.x, q.z)))


static func walls(open: int, r: float) -> ArrayMesh:
	open |= 1   # Stück 0: über der Leiter immer offen
	if _walls.has(open):
		return _walls[open]
	if _body == null:
		var b := SurfaceTool.new()
		b.begin(Mesh.PRIMITIVE_TRIANGLES)
		_arc(b, r, 0.0, TAU, 0.0, 6.0, 1.0, DEEP)
		_ring(b, r - THICK, r, 0.0, TAU, 6.0)
		_body = b.commit()   # ohne Index, sonst gehen beim Anhängen die Zinnen verloren
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(_body, 0, Transform3D.IDENTITY)
	var step := TAU / SEG
	for s in SEG:
		if open >> s & 1:
			continue
		var a0 := (s - 0.5) * step
		var a1 := (s + 0.5) * step
		var m0 := (s - MERLON_W / 2.0) * step
		var m1 := (s + MERLON_W / 2.0) * step
		for e in [[a0, a1, 6.0, PARAPET], [m0, m1, PARAPET, MERLON]]:
			_arc(st, r, e[0], e[1], e[2], e[3], 1.0, 0.0)
			_arc(st, r - THICK, e[0], e[1], e[2], e[3], -1.0, 0.0)
			_ring(st, r - THICK, r, e[0], e[1], e[3])
			for side in [-1.0, 1.0]:   # Stirnseiten
				if e[3] == PARAPET and not open >> posmod(s + int(side), SEG) & 1:
					continue
				var d := _dir(e[0] if side < 0.0 else e[1])
				var lo: float = r - THICK if side < 0.0 else r
				var hi: float = r if side < 0.0 else r - THICK
				var n: Vector3 = Vector3.UP.cross(d) * side
				_tri_quad(st, [d * lo + Vector3.UP * e[2], d * hi + Vector3.UP * e[2], d * hi + Vector3.UP * e[3], d * lo + Vector3.UP * e[3]], [n, n, n, n],
					[Vector2(lo, e[2]), Vector2(hi, e[2]), Vector2(hi, e[3]), Vector2(lo, e[3])])
	st.index()
	_walls[open] = st.commit()
	return _walls[open]


## Behauener Stein: Vorderseite (+z von b) mit gebrochener Kante. at: Mitte der Rückseite.
static func _stone(st: SurfaceTool, b: Basis, at: Vector3, size: Vector3, seed_: float) -> void:
	var g := 0.86 + 0.2 * fposmod(sin(seed_ * 12.9898) * 43758.5453, 1.0)
	var ch := minf(0.025, minf(size.x, size.y) * 0.2)
	var q := []
	for e in [[0.0, 0.0], [size.z - ch, 0.0], [size.z, ch]]:
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			q.append(at + b * Vector3(c.x * (size.x * 0.5 - e[1]), c.y * (size.y * 0.5 - e[1]), e[0]))
	var faces := [[8, 9, 10, 11]]
	for i in 4:
		var j := (i + 1) % 4
		faces.append([i, j, 4 + j, 4 + i])
		faces.append([4 + i, 4 + j, 8 + j, 8 + i])
	st.set_color(Color(g, g * 0.985, g * 0.96))
	st.set_smooth_group(-1)
	for f in faces:
		for k in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(q[f[k]])


static func trims(open: int, r: float) -> ArrayMesh:
	open |= 1
	if _trims.has(open):
		return _trims[open]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sockel (reicht am Hang in den Boden), Gesims, Kranz unter der Brüstung: [Höhe, Steinhöhe, Vorsprung, Steine rundum]
	for e in [[-0.35, 0.7, 0.13, 16], [0.16, 0.3, 0.08, 20], [3.1, 0.13, 0.05, 22], [5.72, 0.16, 0.06, 24], [5.89, 0.2, 0.12, 20]]:
		for i in e[3]:
			var a: float = (i + 0.5) * TAU / e[3]
			var w: float = 2.0 * (r + e[2]) * tan(PI / e[3]) - 0.012
			_stone(st, Basis(Vector3.UP, a), _dir(a) * (r - 0.1) + Vector3.UP * float(e[0]), Vector3(w, e[1], 0.1 + e[2]), i * 1.7 + e[0])
	for i in 6:   # Schießscharten, nicht hinter der Leiter: zwei Reihen Gewändesteine, Sturz und Sohlbank
		var a := TAU * (i + 1) / 7.0
		var b := Basis(Vector3.UP, a)
		var at := _dir(a) * (r - 0.12) + Vector3.UP * slit_y(i)
		for k in 3:
			for s in [-1.0, 1.0]:
				var w := 0.2 if (k + int(s)) % 2 == 0 else 0.14
				_stone(st, b, at + b.x * s * (0.06 + w / 2.0) + Vector3.UP * (0.13 + k * 0.245), Vector3(w, 0.235, 0.17), i * 9.0 + k * 2.0 + s)
		_stone(st, b, at + Vector3.UP * 0.835, Vector3(0.56, 0.18, 0.19), i * 5.0 + 0.3)
		_stone(st, b, at + Vector3.UP * -0.05, Vector3(0.5, 0.11, 0.21), i * 5.0 + 0.7)
	var step := TAU / SEG
	for s in SEG:   # Decksteine auf Zinnen und Brüstung, stehen rundum etwas über
		if open >> s & 1:
			continue
		var up := Basis(Vector3.RIGHT, -PI / 2)   # Vorderseite nach oben
		var a := s * step
		_stone(st, Basis(Vector3.UP, a) * up, _dir(a) * (r - THICK / 2.0) + Vector3.UP * (MERLON - 0.02), Vector3(MERLON_W * step * r + 0.06, THICK + 0.1, 0.09), s * 3.1)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://assets/textures/stone_grain.jpg")
	m.albedo_color = STONE
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 2.1
	st.set_material(m)
	_trims[open] = st.commit()
	return _trims[open]


const STONE := Color(0.56, 0.555, 0.53)


static func slit_y(i: int) -> float:
	return 1.3 + 1.9 * (i % 2)
