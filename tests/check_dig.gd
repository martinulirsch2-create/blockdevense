extends "res://tests/check_water.gd"
## Umleiten wie im Spiel: Graben mit der Schaufel (main.dig) erst trocken ausheben, dann zum Bach durchstechen. Misst, wann das Wasser wo ankommt und wie es steigt.
var way: Array[Vector2i] = []


func _ready() -> void:
	get_tree().create_timer(115.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	seed(int(OS.get_environment("BD_SEED")))
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait_s(1.0)
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 11.0
	lw = main.live_water
	main.player.set_physics_process(false)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var hit := _find()
	if hit.is_empty():
		print("TEST keine Stelle")
		get_tree().quit()
		return
	var mid: Vector2i = hit.at
	var side: Vector2i = hit.side
	var bed: int = main.stream_cells[mid] - 1
	print("TEST stelle ", mid, " seite ", side, " bett ", bed)
	# von hinten nach vorn graben, das letzte Stück am Bach bleibt zunächst stehen
	var plug: Array[Vector2i] = []
	var bad := 0
	var cross := Vector2i(side.y, side.x)
	for k in range(26, 0, -1):
		for b in [-1, 0, 1]:
			var c: Vector2i = mid + side * k + cross * b
			if main.stream_cells.has(c):
				continue
			if k <= hit.first + 1:
				plug.append(c)
				continue
			bad += _spade(c, bed)
		if k > hit.first + 1:
			way.append(mid + side * k)
	way.reverse()
	await _wait_s(4.0)   # Einlaufen im Hintergrund
	print("TEST graben felder=", way.size(), " gesperrt=", bad, " lebendig=", lw.running, " nass vor dem Durchstich=", way.filter(func(c): return lw.depth(c) > 0.02).size())
	var at: Vector2i = mid + side * 10
	await _shot(at)
	for c in plug:
		bad += _spade(c, bed)
	var t0 := Time.get_ticks_msec()
	print("TEST durchstich gesperrt=", bad)
	for t in [2, 5, 10, 20, 35, 50]:
		while Time.get_ticks_msec() - t0 < t * 1000:
			await get_tree().process_frame
		var row := []
		for k in [0, 4, 9, 14, 19, way.size() - 1]:
			row.append(snappedf(lw.depth(way[mini(k, way.size() - 1)]), 0.01))
		print("TEST ", t, " s: tiefe im Graben=", row, " front=", way.filter(func(c): return lw.depth(c) > 0.02).size(), " bach unten=", snappedf(lw.depth(hit.below), 0.01))
		await _shot(at)
	_sheet()
	print("TEST DONE")
	get_tree().quit()


func _spade(c: Vector2i, bed: int) -> int:
	while main.h_at(c.x, c.y) > bed:
		var h: int = main.h_at(c.x, c.y)
		var why: String = main.dig(c.x, c.y)
		if main.h_at(c.x, c.y) >= h:
			print("TEST gesperrt ", c, " ", why)
			return 1
	return 0


## Gerade Bachstelle mit freiem, nicht zu hohem und nirgends tieferem Land daneben.
func _find() -> Dictionary:
	var best := {}
	var low := 1e9
	var trees := {}
	for t in main.tree_cells:
		trees[t] = true
	for st in main.streams:
		if st.hi < 0:
			continue
		var cells: Array = st.cells.keys()
		for q in range(cells.size() / 5, cells.size() * 4 / 5, 7):
			var c: Vector2i = cells[q]
			for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var first := 1
				while first < 5 and st.cells.has(c + s * first):
					first += 1
				var cost := 0.0
				for k in range(first, 28):
					for b in [-2, 0, 2]:
						var p: Vector2i = c + s * k + Vector2i(s.y, s.x) * b
						var up: int = main.h_at(p.x, p.y) - st.cells[c]
						cost += up if up >= 0 else 9
						if main.stream_cells.has(p) and k > 4 or main._in_lake(p, 1.0) or trees.has(p) or main.terrain_locked(p.x, p.y) != "":
							cost += 50
				if cost < low:
					low = cost
					var dir: Vector2 = main.stream_dir.get(c, Vector2.ZERO)
					var below := c
					for e in cells:
						if Vector2(e - c).dot(dir) > 5.0 and Vector2(e - c).length() < 8.0:
							below = e
							break
					best = {"at": c, "side": s, "first": first, "below": below}
	return best


func _shot(at: Vector2i) -> void:
	for tr in get_tree().get_nodes_in_group("harvest_wood"):
		if Vector2(tr.global_position.x - at.x, tr.global_position.z - at.y).length() < 26.0:
			tr.visible = false
	_go(at)
	var cam := Camera3D.new()
	add_child(cam)
	var p := Vector3(at.x, main.h_at(at.x, at.y), at.y)
	cam.position = p + Vector3(6, 12, 13)
	cam.look_at(p)
	cam.make_current()
	for k in 3:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(800, 450)
	shots.append(img)
	cam.queue_free()
