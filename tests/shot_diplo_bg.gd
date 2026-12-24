extends Node
## Hintergründe des Diplomatie-Menüs: Blicke in die vier Lager und auf eine Burg (Osric). Schreibt s_bg0..4.jpg nach SHOT_DIR.
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.trickle_timer = 9999.0
	m.autosave_t = -1e9
	Game.has_axe = true
	Game.set_ui_open(false)
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	m.player.set_physics_process(false)
	m.player.hp = 1.0e6
	var rv = m.rivals
	var cam := Camera3D.new()
	cam.fov = 45
	add_child(cam)
	cam.make_current()
	for i in 4:
		m.hour = [17.6, 8.2, 16.8, 12.0][i]
		rv.camps[i].merge({"age": 6.0, "men": 0, "army": 0}, true)
		rv._upto[i] = -1
		rv._dirty[i] = true
		var o: Vector3 = rv._roots[i].position
		m.player.global_position = o + rv._local(i, 40, 30) + Vector3.UP
		for k in 120:
			await get_tree().create_timer(0.5).timeout
			if not rv._dirty[i] and rv._queue[i].is_empty():
				break
		for e in rv._folk[i]:
			if is_instance_valid(e):
				e.visible = false
		await get_tree().create_timer(2.0).timeout
		cam.position = o + rv._local(i, 11, 1.5) + Vector3.UP * 2.4
		cam.look_at(o + rv._local(i, -6, -1.5) + Vector3.UP * 4.0)
		await _snap("bg%d" % i)
		cam.position = o + rv._local(i, 30, -1.5) + Vector3.UP * 2.4
		cam.look_at(o + rv._local(i, 10, 0) + Vector3.UP * 5.5)
		await _snap("bh%d" % i)
	m.hour = 17.9
	var cv = m.caves[0]
	var c := Vector3(cv.center.x, m.ground_y(cv.center.x, cv.center.y), cv.center.y)
	for k in 3:
		var dir := Vector3(1, 0, 0).rotated(Vector3.UP, k * 2.1)
		m.player.global_position = c + dir * 29 + Vector3.UP
		cam.position = c + dir * 28
		cam.position.y = m.ground_y(cam.position.x, cam.position.z) + 3.0
		cam.look_at(c + Vector3.UP * 9)
		await _snap("bk%d" % k)
	print("TEST fertig")
	get_tree().quit()


func _snap(n: String) -> void:
	await get_tree().create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_%s.jpg" % n, 0.92)
