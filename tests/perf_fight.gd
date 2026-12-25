extends Node
## Leistung: 24 Arbeiter bei der Arbeit, dann dazu 40 angreifende Gegner. Bilder je Sekunde und Physikzeit.
var main: Node3D


func _rate(what: String, secs: float) -> void:
	var t0 := Time.get_ticks_usec()
	var n := 0
	var ph := 0.0
	var gpu := 0.0
	var cpu := 0.0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var ph0 := Engine.get_physics_frames()
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await get_tree().process_frame
		n += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	print("TEST %s: fps %d  Bild %.1f ms  Grafikkarte %.1f  Zeichnen(CPU) %.1f  Physikschritte/s %d  Aufrufe %d  Dreiecke %dk" % [what, n / secs, secs * 1000.0 / n, gpu / n, cpu / n, (Engine.get_physics_frames() - ph0) / secs,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.5).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	main.hour = 9.0
	main.player.set_physics_process(false)
	var jobs := ["wood", "stone", "farm", "warrior"]
	for i in 24:
		var w: Node3D = main.spawn_worker("W%d" % i, {}, true)
		w.global_position = Vector3(randf_range(-6, 6), main.CAMP_H + 1.0, randf_range(-6, 6))
		w.set_job(jobs[i % 4], true)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(0, main.CAMP_H + 14.0, 22)
	cam.look_at(Vector3(0, main.CAMP_H, 0))
	cam.current = true
	await get_tree().create_timer(4.0).timeout
	await _rate("24 Arbeiter", 5.0)
	for i in 40:
		var a := i * TAU / 40.0
		var at := Vector3(cos(a) * 26.0, 0, sin(a) * 26.0)
		at.y = main.ground_y(at.x, at.z) + 0.3
		var e: Node3D = main._spawn_enemy(["orc", "skeleton", "rat", "wolf"][i % 4], at)
		e.hp = 1e6
	await _rate("dazu 40 Gegner, Anmarsch", 5.0)
	await _rate("Kampf", 8.0)
	get_tree().quit()
