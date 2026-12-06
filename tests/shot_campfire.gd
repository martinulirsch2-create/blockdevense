extends Node
## Lagerfeuer bei Tag und Nacht.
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
	cam.global_position = Vector3(3.2, main.CAMP_H + 1.8, 3.2)
	cam.look_at(Vector3(0, main.CAMP_H + 1.2, 0))
	for h in [21.5, 13.0]:
		main.hour = h
		main._update_daylight()
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/campfire_%d.png" % int(h))
	print("TEST sparks=", main.get_node("Camp/CampSparks") != null)
	print("TEST DONE")
	get_tree().quit()
