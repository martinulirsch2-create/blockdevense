extends Node
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dir := OS.get_environment("SHOT_DIR")
	Game.reset()
	preload("res://scripts/loading_screen.gd").go(get_tree())
	var shots := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
		var ls_alive := false
		for c in get_tree().root.get_children():
			if c is CanvasLayer and c.get_script() and c.get_script().resource_path.ends_with("loading_screen.gd"):
				ls_alive = true
				if Engine.get_process_frames() % 20 == 0:
					print(Time.get_ticks_msec() - t0, " ms phase ", c._phase, " fill ", snappedf(c._shown, 0.01), " fps ", Engine.get_frames_per_second(), " ts ", Engine.time_scale)
				if shots < 3 and (Time.get_ticks_msec() - t0) > shots * 400 + 50:
					get_viewport().get_texture().get_image().save_png(dir + "/loading_%d.png" % shots)
					print("shot ", shots, " fill ", c._shown, " phase ", c._phase)
					shots += 1
		if not ls_alive and Time.get_ticks_msec() - t0 > 500:
			print("loading screen gone after ", Time.get_ticks_msec() - t0, " ms, scene ", get_tree().current_scene.name if get_tree().current_scene else "none")
			break
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/loading_after.png")
	print("TEST DONE")
	get_tree().quit()
