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
	var pick = _nearest(main, "pickups", Vector3(3, 0, 3))   # den hebt der Gast gleich auf
	var t := 0.0
	while Net.remotes.is_empty() and t < 200.0:   # Mitspieler baut die Welt ~70 s
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	var heard := []
	Game.chat.connect(func(t): heard.append(t))
	for n in get_tree().get_nodes_in_group("inhabitants"):   # Bewohner überleben den Test (sonst Spielende)
		n.hp = 1.0e6
	# Schritt 4: Arbeiter und Gegner denken beim Host
	var wk = main.spawn_worker("Testo", {})
	wk.set_job("stone", true)
	var orc = main._spawn_enemy("orc", Vector3(-14.5, main.h_at(-14, 20) + 0.5, 20.5))
	await get_tree().create_timer(4.0).timeout
	var r = Net.remotes.values()[0] if not Net.remotes.is_empty() else null
	print("TEST host remotes=", Net.remotes.size(), " guest_item=", r.item if r else "", " guest_swings=", r.swing_n if r else -1,
		" guest_label=", r.label.text if r else "", " guest_pos=", r.global_position.round() if r else Vector3.ZERO)
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mp_host_sees.png")
	for i in 4:
		p.swing_n += 1
		await get_tree().create_timer(0.6).timeout
	# Schritt 3: Welt verändern – Mitspieler muss es sehen
	main.place_structure("stone_wall", Vector3i(16, main.h_at(16, 3), 3), 0)
	var tree = _nearest(main, "harvest_wood", Vector3(10, 0, 10))
	var tree_pos: Vector3 = tree.global_position
	for i in 12:
		if is_instance_valid(tree) and tree.hp > 0:
			tree.chop("iron_axe", false, null, 2.0)
	main.dig(-20, 20)
	# Balken schräg zwischen zwei Blocktürmchen, ein Block darauf
	var by: int = maxi(main.h_at(20, 10), main.h_at(23, 13)) + 2
	for e in [Vector3i(20, by, 10), Vector3i(23, by, 13)]:
		main.place_structure("wood_block", e, 0)
	var plan: Dictionary = main.beam_plan(Vector3i(20, by, 10), Vector3i(23, by, 13), Vector3.ZERO)
	print("TEST host beam why='", plan.why, "' n=", plan.n)
	main.place_structure("beam", plan.cell, plan.rot)
	main.place_structure("wood_block", Vector3i(21, by + 1, 11), 0)
	main.place_structure("ammo_box", Vector3i(-12, main.h_at(-12, 4), 4), 0)
	var box = main.structures.get(Vector3i(-12, main.h_at(-12, 4), 4))
	box.inv.add("arrow", 7)
	main.net_store(box)
	print("TEST host did: wall, tree at ", tree_pos.round(), ", dig, ammo_box; guest pickup target ", pick.global_position.round() if is_instance_valid(pick) else "schon weg")
	await get_tree().create_timer(14.0).timeout
	for i in 40:   # bis der Gast den Balken abgerissen hat
		if not main.structures.has(Vector3i(21, by, 11)):
			break
		await get_tree().create_timer(1.0).timeout
	await get_tree().create_timer(1.0).timeout
	print("TEST host sees guest: wood_block=", main.structures.has(Vector3i(16, main.h_at(16, 6), 6)), " palisade_removed=", not main.structures.has(Vector3i(14, main.h_at(14, 3), 3)),
		" dug=", main.dig_log.has(Vector2i(18, -16)), " pickup_gone=", pick == null or not is_instance_valid(pick) or pick.is_queued_for_deletion())
	print("TEST host guest_beam_removed=", not main.structures.has(Vector3i(21, by, 11)), " guest_beam2=", main.structures.has(Vector3i(20, by, 11)), " block_fell=", not main.structures.has(Vector3i(21, by + 1, 11)))
	var tw := 0.0
	var hurt := []
	while hurt.is_empty() and tw < 12.0:
		await get_tree().create_timer(0.5).timeout
		tw += 0.5
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.hp < e.STATS[e.kind].hp - 0.1:
				hurt.append("%s#%d %d/%d" % [e.kind, e.net_id, e.hp, e.STATS[e.kind].hp])
	# Welle geschafft: Lohn nur einmal (in die gemeinsame Kasse), nicht je Spieler
	var before_wave := Game.money
	main.wave = maxi(main.wave, 1)
	main.wave_alive = 1
	main._on_wave_enemy_killed(null)
	print("TEST host wave_pay=", Game.money - before_wave, " expected=", 40 + main.wave * 2)
	await get_tree().create_timer(6.0).timeout
	print("TEST host step5: worker_tool=", wk.gear.tool, " bag_seeds=", wk.bag.count("seed_wheat"), " money=", Game.money, " torch_bp=", "torch" in Game.blueprints)
	print("TEST host step4: hurt_enemies=", hurt, " worker_job=", wk.job, " orc_alive=", is_instance_valid(orc))
	# Schritt 6: Gast niederschlagen, aufhelfen, Chat, sein Spielstand
	if r and r.hitbox:
		await get_tree().create_timer(2.0).timeout
		r.hitbox.take_damage(500.0)
		var td := 0.0
		while r.hp > 0 and td < 5.0:
			await get_tree().create_timer(0.25).timeout
			td += 0.25
		var prompt: String = r.revive_spot.get_prompt()
		print("TEST host guest_down hp=", r.hp, " prompt='", prompt, "' label='", r.label.text.replace("
", " / "), "'")
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mp_host_down.png")
		r.revive_spot.interact(p)
		td = 0.0
		while is_instance_valid(r) and r.hp <= 0 and td < 5.0:
			await get_tree().create_timer(0.25).timeout
			td += 0.25
		Net.chat_send("Hallo Gast")
		print("TEST host step6: guest_hp_after=", r.hp if is_instance_valid(r) else -1.0, " heard=", heard, " guest_saves=", Net.guest_saves.keys(),
			" seeds_saved=", Net.guest_saves.get("Gast", {}).get("game", {}).get("inventory", {}).get("seed_wheat", -1),
			" in_save=", main.save_data().get("guests", {}).has("Gast"), " game_over=", main.game_over)
	await get_tree().create_timer(7.0).timeout   # Gast liest noch den Chat
	print("TEST host peers=", multiplayer.get_peers())
	get_tree().quit()


static func _nearest(main: Node, group: String, at: Vector3) -> Node:
	var best: Node = null
	var bd := INF
	for n in main.get_tree().get_nodes_in_group(group):
		var d: float = Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length()
		if d < bd and not n.is_queued_for_deletion():
			bd = d
			best = n
	return best
