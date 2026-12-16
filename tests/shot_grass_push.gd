extends Node
## Gras weicht dem Spieler aus: Foto von oben/schräg auf den Spieler in einer Wiese (BD_SEED, SHOT_DIR).
func _ready() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	var at := Vector3(18, 0, 18)
	at.y = main.ground_y(at.x, at.z)
	p.global_position = at
	var cam: Camera3D = get_viewport().get_camera_3d()
	await get_tree().create_timer(2.0).timeout
	for k in 2:
		if k == 1:
			p.global_position = at + Vector3(0, 0, 40)   # weg: Gras steht wieder
		cam.global_position = at + Vector3(1.8, 1.6, 1.8)
		cam.look_at(at)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/grass_push_%d.png" % k)
	print("TEST DONE")
	get_tree().quit()
