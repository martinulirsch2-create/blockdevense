extends Node
## Schlafende Bewohner in den Stuben: s_sleep_<haus>.jpg, dazu Ausschau am Fenster
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 23.0
	var x := -24
	for e in [["hut", 0, 3], ["house", 1, 4], ["big_house", 2, 7]]:
		var c := Vector3i(x, 0, 20)
		for g in ["harvest_wood", "harvest_stone"]:
			for t in get_tree().get_nodes_in_group(g):
				if Vector2(t.global_position.x - x - 2, t.global_position.z - 22).length() < 7.0:
					t.queue_free()
		c.y = m.anchor_height(e[0], c)
		m.place_structure(e[0], c, e[1])
		var s = m.structures[c]
		x += 12
		var f := {}
		for k in Game.FURNITURE:
			f[k] = Game.FURNITURE[k][e[1]]
		s.set_meta("furn", f)
		var jobs := ["wood", "farm", "cook", "hunt", "stone", "healer", "bake"]
		for i in e[2]:
			var w: Node3D = m.spawn_worker("Person%d" % i, {}, true)
			w.set_job(jobs[i], true)
			w.set_physics_process(false)
			w.home = s
			w.sleeping = 3 if e[0] == "big_house" and i > 4 else 1
			w.visible = false
		m.player.global_position = m.room.door_at(s) + s.global_transform.basis.z
		await get_tree().create_timer(0.3).timeout
		m.room.enter(s)
		await get_tree().create_timer(1.4).timeout
		var z: Vector3 = m.room.PLAN[e[0]].size
		for n in m.find_children("*", "CanvasLayer", true, false):
			n.visible = false
		m.player.global_position.y += 1.0   # eigene Figur aus dem Bild
		m.player.set_physics_process(false)
		m.player.visible = false
		var v := 0
		for q in [[Vector3(z.x * 0.4, z.y * 0.75, z.z * 0.42), Vector3(-z.x * 0.2, 0.3, -z.z * 0.2)], [Vector3(-z.x * 0.3, z.y * 0.7, -z.z * 0.1), Vector3(z.x * 0.3, 0.3, z.z * (-0.2 if v == 0 and e[0] == "house" else 0.25))], [m.room.PLAN[e[0]].Bed + Vector3(1.1, 1.7, -0.3), m.room.PLAN[e[0]].Bed + Vector3(0, 0.5, -0.5)]]:
			var cam: Camera3D = m.player.cam
			cam.top_level = true
			cam.global_position = m.room.global_transform * q[0]
			cam.look_at(m.room.global_transform * q[1])
			await get_tree().create_timer(0.35).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_sleep_%s%d.jpg" % [e[0], v])
			cam.top_level = false
			v += 1
		m.player.set_physics_process(true)
		m.room.leave()
		await get_tree().create_timer(1.0).timeout
	print("TEST fertig")
	get_tree().quit()
