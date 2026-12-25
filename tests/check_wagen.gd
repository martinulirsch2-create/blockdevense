extends Node
## Überfallener Wagen, den niemand besucht hat: verschwindet samt seiner Wachen.
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	var n := get_tree().get_nodes_in_group("enemies").size()
	var r: Node = m.find_children("*", "Node", false, false).filter(func(x): return x.get_script() == preload("res://scripts/road_events.gd"))[0]
	r.start("wagon", Vector3(150, m.ground_y(150, 100), 100))
	var mit := get_tree().get_nodes_in_group("enemies").size()
	r.drop(r.events[-1].id)
	await get_tree().process_frame
	var nach := get_tree().get_nodes_in_group("enemies").size()
	print("TEST vorher ", n, " mit Wagen ", mit, " danach ", nach)
	assert(mit > n and nach == n)
	print("TEST DONE")
	get_tree().quit()
