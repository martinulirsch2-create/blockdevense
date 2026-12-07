extends Node
## Spielregel "Beim Tod": behalten, fallen lassen (Beutel an der Todesstelle) oder verlieren.

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var p = main.player
	for mode in [0.0, 1.0, 2.0]:
		Game.rules["death"] = mode
		for d in get_tree().get_nodes_in_group("drops"):
			d.free()
		Game.add_item("wood", 7)
		Game.add_item("sword", 1)
		Game.put_in_hotbar("sword")
		p.global_position += Vector3(25, 0, 0)
		var at: Vector3 = p.global_position
		p.take_damage(9999.0)
		await get_tree().process_frame
		var drops := get_tree().get_nodes_in_group("drops").filter(func(d): return d.global_position.distance_to(at) < 6.0)
		print("TEST death mode=", mode, " wood=", Game.count("wood"), " sword=", Game.count("sword"),
			" hotbar_sword=", Game.hotbar.has("sword"), " drops_at_death=", drops.map(func(d): return [d.item, d.amount]), " hp=", p.hp)
		Game.inventory.clear()
	print("TEST DONE")
	get_tree().quit()
