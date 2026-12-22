extends Node
## Was kosten die Figuren? Erstes Erscheinen je Art (ms) und Bildzeit mit 40 Gegnern vor der Kamera.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await get_tree().create_timer(5.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 11.0
	var pl: Node3D = main.player
	pl.set_physics_process(false)
	print("TEST leer ", await _ms(), " ms je Bild")
	var o := ""
	for k in ["orc", "orc_archer", "cultist", "skeleton", "skeleton_small", "troll", "wolf", "rat", "spider", "wraith", "chief", "dark_knight", "witch"]:
		var t := Time.get_ticks_usec()
		var e: Node3D = main._spawn_enemy(k, pl.global_position + Vector3(0, 1, -30))
		var a := (Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		var f: Node3D = main._spawn_enemy(k, pl.global_position + Vector3(0, 1, -30))
		o += "%s %.0f/%.1f  " % [k, a, (Time.get_ticks_usec() - t) / 1000.0]
		e.free()
		f.free()
	print("TEST erscheinen erstes/zweites ms: ", o)
	var fwd: Vector3 = -pl.get_viewport().get_camera_3d().global_basis.z
	var ks := ["orc", "orc_archer", "cultist", "skeleton", "wolf", "rat", "troll", "wraith"]
	var all := []
	for i in 40:
		var at: Vector3 = pl.global_position + fwd * (8.0 + (i / 8) * 4.0) + fwd.cross(Vector3.UP) * ((i % 8) * 2.5 - 9.0)
		at.y = main.ground_y(at.x, at.z) + 0.2
		var e: Node3D = main._spawn_enemy(ks[i % 8], at)
		e.set_physics_process(false)
		all.append(e)
	await get_tree().create_timer(1.0).timeout
	print("TEST 40 Gegner ", await _ms(), " ms je Bild, Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("TEST DONE")
	get_tree().quit()


func _ms() -> float:
	var t := Time.get_ticks_usec()
	for i in 200:
		await get_tree().process_frame
	return snappedf((Time.get_ticks_usec() - t) / 200000.0, 0.01)
