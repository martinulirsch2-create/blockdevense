extends Node
## Bildschirmfoto: Palisaden-Ecke (nicht headless starten).

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	main.hour = 10.0
	await get_tree().process_frame
	var y: int = main.h_at(3, 3)
	var p = main.player
	p.global_position = Vector3(4, y + 0.2, 8)
	main.place_structure("palisade", Vector3i(2, y, 3), 1)   # quer (links, wird zur Ecke)
	for x in [3, 4, 5]:
		main.place_structure("palisade", Vector3i(x, y, 3), 0)
	main.place_structure("palisade", Vector3i(2, y, 4), 1)   # zweite quer -> Ecke mit Arm nach vorn
	p.look_at(Vector3(3.5, y + 1, 3.5))
	p.rotation.x = 0
	p.cam.rotation.x = -0.25
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_PATH"))
	print("SHOT saved")
	get_tree().quit()
