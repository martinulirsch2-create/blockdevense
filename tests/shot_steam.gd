extends Node
## Bilder für die Steam-Momente: Nachtangriff, wachsendes Totem, Dorf am Abend, Endburg in der Ferne. TEIL = Auswahl (Kommas)
var main: Node3D
var cam: Camera3D

func snap(n: String, from: Vector3, to: Vector3, t := .8) -> void:
	cam.global_position = from
	cam.look_at(to)
	await get_tree().create_timer(t).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_%s.jpg" % n, 0.9)


func g(x: float, z: float, h := 0.0) -> Vector3:
	return Vector3(x, main.ground_y(x, z) + h, z)


func want(n: String) -> bool:
	var o := OS.get_environment("TEIL").split(",", false)
	return o.is_empty() or n in o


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
	cam.far = 900
	cam.fov = 70
	main.add_child(cam)
	cam.current = true
	var tot = main.get_node("Camp/Totem")
	Game.has_axe = true
	if want("ring"):
		main.hour = 22.9
		await snap("ring_halb", g(-9, -9, 2.5), g(40, 40, 3.0), 2.0)
		main.hour = 23.95
		print("TEST fackeln ", main.dusk.torches.size(), " an ", main.dusk.torches.filter(func(t): return t[2].visible).size(), " nebel ", main.dusk.mist.visible)
		for a in 4:
			var d := Vector2.from_angle(a * TAU / 4 + .4)
			main.hour = 23.9
			await snap("ring_%d" % a, g(-d.x * 9, -d.y * 9, 2.5), g(d.x * 60, d.y * 60, 2.0), .5)
		var tp: Vector3 = main.dusk.torches[3][0].global_position
		var o := Vector3(tp.x, 0, tp.z).normalized()
		await snap("fackel_nah", tp - o * 5 + Vector3.UP * 1.7, tp + Vector3.UP * 1.5, .5)
		var vp := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		for on in [false, true, false, true]:
			main.dusk.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			main.dusk.visible = on
			main.hour = 23.9
			await get_tree().create_timer(.5).timeout
			var sum := 0.0
			for i in 40:
				await get_tree().process_frame
				sum += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			print("TEST grafikzeit nachtstimmung=", on, " ", snappedf(sum / 40.0, .01), " ms")
		tot.flare()
		await get_tree().create_timer(.3).timeout
		await snap("horn", g(-2, 9, 1.7), Vector3(0, tot.global_position.y + 3.4, 0), .9)
	tot.flare_t = minf(tot.flare_t, .01)
	if want("totem"):
		for s in [[0, 0], [2, 1], [5, 12]]:
			tot.stage = s[0]
			main.story.given = s[1]
			await get_tree().create_timer(.6).timeout
			var gr = tot.get_node("Growth")
			gr.shown = gr.g
			main.hour = 11.0
			await snap("totem_tag_%d" % s[0], g(4, 8, 2.2), g(0, 0, 2.4), .4)
		await snap("totem_fuss", g(1.4, 2.6, 1.3), g(0.1, 0.5, 0.55), .4)
		await snap("ranken", g(3.4, 5.6, 1.1), g(2.4, 3.6, 0.0), .4)
		main.hour = 21.0
		await snap("totem_nacht", g(4, 8, 2.2), g(0, 0, 2.4), .6)
	if want("dorf"):
		tot.stage = 5
		main.story.given = 6
		for c in [["hut", -14, -6], ["house", -14, -11], ["big_house", -14, -16], ["hut", -20, -9]]:
			main.place_structure(c[0], Vector3i(c[1], main.h_at(c[1], c[2]), c[2]), 0)
		var ws := []
		for i in 4:
			var w = main.spawn_worker("Bo%d" % i, {}, true)
			w.global_position = g(-6 - i * 1.6, -2.0 - i * .9, .3)
			w.set_job("wood", true)
			ws.append(w)
		for w in ws:
			w._find_home()
		main.hour = 19.95
		main._life_t = 0.0
		await get_tree().create_timer(2.2).timeout
		for w in ws:
			print("TEST heim ", w.home, " schlaf ", w.sleeping, " weg ", w._sleep_walk, " fackel ", w.torch_node.visible)
		await snap("dorf_weg", g(-4, 0, 2.4), g(-14, -8, 1.2), .1)
		await snap("dorf_seite", g(-26, 1, 3.5), g(-15, -10, 1.6), .5)
		await snap("dorf_nah", g(-9.5, -4.5, 1.7), g(-14, -7, 1.5), .4)
		main.hour = 18.6
		await snap("dorf_abend", g(-3, -14, 3.5), g(-15, -10, 1.8), 1.0)
	if want("burg"):
		var c: Vector2i = main.caves[-1].center
		var cd := Vector2(c).normalized()
		for h in [12.0, 19.9, 23.0]:
			main.hour = h
			await snap("burg_%d" % int(h), Vector3(cd.x * 24 - cd.y * 8, main.CAMP_H + 5, cd.y * 24 + cd.x * 8), main.citadel_eyes)
		cam.fov = 25
		await snap("burg_nah", g(cd.x * 100, cd.y * 100, 14), main.citadel_eyes)
	print("TEST wuchs ", tot.get_node("Growth").g, " blüten ", tot.get_node("Growth").blooms.multimesh.visible_instance_count, " runen ", tot.get_node("Growth").runes.filter(func(r): return r.visible).size(), " ", tot.get_node("Growth").blooms.multimesh.get_instance_transform(5), tot.get_node("Growth").runes[0].global_transform)
	print("TEST DONE")
	get_tree().quit()
