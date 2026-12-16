extends Node
## Bauernhof, Bauer (Hacke, Samen aus dem Lebensmittellager), Jäger (Bogen, Pfeile aus dem Munitionslager), Werkzeug-Abnutzung.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.pause_menu._unlock_all()
	var p = main.player
	main.place_structure("food_storage", main.plot_cell("food_storage"), 0)
	main.place_structure("ammo_depot", main.plot_cell("ammo_depot"), 0)
	await get_tree().process_frame
	var fs = get_tree().get_nodes_in_group("food_storages")[0]
	var dep = get_tree().get_nodes_in_group("ammo_depots")[0]
	fs.inv.add("seed_carrot", 10)
	dep.inv.add("arrow", 40)
	var farmer = main.spawn_worker("Gunda", {"accuracy": 5, "speed": 9, "wood": 3, "stone": 3, "farm": 8})
	var hunter = main.spawn_worker("Jakob", {"accuracy": 8, "speed": 9, "wood": 3, "stone": 3, "farm": 3})
	await get_tree().process_frame
	farmer.set_job("farm", true, true)
	hunter.set_job("hunt", true, true)
	for w in [farmer, hunter]:
		w.hunger = 95.0
		w.thirst = 95.0
	print("TEST no_tool farmer='", farmer._missing(), "' hunter='", hunter._missing(), "'")
	farmer.gear.tool = "hoe"
	hunter.gear.tool = "bow"
	print("TEST no_farm farmer='", farmer._missing(), "' hunter_no_area='", hunter._missing(), "'")
	hunter.set_area({"circle": Vector2(10, -5), "r": 40.0})
	var hide0 := Game.count("hide")
	# Bauernhof
	var fc := Vector3i(8, 0, 8)
	main.place_structure("farmhouse", Vector3i(fc.x, main.anchor_height("farmhouse", fc), fc.z), 0)
	await get_tree().process_frame
	print("TEST farmhouses=", get_tree().get_nodes_in_group("farmhouses").size(), " farmer='", farmer._missing(), "'")
	var fh = get_tree().get_nodes_in_group("farmhouses")[0]
	p.global_position = fh.global_position + Vector3(0, 3, 10)
	p.look_at(fh.global_position + Vector3.UP)
	# Wild in die Nähe
	var deer = CharacterBody3D.new()
	deer.set_script(preload("res://scripts/animal.gd"))
	deer.setup("deer")
	deer.position = Vector3(14.5, main.h_at(14, -10) + 0.3, -9.5)
	main.add_child(deer)
	farmer.target = null
	hunter.target = null
	var seeds_ok := false
	for i in 120:
		await get_tree().create_timer(0.25).timeout
		if farmer.bag.count("seed_carrot") > 0:
			seeds_ok = true
		if not is_instance_valid(deer) or deer.hp <= 0:
			if fs.inv.count("meat") > 0:
				break
	_shot("farmhouse17")
	print("TEST farmer seeds_from_food=", seeds_ok, " store_left=", fs.inv.count("seed_carrot"))
	print("TEST hide_to_camp=", Game.count("hide") - hide0, " deer_left=", is_instance_valid(deer))
	print("TEST hunter deer_dead=", not is_instance_valid(deer) or deer.hp <= 0, " arrows_bag=", hunter.bag.count("arrow"), " depot=", dep.inv.count("arrow"), " meat_store=", fs.inv.count("meat"), " carry=", hunter.carry, " act=", hunter.activity())
	# Abnutzung bleibt am Werkzeug: abnehmen und wieder anlegen
	hunter.tool_wear = 50
	Game.add_item("bow", 1)
	Game.wear.erase("bow")
	hunter.unequip("tool")
	var w_store: int = Game.wear.get("bow", 0)
	hunter.equip("bow")
	print("TEST wear_kept store=", w_store, " back=", hunter.tool_wear)
	# Karte aufgedeckt (Regel)
	print("TEST map_before=", main.is_explored(150, 150))
	Game.rules["map"] = 0.0
	await get_tree().create_timer(0.3).timeout
	print("TEST map_after=", main.is_explored(150, 150), " easy=", Game.DIFFICULTIES[0][1].map)
	# Abnutzung: Bogen bricht nach dem nächsten Schuss
	hunter.tool_wear = int(Game.max_wear("bow")) - 1
	hunter._wear_tool()
	print("TEST broke tool='", hunter.gear.tool, "' why='", hunter._missing(), "' target=", hunter._find_target())
	print("TEST DONE")
	get_tree().quit()
