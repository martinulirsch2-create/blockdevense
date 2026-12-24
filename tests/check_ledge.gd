extends Node
## Felskanzeln der großen Höhle (BD_PART=0|1): gefunden, mit "vorwärts" hinaufklettern, Truhe erreichbar. Bilder s_ledge*.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	var bc = m.bigcave
	bc._settle()
	var i := int(OS.get_environment("BD_PART"))
	bc._build(i)
	bc.enter(i)
	await get_tree().create_timer(1.5).timeout
	m.player.hp = 1e7
	var all: Array = bc.sites[i].get("climbs", [])
	print("TEST Kanzeln ", all.size())
	var cam := Camera3D.new()
	cam.fov = 75
	add_child(cam)
	var k := 0
	for n: Node3D in all:
		var g := n.global_transform
		m.player.visible = false
		m.player.global_position = g * Vector3(0, 0.4, 2.7)
		cam.global_position = g * Vector3(2.4, 2.3, 7.5)
		cam.look_at(g * Vector3(0, 2.6, 0))
		cam.current = true
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_ledge%d%d.jpg" % [i, k])
		m.player.global_basis = g.basis   # Blick auf den Pfeiler (-z)
		Input.action_press("move_forward")
		var t := 0.0
		while t < 6.0 and (g.affine_inverse() * m.player.global_position).z > 0.75:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		Input.action_release("move_forward")
		await get_tree().create_timer(0.4).timeout
		var q: Vector3 = g.affine_inverse() * m.player.global_position
		var c: Node3D = get_tree().get_nodes_in_group("chests").filter(func(x): return x.global_position.distance_to(g * Vector3(0, 4.3, -0.15)) < 0.5)[0]
		print("TEST Kanzel ", k, " oben nach ", snappedf(t, 0.1), " s, steht bei ", q.snappedf(0.01), " auf Boden ", m.player.is_on_floor(), " Truhe ", c.get_prompt(), " ab Weg ", snappedf(bc.sites[i].pts.values().map(func(v): return Vector2(v.x - n.global_position.x, v.z - n.global_position.z).length()).min(), 0.1))
		m.player.cam.current = true
		m.player.cam.rotation.x = -0.6
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_ledge%d%d_oben.jpg" % [i, k])
		for part in 3:   # Bildrate oben, während die Gegner unten stehen
			var f0 := Engine.get_frames_drawn()
			var t0 := Time.get_ticks_msec()
			await get_tree().create_timer(2.0).timeout
			print("TEST   fps ", roundi((Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0)), " Physik ms ", snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1), " Bild ms ", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), " Gegner ", bc.sites[i].foes.values().filter(func(e): return is_instance_valid(e)).map(func(e): return [e.kind, snappedf(e.global_position.distance_to(m.player.global_position), 0.1)]))
		k += 1
	print("TEST DONE")
	get_tree().quit()
