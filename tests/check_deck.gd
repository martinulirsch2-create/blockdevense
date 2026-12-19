extends Node
## Balken über F (2 je Meter), blanke Balken tragen niemanden, Plattformen, schräge Hurde, Hängebrücken verschieden lang, alter Spielstand (SHOT_DIR).
var main
var p


func _shot(n: String) -> void:
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _cam(from: Vector3, to: Vector3) -> void:
	p.velocity = Vector3.ZERO
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	p.cam.rotation = Vector3.ZERO
	p.cam.look_at(to)


func _clear(c: Vector2, r: float) -> void:
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - c.x, t.global_position.z - c.y).length() < r:
				t.free()


## Bauwerk in die Hand, zielen, klicken. Gibt das Bauwerk zurück.
func _hand(id: String, eye: Vector3, at: Vector3, shot := "") -> Node:
	Game.unlock_blueprint(id)
	Game.held_bp = ""
	Game.hotbar[0] = id
	Game.selected = 0
	Game.hotbar_changed.emit()
	p.set_physics_process(true)
	_cam(eye - Vector3(0, p.cam.position.y, 0), at)
	for k in 3:
		await get_tree().physics_frame
	p.set_physics_process(false)
	if shot != "":
		await _shot(shot)
	var ok: bool = p.ghost_ok
	var c: Vector3i = p.ghost_cell
	p._place()
	var s = main.structures.get(c)
	print("TEST hand ", id, " ok=", ok, " cell=", c, " placed=", s != null and s.id == id)
	return s


func _walk(from: Vector3, to: Vector3, n := 200) -> float:
	p.hp = 100.0
	p.set_physics_process(true)
	p.velocity = Vector3.ZERO
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	Input.action_press("move_forward")
	var best := INF
	for i in n:
		await get_tree().physics_frame
		best = minf(best, p.global_position.distance_to(to))
		if i % 60 == 0:
			print("TEST   walk ", i, " ", p.global_position.snappedf(0.01), " floor=", p.is_on_floor(), " wall=", p.is_on_wall())
		if best < 0.5:
			break
	Input.action_release("move_forward")
	p.set_physics_process(false)
	return snappedf(best, 0.1)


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
	for it in ["stick", "nail", "plank", "wood", "stone", "stone_brick", "beam", "iron", "hide"]:
		Game.add_item(it, 400)
	var x := 22
	var z := 4
	_clear(Vector2(x + 10, z), 24)
	var g := 0
	for i in 24:
		g = maxi(g, main.h_at(x + i, z))
	for i in [0, 5]:
		for y in range(main.h_at(x + i, z), g + 3):
			main.place_structure("stone_block", Vector3i(x + i, y, z), 0)
	for i in [8, 10, 12, 22]:   # zwei Brücken: 1 und 9 Felder
		for y in range(main.h_at(x + i, z), g + 3):
			main.place_structure("stone_block", Vector3i(x + i, y, z), 0)
	var top := g + 3
	var o := Vector3(x, top, z)
	Game.unlock_blueprint("beam")
	print("TEST menu beam=", p.hud._in_menu(Game.BLUEPRINTS.beam, "beam"), " farmhouse cat=", Game.BLUEPRINTS.farmhouse.cat, " platform known=", "platform" in Game.blueprints)
	# Balken aus dem Baumenü: zwei Klicks
	Game.hotbar[0] = ""
	Game.hold_blueprint("beam")
	var n0 := Game.count("beam")
	await _span(Vector3i(x, top - 1, z), Vector3i(x + 5, top - 1, z), "e_beam")
	var bc := Vector3i(x + 1, top - 1, z)
	var bs = main.structures.get(bc)
	print("TEST beam=", bs != null and bs.id == "beam", " cost=", n0 - Game.count("beam"), " fields=", bs.cells.size() if bs else 0)
	# blank: man fällt hindurch, nichts lässt sich bauen
	p.set_physics_process(true)
	p.global_position = o + Vector3(2.5, 0.3, 0.5)
	p.velocity = Vector3.ZERO
	for i in 60:
		await get_tree().physics_frame
	print("TEST bare: fell to ", snappedf(p.global_position.y - top, 0.1), " nav=", main.nav_h(Vector2i(x + 2, z)) - top)
	await _hand("railing", o + Vector3(1.5, 2.2, 3.4), o + Vector3(1.5, 0.0, 0.8))
	await _hand("hoarding", o + Vector3(2.5, 2.0, -2.6), o + Vector3(2.5, 0.0, 0.3), "e_hoard_bare")
	print("TEST bare block=", main.can_place("stone_block", Vector3i(x + 3, top, z), Vector3.ZERO))
	# Boden Stück für Stück, auch von unten gezielt
	for i in [1, 2, 3, 4]:
		var eye := Vector3(i + 0.5, 1.9, 2.4) if i < 4 else Vector3(i + 0.2, -1.6, 2.0)
		await _hand("platform", o + eye, o + Vector3(i + 0.5, -0.1, 0.5), "e_platform" if i == 2 else "")
	var decks := 0
	for i in [1, 2, 3, 4]:
		decks += 1 if not main.bare_beam(Vector3i(x + i, top - 1, z)) else 0
	print("TEST decks=", decks, " nav rel=", main.nav_h(Vector2i(x + 2, z)) - top)
	print("TEST walk deck rest=", await _walk(o + Vector3(0.5, 0.3, 0.5), o + Vector3(5.5, 0.0, 0.5), 400), " y=", snappedf(p.global_position.y - top, 0.01))
	await _hand("railing", o + Vector3(1.5, 2.2, 3.4), o + Vector3(1.5, 0.0, 0.8))
	p.build_diag = true
	await _hand("hoarding", o + Vector3(3.5, 2.2, -2.8), o + Vector3(3.5, 0.0, 0.3), "e_hoard_diag_ghost")
	p.build_diag = false
	await _hand("hoarding", o + Vector3(2.5, -1.5, -2.2), o + Vector3(2.5, -0.15, 0.2), "e_hoard_below")
	_cam(o + Vector3(1.0, 1.6, 6.5), o + Vector3(2.8, 0.2, 0.5))
	await _shot("e_deck")
	_cam(o + Vector3(4.5, 2.4, -5.0), o + Vector3(3.0, 0.4, 0.5))
	await _shot("e_deck_back")
	# Hängebrücken: Länge aus den beiden Punkten
	Game.unlock_blueprint("rope_bridge")
	for e in [[8, 10], [12, 22]]:
		Game.hold_blueprint("rope_bridge")
		await _span(Vector3i(x + e[0], top - 1, z), Vector3i(x + e[1], top - 1, z), "e_rope%d" % e[1])
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "rope_bridge":
			print("TEST rope fields=", s.cells.size())
	_cam(o + Vector3(14.0, 1.5, 9.0), o + Vector3(14.0, -0.3, 0.5))
	await _shot("e_ropes")
	# Arbeiter: von allen Seiten über die Treppe auf den Gang
	var best := Vector2i(x, z + 8)   # flachste Stelle in der Nähe
	var bd := 99
	for dz in range(-30, 31, 2):
		for dx in range(-30, 31, 2):
			var q := Vector2i(x + 10 + dx, z + 8 + dz)
			var lo := 99
			var hi := -99
			for e in [Vector2i(-7, 0), Vector2i(-4, 3), Vector2i(-4, -3), Vector2i(0, 0), Vector2i(4, 3), Vector2i(4, -3), Vector2i(2, 0)]:
				lo = mini(lo, main.h_at(q.x + e.x, q.y + e.y))
				hi = maxi(hi, main.h_at(q.x + e.x, q.y + e.y))
			if hi - lo < bd and q.length() > 16.0 and main.water_level(q.x, q.y) == -INF and main.water_level(q.x - 5, q.y) == -INF:
				bd = hi - lo
				best = q
	_clear(Vector2(best), 14)
	var wy: int = main.h_at(best.x, best.y) + 3
	for i in 4:
		for y in range(main.h_at(best.x + i, best.y), wy):
			main.place_structure("stone_block", Vector3i(best.x + i, y, best.y), 0)
	o = Vector3(best.x, wy, best.y)
	var wc := Vector3i(best.x, wy - 1, best.y)
	var sn: Dictionary = main.high.snap("stairs", wc + Vector3i(-1, 0, 0), {"point": Vector3(wc) + Vector3(0, 0.5, 0.5), "normal": Vector3(-1, 0, 0), "node": main.structures[wc]}, Vector3(1, 0, 0))
	print("TEST flat diff=", bd, " stairs=", sn)
	main.place_structure("stairs", sn.cell, sn.rot)
	main.nav_cache.clear()
	main.nav_obst_t = -100.0
	await get_tree().physics_frame
	_cam(o + Vector3(-3.0, 1.0, 7.0), o + Vector3(-1.5, -1.0, 0.5))
	for from in [Vector3(-1.5, 0, 1.15), Vector3(-2.5, 0, -0.15), Vector3(-1.0, 0, 3.5), Vector3(2.5, 0, -3.0), Vector3(-7.0, 0, 0.5)]:
		var w = main.spawn_worker("Tim", {"speed": 3, "skill": 3, "strength": 3}, true)
		w.set_physics_process(false)
		var at: Vector3 = o + from
		at.y = main.ground_y(at.x, at.z) + 0.1
		w.global_position = at
		var there := false
		var t := 0
		while t < 900 and not there:
			t += 1
			w.clock += 1.0 / 60.0
			w.velocity.y -= 20.0 / 60.0
			there = w._go(o + Vector3(1.5, 0.0, 0.5), 0.6, 1.0 / 60.0, 1.0)
			w.move_and_slide()
			await get_tree().physics_frame
		print("TEST worker stairs from ", from, " there=", there, " t=", snappedf(t / 60.0, 0.1), " at=", (w.global_position - o).snappedf(0.1))
		if not there:
			await _shot("e_worker_stuck")
		w.queue_free()
	for id in Game.BLUEPRINTS:
		for k in Game.BLUEPRINTS[id].cost:
			if Game.item_name(k) == k:
				print("TEST cost without name: ", id, " ", k)
	o = Vector3(x, top, z)
	# Boden weg: Hurde darauf fällt, Balken bleibt; Balken weg: Boden fällt
	main.remove_structure(main.structures[Vector3i(x + 3, top - 1, z) + main.high.DECK])
	await get_tree().create_timer(1.0).timeout
	print("TEST deck gone: hoarding=", main.structures.has(Vector3i(x + 3, top, z)), " beam=", main.structures.has(bc), " rail=", main.structures.has(Vector3i(x + 1, top, z)))
	# Speichern wie ein alter Stand (ohne Boden): Balken bekommen ihn beim Laden
	var d: Dictionary = main.build_save() if main.has_method("build_save") else {}
	print("TEST save decks=", d.get("decks"), " n=", d.get("structures", []).filter(func(q): return q.id == "platform").size())
	main.remove_structure(main.structures[bc])
	await get_tree().create_timer(1.2).timeout
	print("TEST beam gone: decks=", main.structures.has(bc + main.high.DECK), " rail=", main.structures.has(Vector3i(x + 1, top, z)))
	Game.level = 99
	Game.xp_unlocked = true
	Game.xp = 0.0
	Game._gain_xp(1.0e9)
	print("TEST level=", Game.level, " xp=", Game.xp)
	print("TEST DONE")
	get_tree().quit()


## Balken oder Hängebrücke mit zwei Klicks spannen.
func _span(a: Vector3i, b: Vector3i, shot: String) -> void:
	p.set_physics_process(true)
	_cam(Vector3(a) + Vector3(-1.2, 2.6 - p.cam.position.y, 2.4), Vector3(a) + Vector3(0.5, 0.95, 0.5))
	for k in 3:
		await get_tree().physics_frame
	p.set_physics_process(false)
	await _shot(shot + "_start")
	p._place()
	p.set_physics_process(true)
	_cam(Vector3(a) + Vector3(-0.6, 2.6 - p.cam.position.y, 2.4), Vector3(b) + (Vector3(0.4, 0.9, 0.5) if shot == "e_beam" else Vector3(0.4, 0.3, 0.5)))   # Brücke: auf die Mauerseite gezielt
	for k in 3:
		await get_tree().physics_frame
	p.set_physics_process(false)
	await _shot(shot + "_ghost")
	print("TEST span active=", p.line_active, " end ok=", p.beam_end == b, " ", p.beam_end - b)
	p._place()
	p.set_physics_process(false)
