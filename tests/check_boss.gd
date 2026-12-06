extends Node


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var bosses := []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_meta("castle"):
			bosses.append(e)
	for b in bosses:
		print("TEST boss ", b.kind, " castle ", b.get_meta("castle"), " pos ", b.global_position.snapped(Vector3.ONE * 0.1), " ground ", main.h_at(floori(b.global_position.x), floori(b.global_position.z)), " visible ", b.visible, " phys ", b.is_physics_processing())
	# Spieler zur ersten Burg, ein paar Sekunden laufen lassen
	main.player.global_position = bosses[0].global_position + Vector3(0, 3, 20)
	for i in 300:
		await get_tree().physics_frame
	var dir := OS.get_environment("SHOT_DIR")
	main.player.set_physics_process(false)
	for b in bosses:
		var cc: Vector2 = Vector2(main.caves[b.get_meta("castle")].center)
		var bp: Vector3 = b.global_position
		var away := Vector3(cc.x - bp.x, 0, cc.y - bp.z).normalized()
		main.player.cam.global_position = bp + away * 6.0 + Vector3.UP * 1.8
		main.player.cam.look_at(bp + Vector3.UP * 1.0)
		await get_tree().create_timer(0.4).timeout
		if dir != "":
			get_viewport().get_texture().get_image().save_png(dir + "/boss_%d.png" % b.get_meta("castle"))
	for b in bosses:
		print("TEST later ", b.kind, " valid ", is_instance_valid(b), " pos ", b.global_position.snapped(Vector3.ONE * 0.1) if is_instance_valid(b) else Vector3.ZERO)
	print("TEST DONE")
	get_tree().quit()
