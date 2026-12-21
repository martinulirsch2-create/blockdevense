extends "res://tests/check_water.gd"
## Bergbäche: wie viele, wie hoch die Fälle; Bilder (SHOT_DIR); lebendig machen, stauen, Fall versiegt.


func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	var t0 := Time.get_ticks_msec()
	add_child(main)
	print("TEST ladezeit ms=", Time.get_ticks_msec() - t0)
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 11.0
	lw = main.live_water
	main.player.set_physics_process(false)
	await _wait_s(1.0)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var ms: Array = main.streams.filter(func(s): return s.hi < 0)
	print("TEST bergbaeche=", ms.size(), " von ", main.streams.size(), " seen=", main.lakes.size())
	for s in ms:
		print("TEST  felder=", s.cells.size(), " see=", s.lo, " faelle=", s.falls.map(func(f): return [Vector2i(f.at), f.top, f.low, f.has("node")]))
	if ms.is_empty():
		get_tree().quit()
		return
	if OS.get_environment("BD_MAP") != "":   # Spiegel/Boden rund um die zweite Kante
		for z in range(148, 164):
			var row := ""
			for x in range(80, 100):
				var c := Vector2i(x, z)
				row += "%3s/%-3d" % [str(main.stream_cells.get(c, "-")), main.h_at(x, z)]
			print("TEST ", z, " ", row)
		get_tree().quit()
		return
	if OS.get_environment("BD_LOAD") != "":
		await _loads()
		return
	for k in mini(3, ms.size()):
		var f: Dictionary = ms[k].falls[0]
		await _fall_shot("a%d_nah" % k, f, ms[k], 9.0)
		await _fall_shot("b%d_fern" % k, f, ms[k], 24.0)
	var st: Dictionary = ms[0]
	var f0: Dictionary = st.falls[0]
	lw.wake(Vector2i(f0.at))
	while not lw.running:
		await get_tree().process_frame
	await _ff(60.0)
	await _wait_s(1.5)   # Sichtbarkeit der Fälle wird nur alle 0,6 s geprüft
	_say(st, "lebendig")
	await _fall_shot("c_lebendig", f0, st, 9.0)
	for c in st.cells:   # Quellbecken abriegeln: ein Riegel gleich vor der Kante
		if st.cells[c] == f0.top and Vector2(c).distance_to(f0.at) < 2.6:
			main._dig_apply(c.x, c.y, f0.top + 1)
	await _ff(60.0)
	await _wait_s(1.0)
	_say(st, "gestaut")
	await _fall_shot("d_gestaut", f0, st, 9.0)
	_sheet()
	print("TEST DONE")
	get_tree().quit()


func _say(st: Dictionary, what: String) -> void:
	lw.hold()
	var wet := 0
	for c in st.cells:
		wet += 1 if lw.d[lw._idx(c)] > 0.1 else 0
	for f in st.falls:
		print("TEST  kante ", f.top, "->", f.low, " tiefen=", f.lip.map(func(c): return snappedf(lw.d[lw._idx(c)], 0.001)))
	print("TEST ", what, ": nass=", wet, "/", st.cells.size(), " see voll=", snappedf(lw.lake_full(st.lo), 0.01), " faelle sichtbar=", st.falls.map(func(f): return f.node.visible if f.has("node") else null), " ms=", snappedf(lw.ms, 0.1))


func _fall_shot(n: String, f: Dictionary, st: Dictionary, far: float) -> void:
	var dir: Vector2 = main.stream_dir[f.cell]
	for tr in get_tree().get_nodes_in_group("harvest_wood"):
		if Vector2(tr.global_position.x, tr.global_position.z).distance_to(f.at + dir * far * 0.5) < far * 0.7 + 3.0:
			tr.visible = false
	var p: Vector2 = f.at + dir * far + Vector2(-dir.y, dir.x) * far * 0.35
	main.player.hp = 1.0e6
	main.player.global_position = Vector3(p.x, main.h_at(floori(p.x), floori(p.y)) + 1.0, p.y)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(p.x, maxf(f.low + 2.5, main.h_at(floori(p.x), floori(p.y)) + 2.5), p.y)
	cam.look_at(Vector3(f.at.x, (f.top + f.low) * 0.5, f.at.y))
	cam.make_current()
	await _wait_s(1.5)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(800, 450)
	shots.append(img)
	cam.queue_free()


## Laden: gleiche Bäche und gleiches Gelände; ein Spielstand von früher (ohne Kennung) bekommt keine Bergbäche.
func _loads() -> void:
	var cells: Dictionary = main.stream_cells.duplicate()
	var h: int = hash(main.heights)
	var data: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	for old in [false, true]:
		main.queue_free()
		await _wait_s(0.5)
		Game.load_data = data.duplicate(true)
		if old:
			Game.load_data.erase("mount_streams")
		Game.load_pending = true
		main = load("res://main.tscn").instantiate()
		add_child(main)
		main.autosave_t = -1e9
		await _wait_s(0.5)
		print("TEST geladen alt=", old, " bergbaeche=", main.streams.filter(func(s): return s.hi < 0).size(), " baeche gleich=", main.stream_cells == cells, " boden gleich=", hash(main.heights) == h, " merkt sich=", main.save_data().mount_streams)
	print("TEST DONE")
	get_tree().quit()
