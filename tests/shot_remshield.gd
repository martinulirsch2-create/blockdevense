extends Node
## Mitspieler mit Schild (Blocken und Gehen) und beiden Angeln.
func _ready() -> void:
	Game.reset()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 11.0
	main.trickle_timer = 1e9
	main.player.set_physics_process(false)
	var rs := []
	for i in 5:
		Net.names[2 + i] = "S"
		var r := Node3D.new()
		r.set_script(preload("res://scripts/remote_player.gd"))
		main.add_child(r)
		r.setup(2 + i)
		r.apply(Vector3(-4.0 + i * 1.6, main.ground_y(-4.0 + i * 1.6, 8.5), 8.5), [0.0, 0.9, 0.0, 0.0, 0.0][i], ["iron_sword", "iron_sword", "iron_sword", "fishing_rod", "fine_rod"][i], 0, 100.0)
		rs.append(r)
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true
	for t in 40:
		await get_tree().process_frame
		for i in 3:
			rs[i]._show_shield(true)
			rs[i].stance = "guard" if i < 2 else ""
	for side in [["a", Vector3(-1.0, 1.5, 6.5)], ["b", Vector3(-1.0, 2.0, -6.5)]]:
		var at := Vector3(-0.8, main.ground_y(0, 8.5) + 0.95, 8.5)
		cam.global_position = at + side[1]
		cam.look_at(at)
		for t in 12:
			await get_tree().process_frame
			for i in 3:
				rs[i]._show_shield(true)
				rs[i].stance = "guard" if i < 2 else ""
				rs[i]._place_shield()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/z_rs_%s.jpg" % side[0], 0.92)
	print("TEST DONE")
	Net.names.clear()
	get_tree().quit()
