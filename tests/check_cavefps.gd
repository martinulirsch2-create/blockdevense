extends Node
## Bildrate in der großen Höhle: was kostet?
var m


func mess(n: String) -> void:
	await get_tree().create_timer(0.6).timeout
	var t := Time.get_ticks_msec()
	var f := Engine.get_frames_drawn()
	var pr := 0.0
	var ph := 0.0
	while Time.get_ticks_msec() - t < 1800:
		await get_tree().process_frame
		pr = maxf(pr, Performance.get_monitor(Performance.TIME_PROCESS))
		ph = maxf(ph, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
	var fps := (Engine.get_frames_drawn() - f) * 1000.0 / (Time.get_ticks_msec() - t)
	print("TEST %s fps %.0f prozess %.1f ms physik %.1f ms zeichnen %d dreiecke %d" % [n, fps, pr * 1000, ph * 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.hour = 11.0
	var bc = m.bigcave
	bc._settle()
	await mess("draussen")
	bc.enter(0)
	await get_tree().create_timer(1.5).timeout
	m.player.hp = 100000.0
	await mess("start")
	m.player.global_position = bc.sites[0].pts.P_mid + Vector3.UP * 0.3
	await mess("mitte")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	await mess("ohne Gegner-Denken")
	m.player.process_mode = Node.PROCESS_MODE_DISABLED
	await mess("ohne Spieler")
	for l in bc.find_children("*", "Light3D", true, false):
		l.visible = false
	await mess("ohne Lichter")
	bc.visible = false
	await mess("ohne Höhle")
	bc.process_mode = Node.PROCESS_MODE_DISABLED
	m.set_process(false)
	await mess("ohne Welt")
	get_tree().quit()
