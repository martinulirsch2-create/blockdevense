extends Node
## Rauch beim Bauen (Sägewerk). SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	await get_tree().create_timer(1.0).timeout
	var sc := Vector3i(12, 0, 10)
	sc.y = main.anchor_height("sawmill", sc)
	main.place_structure("sawmill", sc, 0)
	main.build_fx("sawmill", sc)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var c: Vector3 = main.structure_center("sawmill", sc)
	cam.global_position = c + Vector3(4.0, 3.0, 6.0)
	cam.look_at(c + Vector3.UP)
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/buildfx.png")
	await get_tree().create_timer(5.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/buildfx_after.png")
	print("TEST DONE")
	get_tree().quit()
