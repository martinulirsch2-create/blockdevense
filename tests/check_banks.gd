extends Node
## Bachufer: kommt hinter dem Uferfeld wieder Wasser zum Vorschein? BD_SEED. Bild der schlimmsten Stelle (BD_AT = feste Stelle).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var pts := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	var sc: Dictionary = main.stream_cells
	var rim := {}
	for c in sc:
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var n: Vector2i = c + Vector2i(dx, dz)
				if not sc.has(n) and main._lake_zone_at(n.x + 0.5, n.y + 0.5, 4.0).is_empty():
					rim[n] = minf(rim.get(n, INF), sc[c] - main.WATER_DROP)
	var bad := {}
	for n in rim:
		for k in 4:
			var p: Vector2i = n + pts[k]
			if [p, p - Vector2i(1, 0), p - Vector2i(0, 1), p - Vector2i(1, 1)].any(func(q): return sc.has(q)):
				continue
			var low: float = rim[n] - main.cell_corners(n.x, n.y)[k]
			if low > 0.0:
				bad[n] = maxf(bad.get(n, 0.0), low)
	var worst := Vector2i.ZERO
	for n in bad:
		if bad[n] > bad.get(worst, 0.0):
			worst = n
	var trees := get_tree().get_nodes_in_group("harvest_wood").map(func(t): return Vector2i(t.global_position.x, t.global_position.z))
	trees.sort()
	print("TEST banks seed=", main.world_seed, " cells=", sc.size(), " rim=", rim.size(), " water behind=", bad.size(), " worst=", worst, " ", snappedf(bad.get(worst, 0.0), 0.01), " trees=", trees.size(), " hash=", hash(trees))
	var f := FileAccess.open(OS.get_environment("SHOT_DIR") + "/trees_%s_%s.txt" % [main.world_seed, OS.get_environment("BD_TAG")], FileAccess.WRITE)
	f.store_string("\n".join(trees.map(func(t): return str(t))))
	var at := worst
	if OS.get_environment("BD_AT") != "":
		var a := OS.get_environment("BD_AT").split(",")
		at = Vector2i(int(a[0]), int(a[1]))
	main.player.global_position = Vector3(at.x, main.ground_y(at.x, at.y) + 3.0, at.y + 9)
	main.player.hp = 1.0e6
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(at.x + 7, main.ground_y(at.x, at.y) + 6.0, at.y + 7)
	cam.look_at(Vector3(at.x, main.ground_y(at.x, at.y), at.y))
	cam.make_current()
	main.hour = 12.0
	await get_tree().create_timer(5.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/bank_%s_%s.png" % [main.world_seed, OS.get_environment("BD_TAG")])
	print("TEST DONE")
	get_tree().quit()
