extends Node
## Steinmauern am Hang, Ecken und schräge Anschlüsse, Palisadenecke, Mauerstufe, Dreieckträger, Last (SHOT_DIR).
var main
var p


func _shot(n: String) -> void:
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _cam(from: Vector3, to: Vector3) -> void:
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	p.cam.rotation = Vector3.ZERO
	p.cam.look_at(to)


func _put(id: String, x: int, z: int, rot := 0) -> Node:
	var c := Vector3i(x, main.h_at(x, z), z)
	main.place_structure(id, c, rot)
	return main.structures[c]


func _top(n: Node) -> float:
	return n.position.y + main.WALL_TOP


func _clear(c: Vector2, r: float) -> void:
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - c.x, t.global_position.z - c.y).length() < r:
				t.free()


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	p = main.player
	p.hud.hide()
	p.set_physics_process(false)
	# Hang suchen: 9 Felder, Anstieg in Einerschritten
	var sx := 0
	var sz := 0
	for r in range(22, 90):
		for k in 60:
			var a := k * TAU / 60.0
			var x := roundi(cos(a) * r)
			var z := roundi(sin(a) * r)
			var hs := range(9).map(func(i): return main.h_at(x + i, z))
			var ok := true
			for i in 8:
				ok = ok and absi(hs[i + 1] - hs[i]) <= 1 and not main._hard_cell(x + i, z)
			if ok and hs.max() - hs.min() >= 3 and hs.min() > 2 and not range(-4, 12).any(func(i): return main.in_safe_zone(Vector3i(x + i, 0, z))):
				sx = x
				sz = z
				break
		if sx != 0:
			break
	_clear(Vector2(sx + 4, sz + 4), 16)
	var row := []
	for i in 9:
		row.append(_put("stone_wall", sx + i, sz))
	for i in 9:
		_put("palisade", sx + i, sz + 4, 0)
	print("TEST slope at ", sx, ",", sz, " h=", range(9).map(func(i): return main.h_at(sx + i, sz)), " tops=", row.map(func(n): return snappedf(_top(n), 0.01)))
	var mid := Vector3(sx + 4.5, row[4].position.y + 1.0, sz + 0.5)
	_cam(mid + Vector3(0, 3.5, 10.5), mid)
	await _shot("w_slope")
	# Mauerstufen auf alle Sprünge
	var n := 0
	for s in row:
		var c: Vector3i = s.cells[1] + Vector3i.UP
		for e in main.step_dirs(c):
			main.place_structure("wall_step", c, main.step_rot(e))
			n += 1
			break
	print("TEST steps=", n)
	_cam(mid + Vector3(-1, 4.0, 5.0), mid + Vector3(0, 1, 0))
	await _shot("w_steps")
	# darüber laufen (mit der echten Spielerphysik)
	var low = row[0] if _top(row[0]) < _top(row[8]) else row[8]
	var high = row[8] if low == row[0] else row[0]
	p.set_physics_process(true)
	p.global_position = Vector3(low.position.x, _top(low) + 0.3, low.position.z)
	p.velocity = Vector3.ZERO
	var dir: Vector3 = (high.position - low.position) * Vector3(1, 0, 1)
	p.look_at(p.global_position + dir)
	Input.action_press("move_forward")
	var reach := 0.0
	for i in 200:
		await get_tree().physics_frame
		reach = maxf(reach, (p.global_position - low.position).dot(dir.normalized()))
		if reach > 8.2:
			break
	Input.action_release("move_forward")
	print("TEST walk reach=", snappedf(reach, 0.1), " of 8, y=", snappedf(p.global_position.y, 0.01), " top=", snappedf(_top(high), 0.01))
	p.set_physics_process(false)
	# Anschlüsse auf ebenem Platz: gerade -> schräg -> gerade, Ecke, Wehrmauer
	var bx := 20
	var bz := 2
	_clear(Vector2(bx + 6, bz + 6), 18)
	for id in ["stone_wall", "rampart"]:
		var ox := bx + (14 if id == "rampart" else 0)
		for i in 3:
			_put(id, ox + i, bz)
		for i in 3:
			_put(id, ox + 3 + i, bz + 1 + i, 4)
		for i in 3:
			_put(id, ox + 5, bz + 4 + i, 1)
		for i in 2:   # V: schräg zurück
			_put(id, ox + 4 - i, bz + 7 + i, 5)
		print("TEST arms ", id, "=", get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == id and not main._wall_arms(s).is_empty()).size())
		var gm := Vector3(ox + 3.5, main.h_at(ox + 3, bz + 3) + 1.5, bz + 3.5)
		_cam(gm + Vector3(5.5, 6.5, 5.5), gm)
		await _shot("w_join_" + id)
		_cam(gm + Vector3(-6.0, 1.5, 4.5), gm)
		await _shot("w_join2_" + id)
	# Lücken: Strahlen quer durch die Anschlüsse auf Brusthöhe
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	await get_tree().physics_frame
	var holes := 0
	for id in ["stone_wall", "rampart"]:
		var ox := bx + (14 if id == "rampart" else 0)
		for i in 60:   # an der Naht gerade/schräg entlang
			var q := Vector3(ox + 2.2 + i * 0.03, 0, bz + 0.5 + maxf(0.0, i * 0.03 - 0.3))
			q.y = main.ground_y(q.x, q.z) + 1.2
			var side := Vector3(1, 0, -1).normalized() * 2.0
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(q + side, q - side, 1)).is_empty():
				holes += 1
	print("TEST holes=", holes)
	# Palisadenecken (alle vier) und schräg
	var px := 4
	var pz := 24
	_clear(Vector2(px + 4, pz + 4), 14)
	for i in 5:
		_put("palisade", px + i, pz, 0)
		_put("palisade", px + i, pz + 6, 2)
	for i in range(1, 6):
		_put("palisade", px, pz + i, 1)
		_put("palisade", px + 5 - 1, pz + i, 3)
	var pm := Vector3(px + 2.5, main.h_at(px + 2, pz + 3) + 0.5, pz + 3.5)
	_cam(pm + Vector3(0, 6.5, 6.0), pm)
	await _shot("w_pal")
	# Last und Dreieckträger
	var tx := -24
	var tz := 8
	_clear(Vector2(tx + 5, tz), 14)
	var h0 := 0
	for i in 12:
		h0 = maxi(h0, main.h_at(tx + i, tz))
	for x in [tx, tx + 6]:
		for y in range(main.h_at(x, tz), h0 + 3):
			main.place_structure("stone_block", Vector3i(x, y, tz), 0)
	var top := h0 + 2
	var pl: Dictionary = main.beam_plan(Vector3i(tx, top, tz), Vector3i(tx + 6, top, tz), Vector3.ZERO)
	main.place_structure("beam", pl.cell, pl.rot)
	var strains := []
	for i in 5:
		strains.append(snappedf(main.load_at("stone_block", Vector3i(tx + 1 + i, top + 1, tz)), 0.01))
		if i < 3:
			main.place_structure("stone_block", Vector3i(tx + 1 + i, top + 1, tz), 0)
	print("TEST beam stone strains=", strains, " wood=", snappedf(main.load_at("wood_block", Vector3i(tx + 4, top + 1, tz)), 0.01), " wall=", snappedf(main.load_at("stone_wall", Vector3i(tx + 4, top + 1, tz)), 0.01))
	var bc := Vector3i(tx - 1, top, tz)
	print("TEST bracket dirs=", main.bracket_dirs(bc), " can=", main.can_place("bracket", bc, Vector3.ZERO), " free_air=", main.can_place("bracket", bc + Vector3i(-1, 0, 0), Vector3.ZERO))
	main.place_structure("bracket", bc, main.bracket_dirs(bc)[0])
	var far_b: Array = main.bracket_dirs(bc + Vector3i(-1, 0, 0))
	main.place_structure("bracket", Vector3i(tx, top, tz + 1), main.bracket_dirs(Vector3i(tx, top, tz + 1))[0])
	print("TEST chain_bracket=", far_b, " on_bracket block=", snappedf(main.load_at("stone_block", bc + Vector3i.UP), 0.01), " wall=", snappedf(main.load_at("stone_wall", bc + Vector3i.UP), 0.01), " rampart=", snappedf(main.load_at("rampart", bc + Vector3i.UP), 0.01))
	main.place_structure("ballista", bc + Vector3i.UP, 0)
	var lm := Vector3(tx + 2.5, top, tz + 0.5)
	_cam(lm + Vector3(-5.0, -0.6, 7.0), lm)
	await _shot("w_load")
	# Vorschau über die Hotbar: leer, voll, zu viel
	p.set_physics_process(true)
	Game.add_item("stone", 200)
	Game.add_item("stone_block", 9)
	Game.unlock_blueprint("stone_block")
	Game.held_bp = ""
	Game.hotbar[0] = "stone_block"
	Game.selected = 0
	Game.hotbar_changed.emit()
	for i in [4, 3]:
		p.global_position = Vector3(tx + 1.6 + i, top + 2.0, tz + 4.4)
		_cam(p.global_position, Vector3(tx + 1.5 + i, top + 1.0, tz + 0.6))
		for k in 3:
			await get_tree().physics_frame
		await get_tree().process_frame
		print("TEST ghost i=", i, " cell=", p.ghost_cell - Vector3i(tx + 1, top + 1, tz), " ok=", p.ghost_ok, " loose=", p.ghost_loose, " load=", snappedf(p.ghost_load, 0.01))
		p.set_physics_process(false)
		await _shot("w_ghost%d" % i)
		p.set_physics_process(true)
		p.velocity = Vector3.ZERO
	p.set_physics_process(false)
	# überladen: bricht ein
	main.place_structure("stone_block", Vector3i(tx + 4, top + 1, tz), 0)
	main.place_structure("stone_wall", Vector3i(tx + 5, top + 1, tz), 0)
	main.support_lost([], [Vector3i(tx + 5, top + 1, tz)]) if false else main.support_lost([Vector3i(tx + 5, top, tz)], [Vector3i(tx + 5, top + 1, tz)])
	await get_tree().create_timer(0.9).timeout
	await _shot("w_break")
	print("TEST overload beam_gone=", not main.structures.has(pl.cell), " bracket_left=", main.structures.has(bc))
	# Mauer weg -> Träger weg
	main.remove_structure(main.structures[Vector3i(tx, top - 1, tz)])
	await get_tree().create_timer(1.0).timeout
	print("TEST bracket_gone=", not main.structures.has(bc))
	# Speichern und neu setzen
	var steps := get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "wall_step")
	if not steps.is_empty():
		var s0 = steps[0]
		var d0 := [s0.cells[0], s0.get_meta("step"), s0.position, s0.rotation.y]
		main.remove_structure(s0)
		await get_tree().process_frame
		main.place_structure("wall_step", d0[0], d0[1])
		var s1 = main.structures[d0[0]]
		print("TEST step_again=", s1.position.is_equal_approx(d0[2]) and is_equal_approx(s1.rotation.y, d0[3]))
	# von Hand setzen: auf Mauer und Säule zielen, einrasten, bauen
	for it in [["nail", 20], ["stone_brick", 20], ["beam", 5]]:
		Game.add_item(it[0], it[1])
	var ha := Vector3i.ZERO   # Mauer mit höherem Nachbarn und freier Krone
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "stone_wall" and s.cells.size() > 1 and not main.step_dirs(s.cells[1] + Vector3i.UP).is_empty():
			ha = s.cells[1] + Vector3i.UP
	for job in [["wall_step", Vector3(ha) + Vector3(0.5, 0.3, 0.5), Vector3(1.2, 1.0, 2.6)], ["bracket", Vector3(tx + 6.5, top + 0.5, tz + 0.95), Vector3(0.3, 0.6, 2.8)]]:
		Game.unlock_blueprint(job[0])
		Game.held_bp = ""
		Game.hotbar[0] = job[0]
		Game.selected = 0
		Game.hotbar_changed.emit()
		p.velocity = Vector3.ZERO
		p.set_physics_process(true)
		_cam(job[1] + job[2] - Vector3(0, 1.0, 0), job[1])
		for k in 3:
			await get_tree().physics_frame
		p.set_physics_process(false)
		var gc: Vector3i = p.ghost_cell
		await _shot("w_hand_" + job[0])
		print("TEST hand ", job[0], " ok=", p.ghost_ok, " cell=", gc)
		p._place()
		print("TEST   placed=", main.structures.has(gc) and main.structures[gc].id == job[0])
	# Forschungstisch
	p.hud.show()
	var names := ["beams", "brackets", "wall_steps"].map(func(i): return Game.research_tree_data().has(i))
	print("TEST research nodes=", names)
	Game.unlock_blueprint("bracket")
	Game.unlock_blueprint("wall_step")
	p.hud.open_research(null)
	await _shot("w_research")
	p.hud.close_menus()
	if p.hud.has_method("open_inventory"):
		p.hud.open_inventory()
	else:
		p.hud.toggle_inventory()
	await _shot("w_inv")
	print("TEST DONE")
	get_tree().quit()
