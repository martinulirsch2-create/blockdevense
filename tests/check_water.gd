extends Node
## Lebendiges Wasser: einlaufen, stauen, umleiten, austrocknen (SHOT_DIR für Bilder). Ein Bach mit seinen zwei Seen.
var main
var lw
var shots: Array[Image] = []


func _ready() -> void:
	get_tree().create_timer(280.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	if OS.get_environment("BD_SEED") != "":
		seed(int(OS.get_environment("BD_SEED")))
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 11.0
	main.day_count = 5
	lw = main.live_water
	main.player.set_physics_process(false)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	print("TEST baeche=", main.streams.size(), " seen=", main.lakes.size())
	var best := -1
	var bd := INF
	for s in main.streams.size():
		var st: Dictionary = main.streams[s]
		if st.hi < 0:
			continue   # Bergbäche: check_falls.gd
		if main.lakes[st.hi].get("frozen", false) or main.lakes[st.lo].get("frozen", false):
			continue
		var dd: float = Vector2(st.cells.keys()[0]).length()
		if OS.get_environment("BD_FLAT") == "" and main.lakes[st.hi].h - main.lakes[st.lo].h < 1:
			continue   # lieber ein Bach mit Stufen
		if dd < bd:
			bd = dd
			best = s
	var st: Dictionary = main.streams[best]
	var cells: Array = st.cells.keys()
	var mid: Vector2i = cells[cells.size() * 5 / 9]
	print("TEST bach ", best, " felder=", cells.size(), " mitte=", mid, " stufen=", st.cells[cells[0]], "->", st.cells[cells[-1]])
	_go(mid)
	await _look("0_fest", mid)
	var t0 := Time.get_ticks_msec()
	lw.wake(mid)
	while not lw.running:
		await get_tree().process_frame
	print("TEST bereit nach ms=", Time.get_ticks_msec() - t0, " felder=", lw.act.size(), " rechengang ms=", snappedf(lw.ms, 0.1))
	_state(st, "eingelaufen")
	await _look("1_lebendig", mid)
	await _ff(60.0)
	_state(st, "nach 60 s")
	if OS.get_environment("BD_MAP") != "":
		for k in [st.hi, st.lo]:
			_map(st, k)
		get_tree().quit()
		return
	await _look("1b_lebendig", mid)
	var L: Dictionary = main.lakes[st.lo]
	await _look("2_see", Vector2i(L.center), L.r * 1.7)
	# Damm quer durch den Bach
	var n := 0
	for c in cells:
		if Vector2(c - mid).length() < 3.2 and absf(Vector2(c - mid).dot(main.stream_dir[mid])) < 1.1:
			main._dig_apply(c.x, c.y, main.h_at(c.x, c.y) + 2)
			n += 1
	print("TEST damm felder=", n)
	# Kanal seitlich ins tiefere Land, 24 Felder
	var dir: Vector2 = main.stream_dir[mid]
	var side := Vector2(-dir.y, dir.x)
	var from := Vector2(mid)
	for c in cells:   # Bachfeld ein Stück oberhalb des Damms
		if absf(Vector2(c - mid).length() - 6.0) < 1.0 and Vector2(c - mid).dot(dir) < 0.0:
			from = Vector2(c)
	var h: int = st.cells[mid] - 1
	var lo := 0.0
	var hi := 0.0
	for k in range(4, 26):
		lo += main.h_at(int(from.x + side.x * k), int(from.y + side.y * k))
		hi += main.h_at(int(from.x - side.x * k), int(from.y - side.y * k))
	if hi < lo:
		side = -side
	for k in range(1, 25):
		for b in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var p: Vector2 = from + side * k + dir * b
			var c := Vector2i(floori(p.x), floori(p.y))
			if not main.stream_cells.has(c) and main.h_at(c.x, c.y) > h - k / 12:
				main._dig_apply(c.x, c.y, h - k / 12)
	await _wait_s(0.5)
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for k in 200:
		await get_tree().process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - last) / 1000.0)
		last = Time.get_ticks_usec()
	print("TEST laengstes Bild ms=", snappedf(worst, 0.1))
	for k in 4:
		await _wait_s(1.0)
		if k in [0, 1, 3]:
			await _look("3_kanal%d" % k, Vector2i(from + side * 8.0))
	await _ff(60.0)
	_state(st, "umgeleitet 60 s")
	await _look("4_umgeleitet", Vector2i(from + side * 10.0))
	await _look("4b_trocken", mid + Vector2i(dir * 9.0))
	for k in (0 if OS.get_environment("BD_SHORT") != "" else 3):
		await _ff(120.0)
		_state(st, "umgeleitet %d s" % (60 + 120 * (k + 1)))
		if k == 1:
			await _look("5_see_halb", Vector2i(L.center), L.r * 1.7)
	await _look("6_see_leer", Vector2i(L.center), L.r * 1.7)
	print("TEST fps=", Engine.get_frames_per_second())
	await _look("7_seegrund", Vector2i(L.center), 6.0)
	# Speichern und Laden: gleiche Bäche, gleiches Wasser
	var before := {"n": (lw.save().zcn / 4), "low": lw.lake_full(st.lo), "hi": lw.lake_full(st.hi), "cells": st.cells.duplicate(), "s": best, "lo": st.lo, "hik": st.hi}
	var data: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	main.queue_free()
	await _wait_s(1.0)
	Game.load_data = data
	Game.load_pending = true
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait_s(1.0)
	main.autosave_t = -1e9
	lw = main.live_water
	print("TEST geladen: laeuft=", lw.running, " felder=", (lw.save().zcn / 4), "/", before.n, " unten=", snappedf(lw.lake_full(before.lo), 0.02), "/", snappedf(before.low, 0.02),
		" oben=", snappedf(lw.lake_full(before.hik), 0.02), "/", snappedf(before.hi, 0.02), " bach gleich=", main.streams[before.s].cells == before.cells)
	for n2 in main.find_children("*", "CanvasLayer", true, false):
		n2.visible = false
	main.player.set_physics_process(false)
	main.hour = 11.0
	await _look("8_geladen", mid + Vector2i(dir * 9.0))
	_sheet()
	print("TEST DONE")
	get_tree().quit()


func _go(c: Vector2i) -> void:
	main.player.hp = 1.0e6
	main.player.global_position = Vector3(c.x, main.ground_y(c.x, c.y) + 1.0, c.y + 14)


func _state(st: Dictionary, what: String) -> void:
	lw.hold()
	var diff := 0.0
	var dry := 0
	var sp := 0.0
	for c in st.cells:
		var i: int = lw._idx(c)
		diff += absf(lw.g[i] + lw.d[i] - (st.cells[c] - main.WATER_DROP))
		dry += 1 if lw.d[i] < 0.12 else 0
		sp += sqrt(lw.fx[i] * lw.fx[i] + lw.fz[i] * lw.fz[i]) / maxf(0.1, lw.d[i])
	print("TEST ", what, ": bach abweichung=", snappedf(diff / st.cells.size(), 0.01), " trocken=", dry, "/", st.cells.size(), " tempo=", snappedf(sp / st.cells.size(), 0.01),
		" oben voll=", snappedf(lw.lake_full(st.hi), 0.01), " unten voll=", snappedf(lw.lake_full(st.lo), 0.01), " netto=", lw.live_lakes.keys().map(func(k): return [k, snappedf(lw.live_lakes[k].net, 0.01), int(lw.live_lakes[k].vol)]),
		" gerechnet=", lw.act.size(), " schlaeft=", lw.asleep, " ms=", snappedf(lw.ms, 0.1))


## Zeit vorspulen (Sekunden Wasserzeit).
func _ff(s: float) -> void:
	lw.set_process(false)   # sonst holt sich der normale Takt den Rechengang
	for k in int(s / 2.0):
		if lw.asleep:
			break
		lw.hold()
		for f in lw._todo:
			f.call()
		lw._todo.clear()
		lw._task = WorkerThreadPool.add_task(lw._work.bind(20, false, false))
		while lw._task >= 0 and not WorkerThreadPool.is_task_completed(lw._task):   # -1: das Spiel hat schon darauf gewartet (hold)
			await get_tree().process_frame
		lw.hold()
	lw.set_process(true)


func _wait_s(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _look(n: String, c: Vector2i, far := 11.0) -> void:
	if OS.get_environment("BD_SHORT") != "" and not n in ["3_kanal3", "8_geladen"]:
		return
	_go(c)
	for tr in get_tree().get_nodes_in_group("harvest_wood"):   # Bäume vor der Kamera weg
		if Vector2(tr.global_position.x - c.x, tr.global_position.z - c.y).length() < 26.0:
			tr.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	var at := Vector3(c.x, main.h_at(c.x, c.y), c.y)
	cam.position = at + Vector3(far * 0.35, far * 0.62, far)
	cam.look_at(at)
	cam.make_current()
	await _wait_s(1.0)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OS.get_environment("SHOT_DIR") + "/w_" + n + ".png")
	img.convert(Image.FORMAT_RGB8)
	img.resize(800, 450)
	shots.append(img)
	cam.queue_free()


## Karte um die Mündung: Art Boden/Spiegel je Feld.
func _map(st: Dictionary, k: int) -> void:
	var l: Dictionary = main.lakes[k]
	var near: Vector2i = st.cells.keys()[0]
	for c in st.cells:
		if Vector2(c).distance_to(Vector2(l.center)) < Vector2(near).distance_to(Vector2(l.center)):
			near = c
	print("TEST karte see ", k, " h=", l.h, " um ", near)
	for z in range(-5, 6):
		var row := ""
		for x in range(-6, 7):
			var c := near + Vector2i(x, z)
			var i: int = lw._idx(c)
			row += " %d%s%5.2f/%5.2f" % [lw.kind[i], "s" if main.stream_cells.has(c) else ("L" if main.lake_d(l, c.x + 0.5, c.y + 0.5) < l.r else "."), lw.g[i], lw.g[i] + lw.d[i]]
		print("TEST ", row)


func _sheet() -> void:
	var sheet := Image.create(1600, 450 * ((shots.size() + 1) / 2), false, Image.FORMAT_RGB8)
	for k in shots.size():
		sheet.blit_rect(shots[k], Rect2i(0, 0, 800, 450), Vector2i(800 * (k % 2), 450 * (k / 2)))
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/sheet.jpg", 0.88)
