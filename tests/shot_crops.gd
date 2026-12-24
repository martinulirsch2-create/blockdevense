extends Node
## Äcker in allen Wachstumsstufen: s_crop.jpg
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.hour = 10.0
	m.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	m.place_structure("farmhouse", Vector3i(5, m.h_at(5, 20), 20), 0)
	var items := ["wheat", "carrot", "potato"]
	for r in 6:
		for i in 8:
			var x := 9 + i
			var z := 24 + r
			m.till(Vector3(x + 0.5, m.h_at(x, z), z + 0.5))
			m.plant_crop(items[r / 2], Vector3(x + 0.5, m.ground_y(x + 0.5, z + 0.5), z + 0.5))
	await get_tree().process_frame
	for c in get_tree().get_nodes_in_group("crops"):
		if c.planted:
			c.grow_left = c.GROW * (1.0 - (floorf(c.global_position.x) - 9.0) / 7.0)
	m.player.hud.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 55
	cam.global_position = Vector3(13, m.ground_y(13, 30) + 2.4, 31)
	cam.look_at(Vector3(13, m.ground_y(13, 24), 24))
	cam.current = true
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_crop.jpg")
	print("TEST Pflanzen ", get_tree().get_nodes_in_group("crops").filter(func(c): return c.planted).size())
	get_tree().quit()
