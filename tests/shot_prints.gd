extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var dir := OS.get_environment("SHOT_DIR")
	main.hour = 12.0
	var p = main.player
	var spot := Vector2(-4, -244)
	p.global_position = Vector3(spot.x, main.top_y(spot.x, spot.y) + 0.3, spot.y)
	p.rotation.y = PI / 2
	await get_tree().create_timer(0.6).timeout
	p.cam.rotation.x = -1.0
	var q: Vector3 = p.global_position + Vector3(-1.5, 0, 0)
	print("TEST dbg biome=", main.biome_amount(q.x, q.z, main.BIOME_SNOW), " water=", main.water_level(q.x, q.z), " top=", main.top_y(q.x, q.z), " py=", q.y)
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.8, q + Vector3.DOWN * 1.2))
	print("TEST ray=", hit.get("position"), " col=", hit.get("collider"), " layer=", hit.collider.collision_layer if hit else -1)
	for i in 6:
		main.snow_print(p.global_position + Vector3(-1.5 - i * 0.5, 0, (i % 2) * 0.3 - 0.15), PI / 2, 1 if i % 2 else -1)
	var a: Vector3 = main._prints.get_instance_transform(0).origin
	print("TEST p0=", a, " player=", p.global_position, " cam=", p.cam.global_position, " camrot=", p.cam.global_rotation)
	for k in 6:
		print("TEST inst", k, " ", main._prints.get_instance_transform(k), " col=", main._prints.get_instance_color(k))
	# Höhentest: drei Abdrücke angehoben
	for k in 3:
		var tf: Transform3D = main._prints.get_instance_transform(k)
		tf.origin.y += [0.0, 0.15, 0.4][k]
		main._prints.set_instance_transform(k, tf)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/prints2.png")
	get_tree().quit()
