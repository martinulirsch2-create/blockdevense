extends Node
## Bodenvielfalt und Triplanar: Wiese, Wald, Hang, Seeufer, Lager mit Pfad. SHOT_DIR = Zielordner.

var dir := ""
var main


func _shot(name: String, wait := 0.6) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _look(cam: Camera3D, tgt: Vector3, off: Vector3) -> void:
	cam.global_position = tgt + off
	cam.look_at(tgt)


func _no_tree(p: Vector2, r: float) -> bool:
	for t in main.tree_cells:
		if Vector2(t).distance_to(p) < r:
			return false
	return true


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var t0 := Time.get_ticks_msec()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	print("TEST load_ms ", Time.get_ticks_msec() - t0)
	main.hour = 10.5
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.global_position += Vector3(0, 80, 0)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	# Pfad vom Lager nach Osten austreten
	for x in range(3, 30):
		var c := Vector2i(x, roundi(sin(x * 0.25) * 2.0))
		main.wear[c] = 200
		main._wear_pixel(c)
	main.splat_tex.update(main.splat_img)
	_look(cam, Vector3(10, main.ground_y(10, 0), 0), Vector3(-6, 7, 9))
	await _shot("g1_lager_pfad", 1.0)
	# Wiese nah
	var m := Vector3(18, 0, -14)
	m.y = main.ground_y(m.x, m.z)
	_look(cam, m, Vector3(3, 2.2, 4))
	await _shot("g2_wiese_nah", 0.4)
	# Wald
	var tc: Vector2i = main.tree_cells[main.tree_cells.size() / 3]
	for t in main.tree_cells:
		if Vector2(t).length() > 40 and Vector2(t).length() < 90:
			tc = t
			break
	var wt := Vector3(tc.x + 2.5, main.ground_y(tc.x + 2.5, tc.y + 2.5), tc.y + 2.5)
	_look(cam, wt, Vector3(4, 3, 5))
	await _shot("g3_wald", 0.4)
	# steiler Hang
	var best := Vector2i.ZERO
	var bs := 0.0
	for r in range(30, 140, 3):
		for a in 48:
			var x := roundi(cos(a * TAU / 48.0) * r)
			var z := roundi(sin(a * TAU / 48.0) * r)
			var cn: PackedFloat32Array = main.cell_corners(x, z)
			var s: float = maxf(absf(cn[0] - cn[2]), absf(cn[1] - cn[3]))
			if s > bs and not main._hard_cell(x, z):
				bs = s
				best = Vector2i(x, z)
	var ht := Vector3(best.x + 0.5, main.ground_y(best.x + 0.5, best.y + 0.5), best.y + 0.5)
	print("TEST slope ", best, " ", bs)
	_look(cam, ht, Vector3(7, 3, 7))
	await _shot("g4_hang", 0.4)
	_look(cam, ht, Vector3(-2, 1.5, 3))
	await _shot("g5_hang_nah", 0.4)
	# Seeufer
	if main.lakes.size() > 0:
		var l = main.lakes[0]
		var sh := Vector3(l.center.x + l.r + 1.0, 0, l.center.y)
		for k in 6:
			var cx := floori(l.center.x + l.r - 1.0 + k)
			print("TEST shore ", k, " water=", main.water_level(cx + 0.5, l.center.y) > -INF, " splat=", main.splat_img.get_pixel(cx + main.HALF, floori(l.center.y) + main.HALF))
		sh.y = main.ground_y(sh.x, sh.z)
		_look(cam, sh, Vector3(5, 4, 6))
		await _shot("g6_ufer", 0.4)
	# Pechquelle
	if main.pitch_spots.size() > 0:
		var pc: Vector2i = main.pitch_spots[0].center
		_look(cam, Vector3(pc.x + 0.5, main.ground_y(pc.x + 0.5, pc.y + 0.5), pc.y + 0.5), Vector3(9, 10, 12))
		await _shot("g8_pech", 0.4)
	# Feindlager
	if main.camps.size() > 0:
		var cc: Vector2i = main.camps[0].center
		_look(cam, Vector3(cc.x + 0.5, main.camps[0].h, cc.y + 0.5), Vector3(14, 18, 20))
		await _shot("g9_lager", 0.4)
	# Burg mit Bergfuß
	if main.caves.size() > 0:
		var bc = main.caves[0].center
		_look(cam, Vector3(bc.x, main.caves[0].h, bc.y), Vector3(8, 45, 30))
		await _shot("g10_burg", 0.4)
	# großes Haus auf leichtem Hang: Planierfläche, Sockel, festgetretener Rand
	var id := "big_house"
	var hc := Vector3i(9999, 0, 0)
	for r in range(25, 80):
		for a in 48:
			var cell := Vector3i(roundi(cos(a * TAU / 48.0) * r), 0, roundi(sin(a * TAU / 48.0) * r))
			cell.y = main.anchor_height(id, cell)
			if main.footprint_ok(id, cell) and not main.structures.has(cell) and Vector2(cell.x, cell.z).length() > 20 and _no_tree(Vector2(cell.x, cell.z), 9.0):
				var lo := 999
				var hi := -999
				for c in main.footprint(id, cell):
					lo = mini(lo, main.h_at(c.x, c.y))
					hi = maxi(hi, main.h_at(c.x, c.y))
				if hi - lo >= 1:
					hc = cell
					break
		if hc.x != 9999:
			break
	print("TEST haus ", hc)
	if hc.x != 9999:
		main.place_structure(id, hc, 0)
		_look(cam, Vector3(hc.x + 1.5, hc.y, hc.z + 1.5), Vector3(7, 3.5, 8))
		await _shot("g11_haus", 0.8)
	# Höhle: Eingang von oben, dann zwei Blicke im Gang
	if main.mines.size() > 0:
		var mn = main.mines[0]
		var p0: Vector2i = mn.path[0]
		_look(cam, Vector3(p0.x + 0.5, mn.h0, p0.y + 0.5), Vector3(5, 7, 6))
		await _shot("g12_hoehle_eingang", 0.4)
		for l in main.find_children("*", "DirectionalLight3D", true, false):
			l.shadow_enabled = false
		await _shot("g12b_ohne_schatten", 0.4)
		for l in main.find_children("*", "DirectionalLight3D", true, false):
			l.shadow_enabled = true
		for j in [mn.path.size() / 3, mn.path.size() * 2 / 3]:
			var a: Vector2i = mn.path[j]
			var b: Vector2i = mn.path[mini(j + 3, mn.path.size() - 1)]
			var fa: Vector3 = main._cell_point(mn, a) + Vector3(0, 1.3, 0)
			var fb: Vector3 = main._cell_point(mn, b) + Vector3(0, 0.6, 0)
			cam.global_position = fa
			cam.look_at(fb)
			await _shot("g13_hoehle_%d" % j, 0.4)
	# Bach
	if main.stream_cells.size() > 0:
		var sc: Vector2i = main.stream_cells.keys()[main.stream_cells.size() / 2]
		_look(cam, Vector3(sc.x + 0.5, main.ground_y(sc.x + 0.5, sc.y + 0.5), sc.y + 0.5), Vector3(4, 5, 5))
		await _shot("g14_bach", 0.4)
		# Mündung in einen See und größte Stufe im Bach
		var mouth := Vector2i(9999, 0)
		var step := Vector2i(9999, 0)
		var bstep := 0
		for c: Vector2i in main.stream_cells:
			for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + nb
				if mouth.x == 9999 and main._in_lake(n, 0.0):
					mouth = c
				if main.stream_cells.has(n) and main.stream_cells[c] - main.stream_cells[n] > bstep:
					bstep = main.stream_cells[c] - main.stream_cells[n]
					step = c
		print("TEST bachstufe ", bstep, " bei ", step)
		if mouth.x != 9999:
			_look(cam, Vector3(mouth.x + 0.5, main.ground_y(mouth.x + 0.5, mouth.y + 0.5), mouth.y + 0.5), Vector3(3, 3.5, 4))
			await _shot("g14b_muendung", 0.4)
		if step.x != 9999:
			_look(cam, Vector3(step.x + 0.5, main.ground_y(step.x + 0.5, step.y + 0.5), step.y + 0.5), Vector3(3, 3.5, 4))
			await _shot("g14c_stufe", 0.4)
	# Gegrabene Stelle neben dem Lager
	var gp := Vector2i(12, -8)
	for a in 36:
		var t := Vector2i(roundi(cos(a * 0.17) * 16.0), roundi(sin(a * 0.17) * 16.0))
		if _no_tree(Vector2(t), 8.0) and not main._hard_cell(t.x, t.y):
			gp = t
			break
	for dz in range(-1, 2):
		for dx in range(-2, 2):
			var gx := gp.x + dx
			var gz := gp.y + dz
			main._dig_apply(gx, gz, main.h_at(gx, gz) - 1)
	_look(cam, Vector3(gp.x, main.ground_y(gp.x, gp.y), gp.y), Vector3(4, 7, 6))
	await _shot("g15_grube", 0.6)
	# Übersicht von oben schräg
	_look(cam, Vector3(20, 4, -20), Vector3(-25, 30, 35))
	await _shot("g7_uebersicht", 0.6)
	get_tree().quit()
