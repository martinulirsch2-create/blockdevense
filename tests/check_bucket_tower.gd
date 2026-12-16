extends Node
## Eimer (Wasser/Pech), Steinicon, Gegner greifen erst den Bogenturm an.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var p = main.player
	# Eimer in der Hotbar
	Game.add_item("bucket", 1)
	Game.put_in_hotbar("bucket")
	var slot := Game.hotbar.find("bucket")
	var pit = get_tree().get_nodes_in_group("pitch_pits")[0]
	pit.charges = 5
	pit.interact(p)
	print("TEST pech: bucket=", Game.count("bucket"), " voll=", Game.count("pitch_bucket_full"), " hotbar=", Game.hotbar[slot], " pitch_count=", Game.count("pitch"))
	pit.interact(p)
	print("TEST zweites schoepfen (eimer voll): voll=", Game.count("pitch_bucket_full"))
	Game.remove_items({"pitch": 1})
	print("TEST pech verbraucht: bucket=", Game.count("bucket"), " voll=", Game.count("pitch_bucket_full"), " lose=", Game.inventory.get("pitch", 0), " hotbar=", Game.hotbar[slot])
	# Wasser + Pilzsuppe
	Game.thirst = 100.0
	var well = null
	main.place_structure("well", Vector3i(6, main.h_at(6, 6), 6), 0)
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "well":
			well = s
	well.interact(p)
	print("TEST wasser: hotbar=", Game.hotbar[slot], " wassereimer=", Game.count("water_bucket"))
	Game.add_item("mushroom", 3)
	print("TEST suppe: ", Game.craft("mushroom_soup", false, true), " hotbar=", Game.hotbar[slot], " eimer=", Game.count("bucket"), " suppe=", Game.count("mushroom_soup"))
	print("TEST stein icon: ", main.get_node("HUD").model_icon("stone") is ImageTexture if main.has_node("HUD") else load("res://scripts/hud.gd").model_icon("stone") is ImageTexture)
	# Bogenturm
	var ac := Vector3i(10, main.h_at(10, 4), 4)
	main.place_structure("archer_tower", ac, 0)
	var at = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "archer_tower":
			at = s
	Game.add_item("bow", 1)
	p.man(at)
	var e = main._spawn_enemy("orc", p.global_position + Vector3(5, 0, 0))
	e.provoked = 5.0
	e.provoker = p
	print("TEST ziel mit turm: ", e._pick_target() == at)
	var hp0: float = at.hp
	var php: float = p.hp
	for i in 20:
		await get_tree().create_timer(1.0).timeout
	print("TEST nach 20s: turm hp ", hp0, " -> ", at.hp, "  spieler hp ", php, " -> ", p.hp, " abstand ", e.global_position.distance_to(at.global_position))
	at.hp = 0
	print("TEST ziel turm kaputt: ", e._pick_target() == p)
	print("TEST DONE")
	get_tree().quit()
