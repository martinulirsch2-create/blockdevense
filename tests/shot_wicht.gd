extends Node
## Bildschirmfoto der neuen Gegner im Spiel (nicht headless starten).

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var p = main.player
	var fwd: Vector3 = -p.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var kinds := ["skeleton_small", "skeleton", "skeleton_small", "witch"]
	for i in kinds.size():
		var pos: Vector3 = p.global_position + fwd * 4.5 + right * (i - 1.5) * 2.6
		pos.y = main.h_at(floori(pos.x), floori(pos.z)) + 0.2
		var e = main._spawn_enemy(kinds[i], pos)
		e.set_physics_process(false)
		e.global_position = pos
		e.look_at(p.global_position * Vector3(1, 0, 1) + Vector3(0, pos.y, 0), Vector3.UP, true)
		if kinds[i] == "troll":
			e.anim.play("attack")
			e.anim.seek(0.25, true)
			e.anim.pause()
	p.cam.rotation.x = -0.12
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_PATH"))
	print("SHOT saved")
	get_tree().quit()
