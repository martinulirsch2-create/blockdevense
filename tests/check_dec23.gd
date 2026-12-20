extends Node
## Biome bleiben stehen, Arbeiter geht ums Lager, Trupps je Nacht, Wegsuche in Burgen/Ruinen/Lagern, Setzling speichern, Karte, Steinbruch.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.trickle_timer = 9999.0
	for day in [6, 13]:
		main.day_count = day
		main.hour = 12.0
		await get_tree().create_timer(0.5).timeout
		print("TEST season day=", day, " ", main.SEASONS[main.season_index()], " camp_snow=", main.season_amount(0, 0, main.BIOME_SNOW), " camp_sand=", main.season_amount(0, 0, main.BIOME_DESERT),
			" north=", main.season_amount(0, -260, main.BIOME_SNOW), " frozen=", main.lakes.filter(func(l): return l.frozen).size(), "/", main.lakes.size())
	main.day_count = 2
	main.hour = 8.0
	# Arbeiter muss an einem Lager vorbei und etwas abliefern
	var c := Vector3i(8, 0, 0)
	c.y = main.anchor_height("storage", c)
	main.place_structure("storage", c, 0)
	await get_tree().process_frame
	var st = get_tree().get_nodes_in_group("storages")[0]
	var sp: Vector3 = st.global_position
	for from: Vector3 in [Vector3(-4, 0, 0), Vector3(4, 0, 0.3), Vector3(3.4, 0, 3.4), Vector3(0, 0, -4)]:
		var w = main.spawn_worker("Miner", {}, true)
		var a := sp + from
		a.y = main.ground_y(a.x, a.z) + 0.2
		w.global_position = a
		var z := sp - from
		z.y = main.ground_y(z.x, z.z)
		w.idle_spot = z
		var t := 0.0
		while t < 15.0 and w._flat(z) > 0.6:
			await get_tree().create_timer(0.25).timeout
			t += 0.25
		print("TEST around store from ", from, " secs=", t, " dist=", snappedf(w._flat(z), 0.1))
		w.set_job("stone", true)
		w.carry = {"stone": 5}
		w.delivering = true
		t = 0.0
		while t < 15.0 and w.delivering:
			await get_tree().create_timer(0.25).timeout
			t += 0.25
		print("TEST deliver secs=", t, " ok=", not w.delivering, " stone=", st.inv.count("stone"))
		w.queue_free()
	# Lagergröße, eigene Truhe, Reparatursperre
	print("TEST smithing=", Game.RESEARCH.copper.name, " slots=", st.inv.size(), " levels=", main.LEVELS.storage)
	st.level = 3
	st.inv.resize(main.LEVELS.storage[2])
	main.player.hud.open_store(st)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/d23_store.png")
	main.player.hud.close_menus()
	main.place_structure("personal_chest", main.plot_cell("personal_chest"), 0)
	var ch = main.structures[main.plot_cell("personal_chest")]
	Game.chest_inv().add("iron", 70)
	print("TEST chest prompt=", ch.get_prompt(), " nav_free=", not main.can_place("personal_chest", main.plot_cell("personal_chest"), Vector3.ZERO))
	ch.interact(main.player)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/d23_chest_ui.png")
	main.player.hud.close_menus()
	var ccam := Camera3D.new()
	add_child(ccam)
	ccam.position = ch.global_position + Vector3(0.5, 2.0, 3.6)
	ccam.look_at(ch.global_position + Vector3(-1.0, 0.4, 0))
	ccam.make_current()
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/d23_chest.png")
	ccam.queue_free()
	var wc := Vector3i(12, main.h_at(12, 3), 3)
	main.place_structure("stone_wall", wc, 0)
	var wall = main.structures[wc]
	Game.add_item("stone", 50)
	Game.add_item("wood", 50)
	wall.take_damage(20.0)
	wall.interact(main.player)
	print("TEST repair blocked=", wall.hp < wall.max_hp, " prompt=", wall.get_prompt())
	wall.hurt_t -= 181.0
	print("TEST repair later prompt=", wall.get_prompt())
	wall.interact(main.player)
	print("TEST repaired=", wall.hp >= wall.max_hp)
	wall.take_damage(20.0)   # Sperre bleibt nach dem Laden
	# Trupps
	for n in [1, 2, 3, 4, 5, 6, 9, 10, 12, 15, 20]:
		print("TEST wave ", n, " boss=", main.boss_wave(n), " leaders=", main._wave_troops(n).reduce(func(a, t): return a + t[1], []).filter(func(k): return k in ["chief", "dark_knight"]), " ", main.wave_name(n), " ", main._wave_troops(n).map(func(t): return "%s x%d" % [t[0], t[1].size()]))
	# Gegnerwege hinein und heraus
	var sites := []
	for x in main.caves:
		sites.append(["castle", x.center, main.castle_style(x).r + 8.0])
	for x in main.ruins.slice(0, 4):
		sites.append(["ruin", x.center, 13.0])
	for x in main.camps.slice(0, 3):
		sites.append(["camp", x.center, 14.0])
	for s in sites:
		for sg in [1.0, -1.0]:
			var a := Vector3(s[1].x + s[2] * sg, 0, s[1].y + 0.5)
			a.y = main.h_at(floori(a.x), floori(a.z))
			var b := Vector3(s[1].x + 0.5, main.h_at(s[1].x, s[1].y), s[1].y + 0.5)
			var ms := []
			var r := {}
			for k in 8:
				var t0 := Time.get_ticks_msec()
				r = main.enemy_path(a, b, 1.6, 4.0)
				ms.append(Time.get_ticks_msec() - t0)
				if not r.partial:
					break
			print("TEST path ", s[0], " ", s[1], " found=", r.found, " partial=", r.partial, " pts=", r.pts.size(), " ms=", ms)
	# gepflanzter Baum überlebt Speichern und Laden
	var spot := Vector3.INF
	for i in 400:
		var q := Vector3(randi_range(-30, 30) + 0.5, 0, randi_range(-30, 30) + 0.5)
		q.y = main.h_at(floori(q.x), floori(q.z))
		if main.plant_sapling(q):
			spot = q
			break
	for t in get_tree().get_nodes_in_group("planted_trees"):
		t.age = 150.0
	main.ruins[0].cleared = true
	var d: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	print("TEST planted at ", spot, " saved=", d.planted_trees)
	# Karte (aufgedeckt) und Minimap
	main._reveal_map()
	main.fog.fill(0)
	main.fog_ver += 1
	main.player.hud._places_ms = -10000
	print("TEST places ", main.player.hud._map_places().map(func(o): return o.kind + ("*" if o.done else "")))
	main.player.hud.toggle_news()
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/d23_news.png")
	main.player.hud.toggle_news()
	main.player.hud.toggle_map()
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/d23_map.png")
	main.player.hud.toggle_map()
	if not main.quarries.is_empty():
		var q: Vector2i = main.quarries[0].center
		var cam := Camera3D.new()
		add_child(cam)
		cam.position = Vector3(q.x + 27, main.quarries[0].h + 15, q.y + 27)
		cam.look_at(Vector3(q.x, main.quarries[0].h - 1, q.y))
		main.player.global_position = Vector3(q.x + 22, main.quarries[0].h + 1, q.y + 22)
		cam.make_current()
		await get_tree().create_timer(4.0).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/d23_quarry.png")
		cam.queue_free()
	main.free()
	Game.load_data = d
	Game.load_pending = true
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	print("TEST loaded planted=", get_tree().get_nodes_in_group("planted_trees").map(func(t): return [t.get_meta("planted"), snappedf(t.age, 0.1)]), " ruin0_guards=",
		get_tree().get_nodes_in_group("enemies").filter(func(e): return e.get_meta("site", []) == ["ruins", 0]).size())
	print("TEST loaded chest=", Game.chest_inv().contents(), " store=", get_tree().get_nodes_in_group("storages")[0].inv.size(), " wall_wait=", snappedf(main.structures[wc].repair_wait(), 1.0))
	Game.announced.connect(func(x): print("TEST announce ", x.replace("\n", " / ")))
	main.wave = 7
	main.wave_paid = 6
	main.wave_title = ""
	main._pay_wave()
	# Niederlage, zuschauen, Escape
	main._show_end("Old Man", main.end_stats())
	main.player.hud.toggle_end()
	await get_tree().create_timer(0.3).timeout
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ESCAPE
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().create_timer(0.3).timeout
	print("TEST escape menu open=", main.pause_menu.is_open(), " mouse=", Input.mouse_mode)
	get_viewport().get_texture().get_image().save_png(dir + "/d23_escape.png")
	print("TEST DONE")
	get_tree().quit()
