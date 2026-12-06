extends Node
## Sternschnuppe am Nachthimmel.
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
	main.hour = 23.5
	main._update_daylight()
	var fx = main.get_node("AmbientFx")
	cam.global_position = Vector3(0, main.CAMP_H + 3.0, 0)
	fx._meteor_t = 0.0
	await get_tree().create_timer(0.2).timeout
	print("TEST meteor started=", not fx._meteor.is_empty(), " sky_k=", snappedf(fx._sky_k, 0.01))
	var m: Dictionary = fx._meteor
	cam.look_at(cam.global_position + (m.from + m.dir * 0.25).normalized())
	await get_tree().create_timer(0.25).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/meteor.png")
	await get_tree().create_timer(1.5).timeout
	print("TEST meteor done=", fx._meteor.is_empty(), " visible=", fx.meteor.visible)
	print("TEST DONE")
	get_tree().quit()
