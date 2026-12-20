extends RefCounted
## Netz eines Mauerfelds für die durchgehende Fassade (shaders/wall.gdshader). Die Seiten mit Nachbarmauer sind
## einfache Flächen, die freien haben genug Punkte, damit die Fugen wirklich in die Tiefe gehen.

const TOP := 2.3        # wie world.gd WALL_TOP
const CAP := 0.4        # so hoch ist die Krone, die Fassade reicht bis knapp darunter
const MODEL := "res://assets/models/stone_wall.glb"
const NX := 16
const ROW := 0.068      # Höhe einer Punktreihe, wie im Shader
const DIRS: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]

const INNER := 0x1E0
static var _cache := {}
static var _mat: ShaderMaterial
static var _cap: ArrayMesh
static var _merlon: ArrayMesh


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/wall.gdshader")
		_mat.set_shader_parameter("stone", preload("res://assets/textures/wall_stone.png"))
		_mat.set_shader_parameter("stone_n", preload("res://assets/textures/wall_stone_n.png"))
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
		var y2 := TOP - CAP if cap else TOP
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
	if cap:   # Kern unter der Krone: ihre Kanten sind rund, sonst sieht man zwischen zwei Decksteinen hindurch
		var e := []
		for i in 4:
			e.append(0.5 if mask & (1 << i) else 0.45)
		var y0 := Vector3.UP * (TOP - CAP - 0.05)
		var y1 := Vector3.UP * (TOP - 0.03)
		for i in 4:
			var n := DIRS[i]
			var t := Vector3.UP.cross(n)
			var r: float = e[DIRS.find(t.round() as Vector3)]
			var l: float = e[DIRS.find((-t).round() as Vector3)]
			var d: float = e[i]
			_quad(st, n * d - t * l + y0, n * d + t * r + y0, n * d + t * r + y1, n * d - t * l + y1, n, t, Color(0, 0, 0))
		_quad(st, Vector3(-e[1], y1.y, e[2]), Vector3(e[0], y1.y, e[2]), Vector3(e[0], y1.y, -e[3]), Vector3(-e[1], y1.y, -e[3]), Vector3.UP, Vector3.RIGHT, Color(0, 0, 0))
	st.index()
	var m := st.commit()
	_cache[key] = m
	return m


## Mauerkrone: der obere Stein des Steinmauer-Modells, unverändert. Liegt nur auf dem obersten Stockwerk.
static func cap_instance() -> MeshInstance3D:
	if _cap == null:
		var scene: Node3D = load(MODEL).instantiate()
		var src: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var tr := Transform3D.IDENTITY
		var up: Node = src
		while up != scene:
			tr = up.transform * tr
			up = up.get_parent()
		tr = Transform3D(Basis.from_scale(Vector3(1, TOP / 2.0, 1)), Vector3.ZERO) * tr
		var a: Array = src.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = tr * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			if v[idx[i]].y + v[idx[i + 1]].y + v[idx[i + 2]].y > (TOP - CAP - 0.06) * 3.0:
				keep.append_array([idx[i], idx[i + 1], idx[i + 2]])
		var nb := tr.basis.inverse().transposed()
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in n.size():
			n[i] = (nb * n[i]).normalized()
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_INDEX] = keep
		_cap = ArrayMesh.new()
		_cap.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_cap.surface_set_material(0, src.mesh.surface_get_material(0))
		scene.free()
	var mi := MeshInstance3D.new()
	mi.mesh = _cap
	mi.material_override = _cap.surface_get_material(0).duplicate()
	mi.set_meta("base", Color.WHITE)
	mi.set_meta("cap", true)
	return mi


## Zinnen eines Mauerfelds (Modell rampart_merlon): das Modell hat drei schmale nebeneinander. Hier bleibt die
## mittlere und wird 60 cm breit, die beiden am Rand werden flach. So steht auf jedem Feld eine ganze Zinne.
const MERLON_H := 0.5
const MERLON_W := 0.6


static func merlon_instance() -> MeshInstance3D:
	if _merlon == null:
		var scene: Node3D = load("res://assets/models/rampart_merlon.glb").instantiate()
		var src: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var a: Array = src.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var high := src.mesh.get_aabb().end.y
		var half := MERLON_W / 2.0
		for i in v.size():
			var p := v[i]
			if (p.x < -0.2 or p.x > 0.16) and p.y > 0.035:
				p.y = 0.035
				n[i] = Vector3.UP
			if p.x < -0.16:
				p.x = remap(p.x, -0.5, -0.16, -0.5, -half)
			elif p.x > 0.11:
				p.x = remap(p.x, 0.11, 0.5, half, 0.5)
			else:
				p.x = remap(p.x, -0.16, 0.11, -half, half)
			p.y *= MERLON_H / high
			v[i] = p
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		_merlon = ArrayMesh.new()
		_merlon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_merlon.surface_set_material(0, src.mesh.surface_get_material(0))
		scene.free()
	var mi := MeshInstance3D.new()
	mi.mesh = _merlon
	mi.material_override = _merlon.surface_get_material(0).duplicate()
	mi.set_meta("base", Color.WHITE)
	return mi


static func _inner(mask: int, c: Vector3) -> bool:
	return mask & (32 << ((1 if c.x > 0.0 else 0) + (2 if c.z > 0.0 else 0))) != 0


static func _joined(mask: int, d: Vector3) -> bool:
	for i in 4:
		if DIRS[i].dot(d) > 0.9:
			return mask & (1 << i) != 0
	return false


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
