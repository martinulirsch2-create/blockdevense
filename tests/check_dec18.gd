extends Node
## Meer am Weltrand (Grenze), Schwimmen/Unterwasser/Ertrinken, Kanonenkugel im Munitionslager.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.pause_menu._unlock_all()
	var p = main.player
	var H: int = main.HALF
	print("TEST edge_h=", main.h_at(H - 1, 0), " coast_h=", main.h_at(H - 14, 0), " sea=", main.water_level(H - 2.0, 0.5))
	# Küste von oben
	p.global_position = Vector3(H - 40, maxi(main.h_at(H - 40, 0), 6) + 26, 0)
	p.set_physics_process(false)
	p.rotation.y = -PI / 2
	p.cam.rotation.x = -0.3
	await get_tree().create_timer(1.5).timeout
	_shot("sea18_coast")
	p.set_physics_process(true)
	# ins Meer: schwimmt oben, Grenze hält auf
	p.global_position = Vector3(H + 5, main.SEA_Y, 0.5)
	await get_tree().create_timer(2.0).timeout
	print("TEST float y=", snappedf(p.global_position.y, 0.01), " under=", p.underwater)
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(H + main.SEA_BORDER - 2, main.SEA_Y - 1.4, 0.5)
	for i in 60:
		p.velocity.x = 8.0
		p.move_and_slide()
		await get_tree().physics_frame
	print("TEST border x=", snappedf(p.global_position.x, 0.1), " lim=", H + main.SEA_BORDER)
	# untertauchen
	p.global_position = Vector3(H + 4, main.SEA_FLOOR + 0.3, 0.5)
	p.cam.rotation.x = 0.0
	p.rotation.y = PI / 2
	await get_tree().create_timer(0.4).timeout
	p.global_position.y = main.SEA_FLOOR + 0.2
	await get_tree().physics_frame
	print("TEST under=", p.underwater, " air=", snappedf(p.air, 0.1))
	_shot("sea18_under")
	p.air = -p.FAINT_TIME * 0.6
	p.global_position.y = main.SEA_FLOOR + 0.2
	await get_tree().create_timer(0.2).timeout
	_shot("sea18_dark")
	p.air = -p.FAINT_TIME + 0.05
	p.global_position.y = main.SEA_FLOOR + 0.2
	await get_tree().create_timer(0.5).timeout
	print("TEST drowned respawn_dist=", int(p.global_position.distance_to(Vector3(H + 4, 0, 0.5))), " hp=", int(p.hp))
	# Munitionslager mit Kanonenkugeln
	main.place_structure("ammo_depot", main.plot_cell("ammo_depot"), 0)
	await get_tree().process_frame
	var dep = get_tree().get_nodes_in_group("ammo_depots")[0]
	dep.inv.add("stone_ball", 60)
	main.refresh_store(dep) if main.has_method("refresh_store") else null
	p.global_position = dep.global_position + Vector3(0, 2.5, 4.5)
	p.rotation.y = 0.0
	p.cam.rotation.x = -0.45
	await get_tree().create_timer(1.0).timeout
	_shot("sea18_depot")
	var img: Image = p.hud._map_image(main)
	var m: Dictionary = main.mines[0]
	var c: Vector2i = Vector2i(m.start) + Vector2i(main.HALF, main.HALF)
	img.get_region(Rect2i(c - Vector2i(30, 30), Vector2i(60, 60))).resize(240, 240, Image.INTERPOLATE_NEAREST)
	var r := img.get_region(Rect2i(c - Vector2i(30, 30), Vector2i(60, 60)))
	r.resize(240, 240, Image.INTERPOLATE_NEAREST)
	r.save_png(OS.get_environment("SHOT_DIR") + "/sea18_mapcave.png")
	print("TEST DONE")
	get_tree().quit()
