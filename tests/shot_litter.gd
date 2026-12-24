extends Node
## Waldboden in Frühling und Herbst: s_li_<n>.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	var n := 0
	for day in [11]:
		m.day_count = day
		for h in [10.0, 18.2]:
			m.hour = h
			for q in [[Vector2(-28, 22), Vector2(-40, 30)], [Vector2(30, -20), Vector2(44, -26)], [Vector2(70, 60), Vector2(90, 90)]]:
				var c: Vector2 = q[0]
				m.player.global_position = Vector3(c.x, m.ground_y(c.x, c.y) + 0.5, c.y)
				cam.global_position = Vector3(c.x, m.ground_y(c.x, c.y) + 1.9, c.y)
				cam.look_at(Vector3(q[1].x, m.ground_y(q[1].x, q[1].y) + 1.0, q[1].y))
				await get_tree().create_timer(5.0).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_li_%d.jpg" % n, 0.92)
				n += 1
	print("TEST OK ", Engine.get_frames_per_second())
	get_tree().quit()
