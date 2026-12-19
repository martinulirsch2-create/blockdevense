extends Node
## Leiter an der Steinmauer, Rundturm schräg (Spieler und Arbeiter klettern), Stapel teilen / Q, Stäbe, Cheat, Dash-Anzeige.
var main: Node3D
var p


func _shot(n: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _cam(from: Vector3, to: Vector3) -> void:
	p.global_position = from - Vector3.UP * p.cam.position.y
	p.rotation = Vector3.ZERO
	p.cam.look_at(to)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 11.0
	main.trickle_timer = 9999.0
	p = main.player
	Game.xp_unlocked = true
	for g in ["harvest_wood", "harvest_stone", "harvest_iron", "enemies", "animals", "field_rocks"]:
		for t in get_tree().get_nodes_in_group(g):
			if is_instance_valid(t) and Vector2(t.global_position.x, t.global_position.z).distance_to(Vector2(40, 40)) < 20:
				t.free()
	p.set_physics_process(false)
	# Rundturm in allen acht Stellungen: Leiter hoch
	var c := Vector3i(40, 0, 40)
	c.y = main.anchor_height("round_tower", c)
	for rot in [0, 1, 4, 5, 6, 7]:
		main.place_structure("round_tower", c, rot)
		var t = main.structures[c]
		await get_tree().physics_frame
		var f: Vector3 = t.global_basis.z
		var foot: Vector3 = t.position + f * 2.2
		foot.y = main.ground_y(foot.x, foot.z) + 0.3
		if rot == 4:
			_cam(t.position + Vector3(8, 3.5, 5), t.position + Vector3(0, 3, 0))
			await _shot("d_tower")
		p.set_physics_process(true)
		p.global_position = foot
		p.velocity = Vector3.ZERO
		p.look_at(foot - f)
		Input.action_press("move_forward")
		for i in 200:
			await get_tree().physics_frame
		Input.action_release("move_forward")
		p.set_physics_process(false)
		var d: Vector3 = p.global_position - t.position
		# Weg für Arbeiter: vom Boden auf die Plattform
		var path: Array = main.find_path(t.position + f * 8.0, t.position + Vector3.UP * 6, 0.8)
		print("TEST tower rot=", rot, " up=", snappedf(d.y, 0.1), " r=", snappedf(Vector2(d.x, d.z).length(), 0.1), " path_top=", path[-1].y - t.position.y if not path.is_empty() else -1)
		if rot == 4:
			var w = main.spawn_worker("Tim", {"speed": 3, "skill": 3, "strength": 3}, true)
			w.global_position = t.position + f * 5.0 + Vector3.UP * 0.5
			if w != null:
				w.set_physics_process(false)
				var k := 0
				for q in path:
					for i in 400:
						if Vector2(w.global_position.x - q.x, w.global_position.z - q.z).length() < 0.35 and absf(w.global_position.y - q.y) < 1.3:
							break
						w.velocity.y -= 20.0 / 60.0
						w._steer(q, 1.0 / 60.0)
						w.move_and_slide()
						k += 1
						if i % 60 == 0:
							await get_tree().physics_frame
				print("TEST worker up=", snappedf(w.global_position.y - t.position.y, 0.1), " steps=", k)
				w.queue_free()
		main.remove_structure(t)
		await get_tree().process_frame
	# Steinmauer mit Leiter (gesetzt) und Vorschau
	for i in 4:
		var wc := Vector3i(40 + i, main.h_at(40 + i, 40), 40)
		main.place_structure("stone_wall", wc, 0)
	var lc := Vector3i(41, main.h_at(41, 41), 41)
	main.place_structure("ladder", lc, 0)
	var top := 0.0
	for mi in main.structures[lc].find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (mi.global_transform * mi.get_aabb()).end.y)
	var wn = main._wall_near(Vector3i(41, main.h_at(41, 40), 40))
	print("TEST ladder top - crown=", snappedf(top - wn.position.y - main.WALL_TOP, 0.01))
	Game.unlock_blueprint("ladder")
	Game.add_item("wood", 50)
	Game.add_item("stick", 50)
	Game.hold_blueprint("ladder")
	p.set_physics_process(true)
	_cam(Vector3(43.8, lc.y + 1.9, 43.2), Vector3(43.5, lc.y + 1.0, 41.0))
	for k in 3:
		await get_tree().physics_frame
	p.set_physics_process(false)
	_cam(Vector3(45.5, lc.y + 3.0, 45), Vector3(42, lc.y + 1.3, 41))
	await _shot("d_ladder")
	Game.hold_blueprint("")
	# Rucksack
	Game.cheat_carry = false
	for id in Game.inventory.keys():
		Game.inventory[id] = 0
	Game.hotbar.fill("")
	Game.inv_order = []
	Game.add_item("wood", 41)
	Game.add_item("wand_fire", 1)
	Game.add_item("wand_arcane", 1)
	var hud = p.hud
	hud.toggle_inventory()
	await get_tree().process_frame
	var P = load("res://scripts/piles.gd")
	var i0: int = Game.inv_order.find("wood")
	P.split(i0)
	hud._refresh_inventory()
	var slots := []
	for i in Game.inv_order.size():
		if Game.inv_order[i] == "wood":
			slots.append([i, P.amount(i)])
	print("TEST split ", slots)
	await get_tree().process_frame
	for t in hud.inv_grid.get_children():
		if t.has_meta("slot") and t.get_meta("slot") == slots[1][0]:
			var mm := InputEventMouseMotion.new()
			mm.position = t.get_global_rect().get_center()
			mm.global_position = mm.position
			get_viewport().push_input(mm, true)
			print("TEST mouse ", get_viewport().get_mouse_position(), " want ", mm.position)
	hud.drop_one()
	await get_tree().create_timer(0.3).timeout
	print("TEST after Q wood=", Game.count("wood"), " pile=", P.amount(slots[1][0]), " drops=", get_tree().get_nodes_in_group("drops").size())
	Game.wear["wand_fire"] = 60.0
	for i in 300:
		Game.wand_wear["wand_fire"] = i
	Game.hotbar[2] = "wand_fire"
	Game.hotbar_changed.emit()
	var w0 := Game.count("wand_fire")
	await _shot("d_inv")
	var saved = Game.save_data() if Game.has_method("save_data") else {}
	print("TEST saved inv_n=", saved.get("inv_n"), " wand=", saved.get("wand_wear"))
	P.move(slots[1][0], slots[0][0])
	print("TEST merged ", P.amount(slots[0][0]))
	Game.wand_wear["wand_fire"] = Game.WAND_LIFE.wand_fire - 1
	for i in 20:
		Game.use_wand("wand_fire", 1)
	print("TEST wand ", w0, " -> ", Game.count("wand_fire"), " mana arcane=", Game.wand_mana("wand_arcane"))
	hud.toggle_inventory()
	# Cheat und Dash
	print("TEST carry slow=", Game.weight_mult(), " has_room=", Game.has_room("xyz"))
	load("res://scripts/pause_menu.gd").cheat_items()
	print("TEST cheat mult=", Game.weight_mult(), " weight=", Game.carried_weight(), " room=", Game.has_room("xyz"))
	Game.tree["move_1_0"] = true
	p.set_physics_process(true)
	p.global_position = Vector3(45, main.ground_y(45, 46) + 0.2, 46)
	p.stamina = 100.0
	await get_tree().create_timer(0.5).timeout
	Input.action_press("dash")
	await get_tree().create_timer(0.1).timeout
	Input.action_release("dash")
	print("TEST dash_cd=", p.dash_cd)
	await _shot("d_dash", 0.3)
	hud.toggle_inventory()
	await _shot("d_inv2")
	print("TEST DONE")
	get_tree().quit()
