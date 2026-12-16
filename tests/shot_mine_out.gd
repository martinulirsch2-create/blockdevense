extends Node
## Höhle von außen: schräg von oben auf den Eingang und von der Seite. SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.7).timeout
	var p = main.player
	p.set_physics_process(false)
	for mm in main.mines:
		var open := 0
		for q in mm.cells:
			if not main._mine_lid(mm).has(q):
				open += 1
		print("TEST mine ", mm.name, " Zellen ", mm.cells.size(), " offen ", open, " Hügel max %.1f" % (mm.hill.values().max() if not mm.hill.is_empty() else 0.0))
	var cam: Camera3D = get_viewport().get_camera_3d()
	var m: Dictionary = main.mines[int(OS.get_environment("MINE_I")) if OS.get_environment("MINE_I") != "" else 0]
	var s: Vector2i = m.start
	var o := Vector3(s.x + 0.5, m.h0, s.y + 0.5)
	var d := Vector3(m.dir.x, 0, m.dir.y)
	var side := d.cross(Vector3.UP)
	var c := Vector3(m.center.x, m.h0, m.center.y)
	var views := {"top": [c + Vector3(0, 38, 0.1), c], "front": [o - d * 11.0 + Vector3.UP * 4.0, o + d * 3.0],
		"side": [o + side * 14.0 - d * 2.0 + Vector3.UP * 5.0, o + d * 3.0], "back": [c + (c - o).normalized() * 5.0 + Vector3.UP * 9.0, o],
		"in_out": [main._cell_point(m, m.path[9]) + Vector3.UP * 1.5, main._cell_point(m, m.path[0]) + Vector3.UP * 1.0],
		"in_deep": [main._cell_point(m, m.path[5]) + Vector3.UP * 1.5, main._cell_point(m, m.path[14]) + Vector3.UP * 1.0]}
	for k in views:
		p.global_position = views[k][0] - Vector3.UP * 1.6
		await get_tree().process_frame
		cam.global_position = views[k][0]
		cam.look_at(views[k][1])
		await get_tree().create_timer(0.8).timeout
		cam.global_position = views[k][0]
		cam.look_at(views[k][1])
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(dir + "/mine_" + k + ".png")
	print("TEST DONE")
	get_tree().quit()
