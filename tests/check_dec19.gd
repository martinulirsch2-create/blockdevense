extends Node
## Flache Küste (Strand ins Meer), Meer auf Karte, Minikarten-Zoom, Fähigkeiten-Reiter, Kartensymbole.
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
	Game.rules["map"] = 0.0   # Karte aufgedeckt
	var p = main.player
	var H: int = main.HALF
	var prof := []
	for e in [40, 30, 22, 18, 14, 10, 5, 1]:
		prof.append(main.h_at(H - e, 3))
	print("TEST coast profile (HALF-40..HALF-1)=", prof)
	# am Strand stehen, Blick aufs Meer
	var bx := H - 20
	p.global_position = Vector3(bx, main.h_at(bx, 3) + 1.0, 3.5)
	p.rotation.y = -PI / 2
	p.cam.rotation.x = -0.15
	await get_tree().create_timer(2.0).timeout
	_shot("c19_beach")
	# ins seichte Wasser laufen: steht noch (kein Schwimmen) bei HALF-15
	p.global_position = Vector3(H - 15, main.h_at(H - 15, 3) + 1.0, 3.5)
	await get_tree().create_timer(1.0).timeout
	print("TEST shallow y=", snappedf(p.global_position.y, 0.01), " floor=", main.h_at(H - 15, 3), " water=", main.water_level(H - 15, 3.5))
	p.global_position = Vector3(H - 40, main.h_at(H - 40, 3) + 1.0, 3.5)
	await get_tree().create_timer(0.5).timeout
	p.hud.mini_zoom = 2
	await get_tree().create_timer(0.3).timeout
	_shot("c19_mini_far")
	p.hud.cycle_mini_zoom()
	await get_tree().create_timer(0.3).timeout
	print("TEST mini_zoom=", p.hud.mini_zoom, " R=", p.hud.MINI_R)
	p.hud.toggle_map()
	await get_tree().create_timer(0.5).timeout
	_shot("c19_map")
	p.hud.toggle_map()
	p.global_position = Vector3(4, main.h_at(4, 4) + 1.0, 4)
	await get_tree().create_timer(0.3).timeout
	p.hud.toggle_map()
	p.hud.map_zoom = 6.0
	p.hud.map_center = Vector2(4, 4)
	p.hud.map_view.queue_redraw()
	await get_tree().create_timer(0.5).timeout
	_shot("c19_map_camp")
	p.hud.toggle_map()
	Game.talents["wood"] = 3
	p.hud.inv_tab = "skills"
	p.hud.toggle_inventory()
	await get_tree().create_timer(0.5).timeout
	_shot("c19_skills")
	print("TEST DONE")
	get_tree().quit()
