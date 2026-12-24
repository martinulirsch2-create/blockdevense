extends Node
## Gewitter: Blitz am Horizont, Einschlag nah, aufspritzende Tropfen, Regen in der Höhle aus. s_storm_<n>.jpg
var n := 0
func _shot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_storm_%d.jpg" % n)
	n += 1
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	var p = m.player
	p.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.weather = "storm"
	m.weather_t = 999.0
	m.weather_k = 1.0
	m.weather_storm_k = 1.0
	m.ground_wet = 1.0
	m.flash_t = 999.0
	for h in [14.0, 22.5]:
		m.hour = h
		await get_tree().create_timer(1.5).timeout
		var cam := get_viewport().get_camera_3d()
		var f := (-cam.global_basis.z).rotated(Vector3.UP, 0.42)
		await _shot()
		var at := cam.global_position + Vector3(f.x, 0, f.z).normalized() * 300.0
		at.y = -4.0
		m.flash = 1.0
		m.storm._draw(at, 126.0, 1.1, 48.0)
		for k in 2:
			await get_tree().process_frame
		await _shot()
		await get_tree().create_timer(1.0).timeout
		at = cam.global_position + Vector3(f.x, 0, f.z).normalized() * 26.0
		at.y = m.ground_y(at.x, at.z)
		m.lightning_bolt(at)
		for k in 2:
			await get_tree().process_frame
		await _shot()
		await get_tree().create_timer(1.0).timeout
		var c2 := Camera3D.new()
		add_child(c2)
		c2.global_position = Vector3(p.global_position.x, m.ground_y(p.global_position.x, p.global_position.z) + 0.8, p.global_position.z)
		c2.look_at(c2.global_position + Vector3(2, -1.5, 0.5))
		c2.current = true
		await get_tree().create_timer(0.6).timeout
		await _shot()
		c2.current = false
		cam.current = true
		c2.queue_free()
	print("TEST Regen ", m.storm._rain.playing, " ", m.storm._rain.volume_db, " Wind ", m.storm._wind.playing, " ", m.storm._wind.volume_db, " Donner ", Sfx.sounds.get("thunder", []).size(), "/", Sfx.sounds.get("thunder_far", []).size())
	print("TEST DONE fps ", Engine.get_frames_per_second())
	get_tree().quit()
