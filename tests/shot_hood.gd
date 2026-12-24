extends "res://tests/check_raid.gd"
## Nachbarschaft: Hausvorschau mit Bögen (s_hood.jpg) und Punkte der Lage.

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.autosave_t = -1e9
	m.hour = 11.0
	put("well", 14, 2)
	put("charcoal_kiln", 24, 6)
	put("oven", 12, 12)
	var hut := put("hut", 24, -4)
	await get_tree().create_timer(1.0).timeout
	print("TEST Hütte ", m.hood.score(hut.global_position), " ", m.hood.words(hut.global_position))
	Game.add_item("wood", 90)
	Game.hold_blueprint("hut")
	var p = m.player
	p.global_position = Vector3(18, m.ground_y(18, 17) + 0.2, 17)
	p.rotation.y = 0.0
	p.cam.rotation.x = -0.35
	await get_tree().create_timer(2.0).timeout
	print("TEST Vorschau ", p.ghost_id, " ", p.ghost != null and p.ghost.visible, " Hinweis: ", p.place_hint, " Punkte ", m.hood._dots.multimesh.instance_count)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_hood.jpg", 0.93)
	print("TEST DONE")
	get_tree().quit()
