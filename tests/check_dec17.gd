extends Node
## Bauernhof-Platzhalter, Bauer mit Eimer/Hacke, Opferaltar-Menü, Effekte, Inventar, Rinde – Fotos.
func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var S := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.hour = 11.0
	var p = main.player
	Game.xp_unlocked = true
	var c := Vector3i(8, main.anchor_height("farmhouse", Vector3i(8, 0, 6)), 6)
	main.place_structure("farmhouse", c, 0)
	var ca := Vector3i(-6, main.anchor_height("altar", Vector3i(-6, 0, 4)), 4)
	main.place_structure("altar", ca, 0)
	var farmer = main.spawn_worker("Gunda", {"accuracy": 3, "speed": 9, "wood": 3, "stone": 3, "farm": 10})
	await get_tree().process_frame
	farmer.job = "farm"
	farmer.set_physics_process(false)
	farmer.global_position = Vector3(5.5, main.h_at(5, 10) + 0.0, 10.5)
	farmer._update_label()
	p.global_position = Vector3(8.5, main.h_at(8, 15) + 0.2, 15.5)
	p.look_at(Vector3(8.5, p.global_position.y, 6.0))
	p.cam.rotation.x = -0.12
	# Effekte: Gift und Kälte
	p.set_meta("poison_until", Time.get_ticks_msec() / 1000.0 + 5.0)
	p.chill()
	Game.body_temp = 35.6
	await get_tree().create_timer(1.5).timeout
	print("TEST effects=", get_tree().current_scene.find_child("HUD", true, false) != null, " bucket=", farmer.farm_bucket.visible, " temp=", Game.body_temp, " rate=", p.cool_rate, " plateau=", p.temp_plateau)
	get_viewport().get_texture().get_image().save_png(S + "/d17_farm.png")
	p.global_position = Vector3(5.5, main.h_at(5, 12) + 0.2, 12.4)
	p.look_at(Vector3(5.5, p.global_position.y, 10.5))
	p.cam.rotation.x = -0.25
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(S + "/d17_farmer.png")
	var hud = null
	for n in main.get_children():
		if n is CanvasLayer and n.has_method("open_research"):
			hud = n
	var alt = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "altar":
			alt = s
	Game.add_item("wand_frost", 1)
	hud.open_altar(alt)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(S + "/d17_altar.png")
	hud.close_menus()
	hud.toggle_inventory() if hud.has_method("toggle_inventory") else null
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(S + "/d17_inv.png")
	hud.close_menus()
	# Rinde: nächster Baum
	var best = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if best == null or t.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
			best = t
	if best:
		var tp: Vector3 = best.global_position
		p.global_position = tp + Vector3(0, 0.2, 2.6)
		p.look_at(Vector3(tp.x, p.global_position.y, tp.z))
		p.cam.rotation.x = 0.15
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(S + "/d17_bark.png")
	print("TEST DONE")
	get_tree().quit()
