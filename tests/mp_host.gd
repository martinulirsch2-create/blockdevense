extends Node
## Mehrspieler-Test (Host): Welt starten, Palisade bauen, auf einen Mitspieler warten.
## Zusammen mit tests/mp_join.tscn in einem zweiten Fenster starten.

func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 15.0
	Game.add_money(77)
	Game.give_axe()
	Game.add_item("wood", 9)
	main.place_structure("palisade", Vector3i(14, main.h_at(14, 3), 3), 0)
	print("TEST host seed=", main.world_seed, " structs=", main.structures.size())
	Game.announced.connect(func(t): if "beigetreten" in t: print("TEST host saw join: ", t))
	await get_tree().create_timer(70.0).timeout
	print("TEST host peers=", multiplayer.get_peers())
	get_tree().quit()
