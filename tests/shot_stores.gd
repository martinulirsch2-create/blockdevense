extends Node
## Bildschirmfotos: feste Lagerplätze, Werkstofflager (Stufen, Füllstand, Truhen-Fenster),
## Munitionslager mit Kiste am Geschütz, Schütze füllt nach, Händler-Kacheln,
## Arbeiter am Lagerfeuer (nicht headless). SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.7).timeout
	var before := {}
	for id in main.plot_markers:
		before[id] = main.plot_markers[id].visible
	main.pause_menu._unlock_all()
	await get_tree().create_timer(0.7).timeout
	var after := {}
	for id in main.plot_markers:
		after[id] = main.plot_markers[id].visible
	print("TEST markers before_unlock=", before, " after_unlock=", after)
	var p = main.player
	# 1) Lager von oben: feste Plätze am Boden
	p.global_position = Vector3(0.5, main.CAMP_H + 9.0, 9.0)
	p.look_at(Vector3(0, main.CAMP_H, 0))
	await _shot("plots_empty", 0.6)
	var sc: Vector3i = main.plot_cell("storage")
	print("TEST plot storage_ok=", main.can_place("storage", sc, Vector3.ZERO), " elsewhere=", main.can_place("storage", sc + Vector3i(4, 0, 0), Vector3.ZERO),
		" ammo_box_free=", main.can_place("ammo_box", Vector3i(20, main.h_at(20, 20), 20), Vector3.ZERO))
	main.place_structure("storage", sc, 0)
	main.place_structure("ammo_depot", main.plot_cell("ammo_depot"), 0)
	main.place_structure("workbench", main.plot_cell("workbench"), 0)
	var store = main.structures[sc]
	await get_tree().create_timer(0.7).timeout
	print("TEST marker_after_build storage=", main.plot_markers["storage"].visible, " workbench=", main.plot_markers["workbench"].visible)
	print("TEST storage built=", main.plot_built("storage"), " again_ok=", main.can_place("storage", sc, Vector3.ZERO), " slots=", store.inv.size())
	# 2) Füllstand: leer, halb, voll – und Ausbaustufen
	var look := func():
		var c: Vector3 = main.structure_center("storage", sc)
		p.global_position = c + Vector3(-2.6, 2.2, 3.2)
		p.look_at(c + Vector3.UP * 0.4)
	look.call()
	await _shot("storage_l1_empty")
	store.inv.add("wood", 150)
	store.inv.add("stone", 120)
	await _shot("storage_l1_half")
	print("TEST upgrade2='", main.upgrade_storage(store), "' upgrade3='", main.upgrade_storage(store), "' level=", store.level, " slots=", store.inv.size())
	store.inv.add("iron", 200)
	store.inv.add("wheat", 300)
	store.inv.add("stone", 400)
	await _shot("storage_l3_full")
	print("TEST fill=", store.inv.fill(), " room_wood=", store.inv.room("wood"))
	# 3) Truhen-Fenster
	store.interact(p)
	await _shot("storage_ui", 0.5)
	var w0: int = Game.count("wood")
	store.inv.take_slot(0)
	p.hud.close_menus()
	# 4) Munitionslager, Geschütz außerhalb der Schutzzone, Kiste daneben
	var depot = main.structures[main.plot_cell("ammo_depot")]
	print("TEST depot_add_wood_left=", depot.inv.add("wood", 5), " arrows_left=", depot.inv.add("arrow", 200))
	var gc := Vector3i(9, main.h_at(9, 2), 2)
	main.place_structure("ballista", gc, 0)
	var gun = main.structures[gc]
	var bc := Vector3i(10, main.h_at(10, 2), 2)
	print("TEST box_can_place=", main.can_place("ammo_box", bc, Vector3.ZERO))
	main.place_structure("ammo_box", bc, 0)
	var box = main.structures[bc]
	print("TEST box_linked=", gun.ammo_box == box)
	var w = main.spawn_worker("Kurt", {"accuracy": 8, "speed": 8, "wood": 2, "stone": 2, "farm": 2})
	w.set_job("ballista", true)
	var filled := false
	for i in 90:
		await get_tree().create_timer(0.5).timeout
		if box.inv.count("arrow") > 0:
			filled = true
			break
	print("TEST box_filled=", filled, " box_arrows=", box.inv.count("arrow"), " depot_arrows=", depot.inv.count("arrow"), " activity=", w.activity())
	var game_arrows: int = Game.count("arrow")
	gun.cd = 0.0
	gun.fire(Vector3(1, 0, 0))
	print("TEST fire_from_box box=", box.inv.count("arrow"), " player_arrows_same=", Game.count("arrow") == game_arrows)
	p.global_position = Vector3(gc) + Vector3(-1.5, 2.0, 3.5)
	p.look_at(Vector3(bc) + Vector3(0.5, 0.3, 0.5))
	await _shot("ammo_box", 0.5)
	var dc: Vector3 = main.structure_center("ammo_depot", main.plot_cell("ammo_depot"))
	p.global_position = dc + Vector3(2.5, 2.0, 2.8)
	p.look_at(dc + Vector3.UP * 0.5)
	await _shot("ammo_depot", 0.3)
	# 5) Arbeiter am Lagerfeuer: jeder auf seinem Platz
	for i in 8:
		main.spawn_worker("Warter%d" % i, {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5})
	await get_tree().create_timer(4.0).timeout
	var min_d := 99.0
	var idle := get_tree().get_nodes_in_group("workers").filter(func(x): return x.job == "")
	for a in idle:
		for b in idle:
			if a != b:
				min_d = minf(min_d, Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length())
	print("TEST idle_workers=", idle.size(), " min_dist=", min_d)
	p.global_position = Vector3(0.5, main.CAMP_H + 3.0, 8.5)
	p.look_at(Vector3(0, main.CAMP_H + 0.5, 0))
	await _shot("campfire_idle", 0.3)
	# 6) Händler: 6 Kacheln
	main._spawn_merchant()
	await get_tree().process_frame
	var hm: Node = main.get_node("Haendler")
	hm.hud = p.hud
	p.hud.open_shop(hm)
	await _shot("shop_tiles", 0.5)
	var names0: Array = hm.offers.map(func(o): return o.name)
	hm.restock_t = 0.01
	await get_tree().create_timer(0.2).timeout
	var names1: Array = hm.offers.map(func(o): return o.name)
	print("TEST restock: ", "OK" if names0 != names1 and names1.size() == 6 else "FAIL", " ", names0, " -> ", names1)
	await _shot("shop_restocked", 0.3)
	p.hud.close_menus()
	p.global_position = Vector3(0.5, main.CAMP_H + 2.5, 7.5)
	p.look_at(Vector3(-4.6, main.CAMP_H + 1.0, 2.2))
	await _shot("merchant_pos", 0.4)
	print("SHOT done")
	get_tree().quit()
