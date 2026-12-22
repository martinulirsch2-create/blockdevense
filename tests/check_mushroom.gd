extends Node
## Rohe Pilze vergiften; Brunnen füllt Eimer; Pilzsuppe am Ofen gibt den Eimer zurück.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.5).timeout
	var p = main.player
	Game.add_item("mushroom", 5)
	p.hp = 90.0
	Game.hunger = 50.0
	p.attack_cd = 0.0
	p._eat("mushroom")
	await get_tree().create_timer(6.5).timeout
	print("TEST hp nach pilz ", p.hp, " (vorher 90)")
	main.place_structure("well", Vector3i(9, main.h_at(9, 1), 1), 3)
	var well = main.structures[Vector3i(9, main.h_at(9, 1), 1)]
	Game.add_item("bucket", 1)
	Game.thirst = 100.0
	print("TEST prompt ", well.get_prompt())
	well.interact(p)
	print("TEST wassereimer ", Game.count("water_bucket"), " eimer ", Game.count("bucket"))
	print("TEST fern ", Game.craft("mushroom_soup", false, false))
	print("TEST am ofen '", Game.craft("mushroom_soup", false, true), "'")
	print("TEST suppe ", Game.count("mushroom_soup"), " eimer zurueck ", Game.count("bucket"), " wassereimer ", Game.count("water_bucket"), " pilze ", Game.count("mushroom"))
	print("TEST rezept bekannt mit ofen ", Game.BLUEPRINT_EXTRAS.oven.has("mushroom_soup"))
	print("TEST DONE")
	get_tree().quit()
