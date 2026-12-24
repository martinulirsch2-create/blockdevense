extends RefCounted
## Raue Felslippe um die Eingänge der kleinen Höhlen: folgt der Kante, an der Wiese, Sand oder Schnee zum Gang hin abbricht,
## und läuft zum Boden hin aus. Nur zu sehen, ohne Kollision (der Weg bleibt so breit wie vorher).
const CORNERS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]   # wie world._CORNERS
const RING := 10


static func build(world: Node3D, m: Dictionary, mat: Material) -> MeshInstance3D:
	var lid: Dictionary = world._mine_lid(m)
	var open := {}
	for q: Vector2i in m.cells:
		if not lid.has(q):
			open[q] = true
	# Randkanten der offenen Gangzellen, als Nachbarschaft der Eckpunkte
	var next := {}
	for q: Vector2i in open:
		for k in 4:
			var nb: Vector2i = q + [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][k]
			if not open.has(nb):
				next[q + CORNERS[k]] = q + CORNERS[(k + 1) % 4]
	if next.is_empty():
		return null
	# je Punkt: Ort der Kante, Tiefe des Abbruchs, Richtung in den Hang
	var at := func(pt: Vector2i) -> Array:
		var hi := -INF
		var lo := INF
		var away := Vector2.ZERO
		for k in 4:
			var c: Vector2i = pt - CORNERS[k]
			if open.has(c):
				away += Vector2(pt) - Vector2(c) - Vector2(0.5, 0.5)
				lo = minf(lo, m.h0 + m.cells[c].x)
			elif lid.has(c):
				hi = maxf(hi, m.lid_top[pt])
			else:
				hi = maxf(hi, world.cell_corners(c.x, c.y)[k])
		return [Vector3(pt.x, hi, pt.y), maxf(hi - lo, 0.0), Vector3(away.x, 0, away.y).normalized()]
	var line := []
	var first: Vector2i = next.keys()[0]
	for pt: Vector2i in next:   # anfangen, wo kein Abbruch ist
		if at.call(pt)[1] < at.call(first)[1]:
			first = pt
	var p := first
	for i in next.size() + 1:
		line.append(at.call(p))
		if not next.has(p) or i > 0 and p == first:
			break
		p = next[p]
	for pass_i in 2:   # Ecken abrunden
		var soft := [line[0]]
		for i in line.size() - 1:
			for f: float in [0.25, 0.75]:
				var o: Vector3 = (line[i][2] as Vector3).lerp(line[i + 1][2], f)
				soft.append([(line[i][0] as Vector3).lerp(line[i + 1][0], f), lerpf(line[i][1], line[i + 1][1], f), o])
		soft.append(line[-1])
		line = soft
	var lump := FastNoiseLite.new()
	lump.seed = hash(m.start)
	lump.noise_type = FastNoiseLite.TYPE_CELLULAR
	lump.frequency = 0.75
	var fine := FastNoiseLite.new()
	fine.seed = lump.seed
	fine.frequency = 0.9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for e in line:
		var ring := PackedVector3Array()
		var c: Vector3 = e[0]
		var o: Vector3 = (e[2] as Vector3).normalized()
		var s := smoothstep(0.02, 1.5, float(e[1]))
		c += o * 0.16 * s - Vector3.UP * 0.12
		for k in RING:
			var a := TAU * k / RING
			var d := o * cos(a) * 0.66 + Vector3.UP * sin(a) * 0.58
			var w := c + d * s
			ring.append(c + d * s * (1.05 + 0.8 * lump.get_noise_3dv(w) + 0.55 * fine.get_noise_3dv(w)))
		rings.append(ring)
	for i in rings.size() - 1:
		for k in RING:
			var k2 := (k + 1) % RING
			for v: Vector3 in [rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k], rings[i + 1][k2], rings[i][k2]]:
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Lip"
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi
