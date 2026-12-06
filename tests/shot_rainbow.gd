extends Node
## Regenbogen nach dem Regen (vormittags und nachmittags).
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
	var fx = main.get_node("AmbientFx")
	for k in 2:
		main.hour = [9.0, 16.5][k]
		main._update_daylight()
		main.set_weather("rain")
		main.weather_k = 1.0
		main.weather_t = 999.0
		await get_tree().create_timer(0.3).timeout
		main.set_weather("clear")
		main.weather_k = 0.4
		await get_tree().create_timer(5.0).timeout
		var anti: Vector3 = -main.sun.global_transform.basis.z
		anti.y = 0.0
		cam.global_position = Vector3(0, main.CAMP_H + 3.0 + (14.0 if k == 0 else 0.0), 0)
		cam.look_at(cam.global_position + anti.normalized() + Vector3.UP * 0.35)
		await get_tree().create_timer(0.5).timeout
		fx.rainbow_t = 70.0   # voll eingeblendet
		await get_tree().create_timer(0.5).timeout
		print("TEST rainbow k=", k, " t=", snappedf(fx.rainbow_t, 0.1), " visible=", fx.rainbow.visible)
		get_viewport().get_texture().get_image().save_png(dir + "/rainbow_%d.png" % k)
	print("TEST DONE")
	get_tree().quit()
