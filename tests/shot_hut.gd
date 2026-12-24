extends Node
## Häuser von allen Seiten und nah: Bogen s_hut_<id>.jpg. ONLY = hut | house | big_house


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var id := OS.get_environment("ONLY")
	var c := Vector3i(12, 0, 12)
	c.y = roundi(m.ground_y(12.0, 12.0))
	m.place_structure(id, c, 0)
	await get_tree().create_timer(1.0).timeout
	var o := Vector3(14, m.ground_y(12.0, 12.0), 14)
	for s in get_tree().get_nodes_in_group("structures"):
		if s.get("id") == id:
			o = s.global_position
			print("TEST haus ", o, " ", s.rotation)
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.global_position = o + Vector3(0, 3, 14)
	var cam := Camera3D.new()
	cam.fov = 55
	add_child(cam)
	cam.current = true
	var sheet := Image.create(853 * 3, 480 * 2, false, Image.FORMAT_RGB8)
	var n := 0
	for v in [[Vector3(0, 2, 9), 1.8], [Vector3(9, 2, 0), 1.8], [Vector3(-9, 2, 0), 1.8], [Vector3(0, 2, -9), 1.8], [Vector3(6, 5, 6), 1.8], [Vector3(4.2, 1.6, 1.2), 1.4]]:
		cam.look_at_from_position(o + v[0], o + Vector3.UP * v[1])
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		var g := get_viewport().get_texture().get_image()
		g.resize(853, 480, Image.INTERPOLATE_LANCZOS)
		g.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(g, Rect2i(0, 0, 853, 480), Vector2i(n % 3 * 853, n / 3 * 480))
		n += 1
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_hut_%s.jpg" % id, 0.93)
	print("TEST DONE")
	get_tree().quit()
