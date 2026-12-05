extends Node
## Bildschirmfotos und Prüfungen: Trollhäuptling (Boss-Balken), Rammbock, Wachturm-Glocke,
## Regen und Sturm, "Alles einlagern", Sortieren, Speichern und Laden (nicht headless).
## SHOT_DIR = Zielordner. Speichert in eine eigene Testdatei, nicht in den echten Spielstand.

var dir := ""


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	Game.save_path = "user://test_save.dat"
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.5).timeout
	main.pause_menu._unlock_all()
	await get_tree().create_timer(0.3).timeout
	var p = main.player
	var hud = p.hud

	# 1) Wachturm und Glocke um 22 Uhr
	var tc := Vector3i(8, main.h_at(8, 9), 9)
	main.place_structure("watchtower", tc, 0)
	main.hour = 21.99
	main._advance_time(1.0)
	print("TEST bell wave_dir=", Game.wave_dir, " angle=", snappedf(main.next_wave_angle, 0.01))
	p.global_position = Vector3(8.5, main.h_at(8, 13) + 0.2, 13.5)
	p.look_at(Vector3(8.5, tc.y + 2.0, 9.5))
	await _shot("watchtower_bell", 0.5)
	var ang: float = main.next_wave_angle
	main.hour = 23.999
	main._advance_time(1.0)
	await get_tree().process_frame
	print("TEST wave_dir_after=", Game.wave_dir, " same_angle_used=", main.next_wave_angle < 0.0, " wave=", main.wave)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()

	# 2) Rammbock geht auf die Palisade los, Boss mit Balken
	main.hour = 12.0
	var wc := Vector3i(-14, main.h_at(-14, 16), 16)
	main.place_structure("palisade", wc, 0)
	var pal = main.structures[wc]
	var hp0: float = pal.hp
	var ram: Node = main._spawn_enemy("ram", Vector3(-14.5, main.h_at(-14, 22) + 0.5, 22.5))
	var chief: Node = main._spawn_enemy("chief", Vector3(-8.5, main.h_at(-8, 24) + 0.5, 24.5))
	await get_tree().process_frame
	print("TEST ram target=", ram._pick_target().get("id") if ram._pick_target() else null, " boss_group=", chief.is_in_group("bosses"))
	p.global_position = Vector3(-11.5, main.h_at(-11, 10) + 0.2, 10.5)
	p.look_at(Vector3(-12, main.h_at(-12, 20) + 1.0, 20))
	await _shot("ram_and_boss", 4.0)
	print("TEST palisade hp ", hp0, " -> ", pal.hp if is_instance_valid(pal) else -1.0)
	chief.take_damage(600.0)
	await _shot("boss_bar", 0.3)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()

	# 3) Regen: Fass füllt sich, Pflanzen wachsen schneller; Sturm dunkel
	main.place_structure("water_barrel", Vector3i(6, main.h_at(6, 12), 12), 0)
	var barrel = main.structures[Vector3i(6, main.h_at(6, 12), 12)]
	barrel.set_barrel(0)
	main.set_weather("rain")
	main.weather_t = 9999.0
	main.weather_k = 1.0
	await get_tree().create_timer(0.5).timeout
	print("TEST rain growth=", Game.growth_mult, " barrel=", barrel.get_meta("water"), " particles=", main.rain.emitting)
	p.global_position = Vector3(3.5, main.CAMP_H + 0.2, 16.5)
	p.look_at(Vector3(0, main.CAMP_H + 1.0, 0))
	await _shot("rain", 0.8)
	main.set_weather("storm")
	main.weather_storm_k = 1.0
	main.flash_t = 0.0
	await _shot("storm", 0.1)
	main.set_weather("clear")
	main.weather_k = 0.0
	main.weather_storm_k = 0.0

	# 4) Alles einlagern und Sortieren
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var st = main.structures[main.plot_cell("storage")]
	var wood0: int = Game.count("wood")
	var axe0: int = Game.count("axe")
	hud.open_store(st)
	await get_tree().process_frame
	for b in hud.store_box.find_children("*", "Button", true, false):
		if b.text == "Alles einlagern":
			b.pressed.emit()
			break
	print("TEST store_all wood ", wood0, " -> ", Game.count("wood"), " in_store=", st.inv.count("wood"), " axe_kept=", Game.count("axe") == axe0)
	await _shot("store_all", 0.4)
	hud.close_menus()
	Game.add_item("cooked_fish", 3)
	Game.add_item("seed_carrot", 2)
	Game.add_item("wood", 5)
	Game.sort_inventory()
	print("TEST sorted first=", Game.inventory.keys().slice(0, 4), " groups_ok=", _groups_sorted())

	# 4b) Jagd, Schmelzen, Brunnen, Fellkleidung
	var animals := get_tree().get_nodes_in_group("animals")
	var deer = null
	for a in animals:
		if a.kind == "deer":
			deer = a
			break
	var meat0: int = Game.count("meat")
	var hide0: int = Game.count("hide")
	if deer:
		p.global_position = deer.global_position + Vector3(0, 1.5, 6)
		p.look_at(deer.global_position + Vector3.UP)
		await _shot("deer", 0.2)
		deer.take_damage(100.0)
	print("TEST hunt animals=", animals.size(), " deer=", deer != null, " meat +", Game.count("meat") - meat0, " hide +", Game.count("hide") - hide0)
	var bars0: int = Game.count("copper_bar")
	print("TEST smelt no_oven='", Game.craft("copper_bar", true, false), "' with_oven='", Game.craft("copper_bar", true, true), "' bars +", Game.count("copper_bar") - bars0)
	print("TEST fur_vest='", Game.craft("fur_vest", true), "' have=", Game.count("fur_vest") > 0, " gear_chest=", "fur_vest" in Game.GEAR.chest)
	var wc2: Vector3i = Vector3i(-6, main.h_at(-6, 12), 12)
	main.place_structure("well", wc2, 0)
	Game.thirst = 30.0
	p.attack_cd = 0.0
	main.structures[wc2].interact(p)
	print("TEST well thirst=", Game.thirst)

	# 4c) Hungriger Arbeiter holt sich Essen aus dem Lebensmittellager
	main.place_structure("food_storage", main.plot_cell("food_storage"), 2)
	var fs = main.structures[main.plot_cell("food_storage")]
	fs.inv.add("cooked_meat", 5)
	var eater = main.spawn_worker("Hungrig", {"wood": 5}, true)
	eater.set_job("cook", true)
	eater.hunger = 10.0
	var slow: float = eater.hunger_mult()
	for i in 40:
		await get_tree().create_timer(0.5).timeout
		if eater.hunger > 50.0:
			break
	print("TEST worker_eat hunger=", int(eater.hunger), " slow_mult=", slow, " now_mult=", eater.hunger_mult(), " store_meat=", fs.inv.count("cooked_meat"))
	eater.queue_free()

	# 5) Speichern und Laden
	Game.add_money(1234)
	var w = main.spawn_worker("Testa", {"wood": 7}, true)
	w.set_job("cook", true)
	w.hunger = 42.0
	st.inv.add("stone", 17)
	main.dig(20, -20)
	main.hour = 15.5
	var money0: int = Game.money
	var pos0: Vector3 = p.global_position
	var n_struct := 0
	for s in main.get_children():
		if s.is_in_group("structures"):
			n_struct += 1
	var h_dug: int = main.h_at(20, -20)
	var heights0: PackedInt32Array = main.heights.duplicate()
	var trees0: int = get_tree().get_nodes_in_group("harvest_wood").size()
	print("TEST save ok=", main.save_game(), " seed=", main.world_seed)
	var seed0: int = main.world_seed
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Game.reset()
	Game.load_pending = true
	var m2: Node3D = load("res://main.tscn").instantiate()
	add_child(m2)
	await get_tree().process_frame
	m2.trickle_timer = 9999.0
	var n2 := 0
	for s in m2.get_children():
		if s.is_in_group("structures"):
			n2 += 1
	var w2 = null
	for x in get_tree().get_nodes_in_group("workers"):
		if x.worker_name == "Testa":
			w2 = x
	var st2 = m2.structures.get(m2.plot_cell("storage"))
	print("TEST load seed_same=", m2.world_seed == seed0, " money=", Game.money == money0, " hour=", snappedf(m2.hour, 0.1),
		" structs ", n_struct, "->", n2, " dug_h=", m2.h_at(20, -20) == h_dug,
		" worker=", [w2.job, w2.stats.wood, snappedf(w2.hunger, 0.1)] if w2 else null,
		" store_stone=", st2.inv.count("stone") if st2 else -1, " player_near=", m2.player.global_position.distance_to(pos0) < 1.0, " py ", snappedf(pos0.y, 0.1), "->", snappedf(m2.player.global_position.y, 0.1), " same_terrain=", m2.heights == heights0,
		" trees ", trees0, "->", get_tree().get_nodes_in_group("harvest_wood").size())
	await _shot("after_load", 1.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.save_path))
	print("TEST DONE")
	get_tree().quit()


func _groups_sorted() -> bool:
	var last := -1
	for id in Game.inventory:
		if Game.inventory[id] <= 0:
			continue
		var g: int = Game._sort_group(id)
		if g < last:
			return false
		last = g
	return true
