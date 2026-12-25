extends Node
## Zugbrücke offen (unten) und hochgezogen, je von vorn und von der Seite: s_zug_0..3.jpg


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	m.player.set_physics_process(false)
	m.player.hud.visible = false
	var at := Vector3i.ZERO
	for i in 400:
		var p := Vector2.from_angle(i * 0.37) * (9.0 + i * 0.05)
		at = Vector3i(roundi(p.x), 0, roundi(p.y))
		at.y = m.h_at(at.x, at.z)
		if m.can_place("drawbridge", at, Vector3(999, 0, 999)):
			break
	m.place_structure("drawbridge", at, 0)
	var s: Node3D = m.structures[at]
	print("TEST Teile ", s.find_children("*", "Node3D", true, false).map(func(n): return [n.name, n.get_class(), n.position]).slice(0, 14))
	var cam := Camera3D.new()
	m.add_child(cam)
	cam.current = true
	for n in 4:
		if n == 2:
			s.interact(m.player) if s.has_method("interact") else m.toggle_gate(s)
			await get_tree().create_timer(4.0).timeout
		var c := s.global_position + Vector3.UP * 1.5
		cam.global_position = c + ([Vector3(4, 3, 8), Vector3(8, 1.5, 0)][n % 2])
		cam.look_at(c)
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_zug_%d.jpg" % n, 0.92)
	# über das liegende Blatt gehen, dann mit Graben darunter: Blatt über dem Boden, begehbar
	s.interact(m.player) if s.has_method("interact") else m.toggle_gate(s)
	await get_tree().create_timer(4.0).timeout
	var draw: Node3D = s.find_child("Draw", true, false)
	for moat in [false, true]:
		if moat:
			for x in range(-2, 3):
				for z in range(1, 4):
					var q := draw.to_global(Vector3(x, 0, z + 0.5))
					var c := Vector2i(floori(q.x), floori(q.z))
					for d in 2:
						m._dig_apply(c.x, c.y, m.h_at(c.x, c.y) - 1)
			await get_tree().create_timer(1.0).timeout
		var b := CharacterBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = CapsuleShape3D.new()
		cs.shape.radius = 0.35
		cs.shape.height = 1.8
		b.add_child(cs)
		m.add_child(b)
		b.global_position = draw.to_global(Vector3(0, 1.4, 6.5))
		b.global_position.y = m.ground_y(b.global_position.x, b.global_position.z) + 1.2
		var low := INF
		for i in 200:
			var to: Vector3 = draw.to_global(Vector3(0, 0, -2.0)) - b.global_position
			to.y = 0
			b.velocity = to.normalized() * 4.0 + Vector3.UP * (b.velocity.y - 0.3)
			b.move_and_slide()
			low = minf(low, b.global_position.y)
			if to.length() < 0.3:
				break
			await get_tree().physics_frame
		var end := draw.to_local(b.global_position)
		print("TEST ", "ok  " if end.z < 0.0 else "FEHLER", " Graben ", moat, " Neigung ", snappedf(draw._rest, 0.001), " angekommen bei ", end, " tiefster Punkt ", low - draw.global_position.y)
		b.queue_free()
	print("TEST DONE")
	get_tree().quit()
