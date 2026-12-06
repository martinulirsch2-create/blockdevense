extends Node
## Mehrspieler-Test (Host) für Verlassen und Wiederkommen: Welt starten und warten.
## Zusammen mit tests/mp_rejoin.tscn in einem zweiten Fenster starten.

func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST rhost ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 10.0
	Game.give_axe()
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	var joins := [0]
	Game.announced.connect(func(t): if "beigetreten" in t:
		joins[0] += 1
		print("TEST rhost: ", t))
	var t := 0.0
	while joins[0] < 2 and t < 170.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
	print("TEST rhost after 2nd join: saves=", Net.guest_saves.keys(), " seeds_saved=", Net.guest_saves.get("Rückkehrer", {}).get("game", {}).get("inventory", {}).get("seed_wheat", -1))
	await get_tree().create_timer(25.0).timeout
	get_tree().quit()
