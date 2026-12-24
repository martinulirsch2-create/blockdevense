extends Node
## Vier Nahkämpfer gegen einen stehenden Spieler: verteilen sie sich um ihn, und wie oft treffen sie? Vergleich mit abgeschaltetem Umringen.


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.hour = 12.0
	var p = m.player
	p.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var at := Vector3(14, 0, 14)
	at.y = m.ground_y(at.x, at.z) + 0.05
	p.global_position = at
	for run in 2:
		p.hp = 1e6
		var foes := []
		for k in 4:
			var e = m._spawn_enemy("orc", at + Vector3(7.0 + k * 0.4, 0.3, -1.5 + k))
			e.set_level(1)
			foes.append(e)
			if run == 1:
				e.strafe_t = 1e9   # Umringen aus
				e.strafe = 0.0
		await get_tree().create_timer(4.0).timeout
		var hp0: float = p.hp
		await get_tree().create_timer(12.0).timeout
		var angs := foes.filter(func(e): return is_instance_valid(e)).map(func(e): return fposmod(atan2(e.global_position.z - at.z, e.global_position.x - at.x), TAU))
		angs.sort()
		var gap := 0.0
		for i in angs.size():
			gap = maxf(gap, fposmod(angs[(i + 1) % angs.size()] - angs[i], TAU))
		print("TEST ", "mit" if run == 0 else "ohne", " Umringen: größte Lücke ", roundi(rad_to_deg(gap)), " Grad, Schaden/s ", snappedf((hp0 - p.hp) / 12.0, 0.1), " Abstand ", foes.map(func(e): return snappedf(e.global_position.distance_to(at), 0.1)))
		if run == 0 and DisplayServer.get_name() != "headless":
			for x in m.find_children("*", "CanvasLayer", true, false):
				x.visible = false
			var cam := Camera3D.new()
			m.add_child(cam)
			cam.global_position = at + Vector3(4, 5, 4)
			cam.look_at(at + Vector3.UP * 0.6)
			cam.current = true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_ri.jpg", 0.92)
		for e in foes:
			e.queue_free()
		await get_tree().create_timer(0.5).timeout
	get_tree().quit()
