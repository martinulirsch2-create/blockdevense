extends Node
## Krieger tragen nachts eine Fackel.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 22.5
	main._update_daylight()
	main.trickle_timer = 9999.0
	var p = main.player
	var ws := []
	for i in 2:
		var w = main.spawn_worker("K%d" % i, {}, true)
		w.set_job("warrior", true)
		ws.append(w)
	await get_tree().create_timer(1.0).timeout
	var w0 = ws[0]
	p.global_position = w0.global_position + Vector3(0, 1.0, 3.0)
	p.look_at(w0.global_position + Vector3(0, 1.0, 0))
	p.rotation.x = 0
	await get_tree().create_timer(0.6).timeout
	print("TEST torch night=", w0.torch_node.visible, " model=", w0.model_key)
	get_viewport().get_texture().get_image().save_png(dir + "/torch_night.png")
	main.hour = 12.0
	main._update_daylight()
	await get_tree().create_timer(0.3).timeout
	print("TEST torch day=", w0.torch_node.visible)
	w0.set_job("wood", true)
	main.hour = 22.5
	main._update_daylight()
	await get_tree().create_timer(0.3).timeout
	print("TEST torch lumberjack_night=", w0.torch_node.visible)
	print("TEST DONE")
	get_tree().quit()
