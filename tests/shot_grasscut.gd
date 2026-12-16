extends Node
## Gras mähen: vorher/nachher-Bild (das Gras drumherum muss stehen bleiben). SHOT_DIR.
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
	var tgt := Vector3(0, 0, 18)
	tgt.y = main.ground_y(tgt.x, tgt.z)
	p.global_position = tgt + Vector3(0, 3, 0)
	await get_tree().create_timer(1.5).timeout
	cam.global_position = tgt + Vector3(0, 1.7, 4)
	cam.look_at(tgt)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/cut_before.png")
	for i in 6:
		main.cut_grass(tgt + Vector3(i * 0.3 - 0.8, 0, 0))
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/cut_after.png")
	print("TEST DONE")
	get_tree().quit()
