extends "res://tests/shot_dec22d.gd"
## Totem-Opfer, Lebensbalken des Totems, Wärme nur bei Feuer, Waffenhändler (SHOT_DIR).

func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	p = main.player
	p.set_physics_process(false)
	Game.give_axe()
	var tot = main.get_node("Camp/Totem")
	Game.npc_progress["Totem"] = [7, true]
	look(ground(1.0, 6.5), Vector3(0, main.CAMP_H + 2.4, 0))
	# Wärme: mittags aus, nachts an, Ofen immer
	main.hour = 13.0
	await wait(0.6)
	print("TEST mittag feuer nah=", p._near_campfire(), " heilung=", p.heal_per_min(), " luft=", p.air_temp(), " opfer offen=", main.pact_open(), " ", tot.get_prompt())
	main.ask_pact(tot.offer())
	print("TEST mittags abgelehnt=", main.pact == "")
	main.hour = 23.0
	await wait(4.5)
	print("TEST nacht feuer nah=", p._near_campfire(), " heilung=", p.heal_per_min(), " luft=", p.air_temp(), " ", tot.get_prompt())
	for i in [1, 5, 10, 20]:
		main.day_count = i
		print("TEST angebot nacht ", i, ": ", tot.offer(), " ", tot.price(tot.offer()))
	main.day_count = 5
	while tot.offer() != "blood":
		main.day_count += 1
	var need: Dictionary = tot.price("blood")
	Game.add_item("meat", need.meat + 1)
	tot.interact(p)
	await wait(0.4)
	await snap("opfer")
	p.hud.close_menus()
	main.ask_pact("iron")
	print("TEST fremdes Opfer abgelehnt=", main.pact == "")
	var normal: int = main._wave_troops(8).reduce(func(a, t): return a + t[1].size(), 0)
	main.ask_pact("blood")
	print("TEST blut=", main.pact, " fleisch übrig=", Game.count("meat"), " heilung=", p.heal_per_min(), " totem regen=", snappedf(tot.regen, 0.01))
	main.ask_pact("blood")
	print("TEST zweites Opfer abgelehnt=", Game.count("meat") == 1, " gespeichert=", main.save_data().pact)
	await wait(4.0)
	var sum := {}
	for id in ["", "mist", "greed"]:
		main.pact = id
		sum[id] = 0
		for i in 30:
			sum[id] += main._wave_troops(8).reduce(func(a, t): return a + t[1].size(), 0) / 30.0
	print("TEST gegner nacht 8 ", sum, " ", normal)
	main.pact = "greed"
	main.wave = 1
	main._pay_wave()
	print("TEST fluch lohn=", main.totem_gold, " (sonst ", roundi(63 * Game.rule("gold")), ")")
	main.pact = "blood"
	main._set_totem_gold(0, false)
	tot.hp = 320.0
	await wait(0.5)
	await snap("balken")
	main.hour = 7.5
	await wait(0.3)
	print("TEST morgens opfer=", main.pact == "", " feuer nah=", main.totem_fire())
	# Waffenhändler
	main.hour = 12.0
	main.set_camp_level(3)
	print("TEST bauplan=", "arms_stall" in Game.blueprints)
	var c: Vector3i = main.find_spot("market_post", Vector2(4, 24))
	main.place_structure("market_post", c, 0)
	main.place_structure("arms_stall", main.find_spot("arms_stall", Vector2(c.x + 4, c.z - 3)), 2)
	var s: Node3D = main.stall("arms_stall")
	s.set_meta("built", main.clock() - 24.1)
	main._market_tick()
	var m = main.get_node("Waffenhaendler")
	look(ground(s.position.x + sin(s.rotation.y + 0.3) * 3.2, s.position.z + cos(s.rotation.y + 0.3) * 3.2), s.position + Vector3.UP * 1.3)
	await wait(1.0)
	await snap("waffen")
	var day1: Dictionary = m.wares()
	var same: bool = m.wares() == day1
	main.day_count += 1
	print("TEST waren ", day1, " stabil=", same, " morgen anders=", m.wares() != day1, " briefe=", Game.letters.map(func(l): return l.title))
	var car := preload("res://scripts/caravan.gd")
	for id in m.GEAR:
		if car.BUY_ALL.get(id, 0.0) >= m.GEAR[id] * m.DEAL or m.BASE[id] >= m.GEAR[id] * m.DEAL:
			print("TEST FEHLER Gewinn ohne Arbeit: ", id)
	Game.add_money(400)
	var id0: String = m.wares().keys()[0]
	var g0 := Game.money
	var ok: bool = m.buy(id0, 1)
	print("TEST kauf ", id0, " ok=", ok, " bezahlt=", g0 - Game.money, " da=", Game.count(id0), " verkauf=", m.sell(id0, 1))
	m.interact(p)
	await wait(0.4)
	await snap("laden")
	p.hud.close_menus()
	var o: Vector3i = main.find_spot("brazier", Vector2(c.x - 6, c.z))
	main.place_structure("brazier", o, 0)
	p.global_position = Vector3(o) + Vector3(1.5, 0.5, 0)
	await wait(1.2)
	var cold: float = p.air_temp()
	main.structures[o].set_meta("pitch", 3)
	await wait(1.2)
	print("TEST feuerschale luft ", cold, " -> ", p.air_temp())
	print("TEST DONE")
	get_tree().quit()
