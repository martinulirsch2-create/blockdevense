extends Node
## Belichtung: Lager, Wald, Pyramide zu mehreren Uhrzeiten auf einem Bogen (light.png), dazu die Grafikzeit.
const W := 640
const H := 360


func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var cam := Camera3D.new()
	cam.fov = 75.0
	main.add_child(cam)
	cam.current = true
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var pyr: Vector3 = Vector3.ZERO
	var fw := Vector3.ZERO
	var sd := Vector3.ZERO
	for lm in main.landmarks:
		if lm.kind == "pyramid":
			var fr: Array = main._desert_frame(lm)
			fw = Vector3(fr[0].x, 0, fr[0].y)
			sd = Vector3(fr[1].x, 0, fr[1].y)
			pyr = Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
			break
	var r: Vector2 = main.caravan_routes[1].rest
	var views := {
		"lager": [Vector3(7, main.CAMP_H + 2.4, 9), Vector3(0, main.CAMP_H + 0.8, 0)],
		"wald": [Vector3(r.x - 2, main.ground_y(r.x - 2, r.y - 2) + 2.0, r.y - 2), Vector3(r.x + 6, main.ground_y(r.x + 6, r.y + 6) + 1.5, r.y + 6)],
		"pyramide": [pyr + fw * 5.5 + sd * 2.0 + Vector3(0, 2.0, 0), pyr - fw * 5.0 - sd * 2.0 + Vector3(0, 1.8, 0)]}
	views.himmel = [views.lager[0], views.lager[0] + Vector3(0.3, 1, -0.6)]
	var shots := [["lager", 7.0], ["lager", 12.0], ["lager", 18.4], ["lager", 23.0], ["wald", 9.0], ["wald", 13.0], ["wald", 18.4], ["wald", 23.0], ["pyramide", 13.0]]
	if OS.get_environment("BD_WEATHER") != "":   # Regen, Sturm, Dämmerung und Höhlenlicht (cave_dim)
		shots = [["wald", 12.0, "rain"], ["wald", 12.0, "storm"], ["lager", 23.0, "storm"], ["wald", 5.6], ["wald", 19.6], ["wald", 20.4], ["wald", 19.2], ["himmel", 22.0], ["himmel", 1.0]]
	var out := Image.create(W * 3, H * 3, false, Image.FORMAT_RGB8)
	var last := ""
	for i in shots.size():
		var v: Array = views[shots[i][0]]
		cam.global_position = v[0]
		cam.look_at(v[1])
		main.player.global_position = v[0] - Vector3(0, 1.6, 0)
		main.hour = shots[i][1]
		var wx: String = shots[i][2] if shots[i].size() > 2 else ""
		main.set_process(wx != "cave")   # sonst regelt die Welt cave_dim zurück
		if wx == "cave":
			main.cave_dim = 1.0
			main._update_daylight()
		main.weather = wx if wx in ["rain", "storm"] else "clear"
		main.weather_t = 999.0
		main.weather_k = 1.0 if wx in ["rain", "storm"] else 0.0
		main.weather_storm_k = 1.0 if wx == "storm" else 0.0
		await get_tree().create_timer(2.5 if last != shots[i][0] else 1.0).timeout
		last = shots[i][0]
		var g := 0.0
		for k in 50:
			await RenderingServer.frame_post_draw
			g += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var im := get_viewport().get_texture().get_image()
		im.resize(W, H, Image.INTERPOLATE_LANCZOS)
		im.convert(Image.FORMAT_RGB8)
		out.blit_rect(im, Rect2i(0, 0, W, H), Vector2i(i % 3 * W, i / 3 * H))
		print("TEST ", shots[i], " gpu=%.2f ms cave_dim=%.2f" % [g / 50, main.cave_dim])
	out.save_png(OS.get_environment("SHOT_DIR") + "/light.png")
	print("TEST DONE")
	get_tree().quit()
