extends Node
## Bildschirmfotos: Alles-Knopf, Werkbank-Menü, Baumenü, Arbeiter-Ausrüstung,
## Bauer am Teich und Karte mit Teichen (nicht headless). SHOT_DIR = Zielordner.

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
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.pause_menu._unlock_all()
	print("TEST cheat wood=", Game.count("wood"), " copper=", Game.count("copper_ore"), " arrows=", Game.count("arrow"), " gold=", Game.money)
	var p = main.player
	# Werkbank bauen und mit E öffnen
	var bc: Vector3i = main.plot_cell("workbench")
	main.place_structure("workbench", bc, 0)
	var bench = main.structures[bc]
	print("TEST bench_prompt='", bench.get_prompt(), "'")
	bench.interact(p)
	await _shot("bench_menu", 0.5)
	var hud = p.hud
	var bench_items := []
	for id in Game.blueprints:
		if hud._in_menu(Game.BLUEPRINTS[id]):
			bench_items.append(id)
	print("TEST bench_mode=", hud.bench_mode, " bench_has_copper_armor=", "copper_armor" in bench_items, " bench_has_palisade=", "palisade" in bench_items)
	hud.build_cat = "Rüstung"
	hud._refresh_build()
	await _shot("bench_armor", 0.3)
	print("TEST craft copper_armor='", Game.craft("copper_armor", true), "' have=", Game.count("copper_armor"))
	hud.toggle_build_menu()
	var menu_items := []
	for id in Game.blueprints:
		if hud._in_menu(Game.BLUEPRINTS[id]):
			menu_items.append(id)
	print("TEST build_mode bench=", hud.bench_mode, " has_pickaxe=", "pickaxe" in menu_items, " has_palisade=", "palisade" in menu_items)
	await _shot("build_menu", 0.3)
	hud.close_menus()
	# Felder: am Lager nicht, am Teich schon
	var l: Dictionary = main.lakes[0]
	print("TEST till_camp=", main.can_till(4, 4), " lake0=", l.center, " r=", l.r)
	# Arbeiter mit Ausrüstung
	var w = main.spawn_worker("Otto", {"accuracy": 5, "speed": 6, "wood": 2, "stone": 2, "farm": 9})
	w.set_job("farm", true)
	print("TEST gear tool=", w.cycle_gear("tool"), " weapon=", w.cycle_gear("weapon"), " chest=", w.cycle_gear("chest"), " hoes_left=", Game.count("hoe"))
	print("TEST equip helmet=", w.equip("iron_helmet"), " legs=", w.equip("copper_legs"), " boots=", w.equip("iron_boots"), " armor=", w.armor_value())
	print("TEST farmer_no_seeds can_sow=", w._can_sow())
	w.bag.add("seed_wheat", 10)
	main.reveal(floori(l.center.x), floori(l.center.y), 20)
	w.set_area({"lake": 0})
	var land := Vector2(l.center) + Vector2(l.r + 2.0, 0).rotated(0.7)
	w.global_position = Vector3(land.x, main.h_at(floori(land.x), floori(land.y)) + 0.5, land.y)
	var before: int = main.farmland.size()
	await get_tree().create_timer(14.0).timeout
	var near := 0
	for c in main.farmland:
		if main.near_water(c.x, c.y) == 0:
			near += 1
	print("TEST farmer fields_new=", main.farmland.size() - before, " at_lake0=", near, " activity=", w.activity())
	# Blick auf den Bauern mit Rüstung und Schwert
	var wp: Vector3 = w.global_position
	p.global_position = wp + Vector3(2.2, 0.6, 2.2)
	p.look_at(wp + Vector3.UP * 1.0)
	await _shot("farmer_gear", 0.5)
	# Rüstung wirkt
	var hp0: float = w.hp
	w.take_damage(10.0)
	print("TEST armor dmg=", hp0 - w.hp)
	# Karte mit Teichen
	p.hud.map_sel = w
	p.hud.toggle_map()
	await _shot("map_ponds", 0.6)
	p.hud.close_menus()
	p.hud.toggle_workers()
	await _shot("workers_gear", 0.5)
	print("SHOT done")
	get_tree().quit()
