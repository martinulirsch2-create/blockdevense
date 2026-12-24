extends Node
## Zufällige Stellen der Welt auf Augenhöhe (BD_PART = Zufallszahl): s_ra_<n>.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var p: Node3D = m.player
	p.set_physics_process(false)
	p.visible = false
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 900
	add_child(cam)
	cam.current = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + int(OS.get_environment("BD_PART"))
	var n := 0
	while n < 12:
		var a := rng.randf() * TAU
		var r := rng.randf_range(20.0, m.HALF - 15.0)
		var c := Vector3(cos(a) * r, 0, sin(a) * r)
		if m.water_level(c.x, c.z) > -INF:
			continue
		c.y = m.ground_y(c.x, c.z)
		p.global_position = c
		m.hour = [8.0, 12.0, 16.5, 19.0][n % 4]
		cam.global_position = c + Vector3.UP * 1.7
		var best := 0.0
		var best_d := 0.0
		for k in 12:   # dorthin schauen, wo es am weitesten frei ist
			var d := Vector3(cos(k * TAU / 12.0), 0.0, sin(k * TAU / 12.0))
			var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + d * 60.0, 1))
			var free: float = hit.position.distance_to(cam.global_position) if hit else 60.0 + rng.randf() * 20.0
			if free > best_d:
				best_d = free
				best = k * TAU / 12.0
		cam.rotation = Vector3(-0.05, -best - PI / 2, 0)
		await get_tree().create_timer(2.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_ra_%02d.jpg" % n, 0.92)
		print("TEST ", n, " ", c.round(), " fps ", Engine.get_frames_per_second())
		n += 1
	get_tree().quit()
