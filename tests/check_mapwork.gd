extends Node
## Karte (M): Tempo mit offener Karte, Miner per Klick auf Höhle und Steinbruch, arbeitet er dort wirklich?
var main
var hud


func _ms(n: int, move := false) -> float:
	var t := Time.get_ticks_usec()
	for i in n:
		if move:
			var e := InputEventMouseMotion.new()
			e.position = Vector2(100 + i * 3, 200 + i)
			hud._map_input(e)
		await get_tree().process_frame
	return snappedf((Time.get_ticks_usec() - t) / 1000.0 / n, 0.1)


func _click(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = hud._world_to_map(p)
	hud._map_input(e)


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	hud = main.player.hud
	for i in range(1, main.fog.size(), 2):
		main.fog[i] = 0
	main.fog_ver += 1
	for m in main.mines:
		m.discovered = true
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var store = get_tree().get_nodes_in_group("storages")[0]
	var ws := []
	for i in 2:
		var w = main.spawn_worker("M%d" % i, {}, true)
		w.gear.tool = "pickaxe"
		w.set_job("stone", true)
		ws.append(w)
	await get_tree().create_timer(1.0).timeout
	print("TEST streams=", main.stream_cells.size(), " mines=", main.mines.size(), " quarries=", main.quarries)
	print("TEST closed ms=", await _ms(60))
	var t := Time.get_ticks_msec()
	hud.toggle_map()
	print("TEST open took ms=", Time.get_ticks_msec() - t)
	await _ms(5)
	print("TEST open still ms=", await _ms(60), " moving ms=", await _ms(60, true))
	t = Time.get_ticks_usec()
	for i in 10:
		hud._map_zoom_at(Vector2(280, 280), 1.0 + (i + 1) * 0.5)
		hud.map_view.queue_redraw()
		await get_tree().process_frame
	print("TEST zooming ms=", (Time.get_ticks_usec() - t) / 10000.0)
	hud.map_zoom = 1.0
	hud.map_center = Vector2.ZERO
	hud.map_mouse = hud._world_to_map(Vector2(main.quarries[0].center)) if not main.quarries.is_empty() else Vector2.ZERO
	hud.map_view.queue_redraw()
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mw_map.png")
	hud.map_sel = ws[0]
	_click(hud._mine_flat(main.mines[0]))
	hud.map_sel = ws[1]
	_click(Vector2(main.quarries[0].center))
	print("TEST areas ", ws[0].area, " ", ws[1].area)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mw_set.png")
	hud.toggle_map()
	# gleich an die Arbeitsstelle stellen (Fußweg vom Lager wäre lang), dann muss Ware in Tasche/Lager kommen
	main.hour = 8.0
	ws[0].set_area({"quarry": main.quarries.size() - 1})
	for i in 2:
		var q: Vector2 = Vector2(main.quarries[ws[i].area.quarry].center)
		var out := q + q.direction_to(Vector2.ZERO) * 24.0
		ws[i].global_position = Vector3(out.x, main.ground_y(out.x, out.y) + 0.3, out.y)
	for qi in main.quarries.size():   # Weg hinein und heraus vorhanden?
		var q: Dictionary = main.quarries[qi]
		var pit := Vector3(q.center.x + 2.5, main._quarry_y(Vector2i(q.center) * 2 + Vector2i(5, 1)), q.center.y + 0.5)
		for k in 4:
			var o := Vector2(q.center) + Vector2.from_angle(k * PI / 2.0 + 0.3) * 22.0
			var rim := Vector3(o.x, main.ground_y(o.x, o.y), o.y)
			var a: Array = main.find_path(rim, pit, 1.2)
			var b: Array = main.find_path(pit, rim, 1.2)
			print("TEST path q", qi, " rot=", roundi(main.get_node("Quarry%d" % (qi + 1)).rotation_degrees.y), " in rest=", snappedf(a[-1].distance_to(pit), 0.1) if a else -1, " out rest=", snappedf(b[-1].distance_to(rim), 0.1) if b else -1)
	Engine.time_scale = 4.0
	for i in 14:
		await get_tree().create_timer(8.0).timeout
		print("TEST ", i, " ", ws.map(func(w): return [w.activity(), w.carry, w.global_position.snappedf(0.1), w.unstuck_n]), " store=", store.inv.slots.filter(func(s): return s != null and s != {}))
	Engine.time_scale = 1.0
	print("TEST DONE")
	get_tree().quit()
