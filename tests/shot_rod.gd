extends Node
## Angeln: ausholen, auswerfen, Biss, anschlagen, verpassen. s_rod_*.jpg
var m
var p


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_rod_%s.jpg" % n)


func _ok(what: String, k: bool) -> void:
	print("TEST ", "OK " if k else "FEHLER ", what)


func _cast(k: float) -> void:
	p.attack_cd = 0.0
	Input.action_press("attack")
	p._attack()
	while p.fishing.get("k", 1.0) < k:
		await get_tree().physics_frame


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.hour = 11.0
	m.trickle_timer = 9999.0
	p = m.player
	var best := {}
	for l in m.lakes:   # Ufer mit 8 m Wasser davor, kein Schnee
		var c: Vector2 = Vector2(l.center)
		if m.season_amount(c.x, c.y, m.BIOME_SNOW) > 0.3:
			continue
		for i in 48:
			var d := Vector2.from_angle(TAU * i / 48.0)
			var r := 0.0
			while r < 60.0 and m.water_level(c.x + d.x * r, c.y + d.y * r) > -INF:
				r += 0.5
			if r > 9.0 and r < 59.0 and best.is_empty():
				best = {"p": c + d * (r + 0.8), "d": -d}
	print("TEST Ufer ", best)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	p.global_position = Vector3(best.p.x, m.ground_y(best.p.x, best.p.y) + 0.3, best.p.y)
	p.rotation.y = atan2(-best.d.x, -best.d.y)
	p.cam.rotation.x = -0.2
	for id in ["fishing_rod", "fine_rod"]:
		Game.add_item(id, 1)
		Game.set_hotbar_slot(0, id)
		Game.select_slot(0)
		p._on_hotbar_changed()
		await get_tree().create_timer(1.0).timeout
		await _shot(id)
		await _cast(0.55 if id == "fishing_rod" else 0.35)
		await _shot(id + "_ausholen")
		Input.action_release("attack")
		await get_tree().create_timer(0.42).timeout
		await _shot(id + "_flug")
		await get_tree().create_timer(1.6).timeout
		_ok("wartet", p.fishing.get("phase", "") == "wait")
		if p.fishing.is_empty():
			continue
		await _shot(id + "_warten")
		var f0 := Game.count("fish")
		p.fishing.nib = -1.0
		p.fishing.t = 0.05
		await get_tree().create_timer(2.6).timeout
		_ok("verpasst, wartet weiter", p.fishing.get("phase", "") == "wait" and Game.count("fish") == f0)
		p.fishing.t = 0.05
		await get_tree().create_timer(0.35).timeout
		await _shot(id + "_biss")
		p._attack()
		_ok("Schnur weg", p.fishing.is_empty())
		await get_tree().create_timer(0.35).timeout
		await _shot(id + "_fang")
		await get_tree().create_timer(2.5).timeout
		_ok("Fisch da", Game.count("fish") > f0)
	p.rotation.y += PI
	await _cast(0.2)
	Input.action_release("attack")
	await get_tree().create_timer(1.5).timeout
	_ok("an Land nichts", p.fishing.is_empty())
	var r := Node3D.new()
	r.set_script(preload("res://scripts/remote_player.gd"))
	m.add_child(r)
	r.setup(77)
	p.rotation.y -= PI
	var side := Vector3(-best.d.y, 0, best.d.x)
	var at: Vector3 = p.global_position + side * 2.2 + Vector3(best.d.x, 0, best.d.y) * 0.2
	at.y = m.ground_y(at.x, at.z)
	r.apply(at, p.rotation.y + PI, "fishing_rod", 0, 100.0, "", 0.4, ["fish", 7.0], 0.0)
	Game.select_slot(3)
	p.rotation.y -= 0.5
	await get_tree().create_timer(1.2).timeout
	await _shot("mitspieler")
	get_tree().quit()
