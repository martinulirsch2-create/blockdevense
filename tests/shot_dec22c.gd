extends Node
## Karte (Wald, Namen am Rand), Haltestellen der Karawane, Pyramide innen. BD_PART = map | rest | pyr
func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var part := OS.get_environment("BD_PART")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.hour = 12.0
	main.trickle_timer = 9999.0
	var hud = main.player.hud
	if part == "map" or part == "":
		await _map(main, hud)
	hud.visible = false
	var cam := Camera3D.new()
	cam.fov = 70.0
	main.add_child(cam)
	cam.current = true
	if part == "rest" or part == "":
		await _rest(main, cam)
	if part == "pyr" or part == "":
		await _pyr(main, cam)
	print("TEST DONE")
	get_tree().quit()


func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _map(main: Node3D, hud) -> void:
	for i in range(1, main.fog.size(), 2):
		main.fog[i] = 0
	main.fog_ver += 1
	var t0 := Time.get_ticks_msec()
	hud.toggle_map()
	print("TEST karte_auf_ms=", Time.get_ticks_msec() - t0)
	await get_tree().create_timer(0.6).timeout
	_shot("m_full")
	# Name am rechten Rand: Karte so schieben, dass ein Ort 20 px vor dem Rand liegt
	var pl: Dictionary = hud._map_places().filter(func(o): return o.kind != "quarry" and absf(o.at.x) < 150.0)[0]
	hud.map_zoom = 3.0
	hud.map_center = Vector2(pl.at) - Vector2(main.SIZE / 3.0 * 0.5 - 24.0, 0)
	hud.map_mouse = hud._world_to_map(pl.at)
	hud.map_view.queue_redraw()
	print("TEST name am Rand ", pl.name, " bei x=", hud.map_mouse.x, " von ", hud.MAP_PX)
	await get_tree().create_timer(0.3).timeout
	_shot("m_edge")
	var best := Vector2i.ZERO   # Baum mit den meisten Nachbarn in Lagernähe
	var n := -1
	for c: Vector2i in main.map_trees:
		if Vector2(c).length() < 160.0 and Vector2(c).length() > 40.0:
			var k := 0
			for dz in range(-8, 9):
				for dx in range(-8, 9):
					if main.map_trees.has(c + Vector2i(dx, dz)):
						k += 1
			if k > n:
				n = k
				best = c
	hud.map_zoom = 6.0
	hud.map_center = Vector2(best)
	hud.map_view.queue_redraw()
	await get_tree().create_timer(0.6).timeout
	_shot("m_wood")
	var cut := 0
	# Fällen: alle Bäume im Umkreis 6 weg, die Karte muss es zeigen
	hud.toggle_map()
	for c: Vector2i in main.map_trees.keys():
		if Vector2(c - best).length() < 7.0:
			main.map_trees.erase(c)
			main.map_dirty.append(c)
			cut += 1
	t0 = Time.get_ticks_msec()
	hud.toggle_map()
	print("TEST gefaellt=", cut, " karte_neu_ms=", Time.get_ticks_msec() - t0)
	hud.map_zoom = 6.0
	hud.map_center = Vector2(best)
	hud.map_view.queue_redraw()
	await get_tree().create_timer(0.6).timeout
	_shot("m_cut")
	hud.toggle_map()


func _rest(main: Node3D, cam: Camera3D) -> void:
	var i := 0
	for rt in main.caravan_routes:
		var r: Vector2 = rt.rest
		var y: float = main.ground_y(r.x, r.y)
		main.player.global_position = Vector3(r.x + 3, y + 1.0, r.y + 14)
		cam.global_position = Vector3(r.x, y + 2.5, r.y)
		var pl: PackedVector2Array = rt.p1
		var sd := (pl[-1] - pl[maxi(pl.size() - 4, 0)]).normalized().orthogonal()
		for q in 2:
			var to: Vector2 = main._flat_spot(r, sd.normalized() * (4.2 if q == 0 else -4.4))
			cam.look_at(Vector3(to.x, main.ground_y(to.x, to.y) + 0.4, to.y))
			await get_tree().create_timer(1.5).timeout
			_shot("rest_%d%d" % [i, q])
		print("TEST rast ", i, " ", r, " ", rt.biome)
		i += 1


func _pyr(main: Node3D, cam: Camera3D) -> void:
	for lm in main.landmarks:
		if lm.kind != "pyramid":
			continue
		var fr: Array = main._desert_frame(lm)
		var fw := Vector3(fr[0].x, 0, fr[0].y)
		var sd := Vector3(fr[1].x, 0, fr[1].y)
		var c := Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
		await get_tree().create_timer(0.5).timeout
		# Begehbar? Eine Kugel (0,45 m) läuft: Tür -> Halle -> beide Kammern frei, Wände und Säulen halten auf
		var sh := SphereShape3D.new()
		sh.radius = 0.45
		for w in [["tuer_halle", fw * 24.0, fw * 1.0, true], ["kammer_rechts", Vector3.ZERO, sd * 9.5, true], ["kammer_links", Vector3.ZERO, -sd * 9.5, true],
		 ["rueckwand", Vector3.ZERO, -fw * 9.0, false], ["saeule", sd * 4.0, sd * 4.0 + fw * 5.0, false], ["gangwand", fw * 14.0, fw * 14.0 + sd * 3.0, false], ["sarkophag", sd * 9.0, sd * 12.0, false]]:
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = sh
			q.transform.origin = c + w[1] + Vector3(0, 0.95, 0)
			q.motion = w[2] - w[1]
			q.collision_mask = 1
			q.exclude = get_tree().get_nodes_in_group("enemies").map(func(e): return e.get_rid()) + [main.player.get_rid()]
			var free: bool = main.get_world_3d().direct_space_state.cast_motion(q)[0] > 0.99
			print("TEST pyramide ", w[0], " frei=", free, " ", "OK" if free == w[3] else "FEHLER")
		var i := 0
		for v in [[fw * 19.5, fw * 8.0, 1.6], [fw * 6.2 + sd * 5.5, -fw * 4.0 - sd * 2.0, 2.0], [-fw * 5.0 - sd * 5.0, fw * 5.0 + sd * 2.0, 3.2], [sd * 3.0, sd * 12.0, 1.7], [-sd * 7.5 + fw * 1.5, -sd * 12.0 - fw, 1.7], [fw * 30.0, fw * 15.0, 3.0]]:
			main.player.global_position = c + v[0] * 0.9 + Vector3(0, 0.3, 0)
			cam.global_position = c + v[0] + Vector3(0, v[2], 0)
			cam.look_at(c + v[1] + Vector3(0, v[2] * 0.8, 0))
			await get_tree().create_timer(1.2).timeout
			_shot("pyr_%d" % i)
			i += 1
		return
