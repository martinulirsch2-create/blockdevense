extends Node
## Nachthimmel: Sterne und Mond.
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
	for k in 3:
		main.hour = [23.0, 2.0, 19.6][k]
		main._update_daylight()
		cam.global_position = Vector3(0, main.CAMP_H + 3.0, 0)
		var a := k * 2.1
		cam.look_at(cam.global_position + Vector3(cos(a), 0.55, sin(a)))
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/night_%d.png" % k)
	# zum Mond schauen
	main.hour = 0.5
	main._update_daylight()
	var md: Vector3 = main.moon.global_transform.basis.z
	cam.look_at(cam.global_position + md + Vector3.UP * 0.05)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/night_moon.png")
	print("TEST DONE")
	get_tree().quit()
