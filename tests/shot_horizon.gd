extends Node
## Horizont von einem hohen Punkt aus zu verschiedenen Zeiten (kein harter Streifen unter dem Himmel): s_hor_<n>.jpg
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
	cam.fov = 60
	cam.far = Game.gfx_view()
	print("TEST Sicht ", cam.far)
	add_child(cam)
	cam.current = true
	var n := 0
	for h in [] if OS.get_environment("BD_PART") == "gras" else [6.6, 11.0, 18.6, 23.0]:
		m.hour = h
		for at: Vector3 in [Vector3(150, 45, 120), Vector3(-200, 12, m.HALF - 30.0)]:
			p.global_position = at
			cam.global_position = at
			cam.look_at(at + Vector3(0.8, -0.1, 1.0))
			await get_tree().create_timer(1.2).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_hor_%d.jpg" % n)
			n += 1
	m.hour = 16.0
	for a in [0.3, 0.1, -0.35]:   # Graskante am Strand
		var d := Vector2(cos(a), sin(a))
		for r in range(int(m.HALF) + 30, 40, -1):
			var q := d * r
			if absf(q.x) < m.HALF - 2 and absf(q.y) < m.HALF - 2 and m.water_level(q.x, q.y) == -INF and m.ground_y(q.x, q.y) > 0.9:
				var at := Vector3(q.x, m.ground_y(q.x, q.y) + 2.2, q.y)
				p.global_position = at
				cam.global_position = at
				var side := d.orthogonal()
				cam.look_at(at + Vector3(side.x * 10 - d.x * 5, -2.0, side.y * 10 - d.y * 5))
				await get_tree().create_timer(1.6).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_hor_%d.jpg" % n)
				n += 1
				break
	print("TEST DONE")
	get_tree().quit()
