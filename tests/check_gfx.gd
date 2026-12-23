extends Node
## Automatische Grafikanpassung: Stufen hinunter/hinauf, Bild je Stufe (SHOT_DIR/s_gfx_N.jpg) und gezeichnete Dreiecke
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	Game.settings.quality = 2.0
	Game.settings.view = 300.0
	Game.settings_changed.emit()
	m.player.global_position = Vector3(30, m.h_at(30, 30) + 1.0, 30)
	var a = m.find_children("*", "Node", false, false).filter(func(n): return n.get_script() and n.get_script().resource_path.ends_with("gfx_auto.gd"))[0]
	a.get_child(0).stop()
	a.warm = 0.0
	for s in 5:
		await get_tree().create_timer(0.8).timeout
		print("TEST stufe ", Game.gfx_step, " q=", Game.gfx_quality(), " fps=", Engine.get_frames_per_second(), " tris=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, "k draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_gfx_%d.jpg" % s)
		for i in 6:
			a.tick(20.0)
	print("TEST unten ", Game.gfx_step == 4)
	for i in 41:
		a.tick(200.0)
	print("TEST wieder hoch ", Game.gfx_step == 3)
	for i in 6:
		a.tick(20.0)
	for i in 50:
		a.tick(200.0)
	print("TEST bleibt nach Fehlversuch ", Game.gfx_step == 4)
	print("TEST DONE")
	get_tree().quit()
