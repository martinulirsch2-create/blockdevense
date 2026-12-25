extends Node
## Mehrspieler: Der Gast reißt ein volles Lager ab, der Host einen Altar mit Stab; bei beiden liegt alles genau einmal (mit mp_inhalt_join).

static func lying(t: SceneTree) -> Dictionary:
	var out := {}
	for d in t.get_nodes_in_group("drops"):
		if not d.is_queued_for_deletion():
			out[d.item] = out.get(d.item, 0) + d.amount
	return out


func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(get_tree().quit)
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 8.0
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(4.0).timeout
	main.player.global_position = Vector3(30, main.ground_y(30, 30) + 0.5, 30)
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var s: Node = main.structures[main.plot_cell("storage")]
	s.inv.add("pebble", 37)
	for i in 100:
		await get_tree().create_timer(0.3).timeout
		if not is_instance_valid(s):
			break
	await get_tree().create_timer(1.0).timeout
	print("TEST host nach Lager ", lying(get_tree()).get("pebble", 0))
	var c := Vector3i(9, 0, 9)
	c.y = main.h_at(c.x, c.z)
	main.place_structure("altar", c, 0)
	var a: Node = main.structures[c]
	a.set_meta("wands", [["wand_fire", 12.0, 3]])
	await get_tree().create_timer(1.0).timeout
	a.take_damage(1.0e6)
	await get_tree().create_timer(4.0).timeout
	print("TEST host Stab ", lying(get_tree()).get("wand_fire", 0))
	print("TEST DONE")
	get_tree().quit()
