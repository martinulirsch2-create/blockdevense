extends Node3D
## Birke allein (ohne Welt, schnell): nah am Stamm, Krone, Reihe in 10-90 m; Dreiecke je Entfernung zeigen die Fernfassung.
func _ready() -> void:
	var S := OS.get_environment("SHOT_DIR")
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	get_viewport().scaling_3d_scale = 0.5
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.74, 0.88)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.8, 0.9)
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var w = load("res://scripts/world.gd").new()
	var m: Mesh = w._new_tree_model(1)
	var nm: Dictionary = w._tree_norm[1]
	print("TEST stamm ", nm)
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	fl.mesh.size = Vector2(400, 400)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.25, 0.4, 0.16)
	fl.material_override = fm
	add_child(fl)
	var cam := Camera3D.new()
	cam.fov = 75
	add_child(cam)
	cam.current = true
	var put := func(p: Vector3, a: float) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.scale = Vector3.ONE * nm.k
		mi.rotation.y = a
		mi.position = p + (nm.off * nm.k).rotated(Vector3.UP, a)
		add_child(mi)
	put.call(Vector3.ZERO, 0.0)
	for v in [["stamm", Vector3(1.1, 1.6, 1.5), Vector3(0, 1.7, 0)], ["krone", Vector3(3.2, 1.7, 3.6), Vector3(0, 4.6, 0)], ["ganz", Vector3(6, 2.5, 7), Vector3(0, 4.2, 0)]]:
		cam.look_at_from_position(v[1], v[2])
		for i in 12:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(S + "/bm_%s.png" % v[0])
	for d in [10, 20, 30, 40, 60, 90]:
		cam.look_at_from_position(Vector3(0, 3, d), Vector3(0, 4, 0))
		for i in 4:
			await get_tree().process_frame
		print("TEST abstand ", d, " dreiecke ", RenderingServer.viewport_get_render_info(get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	for i in 14:
		put.call(Vector3(-20 + i * 3.4, 0, -8 - i * 6), i * 1.3)
	cam.look_at_from_position(Vector3(-14, 3, 10), Vector3(4, 4, -40))
	for i in 12:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(S + "/bm_reihe.png")
	w.free()
	print("TEST DONE")
	get_tree().quit()
