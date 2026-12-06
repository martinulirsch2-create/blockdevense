extends Node
## Morgennebel an nebligen Tagen.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.far = 400
	main.add_child(cam)
	cam.current = true
	var foggy := -1
	for d in range(2, 12):
		main.day_count = d
		main.hour = 6.2
		if main.morning_mist() > 0.5:
			foggy = d
			break
	print("TEST foggy_day=", foggy)
	cam.global_position = Vector3(0, main.CAMP_H + 3.0, 0)
	cam.look_at(cam.global_position + Vector3(1, -0.05, 0.4))
	for h in [6.2, 10.0]:
		main.hour = h
		main._update_daylight()
		await get_tree().create_timer(0.6).timeout
		print("TEST hour=", h, " mist=", snappedf(main.morning_mist(), 0.01), " fog=", snappedf(main.env.fog_density, 0.001))
		get_viewport().get_texture().get_image().save_png(dir + "/mist_%d.png" % int(h))
	print("TEST DONE")
	get_tree().quit()
