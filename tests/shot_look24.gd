extends "res://tests/shot_steam.gd"
## Bilder: Baulinie, Ranken, Nachthimmel, Wiese und Waldrand, Dorf in den Jahreszeiten, Schrift nur beim Hinschauen. TEIL = Auswahl
func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	var p = main.player
	p.set_physics_process(false)
	p.hud.visible = false
	p.visible = false
	p.cam.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	cam = Camera3D.new()
	cam.far = p.cam.far
	cam.fov = p.cam.fov
	main.add_child(cam)
	cam.current = true
	main.hour = 11.0
	if want("wiese"):
		await snap("wiese_1", g(1, 8, 1.7), g(40, 30, 2.0), 3.0)
		await snap("wiese_2", g(-9, 9, 1.7), g(-40, 40, 2.0))
		await snap("wiese_3", g(12, -9, 1.7), g(60, -40, 3.0))
		main.hour = 17.5
		await snap("wiese_abend", g(1, 8, 1.7), g(40, 30, 2.0))
		main.hour = 11.0
	if want("linie"):
		var tot = main.get_node("Camp/Totem")
		tot.stage = 5
		main.story.given = 12
		await get_tree().create_timer(.8).timeout
		tot.get_node("Growth").shown = 1.0
		await snap("linie_1", g(-3, 11, 3.4), g(0, 0, 0.6), 1.0)
		await snap("linie_2", g(5.5, 8.4, 1.1), g(3, 6, 0.1))
	if want("himmel"):
		main.hour = 23.0
		await snap("himmel_1", g(1, 8, 1.7), g(1, 8, 1.7) + Vector3(.3, .45, .9), 1.5)
		var md: Vector3 = main.moon.global_transform.basis.z.normalized()
		await snap("himmel_mond", g(1, 8, 1.7), g(1, 8, 1.7) + md)
		cam.fov = 14
		await snap("himmel_mond_nah", g(1, 8, 1.7), g(1, 8, 1.7) + md)
		cam.fov = 75
		await snap("himmel_2", g(1, 8, 1.7), g(1, 8, 1.7) + Vector3(-.9, .6, .2))
	if want("dorf"):
		for c in [["hut", -14, -6], ["house", -14, -11], ["hut", -20, -9]]:
			main.place_structure(c[0], Vector3i(c[1], main.h_at(c[1], c[2]), c[2]), 0)
		main.hour = 12.0
		for d in [[2, "frueh"], [11, "herbst"], [14, "winter"]]:
			main.day_count = d[0]
			main._cap_t = 0.0
			await get_tree().create_timer(2.6).timeout
			main.hour = 12.0
			for h in get_tree().get_nodes_in_group("huts"): print("TEST zapfen ", h.id, main.season_deco._eaves, h.get_node_or_null("Icicles"), h.get_node_or_null("Icicles").get_child(0).multimesh.instance_count if h.has_node("Icicles") else 0)
			print("TEST saison ", d[1], " jahr ", main.year_pos(), " frost ", main.season_deco.frost, " herbst ", main.autumn_k)
			await snap("dorf_" + d[1], g(-9.6, -4.2, 1.8), g(-14, -7.5, 1.5), .5)
			await snap("dorf2_" + d[1], g(-16.4, -4.6, 1.4), g(-14.2, -5.6, 1.2), .3)
	if want("schild"):
		main.day_count = 2
		main.hour = 12.0
		var w = main.spawn_worker("Bo", {}, true)
		w.set_physics_process(false)
		w.set_process(false)
		w.global_position = g(3, 6.5)
		await get_tree().create_timer(.3).timeout
		for t in [["an", 0.0], ["weg", 3.0]]:
			await snap("schild_" + t[0], g(3, 11, 1.7), g(3 + t[1], 6.5, 1.2), .4)
			print("TEST schild ", t[0], " ", w.label.transparency, " totem ", main.get_node("Camp/Totem").label.transparency)
	if want("rest"):
		var tot = main.get_node("Camp/Totem")
		tot.stage = 5
		main.story.given = 12
		await get_tree().create_timer(1.2).timeout
		var ab: AABB = tot.get_node("Growth").vines.mesh.get_aabb()
		var far := maxf(maxf(-ab.position.x, ab.end.x), maxf(-ab.position.z, ab.end.z))
		print("TEST ranken bis ", snappedf(far, .01), " von ", main.SAFE_ZONE, " OK" if far < main.SAFE_ZONE and far > 3.5 else " FEHLER")
		main._draw_market(g(16, -12))
		await snap("markt", g(16, -1, 2.6), g(16, -12, 0.3), 1.0)
		var vp := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		main.hour = 23.0
		await snap("nacht_eben", g(1, 8, 1.7), g(1, 8, 1.7) + main.moon.global_transform.basis.z * Vector3(1, .25, 1), .5)
		var sum := 0.0
		for i in 40:
			await get_tree().process_frame
			sum += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		print("TEST grafikzeit nacht ", snappedf(sum / 40.0, .01), " ms")
		Game.rules["world"] = "moon"
		main.day_count = 4
		while main.boss_wave(main.day_count):
			main.day_count += 1
		await snap("blutmond", g(1, 8, 1.7), g(1, 8, 1.7) + main.moon.global_transform.basis.z * Vector3(1, .45, 1), 1.0)
		print("TEST blutmond ", main.nights.tonight(), " ", main.nights.strength())
	print("TEST DONE")
	get_tree().quit()
