extends Node
## Sonderangriffe der Bosse: jeder einmal ausgelöst. Trifft er einen stehenden Spieler, springt man übers Beben,
## ist der Boss danach wieder frei? Bilderbogen specials.png in SHOT_DIR (je Zeile vier Augenblicke).

const LIST := [["chief", "sp_leap", 8.0], ["chief", "sp_quake", 6.0], ["king", "sp_rain", 9.0], ["king", "sp_quake", 6.0],
	["dark_knight", "sp_dash", 7.0], ["dark_knight", "sp_whirl", 3.0], ["troll", "sp_boulder", 10.0]]


func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 99999.0
	main.hour = 11.0
	var p = main.player
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var pics: Array[Image] = []
	for l in LIST + [["king", "sp_quake", 6.0, true]]:
		var z := 12.0
		var at := Vector3(-4.0, main.ground_y(-4.0, z) + 0.1, z)
		p.global_position = at + Vector3(l[2], 0, 0)
		p.global_position.y = main.ground_y(p.global_position.x, z) + (1.2 if l.size() > 3 else 0.05)
		p.set_physics_process(false)
		p.velocity = Vector3.ZERO
		p.hp = 100.0
		var e = main._spawn_enemy(l[0], at)
		e.alerted = true
		e.special_t = 999.0
		await get_tree().create_timer(0.15).timeout
		cam.global_position = at + Vector3(l[2] * 0.5, 3.2, 11.0)
		cam.look_at(at + Vector3(l[2] * 0.5, 1.8, 0))
		if not e.anim.has_animation(l[1]):
			print("TEST ", l, " FEHLER kein Clip")
		var hp0: float = p.hp
		e._special(l[1], p)
		if l.size() == 3:
			var before := 0.0
			for t in [0.4, 0.95, 1.22, 1.5]:
				await get_tree().create_timer(t - before).timeout
				before = t
				await RenderingServer.frame_post_draw
				var im := get_viewport().get_texture().get_image()
				im.resize(560, 315)
				pics.append(im)
		var w := 0.0
		while e._busy and w < 3.0:
			await get_tree().physics_frame
			w += get_physics_process_delta_time()
		var hurt: float = hp0 - p.hp
		var want: bool = hurt == 0.0 if l.size() > 3 else hurt > 0.0
		print("TEST ", l[0], " ", l[1], " Schaden ", snappedf(hurt, 0.1), " frei=", not e._busy, " Höhe über Boden ", snappedf(e.global_position.y - main.ground_y(e.global_position.x, e.global_position.z), 0.01), " ", "OK" if want and not e._busy else "FEHLER")
		e.queue_free()
		await get_tree().create_timer(0.4).timeout
	# von selbst: der Boss sucht sich einen aus, sobald die Entfernung passt
	p.hp = 100.0
	var b = main._spawn_enemy("dark_knight", Vector3(-4.0, main.ground_y(-4.0, 12.0) + 0.1, 12.0))
	p.global_position = Vector3(3.0, main.ground_y(3.0, 12.0) + 0.05, 12.0)
	b.special_t = 0.0
	var t2 := 0.0
	while not b._busy and t2 < 6.0:
		await get_tree().physics_frame
		t2 += get_physics_process_delta_time()
	print("TEST von selbst nach %.1f s: %s %s" % [t2, b._last_special, "OK" if b._busy else "FEHLER"])
	var out := Image.create(560 * 4, 315 * LIST.size(), false, pics[0].get_format())
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, 560, 315), Vector2i(i % 4 * 560, i / 4 * 315))
	out.save_png(OS.get_environment("SHOT_DIR") + "/specials.png")
	print("TEST DONE")
	get_tree().quit()
