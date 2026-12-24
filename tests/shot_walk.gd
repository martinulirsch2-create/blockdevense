extends Node
## Suche nach Grafikfehlern: 16 beliebige Stellen der Welt in Augenhöhe, Bogen s_walk_<BD_PART>.jpg mit Koordinaten im Protokoll.
## BD_PART = Startwert; HOUR = Uhrzeit


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = float(OS.get_environment("HOUR")) if OS.get_environment("HOUR") != "" else 11.0
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hp = 1e7
	var cam := Camera3D.new()
	cam.fov = 68
	add_child(cam)
	cam.current = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + int(OS.get_environment("BD_PART"))
	var sheet := Image.create(640 * 4, 360 * 4, false, Image.FORMAT_RGB8)
	var n := 0
	var tries := 0
	while OS.get_environment("AT") == "" and n < 16 and tries < 400:
		tries += 1
		var x: float = rng.randf_range(-m.HALF + 12.0, m.HALF - 12.0)
		var z: float = rng.randf_range(-m.HALF + 12.0, m.HALF - 12.0)
		var e := Vector3(x, m.ground_y(x, z) + 1.7, z)
		var q := PhysicsPointQueryParameters3D.new()
		q.position = e
		if m.water_level(x, z) > m.ground_y(x, z) or not m.get_world_3d().direct_space_state.intersect_point(q, 1).is_empty():
			continue
		var d := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
		m.player.global_position = e
		cam.look_at_from_position(e, e + d * 10.0 + Vector3.DOWN * 1.2)
		await get_tree().create_timer(1.3).timeout
		await RenderingServer.frame_post_draw
		var g := get_viewport().get_texture().get_image()
		g.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		g.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(g, Rect2i(0, 0, 640, 360), Vector2i(n % 4 * 640, n / 4 * 360))
		print("TEST ", n, " ", Vector2(x, z).round(), " blick ", Vector2(d.x, d.z).snapped(Vector2.ONE * 0.01))
		n += 1
	if OS.get_environment("AT") != "":   # AT=x,z,dx,dz;…: diese Stellen groß
		var i := 0
		for p in OS.get_environment("AT").split(";"):
			var a := p.split_floats(",")
			var e := Vector3(a[0], m.ground_y(a[0], a[1]) + 1.6, a[1])
			m.player.global_position = e
			cam.look_at_from_position(e, e + Vector3(a[2], -0.3, a[3]))
			await get_tree().create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_at%d.jpg" % i, 0.93)
			i += 1
		get_tree().quit()
		return
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_walk_%s.jpg" % OS.get_environment("BD_PART"), 0.92)
	print("TEST DONE")
	get_tree().quit()
