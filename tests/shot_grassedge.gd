extends Node
## Wiesenränder von der Seite: abgeräumtes Feld, einzelne Zellen, natürliche Erdflecken; Bogen s_grassedge.jpg und Bildrate


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	var cam := Camera3D.new()
	cam.fov = 65
	add_child(cam)
	cam.current = true
	var at: Vector3 = m.road.find_place(Vector3.ZERO, 40.0, 120.0, Vector3(9, 2, 9))
	var c := Vector2i(floori(at.x), floori(at.z))
	for x in range(-4, 4):
		for z in range(-3, 3):
			m._remove_grass(c + Vector2i(x, z))
	var o := Vector3(c.x, 0, c.y)
	var views := [[o + Vector3(0, 1.6, 3), o + Vector3(1, 0, -5)], [o + Vector3(-3, 1.0, 0), o + Vector3(5, 0.2, 1)], [o + Vector3(3.5, 2.5, 2.5), o + Vector3(-5, 0, -3)],
		[o + Vector3(-12, 1.7, 12), o + Vector3(-22, 0, 16)], [o + Vector3(16, 1.7, -8), o + Vector3(24, 0, -16)], [Vector3(0, 2.0, 9), Vector3(4, 0, 22)]]
	var sheet := Image.create(853 * 3, 480 * 2, false, Image.FORMAT_RGB8)
	for n in views.size():
		var e: Vector3 = views[n][0]
		e.y += m.ground_y(e.x, e.z)
		var t: Vector3 = views[n][1]
		t.y += m.ground_y(t.x, t.z)
		m.player.global_position = e + Vector3.UP
		cam.look_at_from_position(e, t)
		await get_tree().create_timer(1.2).timeout
		var f0 := Engine.get_frames_drawn()
		var t0 := Time.get_ticks_msec()
		await get_tree().create_timer(0.8).timeout
		print("TEST fps ", roundi((Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0)))
		await RenderingServer.frame_post_draw
		var g := get_viewport().get_texture().get_image()
		g.resize(853, 480, Image.INTERPOLATE_LANCZOS)
		g.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(g, Rect2i(0, 0, 853, 480), Vector2i(n % 3 * 853, n / 3 * 480))
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_grassedge%s.jpg" % OS.get_environment("BD_PART"), 0.93)
	get_tree().quit()
