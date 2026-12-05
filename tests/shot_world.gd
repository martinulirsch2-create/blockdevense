extends Node
## Bildschirmfoto der Landschaft (nicht headless starten).

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	main.hour = 10.0
	await get_tree().process_frame
	var p = main.player
	p.global_position = Vector3(0.5, main.h_at(0, 0) + 1.5, 10)
	p.rotation.y = 0.6
	p.cam.rotation.x = float(OS.get_environment("PITCH"))
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_PATH"))
	print("SHOT saved")
	get_tree().quit()
