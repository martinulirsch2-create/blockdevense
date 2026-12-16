extends Node
## Höhlen/Dungeons weg vom Meer, Tempel im Süden, Karte (Dungeongang, Relief, Burgen), buchtige Seen,
## Fische fliehen, Tiere kommen nicht zurück, größere Ruinen, AK47 ohne Absturz, neue Arbeiter.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.pause_menu._unlock_all()
	Game.rules["map"] = 0.0
	var p = main.player
	var H: int = main.HALF
	for m in main.mines:
		var far := 0
		for q in m.cells:
			far = maxi(far, maxi(absi(q.x), absi(q.y)))
		print("TEST mine ", m.ore, " max_edge=", far, " lim=", H - main.SEA_KEEP)
	for d in main.dungeons:
		print("TEST dungeon ", d.kind, " origin=", d.origin, " center=", d.center)
	# Seeform: Abstand Mitte->Ufer schwankt je Richtung
	var l: Dictionary = main.lakes[1]
	var rs := []
	for k in 8:
		var a := k * TAU / 8.0
		var r := 0.0
		while main.lake_d(l, l.center.x + cos(a) * r, l.center.y + sin(a) * r) < l.r and r < 40.0:
			r += 0.25
		rs.append(snappedf(r, 0.25))
	print("TEST lake r=", l.r, " shore by angle=", rs)
	# Fisch erschrecken
	if main.fishes.size() > 0:
		var f: Dictionary = main.fishes[0]
		p.global_position = f.node.global_position + Vector3(1.5, 1.0, 0)
		await get_tree().create_timer(0.3).timeout
		print("TEST fish scare=", snappedf(f.get("scare", 0.0), 0.1), " dist_after=", snappedf(Vector2(f.node.global_position.x - p.global_position.x, f.node.global_position.z - p.global_position.z).length(), 0.1))
	# Tier flieht und kommt nicht gleich zurück
	var an = null
	for a in get_tree().get_nodes_in_group("animals"):
		if a.kind in ["deer", "rabbit"]:
			an = a
			break
	if an:
		p.global_position = an.global_position + Vector3(30, 0.5, 0)   # weit genug (nicht scheu), nah genug (wach)
		an.flee_t = 1.0
		an.flee_from = an.global_position + Vector3(2, 0, 0)   # erschreckt von +x
		await get_tree().create_timer(10.0).timeout
		print("TEST animal ", an.kind, " calm_t=", snappedf(an.calm_t, 0.1), " moved_x=", snappedf(an.global_position.x - (p.global_position.x - 30), 0.1), " (neg = weg vom Schreck)")
	# Ruinen ansehen
	for i in main.ruins.size():
		var ru: Dictionary = main.ruins[i]
		p.global_position = Vector3(ru.center.x + 13, main.h_at(ru.center.x + 13, ru.center.y + 13) + 1.5, ru.center.y + 13)
		p.rotation.y = PI / 4
		p.cam.rotation.x = -0.05
		await get_tree().create_timer(1.5).timeout
		_shot("c20_ruin%d" % i)
	# AK47 feuern (stürzte vorher ab)
	p.global_position = Vector3(4, main.h_at(4, 4) + 1.0, 4)
	if p.has_method("_fire_ak"):
		p._fire_ak()
		await get_tree().create_timer(0.3).timeout
		print("TEST ak fired ok")
	# Karte: Dungeons und Burgen
	p.hud.toggle_map()
	await get_tree().create_timer(0.5).timeout
	_shot("c20_map")
	for d in main.dungeons:
		p.hud.map_zoom = 5.0
		p.hud.map_center = Vector2(d.center)
		p.hud.map_view.queue_redraw()
		await get_tree().create_timer(0.3).timeout
		_shot("c20_map_" + d.kind)
	for c in main.caves:
		p.hud.map_zoom = 5.0
		p.hud.map_center = Vector2(c.center)
		p.hud.map_view.queue_redraw()
		await get_tree().create_timer(0.3).timeout
		_shot("c20_map_castle_" + str(c.get("style", "")))
	p.hud.toggle_map()
	print("TEST DONE")
	get_tree().quit()
