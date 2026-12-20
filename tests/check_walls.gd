extends Node
## Durchgehende Mauerfassade: Reihe, zwei Stockwerke, Ecke, schräge Mauer, doppelte Reihe, Wehrmauer, Stufe (SHOT_DIR).
var main


func _shot(n: String, at: Vector3, from: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = from
	cam.look_at(at)
	cam.make_current()
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
	cam.queue_free()


func _wall(x: int, z: int, k := 0, id := "stone_wall", rot := 0) -> void:
	main.place_structure(id, Vector3i(x, main.h_at(x, z) + k * 2, z), rot)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.hour = 10.0
	main.pause_menu._unlock_all()
	main.player.set_physics_process(false)
	main.player.visible = false
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x, t.global_position.z).distance_to(Vector2(6, 20)) < 16.0:
				t.free()
	for x in range(0, 9):   # Reihe, rechts zwei Stockwerke
		_wall(x, 18)
		if x >= 3:
			_wall(x, 18, 1)
	for z in range(19, 23):   # Ecke nach vorn
		_wall(0, z)
	for i in range(1, 5):   # schräg weiter
		_wall(8 + i, 18 + i, 0, "stone_wall", 4)
		_wall(8 + i, 18 + i, 1, "stone_wall", 4)
	for x in range(3, 8):   # doppelte Reihe Wehrmauer, eine davon gedreht gebaut
		_wall(x, 24, 0, "rampart")
		_wall(x, 25, 0, "rampart", 1)
	for x in [1, 4]:   # Leiter an einfacher und an doppelter Mauer
		main.place_structure("ladder", Vector3i(x, main.h_at(x, 17), 17), 0)
	var steps := []
	for x in range(0, 9):   # Mauerstufen überall, wo die Kronen verschieden hoch sind
		for k in [2, 4]:
			var sc := Vector3i(x, main.h_at(x, 18) + k, 18)
			var dirs: Array = main.step_dirs(sc)
			if not dirs.is_empty():
				main.place_structure("wall_step", sc, main.step_rot(dirs[0]))
				steps.append([x, k, snappedf(dirs[0][1], 0.01), main.structures.get(sc) != null])
	print("TEST steps ", steps)
	var y: float = main.h_at(4, 18)
	await _shot("wl_front", Vector3(4.5, y + 2.0, 18.5), Vector3(4.5, y + 3.0, 24.5))
	await _shot("wl_side", Vector3(5, y + 2.2, 18.5), Vector3(-2.5, y + 4.5, 23.5))
	await _shot("wl_close", Vector3(3.0, y + 2.0, 19.0), Vector3(2.2, y + 2.4, 21.0))
	await _shot("wl_inner", Vector3(1.0, y + 1.5, 19.0), Vector3(2.4, y + 2.0, 20.6))
	await _shot("wl_diag", Vector3(9.5, y + 2.4, 19.5), Vector3(7.0, y + 4.0, 25.0))
	await _shot("wl_lad1", Vector3(1.5, y + 1.3, 17.5), Vector3(0.2, y + 2.6, 14.2))
	await _shot("wl_lad2", Vector3(4.5, y + 2.3, 17.5), Vector3(2.6, y + 3.6, 12.6))
	await _shot("wl_back", Vector3(4.5, y + 2.2, 18.5), Vector3(3.0, y + 7.0, 12.0))
	for q in steps.slice(0, 3):
		await _shot("wl_step%d" % steps.find(q), Vector3(q[0] + 0.5, y + q[1] + 0.6, 18.5), Vector3(q[0] - 0.8, y + q[1] + 2.2, 16.2))
	await _shot("wl_ramp", Vector3(5, y + 2.0, 25), Vector3(0.5, y + 5.0, 30.0))
	main.structures[Vector3i(6, main.h_at(6, 18) + 2, 18)].take_damage(9999.0)
	await _shot("wl_gap", Vector3(6.5, y + 2.6, 18.5), Vector3(4.5, y + 5.0, 23.0))
	var p = main.player
	p.set_physics_process(true)
	for x in [1, 4]:   # wirklich hinaufklettern
		p.global_position = Vector3(x + 0.5, main.ground_y(x + 0.5, 16.6) + 0.1, 16.6)
		p.rotation = Vector3(0, PI, 0)   # Blick nach +z zur Mauer
		p.velocity = Vector3.ZERO
		await get_tree().create_timer(0.4).timeout
		Input.action_press("move_forward")
		var top := 0.0
		for i in 60:
			await get_tree().create_timer(0.1).timeout
			top = maxf(top, p.global_position.y)
			if p.global_position.z > 18.3:
				break
		Input.action_release("move_forward")
		await get_tree().create_timer(0.6).timeout
		var w = main.stack_top(main._wall_near(Vector3i(x, main.h_at(x, 18), 18)))
		print("TEST climb x=", x, " pos=", p.global_position, " crown=", w.position.y + main.WALL_TOP, " max=", top)
	print("TEST DONE draw=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
