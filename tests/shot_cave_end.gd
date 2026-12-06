extends Node
## Sichtbarer Test: Höhlenende mit dem Steinhaufen (Klumpen) – kein eigener Raum mehr.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	p.set_physics_process(false)
	for i in mini(2, main.mines.size()):
		var m: Dictionary = main.mines[i]
		var lumps := get_tree().get_nodes_in_group("mine_veins").filter(func(v): return v.get_meta("mine") == i)
		var hc: Vector2i = m.path[-1]
		var ceil_h := 0
		for q in m.hall:
			ceil_h = maxi(ceil_h, m.cells[q].y - m.cells[q].x)
		print("TEST cave ", i, " ore=", m.ore, " end_cells=", m.hall.size(), " end_height=", ceil_h, " lumps=", lumps.size())
		# vom Gang aus auf den Haufen schauen, mit Fackellicht
		var from: Vector2i = m.path[maxi(0, m.path.size() - 9)]
		var eye: Vector3 = main._cell_point(m, from) + Vector3.UP * 1.5
		var pile: Vector3 = lumps[0].global_position if not lumps.is_empty() else main._cell_point(m, hc)
		var cam := Camera3D.new()
		main.add_child(cam)
		cam.global_position = eye
		cam.look_at(pile + Vector3.UP * 0.3)
		cam.current = true
		var light := OmniLight3D.new()
		light.omni_range = 12.0
		light.light_energy = 1.6
		light.light_color = Color(1, 0.8, 0.55)
		main.add_child(light)
		light.global_position = eye.lerp(pile, 0.5) + Vector3.UP * 0.6
		await get_tree().create_timer(0.6).timeout
		if dir != "":
			get_viewport().get_texture().get_image().save_png(dir + "/cave_end_%d.png" % i)
		cam.queue_free()
		light.queue_free()
	print("TEST DONE")
	get_tree().quit()
