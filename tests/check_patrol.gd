extends Node
## Schütze auf Streife über Mauer und Treppe. Aufbau wie check_dec25: Mauern auf Mauern (höchstens 4), Treppe auf der Mauer bis zur nächsten hinauf, lange Leiter, Einsturz, Speichern; Spieß in drei Stufen (SHOT_DIR).
var main
var p


func _shot(n: String, at: Vector3, from: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = from
	cam.look_at(at)
	cam.make_current()
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
	cam.queue_free()


## Bauwerk in die Hand und auf at zielen: Vorschau wie im Spiel.
func _aim(id: String, eye: Vector3, at: Vector3) -> void:
	Game.hotbar[0] = id
	Game.selected = 0
	Game.held_bp = ""
	Game.hotbar_changed.emit()
	p.set_physics_process(true)
	p.velocity = Vector3.ZERO
	p.global_position = eye - Vector3(0, p.cam.position.y, 0)
	p.look_at(Vector3(at.x, p.global_position.y, at.z))
	p.cam.rotation = Vector3.ZERO
	p.cam.look_at(at)
	for k in 3:
		await get_tree().physics_frame
	p.set_physics_process(false)


func _walk(from: Vector3, to: Vector3, n := 240) -> Vector3:
	p.hp = 100.0
	p.set_physics_process(true)
	p.velocity = Vector3.ZERO
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	Input.action_press("move_forward")
	for i in n:
		await get_tree().physics_frame
		if Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length() < 0.35:
			break
	Input.action_release("move_forward")
	p.set_physics_process(false)
	return p.global_position


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.hour = 11.0
	main.pause_menu._unlock_all()
	p = main.player
	p.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	# ebener Platz
	var o := Vector3i.ZERO
	var best := 1e9
	for x in range(-40, 40, 2):
		for z in range(-40, 40, 2):
			if Vector2(x, z).length() < 16.0:
				continue
			var bad := 0.0
			var h: int = main.h_at(x, z)
			for dx in range(-3, 11):
				for dz in range(-3, 6):
					bad += absf(main.h_at(x + dx, z + dz) - h) + (5.0 if main.water_level(x + dx, z + dz) > -INF else 0.0)
			bad += main.quarry_at(Vector2(x, z), 40.0) * 5.0 + 5.0
			if bad < best:
				best = bad
				o = Vector3i(x, h, z)
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - o.x - 4, t.global_position.z - o.z).length() < 13.0:
				t.free()
	print("TEST uneven=", best)
	var far := Vector3(0, 60, 0)
	var U2 := Vector3i.UP * 2
	for i in 8:
		main.place_structure("rampart" if i < 6 else "stone_wall", o + Vector3i(i, 0, 0), 0)   # eine Reihe Wehrmauer allein ist zwischen den Zinnen zu schmal zum Gehen
	print("TEST on wall: wall=", main.can_place("stone_wall", o + U2, far), " rampart=", main.can_place("rampart", o + U2, far), " palisade=", main.can_place("palisade", o + U2, far), " gate=", main.can_place("gate", o + U2, far), " load=", snappedf(main.load_at("stone_wall", o + U2), 0.01))
	await _aim("rampart", Vector3(o) + Vector3(0.5, 4.5, 3.0), Vector3(o) + Vector3(0.5, 2.3, 0.5))
	print("TEST hand wall cell=", p.ghost_cell == o + U2, " ok=", p.ghost_ok, " y=", snappedf(p.ghost.position.y - o.y, 0.01))
	for i in 3:
		main.place_structure("rampart" if i < 1 else "stone_wall", o + Vector3i(i, 2, 0), 0)
	main.place_structure("stone_wall", o + Vector3i(0, 4, 0), 0)
	print("TEST 4th=", main.can_place("stone_wall", o + U2 * 3, far), " load=", snappedf(main.load_at("stone_wall", o + U2 * 3), 0.01))
	main.place_structure("stone_wall", o + U2 * 3, 0)
	print("TEST 5th=", main.can_place("stone_wall", o + U2 * 4, far), " tops=", [0, 1, 2, 3].map(func(k): return snappedf(main.structures[o + U2 * k].position.y + main.WALL_TOP - o.y, 0.01)))
	print("TEST merlons under=", main.structures[o + Vector3i(1, 0, 0)].get_children().filter(func(c): return c.has_meta("merlon")).size(), " top=", main.structures[o + Vector3i(4, 0, 0)].get_children().filter(func(c): return c.has_meta("merlon")).size())
	# Treppe auf der unteren Mauer bis auf die nächste, aus der Hand gesetzt
	await _aim("stairs", Vector3(o) + Vector3(6.5, 4.0, 0.5), Vector3(o) + Vector3(3.0, 3.2, 0.5))
	print("TEST stairs ok=", p.ghost_ok, " cell=", p.ghost_cell - o, " why=", "" if p.ghost_hb.is_empty() else main.high.block("stairs", p.ghost_hb.cell, p.ghost_hb.rot, p.global_position))
	if not p.ghost_hb.is_empty():
		var hb: Dictionary = p.ghost_hb
		main.place_structure("stairs", hb.cell, hb.rot)
	await get_tree().physics_frame
	var up: Vector3 = await _walk(Vector3(o) + Vector3(7.5, 2.5, 0.5), Vector3(o) + Vector3(2.5, 0, 0.5))
	print("TEST walked to ", up - Vector3(o), " (top 4.6)")
	print("TEST merlons under stairs=", main.structures[o + Vector3i(4, 0, 0)].get_children().filter(func(c): return c.has_meta("merlon")).size())
	main.nav_cache.clear()
	print("TEST nav heights ", range(8).map(func(i): return main.nav_h(Vector2i(o.x + i, o.z)) - o.y))
	main.place_structure("ladder", o + Vector3i(7, 0, 1), 0)
	main.place_structure("ammo_depot", main.plot_cell("ammo_depot"), 0)
	await get_tree().process_frame
	get_tree().get_nodes_in_group("ammo_depots")[0].inv.add("arrow", 60)
	var w = main.spawn_worker("Guard", {"speed": 8, "accuracy": 8}, true)
	w.set_job("ballista", true)
	p.start_route(w)
	await _walk(Vector3(o) + Vector3(7.5, 2.5, 0.5), Vector3(o) + Vector3(1.5, 0, 0.5))
	print("TEST prompt ", p.route_text().replace("\n", " | "))
	p._route_end(true)
	print("TEST route points ", w.area.patrol.size(), " ", w.area)
	main.hour = 21.0
	Engine.time_scale = 2.0
	var hi := -99.0
	var xs := [99.0, -99.0]
	var foe = null
	for i in 160:
		await get_tree().create_timer(0.5).timeout
		var r: Vector3 = w.global_position - Vector3(o)
		if r.y > 1.8:
			xs = [minf(xs[0], r.x), maxf(xs[1], r.x)]
		hi = maxf(hi, r.y)
		if i % 10 == 0:
			print("TEST %.0f s pos (%.1f %.1f %.1f) %s wp=%d arrows=%d" % [i * 0.5, r.x, r.y, r.z, w.activity(), w._patrol_i, w.bag.count("arrow")])
		if i == 110:
			foe = main._spawn_enemy("orc", Vector3(o) + Vector3(4, 1, 14))
			foe.hp = 400.0
		if i == 118:
			for n in main.find_children("*", "CanvasLayer", true, false):
				n.visible = false
			p.visible = false
			main.hour = 11.0
			w._wake_t = w.clock + 999.0
			await _shot("patrol", w.global_position + Vector3.UP, w.global_position + Vector3(2.5, 2.0, 3.5))
	print("TEST walked x ", xs, " highest ", hi, " foe hp ", foe.hp if is_instance_valid(foe) else 0)
	var d: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	print("TEST saved ", d.workers.map(func(e): return e.area.has("patrol")))
	print("TEST DONE")
	get_tree().quit()
