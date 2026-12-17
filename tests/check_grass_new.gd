extends Node
## Neues Gras: Blender-Halme und Blumen, Gegenlicht, Wolkenschatten, Trampelspur mit Zurückfedern (SHOT_DIR).
func _ready() -> void:
	var S := OS.get_environment("SHOT_DIR")
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	var at := Vector3(18, 0, 18)
	var best := 9.0
	for z in range(-120, 121, 6):
		for x in range(-120, 121, 6):
			if Vector2(x, z).length() < 30 or not main.is_grass(x, z) or main.water_level(x, z) > -INF:
				continue
			var v: float = main.veg_noise.get_noise_2d(x + 0.5, z + 0.5)
			if v < best and main.grass_at.has(Vector2i(x, z)):
				best = v
				at = Vector3(x + 0.5, 0, z + 0.5)
	at.y = main.ground_y(at.x, at.z)
	p.global_position = at + Vector3(0, 0.1, 0)
	var tr = main.get_node_or_null("GrassTrample")
	print("TEST trample=", tr != null, " tuft meshes=", main.find_children("*", "MultiMeshInstance3D", true, false).size())
	var cam: Camera3D = get_viewport().get_camera_3d()
	await get_tree().create_timer(2.0).timeout
	var shot := func(name: String) -> void:
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(S + "/grass_" + name + ".png")
		print("TEST ", name, " fps=", Engine.get_frames_per_second(), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, "k")
	cam.global_position = at + Vector3(1.4, 0.8, 1.4)
	cam.look_at(at)
	await shot.call("close")
	cam.global_position = at + Vector3(-3, 5, -3)
	cam.look_at(at + Vector3(14, 0, 14))
	await shot.call("wide")
	# Spur: ein "Fuß" läuft 5 m geradeaus
	var foot := Node3D.new()
	main.add_child(foot)
	for i in 50:
		var q := at + Vector3(-2.5 + i * 0.1, 0, 0.5)
		q.y = main.ground_y(q.x, q.z)
		foot.global_position = q
		tr._stamp(foot)
		await get_tree().process_frame
	cam.global_position = at + Vector3(0, 2.2, 3.2)
	cam.look_at(at + Vector3(0, 0, 0.5))
	await shot.call("trample_0s")
	await get_tree().create_timer(1.6).timeout
	await shot.call("trample_2s")
	await get_tree().create_timer(4.0).timeout
	await shot.call("trample_6s")
	main.hour = 17.6   # Gegenlicht am späten Nachmittag
	await get_tree().create_timer(0.5).timeout
	var sun: DirectionalLight3D = main.sun
	var to_sun := sun.global_transform.basis.z
	cam.global_position = at + Vector3(0, 0.6, 0) - Vector3(to_sun.x, 0, to_sun.z).normalized() * 2.5
	cam.look_at(cam.global_position + Vector3(to_sun.x, 0.0, to_sun.z).normalized() * 3.0 + Vector3(0, -0.25, 0))
	print("TEST sun_glow=", RenderingServer.global_shader_parameter_get("sun_glow"), " sun_elev_deg=", rad_to_deg(asin(to_sun.y)))
	cam.global_position.y = at.y + 1.6
	cam.look_at(cam.global_position + Vector3(to_sun.x, 0.0, to_sun.z).normalized() * 3.0 + Vector3(0, -0.9, 0))
	main.set_process(false)
	RenderingServer.global_shader_parameter_set("sun_glow", Vector4(to_sun.x, to_sun.y, to_sun.z, 0.8))
	await shot.call("backlit")
	RenderingServer.global_shader_parameter_set("sun_glow", Vector4(to_sun.x, to_sun.y, to_sun.z, 0.0))
	main.set_process(false)
	await shot.call("backlit_off")
	print("TEST DONE")
	get_tree().quit()
