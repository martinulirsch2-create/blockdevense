extends Node
## Bäume aus der Nähe (Äste/Laub dürfen nicht wie flache Scheiben wirken). SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var trees := get_tree().get_nodes_in_group("harvest_wood")
	trees.sort_custom(func(a, b): return a.global_position.length() < b.global_position.length())
	var i := 0
	for t in trees.slice(0, 40):
		if i >= 4:
			break
		if i > 0 and t.global_position.distance_to(trees[0].global_position) < 3.0:
			continue
		var tp: Vector3 = t.global_position
		p.global_position = tp + Vector3(0, 2, 6)
		await get_tree().create_timer(1.0).timeout
		cam.global_position = tp + Vector3(2.5, 1.7, 3.0) if i % 2 == 0 else tp + Vector3(1.2, 1.6, 1.8)
		cam.look_at(tp + Vector3(0, 3.5 if i % 2 == 0 else 5.0, 0))
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/tree%d.png" % i)
		i += 1
	print("TEST DONE")
	get_tree().quit()
