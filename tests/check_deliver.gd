extends Node
## Holzfäller bringt Holz ins Werkstofflager, nicht in den Rucksack des Spielers.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.player.global_position = Vector3(60, 40, 60)
	var sc: Vector3i = main.plot_cell("storage")
	main.place_structure("storage", sc, 0)
	var store = get_tree().get_nodes_in_group("storages")[0]
	var w = main.spawn_worker("K", {}, true)
	w.gear.tool = "axe"
	w.set_job("wood", true)
	var tr: Node3D = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if tr == null or t.global_position.length() < tr.global_position.length():
			tr = t
	w.set_area({"circle": Vector2(tr.global_position.x, tr.global_position.z), "r": 12.0})
	main.hour = 8.0
	var inv0 := Game.inventory.duplicate()
	Engine.time_scale = 6.0
	await get_tree().create_timer(300.0).timeout
	var gain := {}
	for k in Game.inventory:
		if Game.inventory[k] != inv0.get(k, 0):
			gain[k] = Game.inventory[k] - inv0.get(k, 0)
	print("TEST store wood=", store.inv.count("wood"), " stick=", store.inv.count("stick"), " sapling=", store.inv.count("sapling"), " carry=", w.carry, " player_gain=", gain)
	print("TEST act ", w.activity(), " pos ", w.global_position, " hour ", main.hour)
	print("TEST drops ", get_tree().get_nodes_in_group("drops").size())
	print("TEST DONE")
	get_tree().quit()
