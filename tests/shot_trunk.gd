extends Node
## Stämme von Birke und Fichte aus der Nähe (Rinde, Wurzeln, Unebenheiten). SHOT_DIR.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 10.0
	main.trickle_timer = 9999.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	for kind in [1, 2]:
		var at := Vector2i(6 + kind * 6, 14)
		var t: Node3D = main.spawn_tree(at.x, at.y, kind)
		var tp := t.global_position
		p.global_position = tp + Vector3(0, 1, 5)
		for g in get_tree().get_nodes_in_group("harvest_wood"):
			if g != t and g.global_position.distance_to(tp) < 9.0:
				g.visible = false
		await get_tree().create_timer(2.0).timeout
		for v in 2:
			cam.global_position = tp + (Vector3(-2.2, 1.3, -1.4) if v == 0 else Vector3(-4.2, 1.8, -2.6))
			cam.look_at(tp + Vector3(0, 0.9 if v == 0 else 2.2, 0))
			await get_tree().create_timer(0.4).timeout
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/trunk_%d%d.png" % [kind, v])
		print("TEST stamm ", kind, " halbmesser ", main._tree_norm[kind].trunk_r)
	print("TEST DONE")
	get_tree().quit()
