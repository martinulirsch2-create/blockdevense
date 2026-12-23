extends Node
## Ufer: endet eine Wasserfläche offen über dem Boden (schwebende Platte)? Reicht jeder Bach bis in seinen See? BD_SEED.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var edges := {}
	for mi: MeshInstance3D in main.find_children("*", "MeshInstance3D", true, false):
		if not (mi.material_override == main.water_mat or mi.material_override == main._ice_smat and mi.material_override) or mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size() - 2, 3):
			for k in 3:
				var a := (v[i + k] * 200.0).round()
				var b := (v[i + (k + 1) % 3] * 200.0).round()
				a.y = 0.0 if absf(a.y - b.y) < 1e9 else 0.0
				var ya := v[i + k].y
				var yb := v[i + (k + 1) % 3].y
				b.y = 0.0
				var key = [a, b] if a < b else [b, a]
				if not edges.has(key):
					edges[key] = [0, (v[i + k] + v[i + (k + 1) % 3]) / 2.0, v[i + k].distance_to(v[i + (k + 1) % 3])]
				edges[key][0] += 1
	var open := []
	for k in edges:
		var e: Array = edges[k]
		if e[0] != 1 or e[2] < 0.3:
			continue
		var m: Vector3 = e[1]
		var over: float = m.y - main.ground_y(m.x, m.z)
		if over > 0.12 and main.coast_d(m.x, m.z) < main.HALF - 60:
			open.append([over, m])
	open.sort_custom(func(p, q): return p[0] > q[0])
	print("TEST offene Kanten ", open.size())
	var shown := []
	for o in open:
		if shown.all(func(s): return s.distance_to(o[1]) > 6.0) and shown.size() < 12:
			shown.append(o[1])
			var c := Vector2i(floori(o[1].x), floori(o[1].z))
			var l: Dictionary = main._lake_zone_at(o[1].x, o[1].z, 6.0)
			print("TEST  ", snappedf(o[0], 0.01), " ", o[1].snapped(Vector3.ONE * 0.1), " See ", "-" if l.is_empty() else "%d d=%.1f" % [l.h, main.lake_d(l, o[1].x, o[1].z) - l.r], " Bach nah ", main._near_stream(c), " Zellen ", [Vector2(0.01,0.01),Vector2(-0.01,-0.01),Vector2(0.01,-0.01),Vector2(-0.01,0.01)].map(func(d): var q := Vector2i((Vector2(o[1].x, o[1].z) + d).floor()); return "s%d" % main.stream_cells[q] if main.stream_cells.has(q) else ("l" if main._in_lake(q) else "h%d" % main.h_at(q.x, q.y))), " Boden ", snappedf(main.ground_y(o[1].x, o[1].z), 0.01))
	var loose := 0
	for st in main.streams:
		for k in [st.hi, st.lo]:
			if k < 0:
				continue
			var l: Dictionary = main.lakes[k]
			var best := INF
			for c in st.cells:
				best = minf(best, main.lake_d(l, c.x + 0.5, c.y + 0.5) - l.r)
			if best > 0.9:
				loose += 1
				print("TEST  Bach endet ", snappedf(best, 0.1), " Felder vor dem See ", l.center)
	print("TEST Baeche ", main.streams.size(), " ohne Anschluss ", loose)
	print("TEST DONE")
	get_tree().quit()
