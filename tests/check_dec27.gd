extends Node
## Stand 27: Keule in der Ork-Faust, Hängebrücke am Rundturm, Spielstand mit Bäumen/Felsen/Karte, Hotbar ins Lager,
## Tierflucht, Arbeiterzeiten, Gras unter Bauwerken, Gelehrter, langsames Heilen. Teil über BD_PART: orc rope save hud misc worker circle wave
const Set := preload("res://tests/high_set.gd")
const Piles := preload("res://scripts/piles.gd")
const FILE := "user://test_dec27.dat"
var main
var p


func _shot(n: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(1280, 720)
	im.save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _look(from: Vector3, to: Vector3) -> void:
	p.set_physics_process(false)
	p.velocity = Vector3.ZERO
	p.global_position = from - Vector3(0, p.cam.position.y, 0)
	p.look_at(Vector3(to.x, p.global_position.y, to.z))
	p.cam.rotation = Vector3.ZERO
	p.cam.look_at(to)


func _world() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	p = main.player
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 11.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()


func _ready() -> void:
	Game.reset()
	await _world()
	await call("_part_" + OS.get_environment("BD_PART"))
	print("TEST DONE")
	get_tree().quit()


func _part_orc() -> void:
	p.hud.hide()
	var at := Vector3(14, main.h_at(14, 14), 14)
	var o = main._spawn_enemy("orc", at)
	o.set_physics_process(false)
	o.set_process(false)
	o.global_position = at
	o.rotation = Vector3.ZERO
	var club: Node3D = o.find_child("Club", true, false)
	print("TEST orc club=", club != null, " scale=", club.global_basis.get_scale() if club else null, " at=", club.global_position - at if club else null)
	for a in [["idle", 0.1], ["walk", 0.3], ["attack", 0.35], ["attack", 0.6]]:
		o.anim.play(a[0])
		o.anim.seek(a[1] * o.anim.get_animation(a[0]).length, true)
		o.anim.pause()
		_look(at + Vector3(-1.6, 1.7, 2.6), at + Vector3(0, 1.2, 0))
		await _shot("d27_orc_%s_%d" % [a[0], int(a[1] * 100)])


func _part_rope() -> void:
	for g in ["harvest_wood", "harvest_stone"]:
		for n in get_tree().get_nodes_in_group(g):
			if Vector2(n.global_position.x - 20, n.global_position.z).length() < 26:
				n.free()
	var c1 := Vector3i(14, 0, -2)
	c1.y = main.anchor_height("round_tower", c1)
	main.place_structure("round_tower", c1, 0)
	var c2 := Vector3i(27, 0, 3)
	c2.y = main.anchor_height("round_tower", c2)
	main.place_structure("round_tower", c2, 1)
	var t1: Node3D = main.structures[c1]
	var t2: Node3D = main.structures[c2]
	var top := Vector3i(0, 5, 0)
	var r: Dictionary = main.high.rope_plan(c1 + top + Vector3i(0, 0, 1), c2 + top + Vector3i(1, 0, 1), Vector3(0, 90, 0))
	print("TEST rope why='", r.why, "' n=", r.n)
	main.place_structure("rope_bridge", r.cell, r.rot)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("TEST rope open t1=", String.num_int64(t1.get_meta("open", 0), 2), " t2=", String.num_int64(t2.get_meta("open", 0), 2), " stands=", main.high.stands(main.structures[r.cell]))
	p.hud.hide()
	var a := Vector3(c1) + Vector3(1.5, 6, 1.5)
	var b := Vector3(c2) + Vector3(1.5, 6, 1.5)
	_look(a + Vector3(4.5, 3.0, 5.0), a + Vector3(1.6, 0.2, 0.3))
	await _shot("d27_rope_out")
	_look(a + Vector3(-1.0, 1.7, -0.3), b)
	await _shot("d27_rope_in")
	_look(a + Vector3(6, 4, 14), (a + b) / 2)
	await _shot("d27_rope_all")
	# hinübergehen
	p.set_physics_process(true)
	p.global_position = a + Vector3(0, 0.1, 0)
	p.look_at(Vector3(b.x, a.y, b.z))
	Input.action_press("move_forward")
	var best := INF
	for i in 700:
		await get_tree().physics_frame
		p.look_at(Vector3(b.x, p.global_position.y, b.z))
		best = minf(best, p.global_position.distance_to(b))
		if best < 0.7:
			break
	Input.action_release("move_forward")
	print("TEST rope walk rest=", snappedf(best, 0.1), " y=", snappedf(p.global_position.y - b.y, 0.1))
	main.remove_structure(main.structures[r.cell])
	await get_tree().physics_frame
	print("TEST rope removed open=", t1.get_meta("open", 0), " ", t2.get_meta("open", 0))


func _nature() -> Dictionary:
	var trees := {}
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.hp > 0 and not t.is_queued_for_deletion():
			trees[Vector2i(floori(t.global_position.x), floori(t.global_position.z))] = t.hp
	var rocks := {}
	for r in get_tree().get_nodes_in_group("field_rocks"):
		if r.hp > 0 and not r.is_queued_for_deletion():
			rocks[[r.get_meta("cell"), snappedf(r.position.y, 0.01)]] = r.hp
	var picks := {}
	for r in get_tree().get_nodes_in_group("pickups"):
		if not r.is_queued_for_deletion():
			picks[[r.item_id, r.position.snappedf(0.05)]] = 1
	return {"trees": trees, "rocks": rocks, "picks": picks}


func _part_save() -> void:
	var n := 0
	var gone := []
	for g in ["harvest_wood", "field_rocks", "pickups"]:
		for t in get_tree().get_nodes_in_group(g):
			if t.global_position.length() < 45.0:
				if g == "harvest_wood":
					main.tree_felled(t.global_position)
				gone.append(t)
				n += 1
	for t in gone:
		t.free()
	var one = get_tree().get_nodes_in_group("harvest_wood")[5]
	one.hp -= 1
	main.spawn_regen_rock(30, 30, 3)
	main._plant_tree(Vector2i(20, 25), 50.0)
	var c := Vector3i(22, 0, 20)
	c.y = main.h_at(22, 20)
	main.dig_log[Vector2i(-25, 25)] = main.h_at(-25, 25) - 1   # gegrabene Erde verschiebt sonst den Zufall
	main.place_structure("storage", c, 0)
	main.reveal(60, 60, 30)
	await get_tree().process_frame
	var a := _nature()
	var fog: PackedByteArray = main.fog.duplicate()
	print("TEST save gone=", n, " trees=", a.trees.size(), " rocks=", a.rocks.size(), " picks=", a.picks.size(), " ok=", main.save_game(false, FILE))
	main.free()
	Game.load_pending = true
	Game.load_path = FILE
	await _world()
	var b := _nature()
	for k in a:
		var miss: Array = a[k].keys().filter(func(x): return b[k].get(x) != a[k][x])
		var extra: Array = b[k].keys().filter(func(x): return not a[k].has(x))
		print("TEST load ", k, " before=", a[k].size(), " after=", b[k].size(), " missing=", miss.size(), " extra=", extra.size(), " ", miss.slice(0, 3), " ", extra.slice(0, 3))
	print("TEST load explored=", main.is_explored(60, 60), " same60=", main.fog[((60 + main.HALF) + (60 + main.HALF) * main.SIZE) * 2 + 1] == fog[((60 + main.HALF) + (60 + main.HALF) * main.SIZE) * 2 + 1], " far=", main.is_explored(-100, -100))


func _part_hud() -> void:
	var c := Vector3i(12, 0, 12)
	c.y = main.h_at(12, 12)
	main.place_structure("storage", c, 0)
	var s = main.structures[c]
	for id in {"wood": 90, "stone": 40, "stick": 30, "plank": 12, "pebble": 9}:
		Game.add_item(id, {"wood": 90, "stone": 40, "stick": 30, "plank": 12, "pebble": 9}[id])
	Game.set_hotbar_slot(0, "wood")
	Game.set_hotbar_slot(1, "stick")
	Piles.sync()
	var h = p.hud
	h.open_store(s)
	await get_tree().process_frame
	await get_tree().process_frame
	print("TEST hud pack=", Game.inv_order.filter(func(x): return x != ""), " panel=", h.store_panel.get_global_rect(), " hotbar=", h.hotbar_box.get_global_rect(), " scale=", h.store_panel.scale)
	await _shot("d27_store")
	# echtes Ziehen mit der Maus: Holz aus der Hotbar ins Lager
	await _drag(h.hotbar_slots[0].get_global_rect().get_center(), h.store_panel.get_global_rect().get_center() - Vector2(0, 90))
	print("TEST hud drag wood have=", Game.count("wood"), " store=", s.inv.contents(), " hotbar=", Game.hotbar.slice(0, 3))
	await _shot("d27_store2")
	h._store_take(0, -1)
	await get_tree().process_frame
	print("TEST hud take wood=", Game.count("wood"), " store=", s.inv.contents())
	h._store_put({"id": "stick", "from": 1})
	h._store_put({"id": "stone", "slot": Game.inv_order.find("stone")}, 5)
	await get_tree().process_frame
	print("TEST hud put ", s.inv.contents(), " stick=", Game.count("stick"), " stone=", Game.count("stone"), " hotbar=", Game.hotbar.slice(0, 3))
	h._drop_on_slot(3, {"id": "stick", "store": s.inv.slots.find_custom(func(x): return x.get("id", "") == "stick")})
	print("TEST hud to hotbar ", Game.hotbar.slice(0, 5), " stick=", Game.count("stick"))
	h.close_menus()
	var w = main.spawn_worker("Q", {}, true)
	Game.add_item("axe", 1)
	Game.add_item("seed_wheat", 5)
	Game.set_hotbar_slot(5, "axe")
	w.set_job("wood", true)
	h._open_workers(w)
	await _shot("d27_worker")
	print("TEST hud worker panel=", h.workers_panel.get_global_rect(), " scale=", h.workers_panel.scale)
	h.close_menus()
	c = Vector3i(-12, 0, 12)
	c.y = main.h_at(-12, 12)
	main.place_structure("altar", c, 0)
	h.open_altar(main.structures[c])
	await _shot("d27_altar")
	h.close_menus()
	p._open_inventory() if p.has_method("_open_inventory") else null


func _drag(a: Vector2, b: Vector2) -> void:
	var vp := get_viewport()
	var xf := vp.get_final_transform()
	for e in [[a, 0], [a, 1], [a.lerp(b, 0.2), 2], [a.lerp(b, 0.6), 2], [b, 2], [b, 2], [b, 3]]:
		var ev: InputEventMouse
		if e[1] in [1, 3]:
			ev = InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = e[1] == 1
		else:
			ev = InputEventMouseMotion.new()
			ev.relative = Vector2(30, 30)
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if e[1] in [1, 2] else 0
		ev.position = xf * e[0]
		ev.global_position = ev.position
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func _part_misc() -> void:
	# Gras unter Spießen
	var c := Vector3i(25, main.h_at(25, 25), 25)
	print("TEST grass can=", main.is_grass(25, 25))
	main._grass_load(Vector2i(25, 25))
	var g0: bool = main.grass_at.has(Vector2i(25, 25))
	main.place_structure("spikes", c, 0)
	print("TEST grass before=", g0, " after=", main.grass_at.has(Vector2i(25, 25)))
	_look(Vector3(c) + Vector3(2.5, 2.2, 2.8), Vector3(c) + Vector3(0.5, 0.2, 0.5))
	await _shot("d27_spikes")
	# Flucht: Zaun-U um das Tier, offen nach Süden, Verfolger im Norden
	var base := Vector2i(30, 5)
	var tms := []
	for i in 12:
		var t0 := Time.get_ticks_usec()
		var way: Array = main.flee_path(Vector3(base.x + 0.5, main.h_at(base.x, base.y), base.y + 0.5), Vector3(base.x + 3.5, 0, base.y + 0.5))
		tms.append(Time.get_ticks_usec() - t0)
		if i == 0:
			print("TEST flee free len=", way.size(), " end=", way.back() if way else null)
	print("TEST flee usec=", tms)
	for d in [[-2, -2], [-2, -1], [-2, 0], [-2, 1], [-2, 2], [-1, 2], [0, 2], [1, 2], [-1, -2], [0, -2], [1, -2]]:
		var f := Vector3i(base.x + d[0], main.h_at(base.x + d[0], base.y + d[1]), base.y + d[1])
		main.place_structure("fence", f, 0)
	var way: Array = main.flee_path(Vector3(base.x + 0.5, main.h_at(base.x, base.y), base.y + 0.5), Vector3(base.x - 3.5, 0, base.y + 0.5))
	var bad := way.filter(func(q): return main.structures.has(Vector3i(floori(q.x), main.h_at(floori(q.x), floori(q.z)), floori(q.z))))
	print("TEST flee fenced len=", way.size(), " through fence=", bad.size(), " end=", way.back() if way else null)
	# Arbeiter
	var w = main.spawn_worker("Q", {}, true)
	w.set_job("wood", true)
	w.hunger = 25.0
	w.carry = {"wood": 1}
	print("TEST worker threshold out=", w._need_at())
	w._at_home = true
	print("TEST worker home=", w._need_at(), " sleep 6:20/6:40/19:20/19:40=", [6.33, 6.67, 19.33, 19.67].map(func(h):
		main.hour = h
		return w._sleep_time()))
	main.hour = 11.0
	# Gelehrter
	Game.reset()
	Game.reset()
	Game.choose_class("gelehrter")
	var tp0: int = Game.talent_points
	Game.xp_unlocked = true
	Game.scholar_start()
	Game.scholar_start()
	print("TEST scholar points before=", tp0, " after=", Game.talent_points)
	# Steinkreis und Beute
	print("TEST loot ", [main._pool_loot("camp", Vector3(1, 0, 1), 0), main._pool_loot("camp", Vector3(9, 0, 1), 0), main._pool_loot("castle", Vector3(1, 0, 1), 2)])
	print("TEST staffs research=", ["staff_hazel", "staff_copper", "staff_opal"].map(func(x): return Game.RESEARCH.has(x)), " iron at start=", Game.blueprints.has("iron_axe"))
	# Essen heilt langsam
	p.set_physics_process(true)
	p.hp = 40.0
	Game.add_item("bread", 1)
	Game.set_hotbar_slot(0, "bread")
	p._eat("bread")
	var h0: float = p.hp
	await get_tree().create_timer(2.0).timeout
	print("TEST food right after=", h0, " after 2s=", p.hp)
	# Baumbilder je Jahreszeit
	p.hud.hide()
	var y: float = main.h_at(0, 40)
	for k in [0.0, 1.0]:
		main.autumn_k = k
		RenderingServer.global_shader_parameter_set("autumn", k)
		main.set_process(false)
		for i in 30:
			main._imp_season()
			await get_tree().process_frame
		_look(Vector3(20, y + 22, 40), Vector3(80, y, 100))
		await _shot("d27_trees_%d" % int(k), 0.8)


## Arbeiter auf Streife: vom Boden über eine Leiter auf eine schräge Mauer, oben entlang und wieder herunter.
func _part_worker() -> void:
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x, t.global_position.z).distance_to(Vector2(4, 24)) < 26.0:
				t.free()
	main.pause_menu._unlock_all()
	for i in 6:
		main.place_structure("stone_wall", Vector3i(2 + i, main.h_at(2 + i, 18 + i), 18 + i), 4)
	main.place_structure("ladder", Vector3i(4, main.h_at(4, 19), 19), 0)
	await get_tree().create_timer(0.5).timeout
	var w = main.spawn_worker("Q", {"speed": 8}, true)
	w.set_job("ballista", true)
	w.global_position = Vector3(8.5, main.ground_y(8.5, 17.5) + 0.2, 17.5)
	main.hour = 17.0   # Schützen schlafen tagsüber
	var way := PackedVector3Array([w.global_position])
	for x in [4, 6, 3]:
		var s = main.structures[Vector3i(x, main.h_at(x, 16 + x), 16 + x)]
		way.append(Vector3(x + 0.5, s.position.y + main.WALL_TOP, 16.5 + x))
	w.set_area({"patrol": way})
	Engine.time_scale = 2.0
	var hit := [false, false, false, false]
	var again := false
	var log := []
	for i in 120:
		await get_tree().create_timer(0.4).timeout
		for k in 4:
			if w.global_position.distance_to(way[k]) < 1.0:
				if k == 0 and hit[3]:
					again = true
				hit[k] = true
		if i % 15 == 0:
			log.append([w.global_position.snappedf(0.1), w._patrol_i, w.errand, w.job, w.area.keys(), w.label.text.replace("\n", " ") if "label" in w else ""])
		if again:
			break
	Engine.time_scale = 1.0
	print("TEST worker ladder reached=", hit, " back down=", again, " way=", way, " log=", log)


## Steinkreis: 400-mal berühren – was der Text verspricht, muss im Rucksack liegen (oder vor den Füßen).
func _part_circle() -> void:
	var lm = null
	for n in main.get_children():
		if n.get_script() == preload("res://scripts/landmark.gd") and n.kind == "circle":
			lm = n
			break
	p.set_physics_process(false)
	p.global_position = lm.global_position + Vector3(2, 0.3, 0)
	var said := [""]
	Game.message.connect(func(t): said[0] = t)
	var ok := 0
	var bad := []
	var kinds := {}
	for i in 400:
		main._circle_pending.clear()
		for e in get_tree().get_nodes_in_group("enemies"):
			e.free()
		main.landmarks[lm.index].claim_day = -1
		Game.inventory.clear()
		Game.money = 100
		p.hp = 50.0
		said[0] = ""
		lm.interact(p)
		var t: String = said[0]
		var good := true
		if "+" in t and "gold" in t:
			good = Game.money == 100 + int(t.get_slice("+", 1))
		elif "healed" in t:
			good = p.hp >= Game.hp_max()
		elif "altar opens" in t:
			var n := int(t.get_slice("opens: ", 1))
			good = Game.inventory.values() == [n]
		elif "A ring" in t:
			good = Game.inventory.values() == [1]
		elif not "glow red" in t:
			good = false
		var k := t.get_slice(". ", 1).left(14)
		kinds[k] = kinds.get(k, 0) + 1
		if good:
			ok += 1
		else:
			bad.append([t, Game.inventory.duplicate(), Game.money])
	print("TEST circle ok=", ok, "/400 bad=", bad.slice(0, 3), " kinds=", kinds)


## Welle: kommen die Gegner bis zum Lager und greifen an?
func _part_wave() -> void:
	for x in range(-8, 9):
		main.place_structure("stone_wall", Vector3i(x, main.h_at(x, 16), 16), 0)
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	p.set_physics_process(false)
	main.hour = 0.1
	main._start_wave()
	Engine.time_scale = 4.0
	var hp0 := 0.0
	for n in get_tree().get_nodes_in_group("inhabitants"):
		hp0 += n.hp
	for i in 6:
		await get_tree().create_timer(25.0).timeout
		p.hp = 1.0e6
		print("TEST wave ", i, " dist=", get_tree().get_nodes_in_group("wave_foes").map(func(e): return [e.kind, roundi(Vector2(e.global_position.x, e.global_position.z).length())]))
	var hp1 := 0.0
	for n in get_tree().get_nodes_in_group("inhabitants"):
		hp1 += n.hp
	print("TEST wave damage to villagers=", hp0 - hp1)
	Engine.time_scale = 1.0
