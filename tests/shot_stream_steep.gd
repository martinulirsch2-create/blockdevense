extends Node
## Steilste Bachstellen und Bachanfänge am oberen See fotografieren (BD_SEED, SHOT_DIR).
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
	var steep := []   # [drop, cell]
	var top := []     # höchste Bachzelle je Bach am See
	for c: Vector2i in sc:
		var dmax := 0.0
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var q := c + Vector2i(dx, dz)
				if sc.has(q):
					dmax = maxf(dmax, sc[c] - sc[q])
		steep.append([dmax, c])
		for l in main.lakes:
			if main.lake_d(l, c.x + 0.5, c.y + 0.5) < l.r + 3.0 and sc[c] >= l.h - 0.5:
				top.append(c)
	steep.sort_custom(func(a, b): return a[0] > b[0])
	var spots := []
	for s in steep:
		if spots.size() >= 3:
			break
		if spots.all(func(o): return Vector2(o).distance_to(Vector2(s[1])) > 30.0):
			spots.append(s[1])
	var tops := []
	for c in top:
		if tops.size() < 3 and tops.all(func(o): return Vector2(o).distance_to(Vector2(c)) > 30.0):
			tops.append(c)
	var i := 0
	for c in spots + tops:
		var gy: float = main.ground_y(c.x + 0.5, c.y + 0.5)
		for k in 2:
			var off := Vector3(5, 4, 5) if k == 0 else Vector3(-5, 4, -5)
			cam.global_position = Vector3(c.x + 0.5, gy, c.y + 0.5) + off
			cam.look_at(Vector3(c.x + 0.5, gy, c.y + 0.5))
			await get_tree().create_timer(0.7).timeout
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/steep_%d_%d.png" % [i, k])
		print("TEST spot ", i, " ", c, " s=", sc[c], " ", "steep" if i < spots.size() else "lake start")
		i += 1
	print("TEST DONE")
	get_tree().quit()
