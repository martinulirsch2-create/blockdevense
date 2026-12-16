extends Node
## Werkzeug bricht beim Holzfällen: kein Absturz, Arbeiter lässt danach das Ziel los.
func _ready() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var w = main.spawn_worker("Test", {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5}, true)
	var tree = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.has_method("chop") and t.hp > 0:
			tree = t
			break
	print("TEST worker=", w != null, " tree=", tree != null)
	w.job = "wood"
	w.gear.tool = "axe"
	w.tool_wear = Game.max_wear("axe") - 1
	w.target = tree
	w.work_t = 0.99
	w._work(0.5)
	print("TEST after hit target_now=", w.target != null, " tool=", w.gear.tool)
	await get_tree().process_frame
	print("TEST next frame target=", w.target)
	print("TEST DONE")
	get_tree().quit()
