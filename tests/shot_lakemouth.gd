extends Node
## Bachmündungen von schräg oben: SHOT_DIR/mouth_*.png (BD_SEED)
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.hour = 11.0
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var n := 0
	for st in main.streams:
		for k in [st.hi, st.lo]:
			if k < 0 or n >= 9:
				continue
			var l: Dictionary = main.lakes[k]
			var best := Vector2i.ZERO
			for c in st.cells:
				if best == Vector2i.ZERO or main.lake_d(l, c.x, c.y) < main.lake_d(l, best.x, best.y):
					best = c
			var b := Vector3(best.x, l.h, best.y)
			var out: Vector3 = (b - Vector3(l.center.x, l.h, l.center.y)).normalized()
			main.player.global_position = b + Vector3.UP * 3
			cam.global_position = b + out * 6.5 + Vector3(-out.z, 0, out.x) * 4.0 + Vector3.UP * 5.5
			cam.look_at(b - out * 1.0)
			await get_tree().create_timer(1.3).timeout
			var im := get_viewport().get_texture().get_image()
			im.resize(800, 450)
			im.save_png(OS.get_environment("SHOT_DIR") + "/mouth_%d.png" % n)
			n += 1
	print("TEST DONE")
	get_tree().quit()
