extends RefCounted
## Netz eines Mauerfelds für die durchgehende Fassade (shaders/wall.gdshader). Die Seiten mit Nachbarmauer sind
## einfache Flächen, die freien haben genug Punkte, damit die Fugen wirklich in die Tiefe gehen.

const TOP := 2.3        # wie world.gd WALL_TOP
const CAP := 0.38       # Höhe der Krone
const OUT := 0.515      # die Krone steht an freien Seiten etwas vor
const BEVEL := 0.02
const NX := 16
const ROW := 0.068      # Höhe einer Punktreihe, wie im Shader
const DIRS: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]

const INNER := 0x1E0
static var _cache := {}
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/wall.gdshader")
		_mat.set_shader_parameter("stone", preload("res://assets/textures/wall_stone.png"))
		_mat.set_shader_parameter("stone_n", preload("res://assets/textures/wall_stone_n.png"))
		_mat.set_shader_parameter("cap", preload("res://assets/textures/wall_cap.png"))
		_mat.set_shader_parameter("cap_n", preload("res://assets/textures/wall_cap_n.png"))
	return _mat


static func instance(mask := 0, cap := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(mask, cap)
	mi.material_override = material()
	mi.set_meta("base", Color.WHITE)
	mi.set_meta("wall", true)
	mi.extra_cull_margin = 1.5   # der Shader zieht den Fuß am Hang nach unten
	return mi


## mask: Bit je Seite aus DIRS, an der die Mauer weitergeht. Bit 5 bis 8 (INNER): in diesen Ecken
## (-x-z, +x-z, -x+z, +x+z) stößt quer eine Mauer an, dort enden die Fassaden bündig. cap: oben liegt die Krone (nichts darauf gemauert).
static func mesh(mask: int, cap: bool) -> ArrayMesh:
	var key := mask | (16 if cap else 0)
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var n := DIRS[i]
		var t := Vector3.UP.cross(n)
		var right := _joined(mask, t)
		var left := _joined(mask, -t)
		var flat_r := not right or _inner(mask, n + t)
		var flat_l := not left or _inner(mask, n - t)
		if mask & (1 << i):   # dahinter steht die Nachbarmauer
			var y1 := TOP - CAP if cap else TOP
			var b := t * 0.468   # schmaler: stünde sonst in den vertieften Fugen der Fassade vor
			_quad(st, n * 0.5 - b, n * 0.5 + b, n * 0.5 + b + Vector3.UP * y1, n * 0.5 - b + Vector3.UP * y1, n, t, Color(0, 0, 0))
			continue
		var y2 := TOP - 0.12 if cap else TOP
		var rows := ceili(y2 / ROW)
		for r in rows:
			for c in NX:
				for k in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
					var cx: int = c + k[0]
					var u := cx / float(NX) - 0.5
					var y: float = minf((r + k[1]) * ROW, y2)
					var deep := 0.0 if (cx == 0 and flat_l) or (cx == NX and flat_r) else 1.0
					st.set_normal(n)
					st.set_uv(Vector2(u + 0.5, y))
					st.set_color(Color(0, deep, 0, 1.0 if r + k[1] == 0 or r + k[1] == rows else 0.0))
					st.add_vertex(n * 0.5 + t * u + Vector3.UP * y)
	if cap:
		_cap(st, mask)
	st.index()
	var m := st.commit()
	_cache[key] = m
	return m


static func _inner(mask: int, c: Vector3) -> bool:
	return mask & (32 << ((1 if c.x > 0.0 else 0) + (2 if c.z > 0.0 else 0))) != 0


static func _joined(mask: int, d: Vector3) -> bool:
	for i in 4:
		if DIRS[i].dot(d) > 0.9:
			return mask & (1 << i) != 0
	return false


static func _cap(st: SurfaceTool, mask: int) -> void:
	var col := Color(1, 0, 1)
	var y0 := Vector3.UP * (TOP - CAP)
	var y1 := Vector3.UP * (TOP - BEVEL)
	var y2 := Vector3.UP * TOP
	for i in 4:
		var n := DIRS[i]
		var t := Vector3.UP.cross(n)
		var open := mask & (1 << i) == 0
		var d := OUT if open else 0.5
		var r := 0.5 if _joined(mask, t) else OUT
		var l := 0.5 if _joined(mask, -t) else OUT
		var ri := r - (BEVEL if r > 0.5 else 0.0)
		var li := l - (BEVEL if l > 0.5 else 0.0)
		var a := n * d - t * l
		var b := n * d + t * r
		if not open:
			_quad(st, a + y0, b + y0, n * d + t * ri + y2, n * d - t * li + y2, n, t, col)
			continue
		_quad(st, a + y0, b + y0, b + y1, a + y1, n, t, col)
		_quad(st, a + y1, b + y1, n * (d - BEVEL) + t * ri + y2, n * (d - BEVEL) - t * li + y2, (n + Vector3.UP).normalized(), t, col)
		_quad(st, n * 0.44 - t * l + y0, n * 0.44 + t * r + y0, b + y0, a + y0, Vector3.DOWN, t, col)
	var e := []
	for i in 4:
		e.append(0.5 if mask & (1 << i) else OUT - BEVEL)
	_quad(st, Vector3(-e[1], TOP, e[2]), Vector3(e[0], TOP, e[2]), Vector3(e[0], TOP, -e[3]), Vector3(-e[1], TOP, -e[3]), Vector3.UP, Vector3.RIGHT, col)


## Viereck a b c d (von außen gesehen unten links, unten rechts, oben rechts, oben links).
## Unterteilt in Stücke von etwa 20 cm: so zerfällt die Mauer beim Einsturz in saubere Brocken.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, t: Vector3, col: Color) -> void:
	var up := n.cross(t)
	var nu := maxi(1, roundi(a.distance_to(b) / 0.2))
	var nv := maxi(1, roundi(a.distance_to(d) / 0.2))
	for i in nu:
		for j in nv:
			for k in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var u: float = (i + k[0]) / float(nu)
				var v: float = (j + k[1]) / float(nv)
				var p := a.lerp(b, u).lerp(d.lerp(c, u), v)
				st.set_normal(n)
				st.set_uv(Vector2(p.dot(t), p.dot(up)))
				st.set_color(col)
				st.add_vertex(p)
