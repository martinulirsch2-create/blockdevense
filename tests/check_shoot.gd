extends Node
## Fremde Lager: Start auf mittlerem Stand, Schützen, Plündern; Armbrust des Spielers. Bilder nach SHOT_DIR.
var main
var rv


func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	rv = main.rivals
	await _s(1.0)
	print("TEST start ", rv.camps.map(func(c): return {"age": snappedf(c.age, 0.01), "men": c.men, "army": c.army}), " band=", rv.band())
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.hp = 1.0e6
	p.global_position = rv._roots[0].position + rv._local(0, 60, 0) + Vector3.UP * 0.3
	for k in 60:
		await _s(0.5)
		if rv._ready_once[0] and rv._folk[0].size() >= 1 + rv.camps[0].men + rv.camps[0].army:
			break
	var jobs := {}
	for e in rv._folk[0]:
		jobs[e.get_meta("job")] = jobs.get(e.get_meta("job"), 0) + 1
	print("TEST leute ", jobs, " stuecke=", rv._made[0].size(), " fehlt=", rv.failed)
	var guns := {}
	for k in rv._made[0]:
		var id: String = rv.plans[0][k].id
		if id in rv.Plan.GUNS:
			guns[id] = guns.get(id, 0) + 1
	print("TEST geschuetze ", guns)
	var o: Vector3 = rv._roots[0].position
	await _shot("camp", o + rv._local(0, 4, 0), o + rv._local(0, 30, 14) + Vector3.UP * 16)
	# Schützen ansehen: in Ruhe und im Anschlag
	rv._folk_add(0, "xbow")
	await _s(1.5)
	for job in ["archer", "xbow"]:
		for e in rv._folk[0]:
			if e.get_meta("job") == job:
				e.set_physics_process(false)
				await _shot(job + "_rest", e.global_position + Vector3.UP * 1.1, e.global_position + e.global_basis.z * 2.2 + e.global_basis.x * 1.4 + Vector3.UP * 1.5)
				e._aim_t = 5.0
				await _s(1.2)
				await _shot(job + "_aim", e.global_position + Vector3.UP * 1.1, e.global_position + e.global_basis.z * 2.2 + e.global_basis.x * 1.4 + Vector3.UP * 1.5)
				e.set_physics_process(true)
				break
	# Werden wir beschossen? 22 m vor dem Tor stehen
	p.global_position = o + rv._local(0, rv.R + 5.5 + 18, 0) + Vector3.UP * 0.3
	p.hp = 1000.0
	var shots := 0
	var t0: int = Engine.get_physics_frames()
	var before := 0
	for e in rv._folk[0]:
		before += e.act_n if e.get_meta("job") in ["archer", "xbow"] else 0
	await _s(10.0)
	var after := 0
	for e in rv._folk[0]:
		after += e.act_n if is_instance_valid(e) and e.get_meta("job") in ["archer", "xbow"] else 0
	print("TEST schuesse in 10 s=", after - before, " leben 1000 -> ", roundi(p.hp))
	p.hp = 1.0e6
	# Plündern
	for k in rv._made[0]:
		var s = rv._made[0][k]
		if is_instance_valid(s) and rv.plans[0][k].id in rv.LOOT:
			var pr: String = s.get_prompt()
			var drops: int = get_tree().get_nodes_in_group("drops").size()
			var got: Dictionary = rv.loot(0, k)
			s.interact(p)
			await _s(0.3)
			print("TEST pluendern ", rv.plans[0][k].id, " '", pr, "' beute=", got, " danach '", s.get_prompt(), "' fuell=", snappedf(s.inv.fill(), 0.01) if s.get("inv") else -1)
	var st = null
	for k in rv._made[0]:
		if rv.plans[0][k].id == "storage":
			st = rv._made[0][k]
	main.day_count = 8
	rv.camps[0].loot["%d" % st.get_meta("piece")] = rv._now() - 60.0
	print("TEST tag 8 voll: ", rv.loot(0, st.get_meta("piece")))
	# Armbrust
	Game.add_item("crossbow", 1)
	Game.add_item("arrow", 20)
	Game.hotbar[0] = "crossbow"
	Game.select_slot(0)
	p._on_hotbar_changed()
	p.set_physics_process(true)
	p.global_position = Vector3(30.5, main.ground_y(30.5, 30.5) + 0.2, 30.5)
	await _s(0.4)
	print("TEST armbrust geladen nach 0.4 s=", p.xbow_loaded)
	await _s(2.3)
	print("TEST armbrust geladen nach 2.7 s=", p.xbow_loaded, " ring=", snappedf(p.cooldown_frac(), 0.01))
	p.cam.make_current()
	await _s(0.3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/sh_fpv.png")
	var dummy = main._spawn_enemy("orc", p.global_position - p.global_basis.z * 12.0 + Vector3.UP * 0.5)
	dummy.set_physics_process(false)
	var h0: float = dummy.hp
	p.look_at(dummy.global_position + Vector3.UP * 1.0)
	p.rotation.x = 0
	p.cam.rotation.x = 0.0
	p._attack()
	await _s(1.0)
	print("TEST armbrust schuss: orc ", roundi(h0), " -> ", roundi(dummy.hp) if is_instance_valid(dummy) else -1, " pfeile=", Game.count("arrow"))
	print("TEST DONE")
	get_tree().quit()


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String, at: Vector3, from: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(from, at)
	cam.make_current()
	await _s(0.4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/sh_" + n + ".png")
	cam.queue_free()
