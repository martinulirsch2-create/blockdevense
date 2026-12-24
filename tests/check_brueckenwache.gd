extends Node
## Brückenwache des Königs: steht friedlich, wehrt sich gemeinsam, kostet Gunst; Gegner nehmen die Brücke statt zu schwimmen. Bilder s_bw_*.jpg
var m: Node3D


func _w(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await _w(3.0)
	m.autosave_t = -1e9
	m.hour = 12.0
	Game.give_axe()
	var g: Node = m.get_node("BridgeGuard")
	var b: Dictionary = g.bridges[0]
	var n: Vector2 = (b.b - b.a).normalized()
	var p = m.player
	p.hp = 1.0e6
	var at: Vector2 = b.a - n * 16.0
	p.set_physics_process(false)
	p.global_position = Vector3(at.x, m.ground_y(at.x, at.y) + 0.2, at.y)
	p.look_at(Vector3(b.b.x, p.global_position.y, b.b.y))
	p.cam.rotation.x = -0.05
	await _w(8.0)
	print("TEST wachen=", g.men[0].size(), " friedlich=", g.men[0].values().all(func(e): return e.minds_own()), " hp=", g.men[0].values().map(func(e): return roundi(e.hp)))
	await _snap("kopf")
	var off: Array = g.men[0].values().map(func(e): return snappedf(e.global_position.distance_to(e.home), 0.1))
	print("TEST abstand_posten ", off)
	# ein Ork südlich des Flusses will nach Norden: Weg über die Brücke
	var s: Vector2 = b.b + n * 14.0
	var r: Dictionary = m.enemy_path(Vector3(s.x, m.ground_y(s.x, s.y), s.y), p.global_position, 2.0, 0.1)
	for t in 4:   # tastet das Deck in Etappen ab, wie im Spiel
		if r.found:
			break
		await _w(0.2)
		r = m.enemy_path(Vector3(s.x, m.ground_y(s.x, s.y), s.y), p.global_position, 2.0, 0.1)
		print("TEST noch einmal: ", r.found, " ", r.partial, " bis ", r.pts[-1] if not r.pts.is_empty() else null)
	var wet := 0
	for q in r.pts:
		wet += int(m.water_level(q.x, q.z) > q.y + 0.3)
	print("TEST weg found=%s punkte=%d nass=%d %s" % [r.found, r.pts.size(), wet, "OK" if r.found and wet == 0 else "FEHLER"])
	# schwimmender Ork geht nicht unter
	var mid: Vector2 = (b.a + b.b) * 0.5 + n.orthogonal() * 15.0
	var o = m._spawn_enemy("orc", Vector3(mid.x, 0.5, mid.y))
	await _w(4.0)
	if is_instance_valid(o):
		print("TEST ork im wasser y=", snappedf(o.global_position.y, 0.1), " grund=", m.h_at(floori(o.global_position.x), floori(o.global_position.z)))
		o.queue_free()
	# mitten durch: niemand greift an
	var c: Vector2 = (b.a + b.b) * 0.5
	p.global_position = Vector3(c.x, m.bridge_y(c.x, c.y) + 0.1, c.y)
	await _w(4.0)
	print("TEST durchgang ruhig=", g.men[0].values().all(func(e): return not e.alerted))
	m.tax.d.favour = 10.0
	m.tax.d.streak = 2
	var cap = g.men[0][0]
	cap.provoker = p
	cap.take_damage(20.0)
	await _w(1.5)
	print("TEST angegriffen alle_wach=", g.men[0].values().filter(func(e): return is_instance_valid(e) and e.alerted).size(), "/8")
	await _snap("kampf")
	for e in g.men[0].values():
		if is_instance_valid(e) and e.hp > 0:
			e.take_damage(1.0e6)
			await _w(0.4)
	await _w(1.0)
	print("TEST danach gunst=%s streak=%d zorn_bis=%d heute=%d heer=%d strikes=%d" % [m.tax.d.favour, m.tax.d.streak, m.tax.d.wrath, m.day_count, m.tax.d.army, m.tax.d.strikes])
	m.day_count += 6
	m.tax.d.army = -1
	p.global_position = Vector3(at.x, m.ground_y(at.x, at.y) + 0.2, at.y)
	await _w(4.0)
	print("TEST neue wache=", g.men[0].values().filter(func(e): return is_instance_valid(e) and e.hp > 0).size(), " greift_an=", g.men[0].values().filter(func(e): return is_instance_valid(e) and e.alerted).size())
	print("TEST DONE")
	get_tree().quit()


func _snap(f: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_bw_%s.jpg" % f, 0.92)
