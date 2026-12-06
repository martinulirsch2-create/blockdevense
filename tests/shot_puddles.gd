extends Node
## Pfützen bei Regen und nach dem Regen.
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
	main.hour = 13.0
	main._update_daylight()
	var fx = main.get_node("AmbientFx")
	main.set_weather("rain")
	main.weather_k = 1.0
	main.weather_t = 999.0
	fx.wet = 1.0
	cam.global_position = Vector3(3, main.CAMP_H + 2.6, 12)
	cam.look_at(cam.global_position + Vector3(0.3, -0.45, 1.0))
	await get_tree().create_timer(1.0).timeout
	print("TEST puddles n=", fx.puddles.multimesh.visible_instance_count, " visible=", fx.puddles.visible)
	get_viewport().get_texture().get_image().save_png(dir + "/puddles_rain.png")
	main.set_weather("clear")
	main.weather_k = 0.0
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/puddles_after.png")
	fx.wet = 0.01
	await get_tree().create_timer(0.3).timeout
	print("TEST dry visible=", fx.puddles.visible)
	print("TEST DONE")
	get_tree().quit()
