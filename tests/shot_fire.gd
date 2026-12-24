extends Node
## Flammen von Fackel, Feuerschale, Lagerfeuer, Kultfeuer (nachts, tags, bewegt). s_fire_*.jpg
var m


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_fire_%s.jpg" % n)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.trickle_timer = 9999.0
	m.player.set_physics_process(false)
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	m.player.global_position = Vector3(20, m.ground_y(20, 32), 32)
	m.player.visible = false
	var o := Vector3(20, 0, 24)
	var x := -3.0
	for id in ["torch", "brazier", "campfire"]:
		var v: Node3D = m.make_visual(id, false)
		m.add_child(v)
		v.global_position = Vector3(o.x + x, m.ground_y(o.x + x, o.z), o.z)
		var f = v.find_child("Flame", true, false)
		print("TEST ", id, " Flamme ", f != null)
		if f:
			f.visible = true
		x += 2.4
	var cult: Node3D = m.TorchFlame.new()
	cult.color = Color(0.6, 0.25, 1.0)
	m.add_child(cult)
	cult.global_position = Vector3(o.x + 4.0, m.ground_y(o.x + 4.0, o.z) + 0.8, o.z)
	var run: Node3D = m.TorchFlame.new()
	m.add_child(run)
	var cam := Camera3D.new()
	m.add_child(cam)
	cam.current = true
	cam.fov = 60.0
	cam.global_position = o + Vector3(0, m.ground_y(20, 28.5) + 1.7, 4.5)
	cam.look_at(Vector3(o.x, m.ground_y(20, 24) + 0.7, o.z))
	for h in [23.0, 12.0]:
		m.hour = h
		m._update_daylight()
		var tw := create_tween()
		tw.tween_method(func(k: float): run.global_position = Vector3(o.x - 4.0 + 7.0 * k, m.ground_y(o.x, o.z) + 2.0, o.z), 0.0, 1.0, 2.0)
		await get_tree().create_timer(1.4).timeout
		await _shot("alle_%d" % int(h))
		await get_tree().create_timer(0.8).timeout
	m.hour = 23.0
	m._update_daylight()
	for q in [["torch", -3.0, 1.3], ["brazier", -0.6, 1.1], ["campfire", 1.8, 0.6]]:
		var at := Vector3(o.x + q[1], m.ground_y(o.x + q[1], o.z) + q[2], o.z)
		cam.global_position = at + Vector3(0.2, 0.5, 1.9)
		cam.look_at(at)
		await get_tree().create_timer(0.7).timeout
		await _shot(q[0])
	get_tree().quit()
