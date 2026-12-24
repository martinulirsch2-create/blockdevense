extends Node
## Küste: Übersicht, Brandung, Strandgut. s_shore_<n>.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = m.player
	p.set_physics_process(false)
	p.visible = false
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 900
	add_child(cam)
	cam.current = true
	var S = load("res://scripts/shore.gd")
	print("TEST Strandgut ", S.spots)
	var v := []
	var line := func(a: float) -> Vector2:   # Wasserlinie in Richtung a
		for r in range(480, 150, -1):
			var q: Vector2 = Vector2(cos(a), sin(a)) * r
			if absf(q.x) < 334 and absf(q.y) < 334 and m.water_level(q.x, q.y) == -INF and m.ground_y(q.x, q.y) > 0.5:
				return q
		return Vector2.ZERO
	for a in [0.12, 1.0, 3.3]:
		var q: Vector2 = line.call(a)
		var o := q.normalized()
		v.append([q - o * 16.0, 14.0, q + o.orthogonal() * 60.0, 0.0])
		v.append([q - o * 4.0, 1.7, q + o.orthogonal() * 14.0 + o * 3.0, 0.3])
	for k in ["wood", "shell", "kelp", "rock", "wreck"]:
		if S.spots.has(k):
			var s: Vector3 = S.spots[k]
			var d: float = {"shell": 1.1, "kelp": 1.3}.get(k, 3.6)
			v.append([Vector2(s.x - d * 0.8, s.z - d * 0.5), minf(d * 0.7, 1.7), Vector2(s.x, s.z), 0.15])
	for i in v.size():
		var g: Vector2 = v[i][0]
		p.global_position = Vector3(g.x, maxf(m.ground_y(g.x, g.y), 0.85) + 1.0, g.y)
		cam.global_position = Vector3(g.x, maxf(m.ground_y(g.x, g.y), 0.85) + v[i][1], g.y)
		var to: Vector2 = v[i][2]
		cam.look_at(Vector3(to.x, maxf(m.ground_y(to.x, to.y), 0.85) + v[i][3], to.y))
		m.hour = [10.0, 10.0, 18.4, 18.8, 14.0, 14.0, 11.0, 11.0, 11.0, 11.0, 11.0][i]
		await get_tree().create_timer(1.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_shore_%d.jpg" % i)
		print("TEST ", i, " fps ", Engine.get_frames_per_second(), " Brandung ", m.get_node("Shore")._surf.volume_db)
	print("TEST DONE")
	get_tree().quit()
