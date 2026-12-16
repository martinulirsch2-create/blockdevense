extends Node
## Bach-Lücken: an Punkten jeder Bachzelle liegt das Wasser (Bäche + Seen) über dem Gelände? BD_SEED.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var tris := {}   # Zelle -> [[a,b,c], ...]
	for mi: MeshInstance3D in main.find_children("*", "MeshInstance3D", true, false):
		if not (mi.material_override == main.water_mat or mi.material_override == main._ice_material()) or mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size() - 2, 3):
			var a := mi.global_transform * v[i]
			var b := mi.global_transform * v[i + 1]
			var c := mi.global_transform * v[i + 2]
			for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
				for z in range(floori(minf(a.z, minf(b.z, c.z))), floori(maxf(a.z, maxf(b.z, c.z))) + 1):
					var k := Vector2i(x, z)
					if not tris.has(k):
						tris[k] = []
					tris[k].append([a, b, c])
	var sc: Dictionary = main.stream_cells
	var gaps := 0
	var shown := 0
	for c: Vector2i in sc:
		for f in [Vector2(0.5, 0.5), Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.2, 0.8), Vector2(0.8, 0.8)]:
			var px: float = c.x + f.x
			var pz: float = c.y + f.y
			var wy := -INF
			for t in tris.get(c, []):
				var h = _bary(t[0], t[1], t[2], px, pz)
				if h != null:
					wy = maxf(wy, h)
			var gy: float = main.ground_y(px, pz)
			if wy < gy + 0.005:
				gaps += 1
				if shown < 25:
					shown += 1
					var cn: PackedFloat32Array = main.cell_corners(c.x, c.y)
					var near := ""
					for l in main.lakes:
						var d: float = main.lake_d(l, c.x + 0.5, c.y + 0.5) - l.r
						if d < 6.0:
							near = " lake d=%.1f lh=%d" % [d, l.h]
					print("TEST gap ", c, " s=", sc[c], " p=", f, " water=", snappedf(wy, 0.01), " ground=", snappedf(gy, 0.01),
						" corners=", cn, near)
				break
	print("TEST stream cells=", sc.size(), " gap cells=", gaps)
	print("TEST DONE")
	get_tree().quit()

func _bary(a: Vector3, b: Vector3, c: Vector3, x: float, z: float):
	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(d) < 1e-9:
		return null
	var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
	var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
	var l3 := 1.0 - l1 - l2
	if l1 < -1e-4 or l2 < -1e-4 or l3 < -1e-4:
		return null
	return l1 * a.y + l2 * b.y + l3 * c.y
