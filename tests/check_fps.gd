extends Node
## FPS an typischen Stellen (Lager, Wiese, Wald), Kamera auf Augenhöhe.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var p: Node3D = main.player
	for spot in [Vector2(0, 14), Vector2(40, 40), Vector2(-60, 30), Vector2(80, -70)]:
		p.global_position = Vector3(spot.x, main.ground_y(spot.x, spot.y) + 0.2, spot.y)
		await get_tree().create_timer(1.5).timeout
		var f0 := Engine.get_frames_drawn()
		var t0 := Time.get_ticks_msec()
		await get_tree().create_timer(3.0).timeout
		print("TEST fps ", spot, " ", snappedf((Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0), 0.1))
	get_tree().quit()
