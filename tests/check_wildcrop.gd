extends Node
## Wildes Gemüse: einmal ernten, dann weg; bleibt nach Speichern/Laden weg.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var wild := get_tree().get_nodes_in_group("crops").filter(func(c): return not c.planted)
	var c = wild[0]
	var pos: Vector3 = c.global_position
	var n: int = c.harvest(true)
	await get_tree().process_frame
	print("TEST geerntet n=", n, " weg=", not is_instance_valid(c), " picked=", main.wild_picked.size(), " wild vorher=", wild.size())
	print("TEST nochmal da? ", main._find_near("crops", pos) != null)
	print("TEST DONE")
	get_tree().quit()
