extends Node
## Fremde Lager und Heizen. BD_PART = look | grow | war | fall | heat | save (SHOT_DIR für Bilder).
var main
var rv
var log := []


func _ready() -> void:
	Game.reset()
	Game.notified.connect(func(t): log.append(t))
	Game.announced.connect(func(t): log.append(t))
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	Game.has_axe = true
	rv = main.rivals
	main.player.set_physics_process(false)
	print("TEST camps ", rv.camps.map(func(c): return [c.at, roundi(Vector2(c.at).length())]))
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	await call("_part_" + OS.get_environment("BD_PART"))
	print("TEST DONE")
	get_tree().quit()


func _put(i: int, a: float, b: float, up := 0.3) -> void:
	main.player.hp = 1.0e6
	main.player.global_position = rv._roots[i].position + rv._local(i, a, b) + Vector3.UP * up


## Lager auf diesen Bautag stellen und warten, bis alles steht.
func _age(i: int, a: float, more := {}) -> void:
	rv.camps[i].merge({"age": a}, true)
	rv.camps[i].merge(more, true)
	rv._upto[i] = -1
	rv._dirty[i] = true
	var t0 := Time.get_ticks_msec()
	await get_tree().process_frame
	var worst := 0.0
	var frames := 0
	while rv._dirty[i] or not rv._queue[i].is_empty():
		await get_tree().process_frame
		frames += 1
		worst = maxf(worst, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		if Time.get_ticks_msec() - t0 > 30000:
			break
	for p in rv._made[i].values():
		if not is_instance_valid(p):
			print("TEST weg!")
	print("TEST age ", a, " camp ", i, " pieces=", rv._made[i].size(), " in ms=", Time.get_ticks_msec() - t0, " failed=", rv.failed, " frames=", frames, " slowest process ms=", roundi(worst), " slow pieces=", rv.slow)


func _shot(n: String, at: Vector3, from: Vector3, fov := 75.0) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = from
	cam.fov = fov
	cam.look_at(at)
	cam.make_current()
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/rv_" + n + ".png")
	cam.queue_free()


## Voll ausgebautes Lager, Bilder und arbeitende Leute.
func _part_look() -> void:
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for i in 2:
		_put(i, 40, 6)
		if i == 0:
			var o: Vector3 = rv._roots[0].position
			if OS.get_environment("BD_DAYS") != "":
				for a in [0.7, 1.7, 2.7, 3.7, 4.7, 5.7]:
					await _age(0, a)
					await _shot("day%d" % (int(a) + 1), o + rv._local(0, 3, 0), o + rv._local(0, 27, 16) + Vector3.UP * 17)
		await _age(i, 9.0, {"men": 9, "army": 4})
		var c: Vector3 = rv._roots[i].position
		await get_tree().create_timer(9.0).timeout
		await _shot("over%d" % i, c, c + rv._local(i, 27, 14) + Vector3.UP * 17)
		await _shot("gate%d" % i, c + rv._local(i, 14, 0) + Vector3.UP * 3, c + rv._local(i, 26, -9) + Vector3.UP * 6)
		await _shot("wall%d" % i, c + rv._local(i, 13, 6) + Vector3.UP * 3, c + rv._local(i, 6, 1) + Vector3.UP * 7)
		await _shot("back%d" % i, c + rv._local(i, -13, 0) + Vector3.UP * 2, c + rv._local(i, -5, 5) + Vector3.UP * 5.5)
		await _shot("king%d" % i, c + rv._local(i, -2, 0) + Vector3.UP * 0.9, c + rv._local(i, 1.6, 1.8) + Vector3.UP * 1.9)
		for what in ["worker", "warrior", "miner"]:
			for e in rv._folk[i]:
				if e.get_meta("job") == what:
					await _shot("%s%d" % [what, i], e.global_position + Vector3.UP, e.global_position + e.global_basis.z * 2.6 + e.global_basis.x * 1.2 + Vector3.UP * 1.6)
					break
	for i in 2:
		print("TEST in der Luft ", rv._folk[i].map(func(e): return snappedf(e.global_position.y - main.ground_y(e.global_position.x, e.global_position.z), 0.1)))
	print("TEST folk ", rv._folk.map(func(f): return f.size()), " fps=", Engine.get_frames_per_second())


## Das rote Lager an zehn Tagen, immer aus demselben Blickwinkel. BD_STATES = Datei mit [[Bautag, Leute, Heer], …] aus _pace.
func _part_ten() -> void:
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var states: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("BD_STATES")))
	var o: Vector3 = rv._roots[0].position
	_put(0, 40, 6)
	for d in states.size():
		await _age(0, states[d][0], {"men": int(states[d][1]), "army": int(states[d][2])})
		main.hour = 10.0
		for k in 20:   # warten, bis alle Leute da sind
			if rv._folk[0].size() >= 1 + int(states[d][1]) + int(states[d][2]):
				break
			await get_tree().create_timer(0.3).timeout
		print("TEST tag ", d + 1, " figuren=", rv._folk[0].size())

		await _shot("ten_%s_%d" % [OS.get_environment("BD_DIFF"), d + 1], o + rv._local(0, 1, 0), o + rv._local(0, 25, 15) + Vector3.UP * 20, 46.0)


## Von selbst wachsen: Bauschritte und Leute je Tag; Baumfällen in der Nähe.
func _part_grow() -> void:
	for d in 9:
		for h in 48:
			main.hour = fposmod(8.0 + h * 0.5, 24.0)
			rv._hour = fposmod(main.hour - 0.5, 24.0)
			for i in 2:
				rv._economy(i, 0.5)
		print("TEST day ", d + 1, " ", rv.camps.map(func(c): return {"age": snappedf(c.age, 0.01), "men": c.men, "army": c.army, "wood": int(c.wood), "stone": int(c.stone)}))
	main.hour = 9.0
	_put(0, 30, 0)
	var trees: int = get_tree().get_nodes_in_group("harvest_wood").size()
	Engine.time_scale = 3.0
	var far := {}
	for k in 40:
		await get_tree().create_timer(1.5).timeout
		main.hour = 9.0
		for e in rv._folk[0]:
			if is_instance_valid(e) and e.hp > 0:
				far[e.name] = maxf(far.get(e.name, 0.0), e.global_position.distance_to(rv._roots[0].position))
	print("TEST trees felled=", trees - get_tree().get_nodes_in_group("harvest_wood").size(), " far=", far.values().map(func(v): return roundi(v)))


## Kundschafter kommt und entkommt, danach greifen Krieger an; ein zweiter Kundschafter wird getötet.
func _part_war() -> void:
	main.player.global_position = Vector3(0, main.ground_y(0, 5) + 0.2, 5)
	main.player.hp = 1.0e6
	for i in 2:
		rv.camps[i].merge({"age": 6.0, "men": 4, "army": 5}, true)
	main.day_count = maxi(main.day_count, rv.WAR_DAY)   # vorher ziehen die Lager nicht los
	rv.camps[1].scout_day = 99
	Engine.time_scale = 5.0
	var near := 999.0
	for k in 70:
		await get_tree().create_timer(2.0).timeout
		main.hour = 10.0
		for e in rv._party[0]:
			if is_instance_valid(e):
				near = minf(near, Vector2(e.global_position.x, e.global_position.z).length())
		if rv.camps[0].scout == 2:
			break
	print("TEST scout state=", rv.camps[0].scout, " nearest=", snappedf(near, 0.1), " next=", rv.camps[0].next)
	main.day_count += 1
	var hp0 := 0.0
	for n in get_tree().get_nodes_in_group("inhabitants"):
		hp0 += n.hp
	near = 999.0
	for k in 40:
		await get_tree().create_timer(2.0).timeout
		main.hour = 10.0
		for e in rv._party[0]:
			if is_instance_valid(e):
				near = minf(near, Vector2(e.global_position.x, e.global_position.z).length())
	var hp1 := 0.0
	for n in get_tree().get_nodes_in_group("inhabitants"):
		hp1 += n.hp
	print("TEST attack size=", rv._party[0].size(), " army left=", rv.camps[0].army, " waves=", rv.camps[0].waves, " nearest=", snappedf(near, 0.1), " damage=", hp0 - hp1)
	rv.camps[1].scout_day = 0
	await get_tree().create_timer(3.0).timeout
	for e in rv._party[1]:
		e.take_damage(1.0e6)
	print("TEST scout killed: state=", rv.camps[1].scout, " again on day ", rv.camps[1].scout_day, " (heute ", main.day_count, ")")
	print("TEST log ", log)


## König angreifen: alle helfen; fällt er, sterben alle (auch die unterwegs) und das Lager bleibt tot.
func _part_fall() -> void:
	_put(0, 5, 0)
	await _age(0, 6.0, {"men": 6, "army": 3})
	rv._party[0].append(rv._march(0, "warrior", 0))
	await get_tree().create_timer(6.0).timeout
	var folk: Array = rv._folk[0].duplicate()
	var king = folk.filter(func(e): return e.base_kind == "rival_king")[0]
	var at: Vector3 = king.global_position
	king.take_damage(20.0)
	await get_tree().create_timer(1.0).timeout
	print("TEST folk=", folk.size(), " helping=", folk.filter(func(e): return is_instance_valid(e) and e.alerted).size(), " king moved=", snappedf(king.global_position.distance_to(at), 0.01), " hp=", king.hp)
	king.take_damage(1.0e6)
	await get_tree().create_timer(4.0).timeout
	print("TEST dead=", rv.camps[0].dead, " alive=", get_tree().get_nodes_in_group("enemies").filter(func(e): return e.hp > 0 and e.get_meta("rival", -1) == 0).size(), " cleared=", rv._lm(0).cleared, " log=", log.slice(-2))
	await _shot("fallen", rv._roots[0].position, rv._roots[0].position + rv._local(0, 12, 6) + Vector3.UP * 8)
	var s: Dictionary = main.save_data()
	print("TEST save dead=", s.rivals[0].dead, " men=", s.rivals[0].men, " places=", main.get_node("Hud")._map_places().size() if main.has_node("Hud") else "-")


func _part_heat() -> void:
	main.pause_menu._unlock_all()
	main.place_structure("storage", main.plot_cell("storage"), 0)
	await get_tree().process_frame
	var st = get_tree().get_nodes_in_group("storages")[0]
	for k in 4:
		main.spawn_worker("W%d" % k, {}, true)
	var h = main.heating
	for si in 4:
		main.day_count = 2 + si * 4
		main.hour = 10.0
		for id in ["wood", "coal", ""]:
			for i in st.inv.slots.size():
				st.inv.slots[i] = {}
			h.fuel = 0.0
			h.cold_h = 0.0
			if id != "":
				st.inv.add(id, 60)
			for k in 24:
				h.burn(4 * h.NEED[si] / 24.0)
				h.cold_h = 0.0 if h.warm else h.cold_h + 1.0
			var w0 = get_tree().get_nodes_in_group("workers")[0]
			w0._extras_t = -99.0
			print("TEST heat season=", main.season_index(), " ", id if id != "" else "nichts", " used=", 60 - st.inv.count(id) if id != "" else 0, " warm=", h.warm, " freezing=", h.freezing(), " mood=", roundi(w0.mood_target()), " extras=", w0.mood_extras(), " | ", h.text())
	h.set_mode(1)
	st.inv.add("wood", 30)
	h.fuel = 0.0
	h.burn(3.0)
	print("TEST coal only: wood left=", st.inv.count("wood"), " warm=", h.warm)
	h.set_mode(0)
	h.burn(1.0)
	var hud = main.find_children("*", "CanvasLayer", true, false).filter(func(n): return n.has_method("toggle_workers"))[0]
	hud.toggle_workers()
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/rv_heat.png")


## Speichern und Laden (in den Speicher, keine Datei) sowie ein älterer Stand ohne fremde Lager.
func _part_save(variant := 0) -> void:
	_put(0, 3, 0)
	await _age(0, 4.5, {"men": 5, "army": 2, "scout": 2, "waves": 1})
	var own0: int = get_tree().get_nodes_in_group("structures").size()
	print("TEST own structures=", own0, " saved=", main.save_data().structures.size())
	main.heating.mode = 1
	var d: Dictionary = main.save_data().duplicate(true)
	var trees0: int = d.trees.size() / 2
	for old in [variant]:   # neu, ohne fremde Lager, mit altem Bauplan
		main.queue_free()
		await get_tree().create_timer(1.0).timeout
		var e: Dictionary = d.duplicate(true)
		if old == 1:
			e.erase("rivals")
			e.erase("heat")
		elif old == 2:
			e.day = 6
			for q in e.rivals:
				q.erase("age")
				q.erase("gone")
				q.step = 9
				q.left = 0.5
		Game.load_data = e
		Game.load_pending = true
		main = load("res://main.tscn").instantiate()
		add_child(main)
		await get_tree().create_timer(2.0).timeout
		rv = main.rivals
		Game.has_axe = true
		await get_tree().create_timer(1.0).timeout
		_put(0, 3, 0)
		await get_tree().create_timer(3.0).timeout
		var trees: Array = get_tree().get_nodes_in_group("harvest_wood").filter(func(t): return not t.is_queued_for_deletion())
		var inside := trees.filter(func(t): return rv.camps.any(func(c): return Vector2(t.position.x - c.at.x, t.position.z - c.at.y).length() < 17.0)).size()
		print("TEST load old=", old, " camps=", rv.camps.map(func(c): return [c.at, snappedf(c.age, 0.01), c.men, c.army, c.scout, c.waves]), " made=", rv._made.map(func(m): return m.size()), " day=", main.day_count, " mode=", main.heating.mode, " trees ", trees0, " -> ", trees.size(), " inside=", inside)


func _part_time() -> void:
	for id in ["sawmill", "round_tower"]:
		for k in 2:
			var t0 := Time.get_ticks_usec()
			var v: Node3D = main.make_visual(id) if id == "sawmill" else main.high.tower_visual()
			var t1 := Time.get_ticks_usec()
			if id == "sawmill":
				main._mesh_hitbox(v, CollisionShape3D.new())
			print("TEST time ", id, " visual ms=", (t1 - t0) / 1000, " hitbox ms=", (Time.get_ticks_usec() - t1) / 1000)
	for o in [1, 5, 9, 17]:
		var t0 := Time.get_ticks_usec()
		var m: ArrayMesh = main.high._tower_mesh_for(o)
		print("TEST time ring ", o, " ms=", (Time.get_ticks_usec() - t0) / 1000, " verts=", m.surface_get_array_len(0))


## Geschütze und Stacheln treffen den Spieler vor dem Tor.
func _part_guns() -> void:
	_put(0, 22, 0)
	await _age(0, 8.9, {"men": 2, "army": 0})
	print("TEST guns=", rv._made[0].values().filter(func(s): return is_instance_valid(s) and s.is_in_group("foe_guns")).map(func(s): return s.get("id")))
	for spot in [Vector2(22, 0), Vector2(0, 24), Vector2(-24, 0), Vector2(45, 0)]:
		_put(0, spot.x, spot.y)
		main.player.hp = 100000.0
		var t0 := Time.get_ticks_msec()
		await get_tree().create_timer(8.0).timeout
		print("TEST guns at ", spot, " hurt=", snappedf(100000.0 - main.player.hp, 0.1), " in ms=", Time.get_ticks_msec() - t0)
	for s in rv._made[0].values():
		if is_instance_valid(s) and s.get("id") == "spikes":
			main.player.global_position = s.global_position + Vector3.UP * 0.3
			break
	for g in rv._made[0].values():
		if is_instance_valid(g) and g.is_in_group("foe_guns"):
			g.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.hp = 100000.0
	await get_tree().create_timer(3.0).timeout
	print("TEST spikes hurt=", 100000.0 - main.player.hp)


## Tempo: ein Spieler baut je Tag eine feste Menge; Bautag und Angreifer der Lager je Spieltag.
func _pace(walls: int) -> void:
	for d in Game.DIFFICULTIES:   # BD_DIFF = Easy / Normal / Hard / Nightmare
		if d[0] == OS.get_environment("BD_DIFF"):
			Game.rules.merge(d[1], true)
	for c in rv.camps:
		c.age = 0.0
	main.player.global_position = Vector3(0, main.ground_y(0, 5) + 0.2, 5)
	var n := 0
	for d in range(1, 13):
		var came := [0, 0]
		main.day_count = d
		for h in 48:
			var hr := 6.0 + h * 0.5
			main.hour = fposmod(hr, 24.0)
			if hr >= 24.0:
				main.day_count = d + 1
			while n < (d - 1 + h / 48.0) * walls:   # Mauern nur als Zähler, weit weg vom Lager
				var c := Vector2i(-60 + n % 40, 60 + n / 40)
				main.net_quiet = true
				main.place_structure("stone_wall", Vector3i(c.x, main.h_at(c.x, c.y), c.y), 0, 0, "test")
				n += 1
			for i in 2:
				rv._economy(i, 0.5)
				rv._war(i)
				if rv.camps[i].scout == 1:
					rv.camps[i].scout = 2
					rv.camps[i].next = main.day_count + 1
				for e in rv._party[i]:
					if e.base_kind == "rival_warrior":
						came[i] += 1
					e.queue_free()
				rv._party[i] = []
		await get_tree().process_frame
		print("TEST tag ", d, " spieler=", snappedf(rv.player_age(), 0.1), " lager=", rv.camps.map(func(c): return snappedf(c.age, 0.1)), " leute=", rv.camps.map(func(c): return c.men), " heer=", rv.camps.map(func(c): return c.army), " angreifer=", came, " nachtwelle=", main._wave_kinds(d).size())


## Abends ziehen die Krieger ab: um Mitternacht ist keiner mehr da. Größter Angriff: 24, auch wenn das Heer viel größer wäre.
func _part_night() -> void:
	main.player.global_position = Vector3(0, main.ground_y(0, 5) + 0.2, 5)
	main.player.hp = 1.0e6
	main.day_count = 40
	for i in 2:
		rv.camps[i].merge({"age": 9.0, "men": 4, "army": 30, "waves": 30, "scout": 2, "next": 0}, true)
	main.hour = 14.5
	main.wave_near = true
	rv._war(0)
	print("TEST bei Wellenresten am Lager: ", rv._party[0].size())
	main.wave_near = false
	Engine.time_scale = 4.0
	var most := 0
	for k in 26:
		await get_tree().create_timer(4.0).timeout
		most = maxi(most, rv._party[0].size() + rv._party[1].size())
		if k == 6:
			main.hour = 17.98
		if k in [5, 7, 9, 11, 13, 15]:
			print("TEST uhr=", snappedf(main.hour, 0.01), " krieger=", rv._party.map(func(p): return p.size()), " abstand=", (rv._party[0] + rv._party[1]).filter(func(e): return is_instance_valid(e)).map(func(e): return int(Vector2(e.global_position.x, e.global_position.z).length())))
	main.hour = 22.98
	await get_tree().create_timer(3.0).timeout
	main.hour = 23.99
	await get_tree().create_timer(4.0).timeout
	print("TEST mitternacht uhr=", snappedf(main.hour, 0.01), " welle=", main.wave_alive, " krieger=", rv._party.map(func(p): return p.size()), " meiste=", most, " heer=", rv.camps.map(func(c): return c.army))
	for n in rv._party[0].size() + 1:   # nachts und morgens vor 9 darf nichts losgehen
		for h in [0.5, 3.0, 5.9, 7.0, 15.5, 19.0, 23.5]:
			main.day_count = 60
			main.hour = h
			rv._war(0)
			rv._war(1)
			if not (rv._party[0] + rv._party[1]).is_empty():
				print("TEST FEHLER los um ", h)
	print("TEST log ", log)


func _part_slow() -> void: await _pace(12)
func _part_real() -> void: await _pace(35)
func _part_fast() -> void: await _pace(90)


## Eigene Stacheln: stechen den Spieler, nicht die Arbeiter.
func _part_stab() -> void:
	var c := Vector2i(6, 14)
	main.place_structure("spikes", Vector3i(c.x, main.h_at(c.x, c.y), c.y), 0)
	var s = main.structures[Vector3i(c.x, main.h_at(c.x, c.y), c.y)]
	var hp0: float = s.hp
	main.player.hp = 100.0
	main.player.global_position = s.global_position + Vector3(0, 0.1, 3)
	await get_tree().create_timer(1.5).timeout
	print("TEST stab daneben hp=", main.player.hp)
	main.player.global_position = s.global_position + Vector3(0.1, 0.1, 0)
	await get_tree().create_timer(0.5).timeout
	print("TEST stab drin hp=", main.player.hp, " weg=", snappedf(main.player.global_position.distance_to(s.global_position), 0.1))
	for k in 6:
		main.player.global_position = s.global_position + Vector3(0.1, 0.1, 0)
		await get_tree().create_timer(0.5).timeout
	print("TEST stab 3 s drin hp=", main.player.hp, " stachel hp=", s.hp, "/", hp0)
	main.player.global_position = s.global_position + Vector3(0, 0.1, 4)
	var foe = main._spawn_enemy("orc", s.global_position + Vector3(0, 0.2, -9))
	for e in [main.spawn_worker("Holz", {}, true), foe]:
		var before = e.get("hp")
		for k in 4:
			e.global_position = s.global_position
			await get_tree().create_timer(0.4).timeout
		print("TEST stab ", e.name, " hp ", before, " -> ", e.get("hp"))


## Von from Richtung to laufen (Vorwärtstaste), gibt den höchsten Stand über dem Startpunkt und das Ende zurück.
func _climb(from: Vector3, to: Vector3, n := 200) -> Array:
	var p = main.player
	p.set_physics_process(true)
	p.velocity = Vector3.ZERO
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	Input.action_press("move_forward")
	var best := INF
	for k in n:
		p.hp = 1.0e6
		await get_tree().physics_frame
		var q: Vector3 = p.global_position
		best = minf(best, Vector2(q.x - to.x, q.z - to.z).length())
		if best < 0.35 and p.is_on_floor():
			break
	Input.action_release("move_forward")
	return [snappedf(p.global_position.y - from.y, 0.1), snappedf(best, 0.1), p.is_on_floor()]


## Leitern, Treppen, Rundtürme und Hängebrücken im fremden Lager begehen.
func _part_climb() -> void:
	_put(0, 5, 0)
	await _age(0, 8.9, {"men": 1, "army": 0})
	for e in rv._folk[0]:
		if is_instance_valid(e):
			e.set_physics_process(false)
	var made: Array = rv._made[0].values().filter(func(s): return is_instance_valid(s))
	for g in made:
		if g.is_in_group("foe_guns"):
			g.process_mode = Node.PROCESS_MODE_DISABLED
	for s in made:
		var id = s.get("id")
		if id == "ladder" or id == "round_tower":
			var z := 1.3 if id == "ladder" else 2.9
			print("TEST climb ", id, " ", await _climb(s.to_global(Vector3(0, 0.3, z)), s.to_global(Vector3(0, 0, -1.0 if id == "ladder" else 0.0)), 260))
		elif id == "stairs":
			var out := []
			for d in [Vector3(3, 0, 0), Vector3(-3, 0, 0), Vector3(0, 0, 3), Vector3(0, 0, -3)]:
				out.append(await _climb(s.to_global(d + Vector3(0, 0.3, 0)), s.to_global(-d), 130))
			print("TEST climb stairs je Richtung ", out)
		elif id == "rope_bridge":
			var k: int = s.get_meta("piece")
			var pc: Dictionary = rv.plans[0][k]
			var a := Vector3(pc.c.x + 0.5, 0, pc.c.y + 0.5)
			var b := Vector3(pc.to.x + 0.5, 0, pc.to.y + 0.5)
			a.y = main.h_at(pc.c.x, pc.c.y) + 7.0
			print("TEST climb rope_bridge len=", snappedf(Vector2(a.x - b.x, a.z - b.z).length(), 0.1), " ", await _climb(a, b, 260), " wall=", range(main.player.get_slide_collision_count()).map(func(q): var o = main.player.get_slide_collision(q).get_collider(); return [o.get("id"), o.get("kind"), (o.global_position - main.player.global_position).snappedf(0.1)]))
			print("TEST climb rueckweg ", await _climb(Vector3(b.x, a.y, b.z), a, 260))
	await _shot("climb", main.player.global_position, rv._roots[0].position) if has_method("_shot") else null


func _part_a() -> void:
	_put(0, 40, 0)
	await _age(0, 7.9, {"men": 9, "army": 4})
	main.player.hp = 100000.0
	await get_tree().create_timer(8.0).timeout
	var folk: Array = rv._folk[0]
	print("TEST folk ", folk.size(), " guns hurt=", 100000.0 - main.player.hp)
	Engine.time_scale = 3.0
	var out := {}
	for k in 30:
		await get_tree().create_timer(1.5).timeout
		main.player.hp = 100000.0
		main.hour = 10.0
		for e in rv._folk[0]:
			if is_instance_valid(e):
				out[e.name] = maxf(out.get(e.name, 0.0), Vector2(e.global_position.x - rv._roots[0].position.x, e.global_position.z - rv._roots[0].position.z).length())
	print("TEST folk far=", out.values().map(func(v): return roundi(v)))
	Engine.time_scale = 1.0
	var at: Vector2i = rv.plans[0].filter(func(p): return p.id == "gate")[0].c
	var gate = main.structures[Vector3i(at.x, main.h_at(at.x, at.y), at.y)]
	print("TEST gate ", gate.get_prompt(), " layer=", gate.collision_layer, " groups=", gate.get_groups(), " build blocked=", main._no_build(Vector3i(at.x, 20, at.y)))
	gate.take_damage(1.0e6)
	await get_tree().create_timer(1.0).timeout
	print("TEST gone=", rv.camps[0].gone, " alerted=", rv._folk[0].filter(func(e): return is_instance_valid(e) and e.alerted).size())
	main.player.global_position = Vector3(rv._roots[0].position.x + rv._fwd(0).x * 80, 30, rv._roots[0].position.z + rv._fwd(0).y * 80)
	main.day_count += 1
	await get_tree().create_timer(2.0).timeout
	print("TEST rebuilt gone=", rv.camps[0].gone, " gate back=", main.structures.has(Vector3i(at.x, main.h_at(at.x, at.y), at.y)), " fps=", Engine.get_frames_per_second())
	Engine.time_scale = 1.0
	await _shot("stage", rv._roots[0].position, rv._roots[0].position + rv._local(0, 30, 12) + Vector3.UP * 9)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = rv._roots[0].position + rv._local(0, 34, 12) + Vector3.UP * 4
	cam.look_at(rv._roots[0].position + Vector3.UP * 3)
	cam.make_current()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await get_tree().create_timer(3.0).timeout
	print("TEST fps lager=", Engine.get_frames_per_second(), " tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	for s in rv._made[0].values():
		s.visible = false
	await get_tree().create_timer(3.0).timeout
	print("TEST fps ohne lager=", Engine.get_frames_per_second(), " tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	print("TEST lists ", ["huts", "storages", "watchtowers", "prod_sites", "water_sources", "ladders", "structures"].map(func(g): return get_tree().get_nodes_in_group(g).size()))
## Wege der Leute: durchs Tor hinaus zu Bäumen auf jeder Seite.
func _part_b() -> void:
	_put(0, 40, 0)
	await _age(0, 7.9, {"men": 6, "army": 0})
	await get_tree().create_timer(3.0).timeout
	var o: Vector3 = rv._roots[0].position
	var c0: Vector2i = rv.camps[0].at
	print("TEST cells n=", rv.cells.size(), " made=", rv._made[0].size(), " has=", rv.cells.has(c0 + Vector2i(4, 14)), rv.cells.has(c0 + Vector2i(-14, 3)), " col=", main._enemy_col(c0 + Vector2i(4, 14)), main.enemy_nav.has(c0 + Vector2i(4, 14)))
	for q in [[25, 0], [16, 0], [12, 0], [5, 25], [-25, 5]]:
		for t in 4:
			var to: Vector3 = o + rv._local(0, q[0], q[1])
			to.y = main.ground_y(to.x, to.z)
			var r: Dictionary = main.enemy_path(o + rv._local(0, 3.5, 0), to, 0.8, 1.0)
			if OS.get_environment("BD_SHORT") != "": print("TEST path ", q, " found=", r.found, " partial=", r.partial, " n=", r.pts.size(), " probes=", main._site_probes)
			if r.found:
				if OS.get_environment("BD_SHORT") != "": print("TEST pts ", r.pts.map(func(p): return [p.x - o.x, p.z - o.z]))
				break
			await get_tree().process_frame
	Engine.time_scale = 3.0
	for k in (0 if OS.get_environment("BD_SHORT") != "" else 10):
		await get_tree().create_timer(6.0).timeout
		main.hour = 10.0
		print("TEST where trees=", get_tree().get_nodes_in_group("harvest_wood").size(), " ", rv._folk[0].map(func(e): return [String(e.get_meta("job")).left(1), roundi(e.global_position.x - o.x), roundi(e.global_position.z - o.z), e.path_pts.size(), roundi(e.get_meta("late", 0.0)), e.get_meta("hits", 0), snappedf(Vector2(e.get_meta("spot", o).x - e.global_position.x, e.get_meta("spot", o).z - e.global_position.z).length(), 0.1)]))
func _part_save1() -> void: await _part_save(1)
func _part_save2() -> void: await _part_save(2)


## Karte: beide Lager entdeckt, eins davon gefallen.
func _part_map() -> void:
	for i in 2:
		_put(i, 20, 0)
		await get_tree().create_timer(3.0).timeout
	rv.fall(1)
	var hud = main.find_children("*", "CanvasLayer", true, false).filter(func(n): return n.has_method("toggle_map"))[0]
	print("TEST places ", hud._map_places().filter(func(p): return "rival" in str(p.get("kind", ""))))
	hud.toggle_map()
	await get_tree().create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/rv_map.png")


## Zwei Arbeiter erschlagen: Drohbrief kurz darauf, dann die Rachewelle; früh am Tag am selben, abends erst am nächsten Tag.
func _part_anger() -> void:
	main.day_count = 5
	for late in [false, true]:
		main.hour = 10.0 if not late else 16.0
		Game.letters.clear()
		_put(0, 5, 0)
		await _age(0, 5.0, {"men": 4, "army": 13, "waves": 1, "next": 99, "scout": 2})
		rv.camps[1].next = 99
		await get_tree().create_timer(6.0).timeout
		var men: Array = rv._folk[0].filter(func(e): return is_instance_valid(e) and e.get_meta("job") == "worker")
		for e in men.slice(0, 2):
			e.take_damage(1.0e6)
		print("TEST wachen=", rv._folk[0].filter(func(e): return is_instance_valid(e) and e.get_meta("job") == "warrior").size(), " erschlagen=", rv.camps[0].slain, " brief in h=", snappedf(rv.camps[0].grudge - rv._now(), 0.01), " briefe=", Game.letters.size())
		main.player.global_position = Vector3(0, main.ground_y(0, 5) + 0.2, 5)
		main.hour += 0.7
		await get_tree().create_timer(1.2).timeout
		print("TEST brief: ", Game.letters.map(func(l): return [l.from, l.title, l.text]))
		for k in 60:
			if not rv._party[0].is_empty():
				break
			main.hour += 0.5
			if main.hour >= 24.0:
				main.hour -= 24.0
				main.day_count += 1
			main.wave_near = false
			rv._war(0)
		print("TEST rache tag=", main.day_count, " uhr=", snappedf(main.hour, 0.1), " krieger=", rv._party[0].size(), " stufe=", rv._party[0][0].level if rv._party[0].size() else 0)
		if not late:
			await get_tree().create_timer(3.0).timeout
			var e0 = rv._party[0][10]
			await _shot("rache", e0.global_position, e0.global_position * Vector3(0.88, 1, 0.88) + Vector3.UP * 6)
		for e in rv._party[0]:
			e.queue_free()
		rv._party[0] = []
		await get_tree().process_frame


## Der König schießt, wenn man ihm nahe kommt: frei und über die Mauer hinweg.
func _part_king() -> void:
	var p = main.player
	for a in [0.0, 6.0]:
		_put(0, 30, 0)
		await _age(0, a, {"men": 1, "army": 0, "next": 99, "scout": 2})
		await get_tree().create_timer(3.0).timeout
		var king = rv._folk[0].filter(func(e): return e.base_kind == "rival_king")[0]
		for spot in [[8.0, 0.0], [rv.R + 7.0, 6.0], [rv.R + 5.0, 0.0], [2.0, rv.R + 6.0]]:
			_put(0, spot[0], spot[1])
			p.hp = 100.0
			var shots := 0
			var seen := {}
			var t := 0.0
			var pic := false
			while t < 6.0:
				await get_tree().physics_frame
				t += 1.0 / 60.0
				for n in get_tree().current_scene.get_children():
					if n is Area3D and n.get("source") == king and not seen.has(n):
						seen[n] = true
						shots += 1
				if shots == 2 and not pic:
					pic = true
					await _shot("king_%d_%d" % [a, spot[0]], king.global_position + Vector3.UP, king.global_position + (p.global_position - king.global_position).normalized().rotated(Vector3.UP, 0.7) * 3.5 + Vector3.UP * 1.5, 60)
			print("TEST koenig tag=", a, " abstand=", snappedf(king.global_position.distance_to(p.global_position), 0.1), " schuesse=", shots, " leben=", snappedf(p.hp, 0.1))
			p.hp = 100.0
