extends Node
## Bach auf flachem Land und See-Ufer seitlich in Augenhöhe fotografieren: schwebt das Wasser? (BD_SEED, SHOT_DIR, TAG)
## Misst außerdem je Bachzelle Wasserspiegel minus Boden der Nachbarufer (positiv = Wasser über dem Ufer).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var sc: Dictionary = main.stream_cells
	var over := []
	var flat := []
	for c: Vector2i in sc:
		var wl: float = main.water_level(c.x + 0.5, c.y + 0.5)
		var worst := -9.0
		for nb in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var q: Vector2i = c + nb
			if not sc.has(q) and main.water_level(q.x + 0.5, q.y + 0.5) == -INF:
				worst = maxf(worst, wl - main.ground_y(q.x + 0.5, q.y + 0.5))
		over.append(worst)
		if worst > 0.05 and flat.size() < 2 and flat.all(func(o): return Vector2(o).distance_to(Vector2(c)) > 40.0):
			flat.append(c)
	over.sort()
	print("TEST streams=", sc.size(), " water_over_bank>0.05: ", over.filter(func(v): return v > 0.05).size(), " max=", snappedf(over[-1], 0.01) if over.size() else 0.0)
	var lk = main.lakes[0] if main.lakes.size() else null
	var spots := flat.map(func(c): return Vector3(c.x + 0.5, 0, c.y + 0.5))
	if lk:
		spots.append(Vector3(lk.center.x + lk.r + 1.0, 0, lk.center.y))
	for i in spots.size():
		var p: Vector3 = spots[i]
		p.y = main.ground_y(p.x, p.z)
		cam.global_position = p + Vector3(3.5, 1.2, 3.5)
		cam.look_at(p)
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/sflat_%s_%d.png" % [OS.get_environment("TAG"), i])
	print("TEST DONE")
	get_tree().quit()
