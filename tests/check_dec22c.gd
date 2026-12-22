extends Node
## Paket vom 22.12. in einem Weltstart: Meldungsliste, Graben (Zeit, XP), Aufwachen, Karte (Bäume, Wasser), Gegner graben unter
## Bauwerken, Hitbox wilder Steine, braune Pilze. BD_SEED, SHOT_DIR.
var main: Node
func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var S := OS.get_environment("SHOT_DIR")
	Game.save_path = "user://test_save_tmp.dat"
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	main.autosave_t = -1e9
	await _s(1.0)
	main.trickle_timer = 9999.0
	main.hour = 11.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	var hud = p.hud
	# --- wilde Steine: Hitbox gegen sichtbaren Stein und Boden
	var worst := 0.0
	var gap := 0.0
	var off := []
	var n := 0
	var stone: Node3D = null
	for b in get_tree().get_nodes_in_group("harvest_stone") + get_tree().get_nodes_in_group("harvest_iron_ore"):
		if not b.has_meta("cell") or b.get_meta("cell").y != main.h_at(b.get_meta("cell").x, b.get_meta("cell").z):
			continue
		n += 1
		if stone == null and b.global_position.length() < 90 and not main._site_cells.has(Vector2i(b.global_position.x, b.global_position.z)):
			stone = b
		var top := -1e9
		var box := 0.0
		for c in b.get_children():
			if c is MeshInstance3D:
				top = maxf(top, (c.global_transform * c.mesh.get_aabb()).end.y)
			elif c is CollisionShape3D:
				box = c.global_position.y + c.shape.size.y * 0.5
		worst = maxf(worst, absf(top - box))
		var g: float = b.global_position.y - main.ground_y(b.global_position.x, b.global_position.z)
		gap = maxf(gap, absf(g))
		if absf(g) > 0.1:
			off.append([b.get_meta("cell"), snappedf(g, 0.01), main._site_cells.has(Vector2i(b.get_meta("cell").x, b.get_meta("cell").z)), b.get_parent().name])
	print("TEST steine=", n, " hitbox gegen optik hoechstens ", snappedf(worst, 0.01), " fuss gegen boden ", snappedf(gap, 0.01))
	print("TEST steine daneben ", off.size(), " ", off.slice(0, 14))
	var cam := Camera3D.new()
	add_child(cam)
	hud.visible = false
	p.set_physics_process(false)
	if stone:
		p.global_position = stone.global_position + Vector3(0, 30, 0)
		cam.current = true
		cam.look_at_from_position(stone.global_position + Vector3(2.6, 1.7, 2.6), stone.global_position + Vector3(0, 0.3, 0))
		await _s(1.0)
		get_viewport().get_texture().get_image().save_png(S + "/n_stein.png")
	for q in get_tree().get_nodes_in_group("pickups"):
		if q.item_id == "mushroom":
			p.global_position = q.global_position + Vector3(0, 30, 0)
			cam.current = true
			cam.look_at_from_position(q.global_position + Vector3(0.5, 0.5, 0.7), q.global_position + Vector3(0, 0.08, 0))
			await _s(1.0)
			get_viewport().get_texture().get_image().save_png(S + "/n_pilz.png")
			break
	# --- Karte: Baum fällen und pflanzen
	var t0 := Time.get_ticks_usec()
	hud._map_refresh(main)
	var t1 := Time.get_ticks_usec()
	hud._map_refresh(main)
	print("TEST karte erstes Bild ms=", (t1 - t0) / 1000, " danach ms=", (Time.get_ticks_usec() - t1) / 1000.0)
	hud.map_img.save_png(S + "/n_karte.png")
	var tr: Node3D = get_tree().get_nodes_in_group("harvest_wood")[20]
	var tc := Vector2i(floori(tr.global_position.x), floori(tr.global_position.z))
	var px := func(c: Vector2i) -> float: return snappedf(hud.map_img.get_pixel(c.x + main.HALF, c.y + main.HALF).get_luminance(), 0.001)
	var a0: float = px.call(tc)
	main.tree_felled(tr.global_position)
	hud._map_refresh(main)
	var free := Vector2i(12, -14)
	while main.map_trees.keys().any(func(t): return Vector2(t).distance_to(Vector2(free)) < 4):
		free += Vector2i(1, 0)
	var b0: float = px.call(free)
	main.spawn_tree(free.x, free.y, 1, 0.0)
	hud._map_refresh(main)
	print("TEST karte gefaellt ", a0, " -> ", px.call(tc), " | gepflanzt ", b0, " -> ", px.call(free))
	# --- Gegner graben unter einem Bauwerk: Wall aus 3 Blöcken Erde, oben Mauern, Ziel dahinter
	var c0 := Vector2i.MAX
	for r in range(20, 70, 3):
		for k in 24:
			var c := Vector2i(roundi(cos(k * TAU / 24) * r), roundi(sin(k * TAU / 24) * r))
			var ok := true
			for z in range(-7, 8):
				for x in range(-7, 8):
					var q := c + Vector2i(x, z)
					if absi(main.h_at(q.x, q.y) - main.h_at(c.x, c.y)) > 1 or main.terrain_locked(q.x, q.y) != "" or main.map_trees.has(q) or main.stream_cells.has(q):
						ok = false
						break
				if not ok:
					break
			if ok:
				c0 = c
				break
		if c0 != Vector2i.MAX:
			break
	var h: int = main.h_at(c0.x, c0.y)
	print("TEST platz ", c0)
	for z in range(-6, 7):
		for x in range(-6, 7):
			var q := c0 + Vector2i(x, z)
			var ring := maxi(absi(x), absi(z)) == 3
			if ring or main.h_at(q.x, q.y) != h:
				main._dig_apply(q.x, q.y, h + 3 if ring else h)
			if ring:
				main.dug.erase(q)   # als wäre es ein natürlicher Hügel: nur das Bauwerk darauf erlaubt das Graben
				main.place_structure("stone_wall", Vector3i(q.x, h + 3, q.y), 0)
	for q in main.dug.keys():
		if maxi(absi(q.x - c0.x), absi(q.y - c0.y)) <= 6:
			main.dug.erase(q)
	main.nav_cache.clear()
	main.enemy_nav.clear()
	await _s(0.5)
	p.global_position = Vector3(c0.x + 0.5, h + 0.1, c0.y + 0.5)
	p.hp = 1e6
	var r1: Dictionary = main.enemy_path(Vector3(c0.x + 6.5, h, c0.y + 0.5), p.global_position, 1.5, 0.5, false, 2.0 * main.BURROW_S)
	print("TEST weg gefunden=", r1.found, " waende=", r1.walls.filter(func(w): return w != null).size())
	var orc = main._spawn_enemy("orc", Vector3(c0.x + 6.5, h + 0.1, c0.y + 0.5))
	orc.alerted = true
	cam.current = true
	cam.look_at_from_position(Vector3(c0.x + 9, h + 7, c0.y + 7), Vector3(c0.x + 2, h + 1, c0.y))
	var walls := func() -> int: return get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "stone_wall" and not s.is_queued_for_deletion()).size()
	var w0: int = walls.call()
	for i in 24:
		await _s(1.0)
		if walls.call() < w0 and orc.global_position.distance_to(p.global_position) < 3.0:
			break
		if i == 1:
			get_viewport().get_texture().get_image().save_png(S + "/n_graben.png")
	var low := 0
	for k in range(-3, 4):
		low += 1 if main.h_at(c0.x + 3, c0.y + k) < h + 3 else 0
	print("TEST gegner: mauern ", w0, " -> ", walls.call(), " abgetragene Felder ", low, " abstand ", snappedf(orc.global_position.distance_to(p.global_position), 0.1))
	orc.queue_free()
	# --- Meldungen
	hud.visible = true
	hud.news_log.clear()
	for t in ["You picked up 3 Wood", "Not enough wood", "A storm is coming!", "Winter is coming", "Shelf full"]:
		hud._on_notify(t)
	print("TEST meldungen ", hud.news_log.map(func(e): return e.text if e is Dictionary else e))
	# --- Aufwachen
	p.set_physics_process(true)
	p.hp = 5.0
	p.take_damage(9999.0)
	var d0 := Time.get_ticks_msec()
	while p.downed > 0.0 and Time.get_ticks_msec() - d0 < 9000:
		await get_tree().process_frame
	print("TEST aufwachen nach s=", (Time.get_ticks_msec() - d0) / 1000.0, " hp=", p.hp, " am lager=", p.global_position.distance_to(main.player.SPAWN) < 3.0)
	print("TEST DONE")
	get_tree().quit()
