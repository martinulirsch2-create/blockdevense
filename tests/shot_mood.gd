extends Node
## Stimmung in der Landschaft: Küste, Wald, Fluss, Wiese, Berge zu verschiedenen Zeiten. s_mood_<n>.jpg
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
	var H: float = m.HALF
	var spots := []
	for a in [0.3, 2.2, 4.0]:   # Küste: vom Rand nach innen das erste Land suchen
		var d := Vector2(cos(a), sin(a))
		for r in range(int(H) + 30, 40, -1):
			var q := d * r
			if absf(q.x) < H - 2 and absf(q.y) < H - 2 and m.water_level(q.x, q.y) == -INF and m.ground_y(q.x, q.y) > 0.3:
				var side := d.orthogonal()
				var at: Vector2 = q - d * 3.0
				spots.append([at, at + side * 20.0 + d * 6.0, 18.7 if a < 1.0 else 10.0])
				break
	var trees := get_tree().get_nodes_in_group("harvest_wood")
	var best := []
	for i in range(0, trees.size(), maxi(trees.size() / 60, 1)):   # dichtester Wald
		var c := 0
		for j in range(0, trees.size(), 3):
			if trees[i].global_position.distance_squared_to(trees[j].global_position) < 400.0:
				c += 1
		best.append([c, trees[i].global_position])
	best.sort_custom(func(x, y): return x[0] > y[0])
	for k in 3:
		var t: Vector3 = best[k * 2][1]
		spots.append([Vector2(t.x + 2.5, t.z + 2.5), Vector2(t.x + 14, t.z + 9), [7.2, 13.0, 21.5][k]])
	for k in 3:
		var a := k * 2.1 + 0.7
		var q := Vector2(cos(a), sin(a)) * 60.0
		spots.append([q, q * 1.5 + Vector2(8, 0), [6.3, 16.0, 19.2][k]])
	for i in spots.size():
		var s: Array = spots[i]
		var y: float = maxf(m.ground_y(s[0].x, s[0].y), m.water_level(s[0].x, s[0].y)) + 1.7
		m.hour = s[2]
		p.global_position = Vector3(s[0].x, y, s[0].y)
		cam.global_position = p.global_position
		cam.look_at(Vector3(s[1].x, y - 1.0, s[1].y))
		await get_tree().create_timer(2.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_mood_%d.jpg" % i)
		print("TEST ", i, " ", s, " fps ", Engine.get_frames_per_second())
	print("TEST DONE")
	get_tree().quit()
