extends Node
## Rauchtest: Aufträge, Baumfällen, Bauen, Truhe, Wellen und Kampf automatisch.

func _ready() -> void:
	get_tree().create_timer(420.0, true, false, true).timeout.connect(func():
		print("TEST TIMEOUT")
		get_tree().quit())   # hängt ein Schritt (Skriptfehler), endet der Test trotzdem
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var boy = main.get_node("Camp/Totem")   # das Totem hat die Lagerfiguren abgelöst
	var player = main.player
	print("TEST load_ms=", Time.get_ticks_msec())
	boy.hp = 1.0e6   # Bewohner sollen den langen Test überleben (am Ende wird das Spielende geprüft)
	Game.announced.connect(func(t): if "verloren" in t: print("TEST LOST ", t))
	print("TEST anim boy=", boy.get_child(0) != null, " enemies_at_start=", get_tree().get_nodes_in_group("enemies").size())
	# Faustkeil von Hand, dann Gaben für das Totem
	Game.add_item("stick", 2)
	Game.add_item("pebble", 3)
	print("TEST craft hand_axe='", Game.craft("hand_axe", false), "' axe=", Game.has_axe, " hotbar=", Game.hotbar)
	boy.stage = 4
	boy.interact(player)
	Game.add_item("wood", 6)
	Game.add_item("stick", 2)
	boy.interact(player)
	print("TEST blueprints=", Game.blueprints)
	# Baum fällen
	for c in main.get_children():
		if c.has_method("chop") and c.item == "wood":
			for i in 8:
				c.chop()
			break
	print("TEST wood_after_chop=", Game.count("wood"))
	# Bauen
	Game.put_in_hotbar("wood_block")
	var cell := Vector3i(10, main.h_at(10, 4), 4)
	print("TEST can_place=", main.can_place("wood_block", cell, player.global_position))
	main.place_structure("wood_block", cell)
	print("TEST structures=", main.structures.size())
	# Verteidigung: Schutzzone, Mauer, Tor, Reparieren
	print("TEST safe_zone blocks=", not main.can_place("stone_wall", Vector3i(3, main.h_at(3, 3), 3), player.global_position), " outside_ok=", main.can_place("stone_wall", Vector3i(12, main.h_at(12, -2), -2), player.global_position))
	var dz := -2
	main.place_structure("stone_wall", Vector3i(12, main.h_at(12, dz), dz), 0)
	main.place_structure("gate", Vector3i(12, main.h_at(12, dz + 1), dz + 1), 1)
	var pit_cell := Vector3i(14, main.h_at(14, dz + 4), dz + 4)
	var wall = main.structures[Vector3i(12, main.h_at(12, dz), dz)]
	var gate = main.structures[Vector3i(12, main.h_at(12, dz + 1), dz + 1)]
	print("TEST wall cells=", wall.cells.size(), " gate_layer=", gate.collision_layer, " gate_door=", gate.door != null)
	wall.take_damage(300)
	Game.add_item("stone", 5)
	var dmg_prompt: String = wall.get_prompt()
	wall.interact(player)
	print("TEST repair prompt='", dmg_prompt, "' hp=", wall.hp, "/", wall.max_hp)
	var trapped = main._spawn_enemy("orc", Vector3(pit_cell) + Vector3(0.5, 0.6, 0.5))
	trapped.set_meta("test", true)
	await get_tree().create_timer(0.5).timeout
	print("TEST orc_hp=", trapped.hp)
	trapped.take_damage(9999)
	# Truhe
	for c in main.get_children():
		if c.has_method("interact") and "loot" in c:
			c.interact(player)
			break
	print("TEST after_chest blueprints=", Game.blueprints, " stone=", Game.count("stone"))
	# Welle sofort
	main.hour = 23.999
	main.trickle_timer = 0.01
	await get_tree().create_timer(0.3).timeout
	print("TEST wave=", main.wave, " wave_alive=", main.wave_alive, " trickle=", main.trickle_alive)
	await get_tree().create_timer(3.0).timeout
	var e = null
	for en in get_tree().get_nodes_in_group("enemies"):
		if not en.guard:
			e = en
			break
	print("TEST enemy anim=", e.anim.current_animation if e.anim else "none", " pos=", e.global_position)
	# Kamera vor den Ork stellen, damit man die Animation sieht
	player.global_position = e.global_position + Vector3(0, 0, 0)
	player.global_position += (Vector3(0, 0, 0) - e.global_position).normalized() * Vector3(10, 0, 10)
	player.look_at(Vector3(e.global_position.x, player.global_position.y, e.global_position.z))
	player.cam.rotation.x = 0.05
	Game.select_slot(0)
	await get_tree().create_timer(12.0).timeout
	for en in get_tree().get_nodes_in_group("enemies"):
		if not en.guard:
			en.take_damage(500)
	await get_tree().create_timer(0.2).timeout
	print("TEST gold=", Game.money, " wave_alive=", main.wave_alive)
	# Neue Gegner: Kultist zaubert, Skelett zerfällt, Ratte
	var spots: Vector3 = player.global_position + Vector3(6, 2, 0)
	var orbs := [0]
	get_tree().node_added.connect(func(n): if n is Area3D and "hit_enemies" in n: orbs[0] += 1)
	var cu = main._spawn_enemy("cultist", spots)
	var sk = main._spawn_enemy("skeleton", spots + Vector3(0, 0, 3))
	var rt = main._spawn_enemy("rat", spots + Vector3(0, 0, -3))
	await get_tree().create_timer(4.0).timeout
	if not is_instance_valid(cu):   # kann schon gefallen sein (Wächter, Geschütz ...)
		cu = main._spawn_enemy("cultist", spots)
		await get_tree().process_frame
	print("TEST cultist anim=", cu.anim.current_animation, " orbs_cast=", orbs[0], " player_hp=", Game.player_hp)
	# Spezialsalve: 5 Kugeln
	var o0: int = orbs[0]
	cu._special_volley(player)
	await get_tree().create_timer(1.0).timeout
	print("TEST volley_orbs=", orbs[0] - o0)
	# Ork-Wut: so lange würfeln, bis er wütend wird
	var orc = main._spawn_enemy("orc", spots + Vector3(0, 0, 6))
	await get_tree().process_frame
	orc.hp = 25
	for i in 60:
		orc.rage_checked = false
		orc._check_rage()
		if orc.enraged:
			break
	print("TEST orc_enraged=", orc.enraged, " dmg=", orc.damage, " label=", orc.label.text)
	var before := get_tree().current_scene.get_children().filter(func(n): return n is RigidBody3D).size()
	if is_instance_valid(sk):
		sk.take_damage(500)
	if is_instance_valid(rt):
		rt.take_damage(500)
	await get_tree().create_timer(1.0).timeout
	var after := get_tree().current_scene.get_children().filter(func(n): return n is RigidBody3D).size()
	print("TEST skeleton_pieces=", after - before)
	# Herstellen
	Game.add_item("stick", 20)
	Game.add_item("pebble", 5)
	Game.add_item("wood", 30)
	Game.add_item("stone", 20)
	print("TEST craft arrows='", Game.craft("arrows", false), "' arrows=", Game.count("arrow"))
	print("TEST craft pickaxe_no_bench='", Game.craft("pickaxe", false), "'")
	main.place_structure("workbench", Vector3i(6, main.h_at(6, 6), 6), 1)
	print("TEST near_bench=", main.near_workbench(Vector3(6.5, main.h_at(6, 6), 7.5)), " craft pickaxe='", Game.craft("pickaxe", true), "' hotbar=", Game.hotbar)
	Game.unlock_blueprint("sword")
	print("TEST craft sword='", Game.craft("sword", false), "' hotbar=", Game.hotbar)
	# Fels: Axt geht nicht, Spitzhacke baut einen Würfel ab
	var rock = null
	for c in main.get_children():
		if c.has_method("chop") and c.item == "stone":
			rock = c
			break
	var st0 := Game.count("stone")
	rock.chop("axe")
	var st1 := Game.count("stone")
	for i in 4:
		rock.chop("pickaxe")
	print("TEST rock axe_gain=", st1 - st0, " pick_gain=", Game.count("stone") - st1, " cube_broken=", rock.collision_layer == 0)
	# Seen, Gemüse, Essen
	var crops := get_tree().get_nodes_in_group("crops")
	crops[0].harvest(true, 2)
	print("TEST lakes=", main.lakes.size(), " crops=", crops.size(), " caves=", main.caves.size(), " ore=", get_tree().get_nodes_in_group("harvest_iron").size())
	Game.add_item("carrot", 2)
	player.hp = 50
	Game.hotbar[8] = "carrot"
	Game.select_slot(8)
	player.attack_cd = 0
	player._attack()
	print("TEST ate carrot hp=", player.hp, " carrots=", Game.count("carrot"))
	# Samen und Säen, Wälder und Wiesen
	var seed_id: String = "seed_" + crops[0].item
	var dry_spot := Vector3(player.global_position.x + 2.5, 0, player.global_position.z)
	dry_spot.y = main.h_at(floori(dry_spot.x), floori(dry_spot.z))
	var dry_till: bool = main.till(dry_spot)   # weit weg vom Wasser: kein Feld
	var pc := Vector2i(99999, 0)   # Feld am Ufer von Teich 1
	var l0: Dictionary = main.lakes[0]
	for a in 720:
		var q: Vector2 = Vector2(l0.center) + Vector2.from_angle(a * 0.35) * (l0.r + (a / 90))
		if pc.x == 99999 and main.can_till(floori(q.x), floori(q.y)):
			pc = Vector2i(q.floor())
	var free_spot := Vector3(pc.x + 0.5, main.h_at(pc.x, pc.y), pc.y + 0.5)
	var n_crops := get_tree().get_nodes_in_group("crops").size()
	var bare: bool = main.plant_crop(crops[0].item, free_spot)   # ohne Acker: geht nicht
	var tilled: bool = main.till(free_spot)
	print("TEST bare_plant=", bare, " tilled=", tilled, " dry_till=", dry_till, " copper=", get_tree().get_nodes_in_group("harvest_copper_ore").size())
	print("TEST seeds=", Game.count(seed_id), " planted=", main.plant_crop(crops[0].item, free_spot), " in_water=", main.plant_crop("wheat", Vector3(main.lakes[0].center.x, main.lakes[0].h, main.lakes[0].center.y)))
	await get_tree().process_frame
	var newest = get_tree().get_nodes_in_group("crops")[-1]
	print("TEST crops_after=", get_tree().get_nodes_in_group("crops").size() - n_crops, " sprout_unripe=", not newest.ripe)
	var in_forest := 0
	var in_meadow := 0
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var v: float = main.veg_noise.get_noise_2d(t.global_position.x, t.global_position.z)
		if v > main.FOREST:
			in_forest += 1
		elif v < main.MEADOW:
			in_meadow += 1
	print("TEST trees=", get_tree().get_nodes_in_group("harvest_wood").size(), " forest=", in_forest, " meadow=", in_meadow)
	# Neue Gegner: Modelle, Animationen, Fähigkeiten
	for k in ["troll", "wolf", "spider", "wraith"]:
		var ne = main._spawn_enemy(k, player.global_position + Vector3(1.8, 0.3, 0))
		var anims: Array = Array(ne.anim.get_animation_list()) if ne.anim else []
		player.hp = 100.0
		player.stamina = 150.0
		ne._attack(player)
		await get_tree().create_timer(0.4).timeout
		var hp_after: float = player.hp
		var stam_after: float = player.stamina
		await get_tree().create_timer(2.2).timeout
		print("TEST enemy ", k, " anims=", anims, " hit=", 100.0 - hp_after, " later=", 100.0 - player.hp, " stamina=", stam_after, "->", player.stamina)
		await get_tree().create_timer(2.5).timeout   # Gift abklingen lassen
		if is_instance_valid(ne):
			ne.take_damage(9999)
		await get_tree().process_frame
	# Händler und Arbeiter (Bewohner halten den langen Test über durch)
	for npc in get_tree().get_nodes_in_group("inhabitants"):
		npc.hp = 1.0e6
	for foe0 in get_tree().get_nodes_in_group("enemies"):
		if foe0.global_position.length() < 45.0:
			foe0.take_damage(99999)
	Game.add_money(500)
	main._spawn_merchant()
	var m = main.get_node("Haendler")
	var gold0 := Game.money
	print("TEST merchant no_hut buy=", m.buy(0), " free=", main.free_huts())
	main.place_structure("hut", Vector3i(-6, main.h_at(-6, 6), 6), 1)
	print("TEST merchant buy=", m.buy(0), " paid=", gold0 - Game.money, " free_after=", main.free_huts())
	var w2 = main.hire_worker("Zweiter", {})
	main.place_structure("hut", Vector3i(-9, main.h_at(-9, 6), 6), 1)
	main.remove_structure(main.structures.get(Vector3i(-9, main.h_at(-9, 6), 6)))
	await get_tree().process_frame
	print("TEST hut_demolished last_bought_leaves=", w2.is_in_group("leaving"), " workers=", get_tree().get_nodes_in_group("workers").size())
	await get_tree().process_frame
	var w = get_tree().get_nodes_in_group("workers")[0]
	print("TEST new_worker job='", w.job, "' idle_spot=", w.idle_spot)
	main.hour = 7.5   # weder Schlafenszeit der Arbeiter (nachts) noch der Verteidiger (tags)
	main.place_structure("storage", main.plot_cell("storage"), 0)   # ohne Lager suchen Arbeiter keine Arbeit
	w.set_job("wood", true)
	Game.add_item("axe", 1)
	print("TEST worker_without_axe_missing=", w._missing(), " equip_axe=", w.equip("axe"))
	w.set_area({"circle": Vector2(0, 6), "r": 40.0})
	w.global_position = Vector3(0, main.h_at(0, 6) + 0.5, 6)
	await get_tree().physics_frame
	var tree_t: Node3D = w._find_target()   # direkt daneben absetzen: Laufweg hängt von Wald/Wiese ab
	var beside: Vector3 = tree_t.global_position + Vector3(1.2, 0, 0)
	w.global_position = Vector3(beside.x, main.h_at(floori(beside.x), floori(beside.z)) + 0.6, beside.z)
	var wood0 := Game.count("wood")
	await get_tree().create_timer(15.0).timeout
	print("TEST worker job=", w.job, " doing=", w.activity(), " thirst=", int(w.thirst), " errand=", w.errand.get("kind", ""), " target=", w.target != null, " wood_gain=", Game.count("wood") - wood0, " carry=", w.carry, " pos=", w.global_position)
	# Geschütz: Arbeiter bemannt und schießt
	main.place_structure("ballista", Vector3i(-6, main.h_at(-6, 6), 6), 0)
	w.set_job("ballista", true)
	var foe = main._spawn_enemy("orc", Vector3(-6, main.h_at(-6, 20) + 1, 20))
	var bolts := [0]
	get_tree().node_added.connect(func(n): if n is Area3D and "source" in n and n.source != null: bolts[0] += 1)
	await get_tree().create_timer(10.0).timeout
	print("TEST worker job=", w.job, " doing=", w.activity(), " sleeping=", w.sleeping, " manning=", w.manning != null, " bolts=", bolts[0], " foe_hp=", foe.hp if is_instance_valid(foe) else -1)
	# Arbeiter können sterben und werden angegriffen
	var wal := []
	Game.alerted.connect(func(t): wal.append(t))
	var orc2 = main._spawn_enemy("orc", w.global_position + Vector3(4, 0.5, 0))
	await get_tree().physics_frame
	var picked = orc2._pick_target()
	w.take_damage(10)
	print("TEST worker hp=", w.hp, " alert=", wal, " orc_targets_worker=", picked == w or picked.is_in_group("workers") or picked.is_in_group("inhabitants"))
	w.take_damage(100)
	await get_tree().process_frame
	print("TEST worker dead=", not w.is_alive(), " in_group=", w.is_in_group("workers"), " ballista_free=", main.get_tree().get_nodes_in_group("ballistas").all(func(b): return b.operator != w))
	if is_instance_valid(orc2):
		orc2.take_damage(9999)
	print("TEST clock=", Game.clock_text)
	var alerts := []
	Game.alerted.connect(func(t): alerts.append(t))
	boy.hp = 100.0
	boy.take_damage(1)
	boy.take_damage(1)
	Game.blueprints.erase("sticks")
	Game.blueprints.erase("workbench")
	Game.unlock_blueprint("workbench")
	var w0 := Game.count("wood")
	print("TEST alerts=", alerts, " sticks_bp=", "sticks" in Game.blueprints, " craft sticks='", Game.craft("sticks", true), "' wood_used=", w0 - Game.count("wood"), " saplings_in_hotbar=", "sapling" in Game.hotbar)
	boy.hp = 1.0   # höchstens 45 Schaden auf einmal
	boy.take_damage(5000)
	print("TEST game_over_after_boy=", main.game_over)
	print("TEST DONE")
	get_tree().quit()   # sonst lädt das Spielende die Szene neu und der Test beginnt von vorn
