extends Node
## Gras nah an Burg/Feindlager/Ruine. SHOT_DIR = Zielordner.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 10.5
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var spots := [["cave", Vector2(main.caves[0].center), main.castle_style(main.caves[0]).r + 6.0], ["camp", Vector2(main.camps[0].center), main.CAMP_RING + 6.0], ["ruin", Vector2(main.ruins[0].center), 10.0]]
	for s in spots:
		var c: Vector2 = s[1]
		var e: Vector2 = c + Vector2(s[2], 3.0)
		p.global_position = Vector3(c.x, 60, c.y)
		await get_tree().create_timer(1.2).timeout
		cam.global_position = Vector3(e.x, main.ground_y(e.x, e.y) + 1.8, e.y)
		cam.look_at(Vector3(c.x, main.ground_y(c.x, c.y) + 1.0, c.y))
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/" + s[0] + ".png")
	print("TEST DONE")
	get_tree().quit()
