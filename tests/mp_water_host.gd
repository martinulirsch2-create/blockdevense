extends Node
## Lebendiges Wasser zu zweit (Host): der Gast gräbt am Bach, der Host staut ihn; beide zeigen dieselben Wasserstände.
func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.player.hp = 1.0e6
	print("TEST host seed=", main.world_seed)
	var t := 0.0
	while OS.get_environment("BD_SOLO") == "" and not main.live_water.running and t < 120.0:   # der Spatenstich des Gastes weckt das Wasser hier
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	print("TEST host: vom Gast geweckt=", main.live_water.running, " seen=", main.live_water.live_lakes.keys())
	var st: Dictionary = main.streams[0]
	var cells: Array = st.cells.keys()
	var mid: Vector2i = cells[cells.size() / 2]
	var free := 0
	var all := 0
	for s in main.streams:
		for c in s.cells:
			all += 1
			free += 1 if main.terrain_locked(c.x, c.y) == "" else 0
	for k in cells.size():   # Stelle, an der die Schaufel erlaubt ist
		var c: Vector2i = cells[(cells.size() / 2 + k) % cells.size()]
		if main.terrain_locked(c.x, c.y) == "":
			mid = c
			break
	print("TEST host: Bachfelder frei zum Graben ", free, "/", all, " Stelle=", mid)
	var why := ""
	var n := 0
	for k in 2:
		for c in cells:
			if Vector2(c - mid).length() < 3.2 and absf(Vector2(c - mid).dot(main.stream_dir[mid])) < 1.1:
				var r: String = main.raise_ground(c.x, c.y)   # echter Weg des Spielers, mit allen Sperren
				n += 1 if r == "" else 0
				why = r if r != "" else why
	print("TEST host: Damm aufgeschuettet=", n, " grund='", why, "'")
	for k in 6:
		await get_tree().create_timer(3.0).timeout
		print("TEST host uhr=", int(Time.get_unix_time_from_system()) % 1000, " ", mp_state(main))
	await get_tree().create_timer(4.0).timeout
	print("TEST DONE")
	get_tree().quit()


static func mp_state(w) -> String:
	w.live_water.hold()
	var lw = w.live_water
	var st: Dictionary = w.streams[0]
	var sum := 0.0
	var wet := 0
	for c in st.cells:
		sum += lw.d[lw._idx(c)]
		wet += 1 if lw.d[lw._idx(c)] > 0.1 else 0
	var dg := 0
	for c in w.dig_log:
		dg += w.h_at(c.x, c.y) * (c.x * 7 + c.y * 13 + 1000)
	return "bach=%.1f nass=%d/%d oben=%.2f unten=%.2f graben=%d/%d bytes=%d" % [sum, wet, st.cells.size(), lw.lake_full(st.hi), lw.lake_full(st.lo), w.dig_log.size(), dg, lw.net_bytes]
