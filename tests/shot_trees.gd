extends Node
## Bäume aus der Nähe (SHOT_DIR/trees<BD_TAG>.png); BD_TREE_FULL=1 = Originalmodelle.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var p = main.player
	var best: Node3D = null
	for n in get_tree().get_nodes_in_group("harvest_wood"):
		if n.global_position.distance_to(Vector3(40, 0, 40)) < 30 and (best == null or n.global_position.distance_to(Vector3(40, 0, 40)) < best.global_position.distance_to(Vector3(40, 0, 40))):
			best = n
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	cam.global_position = best.global_position + Vector3(1.8, 2.2, 1.8)
	cam.look_at(best.global_position + Vector3(0, 2.4, 0))
	p.global_position = best.global_position + Vector3(9, 0.5, 9)
	main.hour = 12.0
	await get_tree().create_timer(2.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/trees" + OS.get_environment("BD_TAG") + ".png")
	get_tree().quit()
