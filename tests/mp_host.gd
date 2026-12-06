extends Node
## Mehrspieler-Test (Host): Welt starten, Palisade bauen, auf einen Mitspieler warten.
## Zusammen mit tests/mp_join.tscn in einem zweiten Fenster starten.

func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 15.0
	Game.add_money(77)
	Game.give_axe()
	Game.add_item("wood", 9)
	main.place_structure("palisade", Vector3i(14, main.h_at(14, 3), 3), 0)
	print("TEST host seed=", main.world_seed, " structs=", main.structures.size())
	Game.announced.connect(func(t): if "beigetreten" in t: print("TEST host saw join: ", t))
	# eigene Figur: steht östlich vom Lagerfeuer, schaut nach Westen, hält das Eisenschwert
	var p = main.player
	p.global_position = Vector3(5.5, main.h_at(5, 6) + 0.2, 6.5)
	p.rotation.y = PI / 2
	p.cam.rotation.x = -0.1
	Game.add_item("iron_sword", 1)
	Game.put_in_hotbar("iron_sword")
	Game.selected = Game.hotbar.find("iron_sword")
	Game.hotbar_changed.emit()
	var t := 0.0
	while Net.remotes.is_empty() and t < 80.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(4.0).timeout
	var r = Net.remotes.values()[0] if not Net.remotes.is_empty() else null
	print("TEST host remotes=", Net.remotes.size(), " guest_item=", r.item if r else "", " guest_swings=", r.swing_n if r else -1,
		" guest_label=", r.label.text if r else "", " guest_pos=", r.global_position.round() if r else Vector3.ZERO)
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mp_host_sees.png")
	for i in 4:
		p.swing_n += 1
		await get_tree().create_timer(0.6).timeout
	await get_tree().create_timer(6.0).timeout
	print("TEST host peers=", multiplayer.get_peers())
	get_tree().quit()
