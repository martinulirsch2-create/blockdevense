extends Node
## Nordlicht am Nordhimmel in einer Nordlicht-Nacht.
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
	main.hour = 23.0
	main._update_daylight()
	var fx = main.get_node("AmbientFx")
	var nights := 0
	for d in range(1, 31):
		main.day_count = d
		if fx.aurora_night():
			nights += 1
	main.day_count = 1
	while not fx.aurora_night():
		main.day_count += 1
	print("TEST aurora nights_of_30=", nights, " first=", main.day_count)
	cam.global_position = Vector3(0, main.CAMP_H + 3.0, 0)
	cam.look_at(cam.global_position + Vector3(0, 0.3, -1))
	fx._aurora_k = 0.99
	await get_tree().create_timer(0.5).timeout
	print("TEST aurora visible=", fx.aurora.visible, " k=", snappedf(fx._aurora_k, 0.01), " sky_k=", snappedf(fx._sky_k, 0.01))
	get_viewport().get_texture().get_image().save_png(dir + "/aurora.png")
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/aurora2.png")
	main.hour = 12.0
	main._update_daylight()
	await get_tree().create_timer(1.0).timeout
	print("TEST aurora day k=", snappedf(fx._aurora_k, 0.01))
	print("TEST DONE")
	get_tree().quit()
