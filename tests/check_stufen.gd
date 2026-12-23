extends Node
## Bildrate je Grafikstufe an einer Stelle im Wald, ohne V-Sync. BD_SEED
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	main.game_over = true
	main.hour = 11.0
	var p = main.player
	var t: Vector2i = Vector2i(40, 40)
	p.global_position = Vector3(t.x, main.ground_y(t.x, t.y) + 0.2, t.y)
	var L: Array = preload("res://scripts/options.gd").LEVELS
	for i in L.size():
		Game.settings.quality = float(i)
		Game.settings.view = L[i][1]
		Game.settings.res3d = L[i][2]
		Game.settings_changed.emit()
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		await get_tree().create_timer(3.0).timeout
		var g := 0.0
		for k in 200:
			await get_tree().process_frame
			g += RenderingServer.viewport_get_measured_render_time_gpu(vp) / 200.0
		print("TEST ", L[i][0], " Grafikkarte ms je Bild ", snappedf(g, 0.01), " Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("TEST DONE")
	get_tree().quit()
