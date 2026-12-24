extends Node
## Bildschirmfotos und Prüfungen: Angler, Koch, Ofen, Lebensmittellager, Fische im Teich,
## Sichtlinie der Geschütze, keine Mauer auf Mauer, Gras beim Graben, Fähigkeiten,
## Hunger/Durst, Trinken, Mülleimer, Esc-Menü (nicht headless). SHOT_DIR = Zielordner.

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
	await get_tree().create_timer(0.5).timeout
	main.pause_menu._unlock_all()
	await get_tree().create_timer(0.3).timeout
	var p = main.player
	var hud = p.hud

	# 1) Keine Mauer auf Mauer
	var wc := Vector3i(14, main.h_at(14, 14), 14)
	main.place_structure("palisade", wc, 0)
	var top := wc + Vector3i.UP * 2
	print("TEST wall_on_wall palisade=", main.can_place("palisade", top, Vector3.ZERO), " stone_wall=", main.can_place("stone_wall", top, Vector3.ZERO),
		" wood_block=", main.can_place("wood_block", top, Vector3.ZERO))

	# 2) Graben: Gras verschwindet, Erde oben
	var gcell: Vector2i = main.grass_at.keys()[0]
	for k in main.grass_at.keys():
		if Vector2(k).length() > 14 and Vector2(k).length() < 40 and main.water_level(k.x + 0.5, k.y + 0.5) == -INF and main.mine_at(k.x, k.y).is_empty() and main._ground_free(k.x, k.y, 3.0) and main.h_at(k.x, k.y) > 3:
			gcell = k
			break
	var why: String = main.dig(gcell.x, gcell.y)
	print("TEST dig why='", why, "' grass_gone=", not main.grass_at.has(gcell), " grass_flag=", main.last_dig_grass, " dug=", main.dug.has(gcell))
	main.dig(gcell.x, gcell.y)
	print("TEST dig2 grass_flag=", main.last_dig_grass)
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		main.dig(gcell.x + d.x, gcell.y + d.y)
	p.global_position = Vector3(gcell.x + 0.5, main.h_at(gcell.x, gcell.y) + 3.0, gcell.y + 4.0)
	p.look_at(Vector3(gcell.x + 0.5, main.h_at(gcell.x, gcell.y), gcell.y + 0.5))
	await _shot("dig_dirt", 0.6)

	# 3) Ofen und Lebensmittellager, Teich mit Fischen
	main.place_structure("food_storage", main.plot_cell("food_storage"), 2)
	main.place_structure("oven", main.plot_cell("oven"), 2)
	var fs = main.structures[main.plot_cell("food_storage")]
	var oven = main.structures[main.plot_cell("oven")]
	print("TEST food_storage accepts fish=", fs.inv.accepts("fish"), " wood=", fs.inv.accepts("wood"))
	var li := 0
	var best := INF
	for i in main.lakes.size():   # nächster Teich
		var d: float = Vector2(main.lakes[i].center).length()
		if d < best:
			best = d
			li = i
	var lake: Dictionary = main.lakes[li]
	main.reveal(floori(lake.center.x), floori(lake.center.y), 30)
	print("TEST fish_in_lakes=", main.fishes.size(), " lake=", li, " dist=", int(best))
	var spot: Dictionary = main.fishing_spot(li, Vector3(lake.center.x, 0, lake.center.y) + Vector3(20, 0, 0))
	print("TEST spot=", spot.get("pos"), " water=", spot.get("water"))

	# 4) Arbeiter: Holzfäller ohne Bereich, Slots je Beruf, Angler und Koch
	var wood_w = main.spawn_worker("Holzi", {})
	wood_w.set_job("wood", true)
	var fisher = main.spawn_worker("Fischer", {"fish": 10, "speed": 10})
	fisher.set_job("fish", true)
	Game.add_item("fishing_rod", 2)
	print("TEST slots wood=", wood_w.gear_slots(), " ballista=", (func(): wood_w.set_job("ballista", true); return wood_w.gear_slots()).call())
	wood_w.set_job("wood", true)
	print("TEST can_equip fisher rod=", fisher.can_equip("fishing_rod"), " sword=", fisher.can_equip("sword"), " axe=", fisher.can_equip("axe"))
	fisher.equip("fishing_rod")
	var cook = main.spawn_worker("Koch", {"cook": 10, "speed": 10})
	cook.set_job("cook", true)
	fisher.global_position = spot.pos + Vector3(0, 0.5, 2)
	fisher.idle_spot = fisher.global_position
	await get_tree().create_timer(1.0).timeout
	print("TEST wood_no_area target=", wood_w.target, " activity='", wood_w.activity(), "' cook='", cook.activity(), "'")
	Engine.time_scale = 4.0
	var tt := 0.0
	while tt < 25.0 and fs.inv.count("fish") == 0 and fs.inv.count("cooked_fish") == 0:
		await get_tree().create_timer(0.5).timeout
		tt += 0.5
		if fisher._at_work and tt > 1.0 and not has_meta("shot_fisher"):
			set_meta("shot_fisher", true)
			Engine.time_scale = 1.0
			var fp: Vector3 = fisher.global_position
			var lk: Vector3 = fisher.target.get_meta("look")
			var side := (lk - fp).cross(Vector3.UP).normalized()
			p.global_position = fp + side * 3.5 + Vector3(0, 1.0, 0) - (lk - fp).normalized() * 1.5
			p.look_at(fp.lerp(lk, 0.4) + Vector3.UP * 0.6)
			await _shot("fisher_at_lake", 0.5)
			Engine.time_scale = 4.0
	print("TEST fisher delivered fish=", fs.inv.count("fish"), " cooked=", fs.inv.count("cooked_fish"), " after=", tt, "s activity='", fisher.activity(), "'")
	# Koch: Fische ins Lager, warten bis gekocht
	fs.inv.add("fish", 4)
	fs.inv.add("wheat", 4)
	tt = 0.0
	var seen_cooking := false
	while tt < 40.0 and fs.inv.count("cooked_fish") == 0:
		await get_tree().create_timer(0.5).timeout
		tt += 0.5
		if cook._at_work and not seen_cooking:
			seen_cooking = true
			Engine.time_scale = 1.0
			p.global_position = oven.global_position + Vector3(-1.5, 1.6, 3.2)
			p.look_at(oven.global_position + Vector3(0.6, 0.6, 0))
			await _shot("cook_at_oven", 0.6)
			Engine.time_scale = 4.0
	Engine.time_scale = 1.0
	print("TEST cook cooked_fish=", fs.inv.count("cooked_fish"), " bread=", fs.inv.count("bread"), " fish_left=", fs.inv.count("fish"), " seen_cooking=", seen_cooking, " after=", tt, "s")

	# 5) Geschütz: Sichtlinie und Stand des Schützen
	var bc := Vector3i(-16, 0, 16)
	bc.y = main.h_at(bc.x, bc.z)
	main.place_structure("ballista", bc, 0)
	var bal = main.structures[bc]
	var en = main._spawn_enemy("orc", Vector3(bc.x + 0.5, bc.y + 0.5, bc.z + 9.5))
	en.set_physics_process(false)
	await get_tree().create_timer(0.4).timeout
	bal.scan_at = 0
	var open_seen = bal._nearest_enemy()
	for x in range(-2, 3):   # Steinmauer dazwischen
		var wc2 := Vector3i(bc.x + x, 0, bc.z + 4)
		wc2.y = main.h_at(wc2.x, wc2.z)
		main.place_structure("stone_wall", wc2, 0)
		main.place_structure("stone_block", wc2 + Vector3i.UP * 2, 0)
	await get_tree().create_timer(0.2).timeout
	bal.scan_at = 0
	print("TEST los open=", open_seen == en, " behind_wall=", bal._nearest_enemy() == en)
	en.queue_free()
	# Schütze im flachen Lager: Gegner erst rechts, dann links
	var bc2 := Vector3i(0, main.CAMP_H, -7)
	main.place_structure("ballista", bc2, 0)
	bal = main.structures[bc2]
	bc = bc2
	var shooter = main.spawn_worker("Schuetze", {"accuracy": 8})
	shooter.global_position = bal.global_position + Vector3(2, 0.5, 0)
	shooter.set_job("ballista", true)
	var en2 = main._spawn_enemy("orc", Vector3(bc.x + 6.5, bc.y + 0.5, bc.z + 0.5))
	en2.set_physics_process(false)
	en2.hp = 1e6
	await get_tree().create_timer(3.0).timeout
	var s1: Vector3 = shooter.global_position
	en2.global_position = Vector3(bc.x - 5.5, bc.y + 0.5, bc.z + 0.5)
	await get_tree().create_timer(1.5).timeout
	var s2: Vector3 = shooter.global_position
	var to_en: Vector3 = en2.global_position - bal.global_position
	var behind: Vector3 = s2 - bal.global_position
	print("TEST seat moved=", s1.distance_to(s2) > 0.5, " behind_dot=", snappedf(Vector2(to_en.x, to_en.z).normalized().dot(Vector2(behind.x, behind.z).normalized()), 0.01),
		" ground_gap=", snappedf(s2.y - bal._ground_y(s2), 0.01), " manning=", shooter.manning == bal)
	p.global_position = bal.global_position + Vector3(3.5, 2.0, 3.5)
	p.look_at(bal.global_position + Vector3.UP * 0.6)
	await _shot("ballista_seat", 0.4)
	en2.queue_free()

	# 6) Fähigkeiten: Baum fällen, Stufen steigen
	var lv0: int = Game.skill("wood")
	for i in 30:
		Game.add_xp("wood", 1.0)
	print("TEST skill wood ", lv0, " -> ", Game.skill("wood"), " frac=", snappedf(Game.skill_frac("wood"), 0.001))
	Game.skill_lv["fishing"] = 37
	Game.skill_lv["combat"] = 12
	var tree: Node = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.hp > 2:
			tree = t
			break
	var hp0: int = tree.hp
	tree.chop("axe", true, {}, 0.32)
	var hp1: int = tree.hp
	tree.chop("axe", true, {}, 0.32)
	tree.chop("axe", true, {}, 0.32)
	print("TEST weak_chop hp ", hp0, " -> ", hp1, " -> ", tree.hp)

	# 7) Hunger, Durst, Trinken, Essen
	Game.hunger = 40.0
	Game.thirst = 20.0
	p.hp = 60.0
	Game.add_item("cooked_fish", 1)
	p.attack_cd = 0.0
	p._eat("cooked_fish")
	print("TEST eat hunger=", Game.hunger, " hp=", p.hp)
	p.global_position = spot.pos + Vector3(0, 0.3, 0)
	p.look_at(spot.water)
	p.cam.rotation.x = -0.5
	await get_tree().create_timer(0.3).timeout
	var can: bool = p._can_drink()
	p.attack_cd = 0.0
	p._drink()
	print("TEST drink can=", can, " thirst=", Game.thirst)
	await _shot("needs_bars", 0.4)
	# Angeln
	Game.select_slot(0)
	Game.set_hotbar_slot(0, "fishing_rod")
	await get_tree().process_frame
	p.attack_cd = 0.0
	p._cast_rod()   # ohne gehaltene Taste: kurzer Wurf
	await get_tree().create_timer(1.6).timeout
	print("TEST cast fishing=", not p.fishing.is_empty())
	await _shot("player_fishing", 0.6)
	if not p.fishing.is_empty():
		p.fishing.t = 0.05
	var fish0: int = Game.count("fish")
	await get_tree().create_timer(0.4).timeout
	p._cast_rod()
	await get_tree().create_timer(2.0).timeout
	print("TEST catch fishing_done=", p.fishing.is_empty(), " fish ", fish0, " -> ", Game.count("fish"))

	# 8) Inventar: Reiter, Mülleimer, Fähigkeiten
	hud.toggle_inventory()
	await _shot("inventory_items", 0.4)
	Game.add_item("dirt", 5)
	var dirt0 := Game.count("dirt")
	hud._trash({"id": "dirt"})
	print("TEST trash dirt ", dirt0, " -> ", Game.count("dirt"))
	hud.inv_tab = "skills"
	hud._refresh_inventory()
	await _shot("inventory_skills", 0.4)
	hud.inv_tab = "items"
	hud.close_menus()
	# Arbeiter-Detail (Angler)
	hud.open_worker(fisher)
	await _shot("worker_fisher", 0.5)
	hud.close_menus()
	hud.toggle_workers()
	await _shot("workers_overview", 0.5)
	hud.close_menus()
	# Esc-Menü mit Gegner-Knöpfen
	main.pause_menu.open()
	await _shot("pause_menu", 0.3)
	main.pause_menu._spawn_test("wolf")
	await get_tree().process_frame
	var wolves := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == "wolf")
	print("TEST spawn_test wolves=", wolves.size(), " dist=", snappedf(wolves[0].global_position.distance_to(p.global_position), 0.1) if wolves.size() > 0 else -1.0)
	print("SHOT done")
	get_tree().quit()
