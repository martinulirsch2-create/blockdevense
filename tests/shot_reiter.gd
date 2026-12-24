extends Node
## Berittene Gegner: Sitz je Art (Bilder s_rt_*.jpg), Anritt durch den Spieler, Wenden, Sturz durch Falle und Wunden, Absitzen vor der Mauer, Wellenplan.
var m: Node3D
var p: Node3D


func pic(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_rt_%s.jpg" % n, 0.93)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func ok(c: bool, what: String) -> void:
	print("TEST ", "ok   " if c else "FEHLT ", what)


func foe(kind: String, coat: int, at: Vector3) -> Node3D:
	at.y = m.ground_y(at.x, at.z) + 0.1
	var e: Node3D = m._spawn_enemy(kind, at)
	if coat >= 0:
		e.set_mount(coat)
	return e


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await wait(3.0)
	m.autosave_t = -1e9
	m.hour = 11.0
	p = m.player
	p.hp = 1.0e6
	var home: Vector3 = m.herds.homes[0][0]
	p.set_physics_process(false)
	p.global_position = home + Vector3(0, 0, 40)
	p.global_position.y = m.ground_y(p.global_position.x, p.global_position.z) + 0.2
	var cam := Camera3D.new()
	cam.fov = 50
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	# Sitz: fünf Arten nebeneinander
	var row := []
	var list := [["orc", 3], ["skeleton", 2], ["r1_warrior", 1], ["royal_captain", 3], ["r3_warrior", 2]]
	for i in 5:
		var e := foe(list[i][0], list[i][1], home + Vector3(i * 2.6 - 5.2, 0, 0))
		e.set_physics_process(false)
		e._loop("idle")
		row.append(e)
	await wait(1.0)
	print("TEST      Sitzhöhen ", row.map(func(e): return e.model.position.snappedf(0.01)))
	cam.look_at_from_position(home + Vector3(1.5, 2.2, 9.0), home + Vector3(0, 1.4, 0))
	await wait(0.3)
	await pic("vorn")
	for h in m.herds.all.values():
		h.hide()
	cam.look_at_from_position(home + Vector3(-9.0, 1.9, 0.6), home + Vector3(-5.2, 1.4, 0))
	await wait(0.3)
	await pic("seite")
	cam.look_at_from_position(home + Vector3(-5.2 + 3.0, 1.9, 2.2), home + Vector3(-5.2, 1.5, 0))
	row[1].visible = false
	cam.look_at_from_position(home + Vector3(-6.4, 1.9, 0.4), home + Vector3(-2.6, 1.4, 0))
	row[0].visible = false
	row[1].visible = true
	await wait(0.2)
	await pic("skelett")
	print("TEST      Bilder/s ", Engine.get_frames_per_second())
	cam.look_at_from_position(home + Vector3(-5.2 + 3.0, 1.9, 2.2), home + Vector3(-5.2, 1.5, 0))
	row[0].visible = true
	row[1].visible = false
	row[0]._attack(p)
	await wait(0.35)
	await pic("ork")
	for e in row:
		e.queue_free()
	# Anritt: Bahn suchen und den Spieler überreiten
	p.set_physics_process(true)
	p.global_position = home + Vector3(0, 0.3, 0)
	p.global_position.y = m.ground_y(home.x, home.z) + 0.3
	p.cam.current = true
	Game.set_ui_open(true)
	var o := foe("orc", 3, home + Vector3(0, 0, -30))
	o.provoked = 90.0
	o.provoker = p
	var top := 0.0
	var hit := []
	var far := 0.0
	var best := 0.0
	var was: float = p.hp
	var track := []
	for i in 300:
		await wait(0.1)
		if not is_instance_valid(o) or o.mount == null:
			break
		o.provoked = 90.0
		var d: float = o.global_position.distance_to(p.global_position)
		top = maxf(top, o.mount.v)
		if p.hp < was:
			hit.append([snappedf(i * 0.1, 0.1), snappedf(was - p.hp, 0.1), snappedf(o.mount.v, 0.1)])
			if hit.size() == 1:
				await pic("treffer")
			was = p.hp
			best = maxf(best, far)
			far = 0.0
		far = maxf(far, d)
		if i % 10 == 0:
			track.append("%s %.0fm %.0f" % [o.mount.mode, d, o.mount.v])
	print("TEST      Verlauf ", track)
	ok(top > 8.0, "Galopp bis %.1f m/s" % top)
	ok(hit.size() >= 2, "Treffer [Zeit, Schaden, Tempo] %s, Anritte %d" % [hit, o.mount.passes if o.mount else -1])
	ok(best > 9.0, "reitet nach dem Hieb weiter und wendet, Abstand %.1f" % best)
	# Sturz
	if o.mount:
		o.mount.v = 7.0
		o.take_damage(3.0, true)
	ok(o.mount == null and o.stun > 0.5, "Falle im Galopp wirft ihn ab")
	await wait(1.0)
	ok(absf(o.model.position.y) < 0.05, "steht wieder auf dem Boden %.2f" % o.model.position.y)
	var loose: Array = m.get_children().filter(func(c): return c.get_script() and c.get_script().resource_path.ends_with("/mount.gd"))
	ok(loose.size() == 1, "Pferd läuft allein davon, Tempo %.1f" % (loose[0].v if loose else -1.0))
	o.queue_free()
	var o2 := foe("skeleton", 2, home + Vector3(0, 0, -14))
	await wait(0.5)
	o2.take_damage(1.0e5)
	await wait(0.3)
	await pic("tod")
	await wait(10.0)
	ok(m.get_children().all(func(c): return c.get_script() == null or not c.get_script().resource_path.ends_with("/mount.gd")), "Pferde sind verschwunden")
	# Wellen: wer reitet wann
	for n in [3, 4, 6, 8, 11, 12]:
		var tr: Array = m._wave_troops(n)
		print("TEST      Nacht %d: %s" % [n, tr.map(func(t): return "%s %d Mann, %d Reiter" % [t[0], t[1].size(), t[1].filter(func(k): return k.ends_with("_rider")).size()])])
	m._spawn_troop(["orc", "orc_rider", "orc"], 0.5, "homes")
	var rd: Array = get_tree().get_nodes_in_group("wave_foes").filter(func(e): return e.mount != null)
	ok(rd.size() == 1 and rd[0].raid == "" and rd[0].kind == "orc", "Reiter im Trupp, sammelt sich seitlich %s" % [Vector3i(rd[0].rally) if rd else null])
	print("TEST DONE")
	get_tree().quit()
