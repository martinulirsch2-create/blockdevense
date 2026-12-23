extends Node
## Läuft der Spieler durchs Tor die Treppe hinauf in den Hof jeder Burg? Kommt ein Arbeiter-Weg in die Grube des Steinbruchs
## und wieder heraus? Ragt Gelände durch das Steinbruch-Modell? Dazu Bilder der Königsburg (SHOT_DIR, nur mit Fenster).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.autosave_t = -1e9
	main.hour = 12.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	for g in main.castle_guns:
		g.process_mode = Node.PROCESS_MODE_DISABLED   # sonst erschießen sie die Testfigur
	var p = main.player
	p.hud.visible = false
	var shots := DisplayServer.get_name() != "headless"
	for ci in ([main.caves.size() - 1] if OS.get_environment("NUR_ENDBURG") == "1" else range(main.caves.size())):
		var m: Node3D = main.get_node("Burg%d" % (ci + 1))
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.global_position.distance_to(m.global_position) < 60.0:
				e.collision_layer = 0
		p.hp = 100.0
		p.global_position = m.to_global(Vector3(0.6, 0.6, 9.5))
		p.velocity = Vector3.ZERO
		p.look_at(Vector3(m.to_global(Vector3(0.6, 0, 0)).x, p.global_position.y, m.to_global(Vector3(0.6, 0, 0)).z), Vector3.UP)
		await get_tree().create_timer(1.0).timeout
		if shots:
			await _shot("tor_%d" % ci)
		Input.action_press("move_forward")
		var t := 0.0
		while t < 9.0 and m.to_local(p.global_position).z > 0.5:
			var ziel := m.to_global(Vector3(0.3, 0, -1))
			p.look_at(Vector3(ziel.x, p.global_position.y, ziel.z), Vector3.UP)
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		Input.action_release("move_forward")
		var l := m.to_local(p.global_position)
		for i in p.get_slide_collision_count():
			if l.z > 0.6:
				print("TEST   stößt an ", p.get_slide_collision(i).get_collider(), " normal ", p.get_slide_collision(i).get_normal().snapped(Vector3.ONE * 0.1))
		print("TEST tor ", main.castle_style(main.caves[ci]).name, " ", "OK" if l.z < 0.6 and l.y > 2.0 else "FEHLER", " ", l.snapped(Vector3.ONE * 0.1), " nach ", snappedf(t, 0.1), " s")
	var space := p.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	for qi in main.quarries.size():
		var q: Dictionary = main.quarries[qi]
		var body: Node3D = main.get_node("Quarry%d" % (qi + 1))
		var bad := 0
		var where := {}
		for x in range(-60, 61):
			for z in range(-60, 61):
				var v := Vector2(x, z) * 0.25
				if v.length() > 12.0:
					continue
				var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.center.x + v.x, q.h + 9, q.center.y + v.y), Vector3(q.center.x + v.x, q.h - 9, q.center.y + v.y), 1))
				if h and h.collider != body and not h.collider.has_meta("quarry") and h.collider != p:
					bad += 1
					where[h.collider.name] = true
		var up := Vector3(q.center.x + 24, 0, q.center.y + 3)
		up.y = main.ground_y(up.x, up.z)
		var down := Vector3(q.center.x + 1.5, main._quarry_y(Vector2i(q.center.x + 1, q.center.y) * 2 + Vector2i.ONE), q.center.y + 0.5)
		main.find_path(up, down, 2.4)
		var a: bool = main.nav_found
		main.find_path(down, up, 2.4)
		var b: bool = main.nav_found
		print("TEST steinbruch ", qi, " Boden ", snappedf(down.y - q.h, 0.1), " hinein ", a, " hinaus ", b, " durchragend ", bad, " ", where.keys())
	if shots:
		var cam := Camera3D.new()
		cam.far = 900
		main.add_child(cam)
		cam.current = true
		var m: Node3D = main.get_node("Burg%d" % main.caves.size())
		for v in [["koenig_vorn", Vector3(9, 16, 24), Vector3(0, 3, 0)], ["koenig_hof", Vector3(5, 8, 4), Vector3(-5, 3, -6)]]:
			cam.global_position = m.to_global(v[1])
			cam.look_at(m.to_global(v[2]))
			await get_tree().create_timer(1.5).timeout
			await _shot(v[0])
	print("TEST DONE")
	get_tree().quit()


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
