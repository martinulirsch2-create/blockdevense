extends Node
## Handwerker: Berufswahl ohne Werkstattberufe, Zuweisung auf der Karte an eine bestimmte Werkstatt, Karte zoomen.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(1.0).timeout
	main.pause_menu._unlock_all()
	var hud = main.player.hud
	var ids := []
	for jb in hud.JOB_BUTTONS:
		ids.append(jb[0])
	print("TEST job buttons=", ids)
	var c1 := Vector3i(-14, 0, 14)
	c1.y = main.anchor_height("sawmill", c1)
	main.place_structure("sawmill", c1, 0)
	var c2 := Vector3i(14, 0, 16)
	c2.y = main.anchor_height("sawmill", c2)
	main.place_structure("sawmill", c2, 0)
	var c3 := Vector3i(4, 0, 24)
	c3.y = main.anchor_height("charcoal_kiln", c3)
	main.place_structure("charcoal_kiln", c3, 0)
	main.reveal(0, 0, 60)
	var w = main.spawn_worker("craft", {"accuracy": 5, "speed": 9, "wood": 5, "stone": 5, "farm": 2, "craft": 10})
	w.set_job("craft", true, true)
	await get_tree().create_timer(0.5).timeout
	print("TEST craft activity='", w.activity(), "' model=", w.model_key)
	hud.toggle_map()
	await get_tree().process_frame
	hud.map_sel = w
	# auf das zweite Sägewerk (weiter weg) klicken
	var far = main.structures[c2]
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = hud._world_to_map(Vector2(far.global_position.x, far.global_position.z)) + Vector2(0, -hud._map_site_px() * 0.35)
	hud._map_input(ev)
	print("TEST after click job=", w.job, " area=", w.area, " site_ok=", w._prod_site() == far)
	# Köhlerei: Beruf wechselt sofort (Handwerker ist nicht gesperrt)
	var kiln = main.structures[c3]
	ev.position = hud._world_to_map(Vector2(kiln.global_position.x, kiln.global_position.z)) + Vector2(0, -hud._map_site_px() * 0.35)
	hud._map_input(ev)
	print("TEST kiln click job=", w.job, " site_ok=", w._prod_site() == kiln)
	# Zoom zur Maus
	var wz := InputEventMouseButton.new()
	wz.button_index = MOUSE_BUTTON_WHEEL_UP
	wz.pressed = true
	wz.position = hud._world_to_map(Vector2.ZERO)
	var before: Vector2 = wz.position
	for i in 6:
		hud._map_input(wz)
	print("TEST zoom=", hud.map_zoom, " camp stays=", hud._world_to_map(Vector2.ZERO).distance_to(before) < 2.0)
	hud.map_view.queue_redraw()
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/cr_map_zoom.png")
	# ein Bauer kann nicht in die Werkstatt
	var f = main.spawn_worker("farm", {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 8, "craft": 2})
	hud.map_sel = f
	ev.position = hud._world_to_map(Vector2(kiln.global_position.x, kiln.global_position.z)) + Vector2(0, -hud._map_site_px() * 0.35)
	hud._map_input(ev)
	print("TEST farmer click job=", f.job)
	print("TEST DONE")
	get_tree().quit()
