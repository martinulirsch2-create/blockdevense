extends Node
## Möwen und Krabben: sitzende Möwe, fliegende, Krabbe nah, Krabbe flieht. s_life_<n>.jpg
var n := 0
func _shot(cam: Camera3D, at: Vector3, to: Vector3) -> void:
	cam.global_position = at
	cam.look_at(to)
	for k in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_life_%d.jpg" % n)
	n += 1
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var p = m.player
	p.set_physics_process(false)
	p.visible = false
	m.hour = 10.0
	var q: Vector3 = load("res://scripts/shore.gd").spots.wood
	p.global_position = q + Vector3.UP
	var cam := Camera3D.new()
	cam.fov = 50
	cam.far = 900
	add_child(cam)
	cam.current = true
	var life: Node3D
	for c in m.get_node("Shore").get_children():
		if c.get_script() == load("res://scripts/shore_life.gd"):
			life = c
	cam.global_position = q + Vector3.UP * 2
	await get_tree().create_timer(4.0).timeout
	print("TEST Möwen ", life._gull.filter(func(g): return g[7] != Vector3.INF).size(), " sitzen ", life._gull.filter(func(g): return g[2] >= 1.0).size(), " Krabben ", life._crab.filter(func(c): return c[0] != Vector3.INF).size())
	for g in life._gull:
		if g[2] >= 1.0:
			await _shot(cam, g[0] + Vector3(0.9, 0.55, 0.7), g[0] + Vector3.UP * 0.18)
			break
	var f: Array = life._gull[7]
	await _shot(cam, f[0] + Vector3(2.0, -0.6, 1.6), f[0])
	f = life._gull[8]
	await _shot(cam, f[0] + Vector3(1.2, 1.6, -1.6), f[0])
	await _shot(cam, q + Vector3(0, 2, 0), f[7] + Vector3.UP * 7)
	var c: Array = life._crab[3]
	await _shot(cam, c[0] + Vector3(0.3, 0.28, -0.4), c[0])
	c[4] = 0.5
	var from: Vector3 = c[0]
	p.global_position = c[0] + Vector3(1.5, 1, 0)
	await get_tree().create_timer(0.8).timeout
	print("TEST Krabbe lief ", from.distance_to(c[0]), " y ", c[0].y)
	await _shot(cam, c[0] + Vector3(0.5, 0.5, -0.6), c[0])
	for g in life._gull:
		if g[2] >= 1.0:
			p.global_position = g[0] + Vector3(2, 1, 0)
			await get_tree().create_timer(0.7).timeout
			print("TEST Möwe hebt ab ", g[2], " Höhe ", g[0].y)
			await _shot(cam, g[0] + Vector3(2, 0.3, 2), g[0])
			break
	print("TEST DONE fps ", Engine.get_frames_per_second())
	get_tree().quit()
