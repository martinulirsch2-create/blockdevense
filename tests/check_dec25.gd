extends Node
## Mauern auf Mauern (höchstens 4), Treppe auf der Mauer bis zur nächsten hinauf, lange Leiter, Einsturz, Speichern; Spieß in drei Stufen (SHOT_DIR).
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
	# Leiter bis ganz nach oben
	main.place_structure("ladder", o + Vector3i(0, 0, 1), 0)
	p.set_physics_process(true)
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(o) + Vector3(0.5, 0.2, 1.5)
	p.look_at(p.global_position + Vector3.FORWARD)
	Input.action_press("move_forward")
	var top := 0.0
	for i in 330:
		await get_tree().physics_frame
		top = maxf(top, p.global_position.y - o.y)
	Input.action_release("move_forward")
	p.set_physics_process(false)
	print("TEST ladder climbed to ", snappedf(top, 0.1), " end ", p.global_position - Vector3(o))
	main.place_structure("rampart", o + Vector3i(1, 2, 0) + U2, 0)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.visible = false
	await _shot("d25_stack", Vector3(o) + Vector3(3, 3, 0), Vector3(o) + Vector3(6, 6, 9))
	# Ork-Leiter an der gestapelten Mauer
	var lad = main.place_enemy_ladder(Vector3(o) + Vector3(2.5, 0, -1.0), main.structures[o + Vector3i(2, 0, 0)])
	print("TEST orc ladder top=", lad.top - o.y if lad else null)
	if lad:
		var orc = main._spawn_enemy("orc", lad.foot())
		if orc:
			orc._start_climb(lad)
			await get_tree().create_timer(8.0).timeout
			if is_instance_valid(orc):
				print("TEST orc at ", orc.global_position - Vector3(o), " climbing=", orc.climb != null)
				orc.free()
	# Speichern und Laden
	var d: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	main.free()
	Game.load_data = d
	Game.load_pending = true
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	p = main.player
	p.set_physics_process(false)
	print("TEST loaded tops=", [0, 1, 2, 3].map(func(k): return snappedf(main.structures[o + U2 * k].position.y + main.WALL_TOP - o.y, 0.01) if main.structures.has(o + U2 * k) else null), " stairs=", get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "stairs").size())
	# unten herausgebrochen: alles darüber fällt
	main._fall([main.structures[o]])
	await get_tree().create_timer(3.0).timeout
	print("TEST fallen=", [0, 1, 2, 3].map(func(k): return not main.structures.has(o + U2 * k)))
	# Spieße
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.visible = false
	var sp := []
	for i in 3:
		var c := o + Vector3i(2 + i * 2, 0, 3)
		c.y = main.h_at(c.x, c.z)
		main.place_structure("spikes", c, 0)
		sp.append(main.structures[c])
		sp[i].hp = sp[i].max_hp * [1.0, 0.5, 0.2][i]
		sp[i]._shade()
	var a: Vector3 = sp[1].global_position
	await _shot("d25_spikes", a + Vector3(0, 0.4, 0), a + Vector3(-1.2, 2.0, 3.4))
	print("TEST DONE")
	get_tree().quit()
