extends Node
## Sichtbarer Test: Rüstungsplätze des Spielers, Arbeiter-Plätze je Beruf, Rechtsklick dreht,
## Mauer ziehen (zwei Klicks), Geschütz schießt nur aus der Munitionskiste.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	# Rüstung anlegen
	for id in ["iron_helmet", "armor", "iron_legs", "iron_boots", "stone"]:
		Game.add_item(id, 200 if id == "stone" else 1)
	for id in ["iron_helmet", "armor", "iron_legs", "iron_boots"]:
		Game.equip_player(id)
	print("TEST player gear ", Game.player_gear, " armor=", snappedf(Game.player_armor(), 0.01), " helmet left=", Game.count("iron_helmet"))
	var hp0: float = p.hp
	p.take_damage(10.0)
	print("TEST damage 10 -> ", snappedf(hp0 - p.hp, 0.01))
	p.hp = hp0
	Game.add_item("bow", 1)
	Game.add_item("wood", 40)
	Game.set_hotbar_slot(1, "bow")
	p.hud.toggle_inventory()
	await get_tree().create_timer(0.4).timeout
	var listed := false   # liegt etwas aus der Hotbar zusätzlich im Raster?
	for tile in p.hud.inv_grid.get_children():
		if tile.tooltip_text == Game.item_name("bow"):
			listed = true
	print("TEST inventory hotbar_inside=", p.hud.inv_panel.is_ancestor_of(p.hud.hotbar_box), " bow_twice=", listed)
	_shot("inventory_gear")
	Game.unequip_player("head")
	print("TEST unequip head -> ", Game.player_gear.head, " helmet back=", Game.count("iron_helmet"))
	p.hud.toggle_inventory()
	print("TEST inventory closed hotbar_back=", p.hud.hotbar_box.get_parent() == p.hud, " visible=", p.hud.hotbar_box.is_visible_in_tree())
	# Baumenü: Klick legt den Bauplan nicht mehr in die Hotbar
	var hb0: Array = Game.hotbar.duplicate()
	p.hud.toggle_build_menu()
	await get_tree().create_timer(0.3).timeout
	var tiles: Array = p.hud.build_list.find_children("*", "Button", true, false)
	for b in tiles:
		if b.get_signal_connection_list("pressed").size() > 0 and b.tooltip_text.begins_with(Game.BLUEPRINTS.wood_block.name):
			b.pressed.emit()
	print("TEST build click hotbar_same=", Game.hotbar == hb0, " hint='", p.hud.build_hint.text, "'")
	p.hud.close_menus()
	# Bogenturm: der Spieler schießt mit dem eigenen Bogen und eigenen Pfeilen, nicht mit der Turmmunition
	Game.add_item("arrow", 10)
	Game.select_slot(0)
	var ac := Vector3i(8, main.h_at(8, -8), -8)
	main.place_structure("archer_tower", ac, 0)
	var at = main.structures[ac]
	p.man(at)
	await get_tree().create_timer(0.2).timeout
	var arrows0 := Game.count("arrow")
	p.stamina = 100.0
	p.attack_cd = 0.0
	p._start_draw()
	p.draw_t = 5.0
	p._release_bow()
	print("TEST bow_tower manned=", p.on_bow_tower(), " bow_selected=", Game.selected_item() == "bow", " bow_visible=", p.bow.visible, " own_arrows_used=", arrows0 - Game.count("arrow"), " at_top=", p.global_position.y > ac.y + 2.0)
	p.cam.rotation.x = -0.2
	await get_tree().create_timer(0.3).timeout
	_shot("bow_tower")
	p.unman()
	# Arbeiter: nur passende Plätze
	var w = main.spawn_worker("Test", {}, true)
	for j in ["fish", "warrior", "cook", "wood"]:
		w.set_job(j, true)
		print("TEST slots ", j, " ", w.gear_slots())
	w.set_job("cook", true)
	Game.add_item("sword", 1)
	print("TEST cook can_equip sword=", w.can_equip("sword"))
	# Rechtsklick dreht, Mauer ziehen
	p.set_physics_process(false)
	Game.unlock_blueprint("stone_wall")
	Game.set_hotbar_slot(0, "stone_wall")
	Game.select_slot(0)
	await get_tree().process_frame
	var ev := InputEventAction.new()
	ev.action = "demolish"
	ev.pressed = true
	var r0: int = p.build_rot
	p._unhandled_input(ev)
	print("TEST right click rot ", r0, " -> ", p.build_rot)
	var start := Vector3i(8, main.h_at(8, 14), 14)
	p.global_position = Vector3(start) + Vector3(3, 2, 8)
	p.ghost.visible = true
	p.ghost_cell = start
	p._place_line()
	p.ghost_cell = Vector3i(start.x + 7, start.y, start.z + 2)
	p._update_line_ghosts()
	p.cam.global_position = Vector3(start) + Vector3(3.5, 5, 9)
	p.cam.look_at(Vector3(start) + Vector3(3.5, 0, 0))
	await get_tree().create_timer(0.3).timeout
	_shot("wall_line_preview")
	var stone0: int = Game.count("stone")
	p._place_line()
	var n := 0
	for i in 8:
		var c := Vector3i(start.x + i, main.h_at(start.x + i, start.z) + (start.y - main.h_at(start.x, start.z)), start.z)
		if main.structures.has(c) and main.structures[c].id == "stone_wall":
			n += 1
	print("TEST wall line placed=", n, " stone used=", stone0 - Game.count("stone"), " active=", p.line_active)
	await get_tree().create_timer(0.3).timeout
	_shot("wall_line_built")
	# Palisadenreihe: Rechtsklick beim Ziehen wechselt die Innenseite (Querlatten)
	Game.unlock_blueprint("palisade")
	Game.add_item("wood", 100)
	Game.set_hotbar_slot(0, "palisade")
	Game.select_slot(0)
	await get_tree().process_frame
	p.build_rot = 0
	var ps := Vector3i(8, main.h_at(8, 22), 22)
	p.global_position = Vector3(ps) + Vector3(3, 2, 6)
	p.ghost.visible = true
	p.ghost_cell = ps
	p._place_line()
	p.ghost_cell = Vector3i(ps.x + 4, ps.y, ps.z)
	p._unhandled_input(ev)   # Rechtsklick während des Ziehens
	var flipped: bool = p.line_flip
	var still: bool = p.line_active
	p._update_line_ghosts()
	p._place_line()
	var pal = main.structures.get(ps + Vector3i(1, 0, 0))
	var slat_z := 0.0
	if pal:
		for ch in pal.get_children():
			if ch is MeshInstance3D and ch.mesh is BoxMesh:
				slat_z = ch.position.z
	print("TEST palisade line flip=", flipped, " still_drawing=", still, " inner=", pal.get_meta("inner", 0) if pal else 0, " slats_z=", snappedf(slat_z, 0.01), " save_rot=", main.save_data().structures.filter(func(e): return e.id == "palisade")[0].rot)
	p.cam.global_position = Vector3(ps) + Vector3(2.5, 3, 4)
	p.cam.look_at(Vector3(ps) + Vector3(2.5, 0.8, 0))
	await get_tree().create_timer(0.3).timeout
	_shot("palisade_flip")
	# Geschütz: nur aus der Kiste
	Game.unlock_blueprint("ballista")
	Game.add_item("arrow", 30)
	var tc := Vector3i(-6, main.h_at(-6, 10), 10)
	main.place_structure("ballista", tc, 0)
	var t = main.structures[tc]
	t.cd = 0.0
	print("TEST no box: fire=", t.fire(Vector3(0, 0.1, -1).normalized()), " arrows=", Game.count("arrow"), " prompt=", t.get_prompt())
	main.place_structure("ammo_box", tc + Vector3i(1, 0, 0), 0)
	var box = main.structures.get(tc + Vector3i(1, 0, 0))
	t.cd = 0.0
	print("TEST empty box: fire=", t.fire(Vector3(0, 0.1, -1).normalized()), " docked=", t.ammo_box == box)
	box.inv.add("arrow", 2)
	t.cd = 0.0
	print("TEST box 2: fire=", t.fire(Vector3(0, 0.1, -1).normalized()), " box left=", box.inv.count("arrow"), " player arrows=", Game.count("arrow"))
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
