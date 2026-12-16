extends Node
## Foto vom Bach nahe dem Lager (Wasser quer eben).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.hour = 12.0
	main.trickle_timer = 9999.0
	var best := Vector2i.ZERO
	var bd := INF
	for c in main.stream_cells:
		var d := Vector2(c).length()
		if d > 25.0 and d < bd:
			bd = d
			best = c
	var w: float = main.stream_cells[best]
	var dir: Vector2 = main.stream_dir.get(best, Vector2(1, 0))
	var side := Vector2(-dir.y, dir.x)
	var p = main.player
	var eye := Vector2(best) + Vector2(0.5, 0.5) + side * 5.0 - dir * 3.0
	p.global_position = Vector3(eye.x, maxf(main.ground_y(eye.x, eye.y), w) + 1.0, eye.y)
	p.look_at(Vector3(best.x + 0.5, w, best.y + 0.5))
	p.cam.rotation.x = -0.45
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/stream16.png")
	print("TEST stream cell=", best, " DONE")
	get_tree().quit()
