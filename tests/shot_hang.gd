extends Node
## Gras am Hang: die steilsten Wiesenhänge in Lagernähe aus 60, 30 und 12 m.


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.hour = 11.0
	var best := []
	for x in range(-150, 150, 6):
		for z in range(-150, 150, 6):
			if Vector2(x, z).length() < 40.0 or m.water_level(x, z) > -INF:
				continue
			var d := Vector2(m.ground_y(x + 4, z) - m.ground_y(x - 4, z), m.ground_y(x, z + 4) - m.ground_y(x, z - 4)) / 8.0
			var frei := true
			for q in 12:
				var w: Vector2 = Vector2(x, z) - d.normalized() * q * 5.0
				frei = frei and m.veg_noise.get_noise_2d(w.x, w.y) < -0.08
			if frei and d.length() < 0.95 and m.biome_amount(x, z, m.BIOME_SNOW) + m.biome_amount(x, z, m.BIOME_DESERT) < 0.1:
				best.append([d.length(), Vector2(x, z), d.normalized()])
	best.sort_custom(func(a, b): return a[0] > b[0])
	var cam := Camera3D.new()
	add_child(cam)
	cam.far = 900.0
	for c in m.get_children():
		if c is CanvasLayer:
			c.visible = false
	var n := 0
	var used := []
	for b in best:
		if used.any(func(u): return u.distance_to(b[1]) < 50.0):
			continue
		used.append(b[1])
		print("TEST Hang ", b)
		for dist in [55.0, 26.0, 11.0]:
			var q: Vector2 = b[1] - b[2] * dist
			m.player.global_position = Vector3(q.x, m.ground_y(q.x, q.y) + 0.5, q.y)
			cam.global_position = Vector3(q.x, m.ground_y(q.x, q.y) + 2.2, q.y)
			cam.look_at(Vector3(b[1].x, m.ground_y(b[1].x, b[1].y), b[1].y))
			cam.make_current()
			await get_tree().create_timer(1.5).timeout
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/h_%d_%d.jpg" % [n, dist])
		n += 1
		if n == 2:
			break
	print("TEST DONE")
	get_tree().quit()
