extends Node
## Verfolgung: Spieler läuft hin und her, Orks sollen ihm hinterher statt an die alte Stelle. Danach Wolkenbilder je Wetter.
func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 12.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	var foes := []
	for i in 14:
		var x := -13.0 + i * 2.0
		foes.append(main._spawn_enemy(["orc", "rat", "skeleton"][i % 3], Vector3(x, main.ground_y(x, 22.0) + 0.5, 22.0)))
	for e in foes:
		e.provoked = 999.0
		e.provoker = p
	var t := 0.0
	var off := 0
	var n := 0
	var ang := 0.0
	var worst := 0.0
	while t < 14.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if "hp" in p:
			p.hp = 100.0
		var x := 9.0 * sin(t * 0.65)   # bis rund 6 m/s
		p.global_position = Vector3(x, main.ground_y(x, 11.0) + 0.1, 11.0)
		worst = maxf(worst, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		for e in foes:
			if not is_instance_valid(e) or e.hp <= 0 or t < 1.5:
				continue
			var v := Vector2(e.velocity.x, e.velocity.z)
			var d := Vector2(p.global_position.x - e.global_position.x, p.global_position.z - e.global_position.z)
			if v.length() < 1.0 or d.length() < 2.0:
				continue
			n += 1
			var a := absf(rad_to_deg(v.angle_to(d)))
			ang += a
			if a > 40.0:
				off += 1
	print("TEST verfolgung: falsche richtung ", roundi(100.0 * off / maxi(n, 1)), " %, mittlere abweichung ", roundi(ang / maxi(n, 1)), " grad, n=", n, " physik max ms=", snappedf(worst, 0.1))
	for e in foes:
		if is_instance_valid(e):
			e.queue_free()
	if OS.get_environment("SHOT_DIR") != "":
		var cam := Camera3D.new()
		cam.fov = 80.0
		cam.far = 900.0
		main.add_child(cam)
		cam.global_position = Vector3(0, main.ground_y(0, 0) + 4.0, 0)
		cam.look_at(cam.global_position + Vector3(1, 0.45, 0.4))
		cam.make_current()
		for wx in ["clear", "rain", "storm"]:
			main.weather = wx
			main.weather_t = 999.0
			main.weather_k = 0.0 if wx == "clear" else 1.0
			main.weather_storm_k = 1.0 if wx == "storm" else 0.0
			await get_tree().create_timer(1.0).timeout
			var img := get_viewport().get_texture().get_image()
			img.resize(960, 540)
			img.save_png(OS.get_environment("SHOT_DIR") + "/sky_%s.png" % wx)
			print("TEST ", wx, " wolken sichtbar=", main.clouds.filter(func(c): return c.visible).size(), " fps=", Engine.get_frames_per_second())
	print("TEST DONE")
	get_tree().quit()
