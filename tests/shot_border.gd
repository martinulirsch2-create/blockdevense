extends Node
## Rand der Schutzzone (Feldsteine, Pflöcke): s_bo_<n>.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.visible = false
	m.player.set_physics_process(false)
	m.hour = 10.0
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var r: float = m.SAFE_ZONE
	for n in 2:
		var from := [Vector3(1.0, 1.7, r - 2.2), Vector3(-1.5, 0.7, r - 1.0)][n] as Vector3
		var to := [Vector3(-1.5, 0.0, r), Vector3(0.0, 0.05, r)][n] as Vector3
		cam.look_at_from_position(from + Vector3.UP * m.ground_y(from.x, from.z), to + Vector3.UP * m.ground_y(to.x, to.z))
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_bo_%d.jpg" % n, 0.92)
	print("TEST DONE")
	get_tree().quit()
