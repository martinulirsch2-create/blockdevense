extends Node
## Mehrspieler (Host): Forschung geteilt, Setzlinge gleich groß. Partner: mp23_join.
func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.finish_research("sawmill")   # vor dem Beitritt erforscht
	_plant(main, 100.0)
	print("TEST host ready")
	var t := 0.0
	while Net.remotes.is_empty() and t < 200.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(3.0).timeout
	main.finish_research("stonemason")
	main.place_structure("personal_chest", main.plot_cell("personal_chest"), 0)
	Game.chest_inv().add("iron", 5)
	main.place_structure("stone_wall", Vector3i(12, main.h_at(12, 3), 3), 0)
	main.structures[Vector3i(12, main.h_at(12, 3), 3)].take_damage(20.0)
	_plant(main, 200.0)   # wie ein Arbeiter: ohne eigene Nachricht
	main.ruins[0].cleared = true
	main.net_send("site_clear", ["ruins", 0])
	await get_tree().create_timer(12.0).timeout
	print("TEST host research=", Game.research.keys(), " bps=", "beam" in Game.blueprints)
	print("TEST host trees=", _trees())
	print("TEST host unix=", Time.get_unix_time_from_system())
	print("TEST host chest=", Game.chest_inv().contents(), " (soll nur Eisen sein)")
	await get_tree().create_timer(15.0).timeout
	get_tree().quit()


func _plant(main: Node, age: float) -> void:
	for i in 500:
		var q := Vector3(randi_range(-30, 30) + 0.5, 0, randi_range(-30, 30) + 0.5)
		q.y = main.h_at(floori(q.x), floori(q.z))
		if main.plant_sapling(q):
			get_tree().get_nodes_in_group("planted_trees")[-1].age = age
			return


func _trees() -> Array:
	return get_tree().get_nodes_in_group("planted_trees").map(func(t): return [t.get_meta("planted"), snappedf(t.age, 1.0), snappedf(t.scale.x, 0.01)])
