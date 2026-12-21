extends "res://tests/check_water.gd"
## See am Dorf: liegt höher, hat eine Quelle, sein Wasser füllt einen Graben rund ums Lager und flutet das Dorf nicht (BD_SEED, SHOT_DIR).


func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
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
	var l: Dictionary = main.lakes[0]
	var qs: Array = main.streams.filter(func(s): return s.hi < 0)
	print("TEST see am dorf hoehe=", l.h, " lager=", main.CAMP_H, " abstand=", roundi(Vector2(l.center).length()), " baeche=", main.streams.size(), " quellen=", qs.map(func(s): return [s.lo, Vector2i(s.spring), main.stream_cells[s.src[0]], main.lakes[s.lo].h, s.cells.size()]))
	for s in qs:   # keine Stufe höher als 1
		var worst := 0
		for c in s.cells:
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				worst = maxi(worst, s.cells[c] - s.cells.get(c + d, s.cells[c]))
		if worst > 1:
			print("TEST FAIL stufe ", worst, " an ", s.spring)
	print("TEST lager der koenige ", main.rivals.camps.map(func(c): return c.at))
	await _look("0_see", Vector2i(l.center), 24.0)
	var mine: Array = qs.filter(func(s): return s.lo == 0) + qs
	if not mine.is_empty():
		await _look("1_quelle", Vector2i(mine[0].spring), 7.0)
		await _look("1b_bach", mine[0].cells.keys()[mine[0].cells.size() / 3], 12.0)
	if OS.get_environment("BD_SHORT") != "":
		_sheet()
		get_tree().quit()
		return
	var cut := {}
	for k in range(-17, 18):
		for b in [0, 1]:
			for c in [Vector2i(k, 16 + b), Vector2i(k, -16 - b), Vector2i(16 + b, k), Vector2i(-16 - b, k)]:
				cut[c] = 2
	var to := Vector2(l.center).normalized()
	var far := Vector2(l.center).length()
	var side := Vector2(-to.y, to.x) * 0.5
	for k in range(30, int(far * 2.0)):
		for s in [-1, 0, 1]:
			var c := Vector2i((to * k * 0.5 + side * s).floor())
			if maxi(absi(c.x), absi(c.y)) > 15 and not main._in_lake(c, -1.0):
				cut[c] = 2
	var lock := 0
	for c in cut:
		if main.terrain_locked(c.x, c.y) != "":
			lock += 1
		elif main.h_at(c.x, c.y) > cut[c]:
			main._dig_apply(c.x, c.y, cut[c])
	var ring: Array = cut.keys().filter(func(c): return maxi(absi(c.x), absi(c.y)) in [16, 17])
	print("TEST graben felder=", cut.size(), " gesperrt=", lock)
	while not lw.running:
		await get_tree().process_frame
	for t in 3:
		await _ff(60.0)
		lw.hold()
		var wet: Array = ring.filter(func(c): return lw.depth(c) > 0.12)
		var sum := 0.0
		for c in ring:
			sum += lw.depth(c)
		var flood := 0
		var home := 0
		for i in lw.act:
			var c: Vector2i = lw._cell(i)
			if lw.d[i] > 0.1 and lw.kind[i] == 0 and not cut.has(c):
				flood += 1
				if maxi(absi(c.x), absi(c.y)) < 16:
					home += 1
		print("TEST ", (t + 1) * 60, " s: ring nass=", wet.size(), "/", ring.size(), " tiefe=", snappedf(sum / ring.size(), 0.01), " see voll=", snappedf(lw.lake_full(0), 0.01), " ueberschwemmt=", flood, " davon im dorf=", home, " felder=", lw.act.size(), " ms=", snappedf(lw.ms, 0.1))
	var box := {}
	var kinds := {}
	for i in lw.act:
		var c: Vector2i = lw._cell(i)
		kinds[lw.kind[i]] = kinds.get(lw.kind[i], 0) + 1
		if lw.d[i] > 0.1 and lw.kind[i] == 0 and not cut.has(c):
			var q := c / 12
			box[q] = box.get(q, 0) + 1
	print("TEST wo ", box, " arten=", kinds, " seen=", lw.live_lakes.keys().map(func(k): return [k, main.lakes[k].center, main.lakes[k].h, snappedf(lw.lake_full(k), 0.01), lw.live_lakes[k].net]), " baeche=", lw.live_streams.keys())
	var leaks := []
	for i in lw.act:
		for q in [[i + 1, lw.fx[i]], [i + lw.S, lw.fz[i]]]:
			var j: int = q[0]
			if absf(q[1]) > 0.1 and (lw.kind[i] == 2) != (lw.kind[j] == 2):
				var ci: Vector2i = lw._cell(i)
				var cj: Vector2i = lw._cell(j)
				leaks.append([ci, lw.kind[i], lw.g[i], lw.d[i], cj, lw.kind[j], lw.g[j], lw.d[j], q[1], main.h_at(ci.x, ci.y), main.h_at(cj.x, cj.y)])
	print("TEST leck ", leaks.size(), " ", leaks.slice(0, 14))
	print("TEST seen ", main.lakes.map(func(l2): return [Vector2i(l2.center), l2.h, l2.r]), " ", main.streams.map(func(s): return [s.hi, s.lo]))
	await _look("2_graben", Vector2i(16, 0), 16.0)
	await _look("3_graben_see", Vector2i(to * (far - 12.0)), 18.0)
	await _look("4_von_oben", Vector2i.ZERO, 34.0)
	_sheet()
	var still := 0
	var under := 0
	for i in lw.act:
		var c: Vector2i = lw._cell(i)
		if lw.d[i] > 0.1 and lw.kind[i] == 0 and not main.dug.has(c):
			under += 1
			main._grass_load(c)
			still += 1 if main.grass_at.has(c) else 0
	print("TEST weggeschwemmt=", main.washed.size(), " wiese unter wasser=", under, " davon noch mit gras=", still, " symbol armbrust=", preload("res://scripts/hud.gd").model_icon("crossbow") != null)
	print("TEST DONE")
	get_tree().quit()
