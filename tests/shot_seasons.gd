extends Node
## Dieselbe Waldstelle in allen Jahreszeiten, dazu wie viel Laub gerade fällt: s_se_<n>.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	var trees := get_tree().get_nodes_in_group("harvest_wood").filter(func(t): return Vector2(t.global_position.x, t.global_position.z).length() < 120.0)
	var best := Vector3.ZERO
	var bn := -1
	for i in 60:
		var t: Node3D = trees[(i * 37) % trees.size()]
		var n := trees.filter(func(q): return not q.has_meta("evergreen") and q.global_position.distance_to(t.global_position) < 16.0).size()
		if n > bn:
			bn = n
			best = t.global_position
	var from := best + Vector3(9, 0, 7)
	from.y = m.ground_y(from.x, from.z) + 1.8
	m.player.global_position = from
	var cam := Camera3D.new()
	cam.fov = 72
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	cam.global_position = from
	cam.look_at(best + Vector3.UP * 2.2)
	var amb = m.get_node("AmbientFx")
	var n := 0
	for day in [2, 6, 11, 14]:   # Frühling, Sommer, Herbst, Winter
		m.day_count = day
		m.hour = 15.5
		await get_tree().create_timer(9.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_se_%d.jpg" % n, 0.92)
		print("TEST Tag ", day, " Laub in der Luft ", amb.leaves.filter(func(l): return l.rest < 0.0).size(), " Bäume ", amb._near_trees.size(), " fps ", Engine.get_frames_per_second())
		n += 1
	print("TEST OK")
	get_tree().quit()
