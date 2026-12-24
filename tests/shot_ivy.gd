extends Node
## Ruinen von nahem mit Moos und Efeu: s_iv_<n><Seite>.jpg


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	print("TEST geladen ", Time.get_ticks_msec() - t0)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	m.player.set_physics_process(false)
	m.player.visible = false
	var cam := Camera3D.new()
	cam.fov = 65
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	m.hour = 10.0
	for i in mini(4, m.ruins.size()):
		var c := Vector2(m.ruins[i].center)
		var n := 0
		for off in [Vector2(9, 9), Vector2(-9, 9)]:
			var e: Vector2 = c + off
			m.player.global_position = Vector3(e.x, m.ground_y(e.x, e.y) + 0.5, e.y)
			cam.global_position = Vector3(e.x, m.ground_y(e.x, e.y) + 1.9, e.y)
			cam.look_at(Vector3(c.x, m.ground_y(c.x, c.y) + 1.6, c.y))
			await get_tree().create_timer(1.6).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_iv_%d%d.jpg" % [i, n], 0.92)
			n += 1
		print("TEST ort ", c)
		for vis in [true, false, true]:
			for v in m.find_children("Ivy", "", true, false):
				v.visible = vis
			await get_tree().create_timer(2.5).timeout
			print("TEST efeu ", vis, " fps ", Engine.get_frames_per_second(), " cpu ", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), " physik ", snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("TEST ruine ", i, " fps ", Engine.get_frames_per_second())
	for lm in m.landmarks:
		if lm.kind == "tomb":
			var c := Vector2(lm.center)
			var n := 0
			for off in [Vector2(12, 9), Vector2(-9, 11), Vector2(-10, -9), Vector2(8, -11)]:
				var e: Vector2 = c + off
				m.player.global_position = Vector3(e.x, m.ground_y(e.x, e.y) + 0.5, e.y)
				cam.global_position = Vector3(e.x, m.ground_y(e.x, e.y) + 1.9, e.y)
				cam.look_at(Vector3(c.x, lm.h + 1.6, c.y))
				await get_tree().create_timer(1.6).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_iv_t%d.jpg" % n, 0.92)
				n += 1
			break
	print("TEST efeu ", m.find_children("Ivy", "", true, false).map(func(v): return v.multimesh.instance_count))
	get_tree().quit()
