extends Node
## Alter Spielstand (Junge/alter Mann, Händler am Feuer, Brunnen auf festem Platz) und neuer Spielstand mit Marktständen laden.

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.set_process(false)
	for x in [[-20, 3], [-20, 8], [-15, 10]]:
		var c: Vector3i = main.find_spot("hut", Vector2(x[0], x[1]))
		main.place_structure("hut", c, 0)
	main.place_structure("workbench", main.plot_cell("workbench"), 0)
	var d: Dictionary = main.save_data()
	d.merchant = true
	d.npcs = {"Boy": {"stage": 2, "talked": true, "hp": 90.0}, "Old Man": {"stage": 1, "talked": false, "hp": 80.0}}
	d.structures.append({"id": "well", "cell": Vector3i(5, main.h_at(5, 1), 1), "hp": 400.0, "level": 1, "rp": 0, "by": "", "rot": 3})
	for e in d.structures:
		if e.id == "workbench":
			e.cell = Vector3i(5, main.h_at(5, -3), -3)   # alter Platz
	d.game.quest_ver = 2
	d.game.npc_progress = {"Boy": [2, true], "Old Man": [1, false]}
	d.game.quests = {"Boy": {"stone": 5}}
	d.game.blueprints = ["bread", "baked_potato", "wood_block", "sword", "well", "hut"]
	d.game.xp_unlocked = false
	for s in get_tree().get_nodes_in_group("structures"):
		if not s.has_meta("rival"):
			main.remove_structure(s)
	await get_tree().process_frame
	main._load_rest(d)
	await get_tree().process_frame
	var tot = main.get_node("Camp/Totem")
	tot._skip_known()
	var wells := get_tree().get_nodes_in_group("water_sources").filter(func(s): return s.id == "well" and not s.has_meta("rival"))
	print("TEST alt: haendler=", main.has_node("Haendler"), " markt=", main.market_center(), " brunnen=", wells.map(func(s): return [s.position, main.in_market(s.position)]),
		" werkbank=", main.has_structure("workbench"), " quests=", Game.quests, " stage=", tot.stage, " hp=", tot.hp, " faustkeil=", "hand_axe" in Game.blueprints)
	print("TEST alt huetten im markt: ", main.camp_progress())
	# neuer Stand: Rohstoffstand wartet noch
	main.camp_level = 2
	main.place_structure("resource_stall", main.find_spot("resource_stall", Vector2(main.market_center().x, main.market_center().z)), 1)
	main.stall("resource_stall").set_meta("built", main.clock() - 10.0)
	tot.hp = 700.0
	tot.stage = 3
	var n: Dictionary = main.save_data()
	for s in get_tree().get_nodes_in_group("structures"):
		if not s.has_meta("rival"):
			main.remove_structure(s)
	await get_tree().process_frame
	main._market_tick(true)
	main._load_rest(n)
	main._market_tick(true)
	print("TEST neu: haendler=", main.has_node("Haendler"), " rohstoff=", main.has_node("Markthaendler"), " wartet=", main.stall_wait(main.stall("resource_stall")), " hp=", tot.hp, " stage=", tot.stage)
	# Rohstoffe: fremde Lager bauen weiter mit dem größeren Brunnen
	print("TEST DONE")
	get_tree().quit()
