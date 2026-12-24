extends Node
## Herden: Tiere stehen beieinander, merken auf, fliehen gemeinsam. Bild s_herd.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.hour = 10.0
	var all := get_tree().get_nodes_in_group("animals")
	for k in ["deer", "sheep", "chicken", "rabbit"]:
		var same := all.filter(func(a): return a.kind == k)
		var alone := same.filter(func(a): return not same.any(func(b): return b != a and b.global_position.distance_to(a.global_position) < 15.0))
		print("TEST ", k, " ", same.size(), " allein ", alone.size())
	var best: Node3D = null
	var bn := 0
	for a in all:
		if a.kind != "deer":
			continue
		var n := all.filter(func(b): return b.kind == "deer" and b.global_position.distance_to(a.global_position) < 12.0).size()
		if n > bn:
			bn = n
			best = a
	var p: Node3D = m.player
	p.set_physics_process(false)
	var herd := all.filter(func(b): return b.kind == "deer" and b.global_position.distance_to(best.global_position) < 12.0)
	var side := (p.global_position - best.global_position)
	side.y = 0
	side = side.normalized()
	var put := func(d: float) -> void:
		var q: Vector3 = best.global_position + side * d
		p.global_position = Vector3(q.x, m.ground_y(q.x, q.z) + 0.1, q.z)
	put.call(30.0)
	await get_tree().create_timer(12.0).timeout
	print("TEST Herde ", bn, " Zustand ruhig: grast ", herd.filter(func(a): return a.grazing).size(), " flieht ", herd.filter(func(a): return a.flee_t > 0).size())
	put.call(15.0)
	await get_tree().create_timer(1.0).timeout
	print("TEST 15 m: aufmerksam ", herd.filter(func(a): return a.alert_t > 0).size(), " flieht ", herd.filter(func(a): return a.flee_t > 0).size())
	var cam := Camera3D.new()
	cam.fov = 45
	m.add_child(cam)
	cam.current = true
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	p.visible = false
	cam.global_position = p.global_position + Vector3.UP * 2.2
	cam.look_at(best.global_position + Vector3.UP * 0.8)
	await get_tree().create_timer(0.6).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_herd.jpg", 0.92)
	var was := herd.map(func(a): return a.global_position)
	put.call(6.0)
	await get_tree().create_timer(1.2).timeout
	print("TEST 6 m: flieht ", herd.filter(func(a): return a.flee_t > 0).size(), " von ", herd.size())
	await get_tree().create_timer(2.5).timeout
	print("TEST gelaufen ", range(herd.size()).map(func(i): return snappedf(herd[i].global_position.distance_to(was[i]), 0.1)))
	get_tree().quit()
