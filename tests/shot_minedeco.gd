extends Node
## Schmuck der kleinen Höhlen: s_md_<Höhle><Stelle>.jpg
var m


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.hour = 11.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var cam := Camera3D.new()
	cam.fov = 78
	add_child(cam)
	cam.current = true
	var lamp := OmniLight3D.new()
	lamp.omni_range = 13.0
	lamp.light_energy = 1.4
	lamp.light_color = Color(1, 0.75, 0.45)
	cam.add_child(lamp)
	m.player.set_physics_process(false)
	for i in range(int(OS.get_environment("BD_PART")), mini(int(OS.get_environment("BD_PART")) + 1, m.mines.size())):
		var mi: Dictionary = m.mines[i]
		var lid: Dictionary = m._mine_lid(mi)
		var mouth := 0
		while not lid.has(mi.path[mouth]):
			mouth += 1
		for k in [-6, 6, 24, 60]:
			var j := clampi(mouth + k, 0, mi.path.size() - 6)
			var at: Vector3 = m._cell_point(mi, mi.path[j]) + Vector3.UP * 1.5
			m.player.global_position = at - Vector3.UP * 1.3
			cam.global_position = at
			cam.look_at(m._cell_point(mi, mi.path[j + 5]) + Vector3.UP * 1.5)
			await get_tree().create_timer(3.0).timeout
			await RenderingServer.frame_post_draw
			print("TEST fps ", k, " ", Engine.get_frames_per_second())
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_md_%d%d.jpg" % [i, [-6, 6, 24, 60].find(k)])
		print("TEST Höhle ", i, " ", mi.get("ore"), " Gang ", mi.path.size(), " Schmuck ", m.find_children("MineDeco*", "", false, false).map(func(n): return n.get_children().map(func(c): return c.multimesh.instance_count if c is MultiMeshInstance3D else 0)))
	get_tree().quit()
