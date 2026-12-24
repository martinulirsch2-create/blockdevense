extends "res://tests/check_raid.gd"
## Jedes Menü im gefüllten Dorf: s_mn_<name>.jpg. MENUS="a,b" nur diese.
var hud
var want := []


func snap(n: String, open: Callable) -> void:
	if not want.is_empty() and not n in want:
		return
	hud.close_menus()
	open.call()
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_mn_%s.jpg" % n, 0.93)
	print("TEST Bild ", n)


func _ready() -> void:
	Game.set_language("de", false)
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.pause_menu._unlock_all()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 11.0
	m.day_count = 9
	m.player.hp = 1e6
	want = Array(OS.get_environment("MENUS").split(",", false))
	hud = m.player.hud
	Game.add_money(640)
	for q in [["wood", 34], ["stone", 18], ["plank", 12], ["iron", 5], ["bread", 6], ["arrow", 40], ["hide", 3], ["coal", 7], ["wheat", 9]]:
		Game.add_item(q[0], q[1])
	var b := {}
	for q in [["hut", -14, 6], ["house", 16, -8], ["storage", 10, 8], ["food_storage", -10, -8], ["ammo_depot", 4, 14], ["sawmill", 20, 8], ["stonemason", -22, -4], ["farmhouse", 24, -20], ["workbench", 6, -12], ["forge", -4, 14], ["oven", -8, 14], ["research_table", 0, -16], ["altar", -18, 16], ["market_post", 30, 4], ["watchtower", -26, 8], ["ballista", 28, 18], ["windmill", -34, 10]]:
		b[q[0]] = put(q[0], q[1], q[2])
	for q in [["wood", 120], ["stone", 80], ["plank", 40], ["stone_brick", 25], ["iron", 14], ["coal", 22], ["hide", 9]]:
		b.storage.inv.add(q[0], q[1])
	for q in [["bread", 30], ["wheat", 44], ["egg", 8], ["cooked_meat", 12]]:
		b.food_storage.inv.add(q[0], q[1])
	b.ammo_depot.inv.add("arrow", 90)
	b.farmhouse.set_meta("herd", {"chicken": 6, "sheep": 2, "feed": 14.0, "egg": 4, "wool": 2})
	for j in ["wood", "stone", "farm", "hunt", "cook", "ballista", "warrior", "saw", "mason", "craft", ""]:
		var w = m.spawn_worker({"wood": "Arne", "stone": "Bert", "farm": "Clara", "hunt": "Doro", "cook": "Emil", "ballista": "Falk", "warrior": "Greta", "saw": "Hanno", "mason": "Ida", "craft": "Jost", "": "Karla"}[j], {}, true)
		w.set_job(j, true)
	m.yield_days = [[5, {"wood": 22, "stone": 12, "wheat": 8}], [6, {"wood": 30, "stone": 15, "wheat": 12, "plank": 9, "egg": 3}], [7, {"wood": 26, "stone": 9, "wheat": 10, "plank": 14, "hide": 2}], [8, {"wood": 34, "stone": 21, "wheat": 15, "plank": 18, "egg": 5, "iron": 4}]]
	m.day_yield = {"wood": 12, "stone": 6, "plank": 5}
	m.diplo.unlock()
	m.raid.show_plan(m.raid.plan(9))
	await get_tree().create_timer(6.0).timeout
	var ws := get_tree().get_nodes_in_group("workers")
	await snap("inventar", hud.toggle_inventory)
	await snap("bau", hud.toggle_build_menu)
	await snap("werkbank", hud.open_workbench)
	await snap("ofen", hud.open_oven)
	await snap("schmiede", hud.open_forge)
	await snap("arbeiter", hud.toggle_workers)
	await snap("arbeiter1", func(): hud.open_worker(ws[0]))
	await snap("produktion", hud.toggle_production)
	await snap("dorf", func(): hud._toggle_village(2))
	await snap("karte", hud.toggle_map)
	await snap("lager", func(): hud.open_store(b.storage))
	await snap("nahrung", func(): hud.open_store(b.food_storage))
	await snap("munition", func(): hud.open_store(b.ammo_depot))
	await snap("saege", func(): hud.open_building(b.sawmill))
	await snap("haus", func(): hud.open_building(b.house))
	await snap("hof", func(): hud.open_building(b.farmhouse))
	await snap("forschung", func(): hud.open_research(null))
	await snap("altar", func(): hud.open_altar(b.altar))
	await snap("diplomatie", hud.toggle_diplomacy)
	await snap("steuer", func(): hud.open_tax(m.tax))
	await snap("buch", hud.toggle_book)
	await snap("talente", hud._open_tree)
	var x := 26
	for q in [["worker_stall", "laden"], ["resource_stall", "handel"], ["arms_stall", "waffen"]]:   # die drei Händler am Markt
		var s2: Node3D = b.hut.get_script().new()   # nur als Ort: ein Händler braucht Art und Platz
		s2.id = q[0]
		s2.position = Vector3(x, m.h_at(x, 4), 4)
		x += 6
		var file: String = {"laden": "merchant.gd", "handel": "trader.gd", "waffen": "arms_trader.gd"}[q[1]]
		m._trader_arrives(s2, true)
		await get_tree().create_timer(0.5).timeout
		for t in m.get_children():
			if t.get_script() and t.get_script().resource_path.get_file() == file:
				await snap(q[1], func(): hud.open_shop(t) if q[1] == "laden" else hud.open_trade(t))
	print("TEST DONE")
	get_tree().quit()
