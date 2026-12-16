extends Node
## Kein Gelehrter, Minenarbeiter, Bauer erntet/sät sichtbar (behält nur 4 Samen), Produktion (H), Tastenliste,
## Handel mit Symbolen, Essen bei 30 %, Werkstatt-Takt 30 s, Karawane handelt nur am Rastplatz.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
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
	main.spawn_scholar()
	print("TEST scholar=", main.has_node("Camp/Gelehrter"), " miner=", preload("res://scripts/worker.gd").JOB_NAMES.stone, " cycle=", preload("res://scripts/worker.gd").CYCLE_S)
	# Spieler legt einen Acker an und sät Weizen; er wird reif
	var lc: Vector2i = main.next_plot_cell(maxi(0, main.nearest_explored_lake(Vector3.ZERO)))
	var spot := Vector3(lc.x + 0.5, main.h_at(lc.x, lc.y), lc.y + 0.5)
	print("TEST cell=", lc)
	main.place_structure("food_storage", Vector3i(lc.x + 4, main.anchor_height("food_storage", Vector3i(lc.x + 4, 0, lc.y + 4)), lc.y + 4), 0)
	main.till(spot)
	main.plant_crop("potato", spot)
	var cell := Vector2i(floori(spot.x), floori(spot.z))
	var crop = main.planted[cell]
	crop._regrow()
	var farmer = main.spawn_worker("Gunda", {"accuracy": 3, "speed": 9, "wood": 3, "stone": 3, "farm": 10})
	await get_tree().process_frame
	farmer.job = "farm"
	farmer.gear.tool = "hoe"
	farmer.bag.add("seed_wheat", 12)   # gehortete Samen aus altem Spielstand
	farmer.hunger = 90.0
	farmer.thirst = 90.0
	farmer.global_position = spot + Vector3(2, 0.5, 0)
	farmer.target = null
	var seen := []
	for i in 60:
		await get_tree().create_timer(0.25).timeout
		var t = farmer.target
		var what: String = "-" if t == null or not is_instance_valid(t) else ("crop" if t.is_in_group("crops") else ("field" if t.is_in_group("farmland") else "other"))
		if seen.is_empty() or seen[-1] != what:
			seen.append(what)
		if main.planted.has(cell) and main.planted[cell] != crop and is_instance_valid(main.planted[cell]):
			break
	print("TEST idle=", farmer.idle_reason(), " act=", farmer.activity(), " ripe=", crop.ripe if is_instance_valid(crop) else "gone", " d=", farmer.global_position.distance_to(spot))
	var now = main.planted.get(cell)
	print("TEST farmer targets=", seen, " replanted=", now != null and now != crop, " kind=", now.item if now else "-", " bag_potato_seed=", farmer.bag.count("seed_potato"))
	p.global_position = spot + Vector3(0, 2.5, 4.5)
	p.look_at(spot)
	await get_tree().create_timer(0.4).timeout
	_shot("farm16")
	farmer._deliver()
	print("TEST seeds_kept wheat=", farmer.bag.count("seed_wheat"), " (max 4)")
	# Hunger: holt ab 30 %, Zufriedenheit erst unter 20 % gedrückt
	farmer.hunger = 25.0
	print("TEST mood food@25=", farmer.mood_parts()["Essen"], " food@10=", (func(): farmer.hunger = 10.0; return farmer.mood_parts()["Essen"]).call(), " FED_AT=", farmer.FED_AT)
	# Produktion (H)
	main.count_yield({"wood": 12, "potato": 3})
	main.day_count += 1
	main._day_report()
	main.count_yield({"stone": 5})
	p.hud.toggle_production()
	await get_tree().create_timer(0.4).timeout
	_shot("prod16")
	p.hud.close_menus()
	# Inventar mit Tastenliste
	p.hud.toggle_inventory()
	await get_tree().create_timer(0.3).timeout
	p.hud._toggle_keys()
	await get_tree().create_timer(0.3).timeout
	_shot("keys16")
	p.hud.close_menus()
	# Karawane: Handel mit Symbolen
	var car = preload("res://scripts/caravan.gd").new()
	car.setup({"kind": "south", "road": "desert"})
	Game.add_item("silver_ore", 14)
	Game.add_item("hide", 3)
	Game.add_item("wood", 40)
	p.hud.open_trade(car)
	await get_tree().create_timer(0.4).timeout
	_shot("trade16")
	p.hud.close_menus()
	print("TEST DONE")
	get_tree().quit()
