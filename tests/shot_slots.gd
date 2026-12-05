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
	p.hud.toggle_inventory()
	await get_tree().create_timer(0.4).timeout
	_shot("inventory_gear")
	Game.unequip_player("head")
	print("TEST unequip head -> ", Game.player_gear.head, " helmet back=", Game.count("iron_helmet"))
	p.hud.toggle_inventory()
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
