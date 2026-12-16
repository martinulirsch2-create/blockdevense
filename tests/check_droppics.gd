extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var p = main.player
	var f: Vector3 = p.global_position - p.global_basis.z * 2.0
	main.drop_items(f + Vector3(-0.6, 1, 0), {"hide": 3})
	main.drop_items(f + Vector3(0.6, 1, 0), {"pitch": 3})
	p.cam.rotation.x = -0.6
	await get_tree().create_timer(2.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/drops.png")
	print("TEST DONE")
	get_tree().quit()
