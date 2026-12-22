extends Node
## Prüft: Lagerstufe, Weglaufen, Wellen-Taktik (Sammelpunkte), Boss-Phasen + Bossmusik, Statistik. SHOT_DIR = Bilder.

var dir := ""
var main: Node3D


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ready() -> void:
	get_tree().create_timer(200.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	dir = OS.get_environment("SHOT_DIR")
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(1.0)
	main.hour = 12.0
	Game.give_axe()
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1e6
	# Lagerstufe 2: 2 Hütten, Brunnen, 3 Arbeiter
	main.place_structure("well", Vector3i(9, main.h_at(9, 1), 1), 0)
	main._spawn_merchant(true)   # Marktplatz
	for q in 3:
		main.place_structure("hut", main.find_spot("hut", Vector2(main.market_center().x, main.market_center().z)), 1)
	main.place_structure("well", main.find_spot("well", Vector2(main.market_center().x, main.market_center().z)), 1)
	var ws := []
	for nm in ["Anna", "Bodo", "Carl"]:
		ws.append(main.spawn_worker(nm, {}, true))
	var money0 := Game.money
	var t := 0.0
	while main.camp_level < 2 and t < 10.0:
		await _wait(0.5)
		t += 0.5
	print("TEST camp level=", main.camp_level, " name=", Game.camp_name, " gold+", Game.money - money0, " next=", main.camp_progress())
	# Weglaufen: Carl ist lange unzufrieden
	var c = ws[2]
	Game.add_item("axe", 0)
	c.mood = 5.0
	c.unhappy_t = c.LEAVE_AFTER - 2.0
	t = 0.0
	while c.is_in_group("workers") and t < 6.0:
		await _wait(0.5)
		c.mood = 5.0
		t += 0.5
	print("TEST leave: in_workers=", c.is_in_group("workers"), " leaving=", c.is_in_group("leaving"))
	# Statistik
	Game.add_stat("built")
	print("TEST stats=", Game.stats, " kills=", main.kill_count)
	# Welle 6: drei Gruppen mit Sammelpunkten
	main.hour = 23.9
	main.wave = 5
	main._start_wave()
	await _wait(1.0)
	var rallies := {}
	var n_rally := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.rally != Vector3.INF:
			n_rally += 1
			rallies[Vector2i(roundi(e.rally.x / 20.0), roundi(e.rally.z / 20.0))] = true
	print("TEST tactics: wave=", main.wave, " with_rally=", n_rally, " rally_groups~", rallies.size())
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await _wait(0.5)
	main.wave_alive = 0
	# Boss: Häuptling neben dem Spieler, Phasen durch Schaden
	main.hour = 12.0
	var p: Vector3 = main.player.global_position
	var boss = main._spawn_enemy("chief", p + Vector3(5, 1, 0))
	await _wait(1.5)
	print("TEST boss: in_group=", boss.is_in_group("bosses"), " music=", Sfx.mood, " phase=", boss.boss_phase)
	var mx: float = boss.get_meta("max_hp")
	boss.take_damage(mx * 0.4)
	await _wait(0.5)
	var n0 := get_tree().get_nodes_in_group("enemies").size()
	print("TEST boss phase2=", boss.boss_phase, " enraged=", boss.enraged)
	await _shot("boss_phase2")
	boss.take_damage(mx * 0.35)
	await _wait(0.5)
	print("TEST boss phase3=", boss.boss_phase, " summoned=", get_tree().get_nodes_in_group("enemies").size() - n0)
	await _shot("boss_phase3")
	main.player.hp = 1e6
	var hp0: float = main.player.hp
	boss.global_position = main.player.global_position + Vector3(2, 0, 0)
	boss.slam_t = 0.0
	await _wait(1.5)
	print("TEST boss slam: player_hurt=", main.player.hp < hp0)
	boss.take_damage(1e7)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await _wait(1.0)
	print("TEST after boss: music=", Sfx.mood, " kills=", main.kill_count)
	# Gelehrter und Forschung
	print("TEST scholar before quest: exists=", main.get_node_or_null("Camp/Gelehrter") != null)
	var om = main.get_node("Camp/Totem")
	om.stage = 7
	om.talked = false
	Game.waves_done = 2
	Game.add_item("stone", 30)
	Game.add_item("iron", 6)
	Game.add_item("hide", 4)
	om.interact(main.player)
	om.interact(main.player)
	await _wait(0.5)
	var sch = main.get_node_or_null("Camp/Gelehrter")
	print("TEST scholar: exists=", sch != null, " prompt=", sch.get_prompt() if sch else "", " stage=", om.stage)
	print("TEST research ids=", Game.RESEARCH.keys(), " no_cannon=", not Game.RESEARCH.has("cannon"), " copper_bp_before=", "copper_armor" in Game.blueprints)
	for k in Game.RESEARCH.tools.cost:
		if k != "gold":
			Game.add_item(k, Game.RESEARCH.tools.cost[k])
	var hud = main.player.hud
	hud.open_research(sch)
	await _wait(0.5)
	await _shot("research_menu")
	hud._do_research("tools")
	print("TEST research started=", Game.research_active, " wood_left=", Game.count("wood"))
	Game.research_left = 0.5
	await _wait(1.5)
	print("TEST research done tools=", Game.has_research("tools"), " active='", Game.research_active, "' axe_max=", Game.max_wear("axe"))
	Game.add_money(100)
	for k in Game.RESEARCH.copper.cost:
		if k != "gold":
			Game.add_item(k, Game.RESEARCH.copper.cost[k])
	hud._do_research("copper")
	Game.research_left = 0.5
	await _wait(1.5)
	print("TEST research copper: done=", Game.has_research("copper"), " copper_bp=", "copper_armor" in Game.blueprints, " boots=", "copper_boots" in Game.blueprints)
	hud.close_menus()
	# Burggeschütze: Anzahl je Burg, ein Geschütz schießt auf den Spieler und lässt sich zerstören
	var per := {}
	for g in main.castle_guns:
		var st: String = "camp" if g.castle < 0 else main.caves[g.castle].get("style", "")
		per[st] = per.get(st, 0) + 1
	print("TEST castle guns per style=", per)
	var tg = main.CastleGunScript.new()
	tg.kind = "ballista"
	tg.idx = -1
	tg.position = main.player.global_position + Vector3(12, 0.5, 0)
	main.add_child(tg)
	tg.setup(main.make_visual("ballista"))
	main.player.hp = 100.0
	await _wait(5.0)
	var hp_after: float = main.player.hp
	var gold0 := Game.money
	tg.take_damage(1e4)
	await _wait(0.3)
	print("TEST castle gun: player_hit=", hp_after < 100.0, " hp=", hp_after, " destroyed=", not is_instance_valid(tg), " drops=", get_tree().get_nodes_in_group("drops").size(), " gold0=", gold0)
	# Ringe: zwei Ringplätze
	Game.add_item("ring_strength", 1)
	Game.add_item("ring_swift", 1)
	Game.add_item("ring_king", 1)
	Game.equip_player("ring_strength")
	Game.equip_player("ring_swift")
	print("TEST rings: slots=", Game.player_gear.ring1, ",", Game.player_gear.ring2, " melee=", Game.ring_bonus("melee"), " speed=", Game.ring_bonus("speed"))
	Game.equip_player("ring_king", "ring1")
	print("TEST rings swap: slots=", Game.player_gear.ring1, ",", Game.player_gear.ring2, " back_in_bag=", Game.count("ring_strength"), " armor=", snappedf(Game.player_armor(), 0.01))
	hud.toggle_inventory()
	await _wait(0.5)
	await _shot("rings_inventory")
	hud.close_menus()
	# Alles fällt zu Boden: Gegner lassen Gold fallen, man sammelt es im Vorbeigehen auf
	var pl = main.player
	var foe = main._spawn_enemy("troll", pl.global_position + Vector3(4, 1, 0))
	await _wait(0.3)
	foe.take_damage(1e5)
	await _wait(1.5)
	var golds := get_tree().get_nodes_in_group("drops").filter(func(d): return d.item == "gold")
	print("TEST drop: gold_piles=", golds.size(), " landed=", golds[0].landed if golds.size() > 0 else false)
	main.drop_items(pl.global_position + Vector3(2.5, 1.0, -2.0), {"wood": 3, "stone": 2, "ring_life": 1})
	await _wait(1.5)
	pl.rotation.y = atan2(-2.5, 2.0)
	await _shot("drops")
	var gold_before := Game.money
	var wood_before := Game.count("wood")
	for d in get_tree().get_nodes_in_group("drops"):
		if not is_instance_valid(d) or d.taken:
			continue
		pl.global_position = d.global_position + Vector3.UP * 0.1
		await _wait(0.6)
	print("TEST pickup: gold+", Game.money - gold_before, " wood+", Game.count("wood") - wood_before, " left=", get_tree().get_nodes_in_group("drops").size())
	# Gesetzte Blöcke: Holz = Bretter, Erde wird neben Gras zu Gras
	var bx := floori(pl.global_position.x) + 3
	var bz := floori(pl.global_position.z) + 3
	var bc := Vector3i(bx, main.h_at(bx, bz), bz)
	main.place_structure("dirt_block", bc, 0)
	main.place_structure("wood_block", bc + Vector3i(1, 0, 0), 0)
	main.place_structure("dirt_block", bc + Vector3i(0, 1, 0), 0)   # liegt auf dem unteren: der untere bleibt Erde
	main.place_structure("dirt_block", bc + Vector3i(0, 0, 1), 0)   # frei am Boden neben Gras
	var db = main.structures.get(bc + Vector3i(0, 1, 0))
	var side_b = main.structures.get(bc + Vector3i(0, 0, 1))
	var low = main.structures.get(bc)
	for i in 60:
		main._grow_grass()
	print("TEST grass: ground_block=", side_b.get_meta("grass", false), " top_block(spreads from it)=", db.get_meta("grass", false), " covered_block=", low.get_meta("grass", false), " wood_tex=", main.structures.get(bc + Vector3i(1, 0, 0)).get_node_or_null("Block") != null)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(bc) + Vector3(-1.8, 2.6, -2.2)
	cam.look_at(Vector3(bc) + Vector3(1.0, 0.8, 1.0))
	cam.current = true
	await _shot("blocks", 0.6)
	cam.queue_free()
	pl.cam.current = true
	# Königsburg und König
	var royal := -1
	for i in main.caves.size():
		if main.caves[i].get("style", "") == "royal":
			royal = i
	var kings := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == "king")
	print("TEST royal castle index=", royal, " kings=", kings.size(), " boss=", kings[0].is_in_group("bosses") if kings.size() > 0 else false)
	var king = main._spawn_enemy("king", main.player.global_position + Vector3(6, 1, 0))
	await _wait(1.0)
	await _shot("king")
	king.queue_free()
	var rc: Vector2i = main.caves[royal].center
	main.castle_won(Vector3(rc.x, main.caves[royal].h, rc.y))
	await _wait(1.0)
	print("TEST victory royal_done=", main.royal_done, " end_panel=", hud.end_panel != null and hud.end_panel.visible, " game_over=", main.game_over)
	await _shot("victory")
	# Spielende: man schaut zu (Übersicht mit Enter)
	hud.close_end()
	main.game_over = false
	main._show_end("Testbewohner", main.end_stats())
	await _wait(1.5)
	print("TEST spectate: active=", main.player.spectator != null and main.player.spectator.current, " text='", hud.spectate_label.text.replace("\n", " / "), "' panel_hidden=", not hud.end_panel.visible)
	await _shot("spectate")
	hud.toggle_end()
	await _wait(0.3)
	await _shot("end_panel")
	print("TEST DONE")
	get_tree().quit()
