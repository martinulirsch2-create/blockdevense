extends Node
## Zugefrorenes Meer im Norden und Übergang zum offenen Wasser: s_ice_<n>.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = m.player
	p.set_physics_process(false)
	p.visible = false
	p.cam.visible = false
	var cam := Camera3D.new()
	cam.fov = 65
	cam.far = Game.gfx_view()
	add_child(cam)
	cam.current = true
	m.hour = 10.0
	var hit := []
	var last := -1
	for i in 360:   # einmal um die Insel: erster Punkt im Schnee, Übergang, Mitte
		var d := Vector2.from_angle(i * TAU / 360.0)
		for r in range(int(m.HALF) + 60, 40, -1):
			var q := d * r
			if absf(q.x) < m.HALF - 2 and absf(q.y) < m.HALF - 2 and m.water_level(q.x, q.y) == -INF and m.ground_y(q.x, q.y) > 0.9:
				var s: int = 1 if m.biome_amount(q.x, q.y, m.BIOME_SNOW) > 0.5 else 0
				if last >= 0 and s != last:
					hit.append([q, d])
				if s == 1 and hit.size() == 1 and i % 12 == 0:
					hit.append([q, d])
				last = s
				break
	print("TEST Punkte ", hit)
	var n := 0
	for h in hit.slice(0, 4):
		for k in 2:
			var d: Vector2 = h[1]
			var side := d.orthogonal() * (1 - 2 * k)
			var at := Vector3(h[0].x, m.ground_y(h[0].x, h[0].y) + [1.7, 9.0][k], h[0].y)
			p.global_position = at
			cam.global_position = at
			cam.look_at(at + Vector3(side.x * 6 + d.x * 10, [-1.5, -5.0][k], side.y * 6 + d.y * 10))
			await get_tree().create_timer(1.6).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_ice_%d.jpg" % n)
			n += 1
	print("TEST DONE fps ", Engine.get_frames_per_second())
	get_tree().quit()
