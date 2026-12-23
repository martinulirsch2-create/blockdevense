extends RefCounted
## Löcher im Dach eines Hauses unter der Hälfte seiner Trefferpunkte: dunkle Öffnung, geborstene Sparren und Schindeln am Rand.
const MAX := 4
static var _spots := {}   # Haus -> [Lage auf dem Dach], einmal am Modell gesucht


static func update(s: Node3D) -> void:
	var k: float = s.hp / s.max_hp
	var want := 0 if k >= 0.5 or s.hp <= 0 else clampi(ceili((0.5 - k) * 2.0 * MAX), 1, MAX)
	var root := s.get_node_or_null("RoofHoles") as Node3D
	if root == null:
		if want == 0:
			return
		root = Node3D.new()
		root.name = "RoofHoles"
		s.add_child(root)
		var key: String = s.id + ("s" if s.has_meta("small") else "")
		if not _spots.has(key):
			_spots[key] = _find(s)
		for i in _spots[key].size():
			var h := _hole(i)
			h.transform = _spots[key][i]
			root.add_child(h)
	for i in root.get_child_count():
		root.get_child(i).visible = i < want


const GRID := 0.15


## Stellen mitten auf den Dachflächen: von oben gesehenes Höhenraster des Modells, eben ringsum, möglichst weit auseinander.
static func _find(s: Node3D) -> Array:
	var top := {}   # Rasterfeld -> [Höhe, Richtung der Fläche]
	var peak := 0.0
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh is ArrayMesh:
			continue
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != s:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var f := mi.mesh.get_faces()
		for i in range(0, f.size(), 3):
			var a := t * f[i]
			var b := t * f[i + 1]
			var c := t * f[i + 2]
			var nn := (c - a).cross(b - a).normalized()
			peak = maxf(peak, a.y)
			if nn.y < 0.2:
				continue
			var lo := a.min(b).min(c) / GRID
			var hi := a.max(b).max(c) / GRID
			for x in range(ceili(lo.x), floori(hi.x) + 1):
				for z in range(ceili(lo.z), floori(hi.z) + 1):
					var p := Vector2(x, z) * GRID
					if Geometry2D.point_is_inside_triangle(p, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
						var y := a.y - (nn.x * (p.x - a.x) + nn.z * (p.y - a.z)) / nn.y
						if not top.has(Vector2i(x, z)) or top[Vector2i(x, z)].x < y:
							top[Vector2i(x, z)] = Vector3(y, nn.x, nn.z)
	var pts := []
	for q: Vector2i in top:
		var y: float = top[q].x
		if y < peak * 0.5:
			continue
		# Ebene aus den Nachbarn: Schindeln machen die einzelne Fläche rau
		var h := []
		for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 2), Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2)]:
			h.append(top[q + d].x if top.has(q + d) else -99.0)
		var up := Vector3((h[1] - h[0]) / (4.0 * GRID), 1.0, (h[3] - h[2]) / (4.0 * GRID)).normalized()
		var off := 0.0
		for e in 4:   # gegenüberliegende Nachbarn mitteln sich zur Mitte
			off = maxf(off, absf((h[e * 2] + h[e * 2 + 1]) / 2.0 - y))
		if off < 0.1 and up.y < 0.95:
			pts.append([Vector3(q.x * GRID, y, q.y * GRID), up])
	var out := []
	for i in MAX:
		var best = null
		var bd := -1.0
		for p in pts:
			var d := 9.0 if out.is_empty() else INF
			for o in out:
				d = minf(d, o.origin.distance_to(p[0]))
			d += p[0].z * 0.15   # lieber vorn, wo man es sieht
			if d > bd:
				bd = d
				best = p
		if best == null or i > 0 and bd < 0.6:
			break
		var y: Vector3 = best[1]
		var x := Vector3.UP.cross(y).normalized()
		out.append(Transform3D(Basis(x, y, x.cross(y)), best[0] + y * 0.05))
	return out


static func _hole(i: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + i
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := []
	var k := 11
	for j in k:
		var a := j * TAU / k
		rim.append(Vector3(cos(a) * rng.randf_range(0.26, 0.44), 0, sin(a) * rng.randf_range(0.26, 0.44)))
	for j in k:
		for v in [Vector3.ZERO, rim[(j + 1) % k], rim[j]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.012, 0.009, 0.007)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = dark
	mi.set_meta("base", dark.albedo_color)   # structure.gd _shade dunkelt davon ab
	n.add_child(mi)
	var burnt := StandardMaterial3D.new()
	burnt.albedo_color = Color(0.1, 0.065, 0.045)
	burnt.roughness = 1.0
	for j in 3:   # Sparren im Loch, einer gebrochen
		_stick(n, burnt, Vector3(0.05, 0.05, 0.74 if j != 1 else 0.36), Vector3((j - 1) * 0.2, 0.012, 0.0 if j != 1 else -0.2), Vector3(0, rng.randf_range(-0.08, 0.08), 0))
	var tile := StandardMaterial3D.new()
	tile.albedo_color = Color(0.24, 0.12, 0.075)
	tile.roughness = 1.0
	for j in 9:   # abstehende Schindeln am Rand
		var p: Vector3 = rim[j]
		_stick(n, tile, Vector3(0.13, 0.025, 0.17), p * 1.05 + Vector3.UP * 0.02, Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.6, 0.6), rng.randf_range(-0.4, 0.4)))
	return n


static func _stick(n: Node3D, m: Material, size: Vector3, at: Vector3, rot: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.set_meta("base", Color(0.24, 0.12, 0.075) if m.albedo_color.g > 0.09 else Color(0.1, 0.065, 0.045))
	mi.position = at
	mi.rotation = rot
	n.add_child(mi)
