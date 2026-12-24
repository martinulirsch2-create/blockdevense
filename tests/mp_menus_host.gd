extends "res://tests/check_raid.gd"
## Mehrspieler: Der Mitspieler sieht in allen Übersichten dasselbe wie der Host (mit mp_menus_join). Texte: mt_host.txt / mt_gast.txt.


func _ready() -> void:
	get_tree().create_timer(190.0).timeout.connect(get_tree().quit)
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.hour = 8.0
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(4.0).timeout
	m.pause_menu._unlock_all()
	m.hour = 10.0
	m.day_count = 9
	var b := {}
	for q in [["hut", -14, 6], ["house", 16, -8], ["storage", 10, 8], ["food_storage", -10, -8], ["ammo_depot", 4, 14], ["sawmill", 20, 8], ["farmhouse", 24, -20], ["altar", -18, 16]]:
		b[q[0]] = put(q[0], q[1], q[2])
	for q in [["wood", 120], ["stone", 80], ["plank", 40]]:
		b.storage.inv.add(q[0], q[1])
	b.food_storage.inv.add("bread", 30)
	b.ammo_depot.inv.add("arrow", 90)
	b.farmhouse.set_meta("herd", {"chicken": 6, "sheep": 2, "feed": 14.0, "egg": 4, "wool": 2})
	for q in [["Arne", "wood"], ["Bert", "farm"], ["Clara", ""], ["Doro", "warrior"]]:
		m.spawn_worker(q[0], {}, true).set_job(q[1], true)
	m.count_yield({"wood": 26, "stone": 9})
	m._day_report()
	m.count_yield({"wood": 12, "stone": 6})
	m.raid.show_plan(m.raid.plan(9))
	m.net_send("wplan", [m.raid.shown])
	await get_tree().create_timer(12.0).timeout
	await preload("res://tests/menu_text.gd").dump(m, "host")
	await get_tree().create_timer(25.0).timeout
	print("TEST DONE")
	get_tree().quit()
