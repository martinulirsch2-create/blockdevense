extends Node
## Anführer mit wehendem Banner, zerbrochener Rammbock, Schwimmer: s_trail.jpg
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	main.hour = 10.0
	main.player.visible = false
	main.player.set_physics_process(false)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 45
	main.add_child(cam)
	cam.current = true
	var sheet := Image.create(960 * 2, 540 * 2, false, Image.FORMAT_RGB8)
	var at := Vector3(18, main.ground_y(18, 12), 12)
	main.player.global_position = at + Vector3(0, 12, 0)
	var o: Node3D = main._spawn_enemy("orc", at)
	o.make_leader({"name": "Grok", "trait": "swift", "rank": 1})
	o.set_physics_process(false)
	var pics := []
	pics.append([at + Vector3(-3.4, 1.9, 3.6), at + Vector3(0, 1.6, -0.4), 0.8])
	pics.append([at + Vector3(-4.2, 1.9, -2.6), at + Vector3(0, 1.7, -0.4), 0.5])
	for i in 4:
		if i == 2:
			o.hide()
			var r: Node3D = main._spawn_enemy("ram", at + Vector3(0, 0.1, 0))
			r.set_physics_process(false)
			await get_tree().create_timer(0.4).timeout
			r._break_ram(at + Vector3(0, 1, 2))
			await get_tree().create_timer(0.1).timeout
			for e in get_tree().get_nodes_in_group("enemies"):
				e.hide()
			pics.append([at + Vector3(-2.6, 1.7, 2.6), at + Vector3(-0.5, 0.2, 0.6), 1.6])
			var b: Node3D = main.player._bobber()
			main.add_child(b)
			b.global_position = at + Vector3(0, 9.0, 0)
			pics.append([at + Vector3(0.3, 9.25, 0.6), at + Vector3(0, 9.05, 0), 0.3])
		cam.global_position = pics[i][0]
		cam.look_at(pics[i][1])
		await get_tree().create_timer(pics[i][2]).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(960, 540)
		sheet.blit_rect(img, Rect2i(0, 0, 960, 540), Vector2i(i % 2 * 960, i / 2 * 540))
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_trail.jpg")
	print("TEST fertig")
	get_tree().quit()
