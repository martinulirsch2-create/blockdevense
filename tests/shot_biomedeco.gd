extends Node
## Landschaftsschmuck aus der Nähe: s_bdeco.jpg (12 Bilder), s_schnee.jpg / s_meer.jpg groß
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	main.hour = 10.0
	main.player.set_physics_process(false)
	main.player.visible = false
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 50
	main.add_child(cam)
	cam.current = true
	var sheet := Image.create(640 * 3, 360 * 4, false, Image.FORMAT_RGB8)
	var W: Dictionary = preload("res://scripts/biome_deco.gd").first
	var i := 0
	for k in ["rocks0", "column1", "column2", "drums0", "jars1", "bones1", "shrub0", "snowrocks0", "ice1", "log0", "log2", "frost_shrub1"]:
		if W.has(k):
			var at: Vector3 = W[k]
			main.player.global_position = at + Vector3(2, 6, 3)
			cam.global_position = at + Vector3(2.4, 1.9, 3.4)
			cam.look_at(at + Vector3(0, 0.6, 0))
			await get_tree().create_timer(1.1).timeout
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(i % 3 * 640, i / 3 * 360))
		i += 1
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_bdeco.jpg")
	for e in [["schnee", Vector2(167, -171), 0.35], ["meer", Vector2(-64, 293), 0.35]]:
		var c: Vector2 = e[1]
		var e2 := c - c.normalized().rotated(e[2]) * 15.0
		main.player.global_position = Vector3(e2.x, main.ground_y(e2.x, e2.y) + 4.0, e2.y)
		cam.global_position = Vector3(e2.x, main.ground_y(e2.x, e2.y) + 2.3, e2.y)
		cam.look_at(Vector3(c.x, main.ground_y(c.x, c.y) + 1.8, c.y))
		await get_tree().create_timer(1.3).timeout
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_%s.jpg" % e[0])
	print("TEST fertig")
	get_tree().quit()
