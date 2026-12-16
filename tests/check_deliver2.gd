extends Node
## Spielstand des Spielers (Kopie) laden und schauen, wohin der Holzfäller liefert.
func _ready() -> void:
	Game.save_path = "user://test_save_tmp.dat"   # nie in echte Spielstände schreiben
	Game.load_path = OS.get_environment("SAVE_COPY")
	Game.load_pending = true
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.set_process(true)
	var stores := get_tree().get_nodes_in_group("storages")
	var w = get_tree().get_nodes_in_group("workers")[0]
	print("TEST stores ", stores.size(), " worker job=", w.job, " area=", w.area, " tool=", w.gear.tool, " act=", w.activity(), " carry=", w.carry)
	print("TEST slots ", stores[0].inv.slots, " level ", stores[0].level, " allowed ", stores[0].inv.allowed)
	var s0: int = stores[0].inv.count("wood") if not stores.is_empty() else -1
	var p0 := Game.count("wood")
	Engine.time_scale = 6.0
	for i in 1:
		await get_tree().create_timer(30.0).timeout
		print("TEST t", i, " act=", w.activity(), " carry=", w.carry, " store_wood=", stores[0].inv.count("wood") - s0 if not stores.is_empty() else -1, " player_wood=", Game.count("wood") - p0, " drop=", w._drop_store())
	print("TEST DONE")
	get_tree().quit()
