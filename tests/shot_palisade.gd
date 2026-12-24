extends Node
## Feindlager von außen (Tor) und die Glocke am Wachturm: s_pa_<n>.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	m.hour = 10.0
	var n := 0
	for c in m.camps.slice(0, 2):
		var at := Vector2(c.center)
		for k in [[13.0, 3.0], [10.0, 1.7]]:
			var p: Vector2 = at - at.normalized() * k[0]
			cam.look_at_from_position(Vector3(p.x, m.ground_y(p.x, p.y) + k[1], p.y), Vector3(at.x, m.ground_y(at.x, at.y) + 1.6, at.y))
			await _shot(m, cam, n)
			n += 1
	var bells: Array = m.find_children("Bell", "MeshInstance3D", true, false)
	print("TEST Glocken ", bells.size())
	if not bells.is_empty():
		var b: Node3D = bells[0]
		cam.fov = 40
		cam.look_at_from_position(b.global_position + Vector3(-1.1, 0.1, -1.1), b.global_position - Vector3(0, 0.12, 0))
		await _shot(m, cam, n)
	print("TEST DONE")
	get_tree().quit()


func _shot(m, cam: Camera3D, n: int) -> void:
	m.player.global_position = cam.global_position
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_pa_%d.jpg" % n, 0.92)
