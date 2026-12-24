extends Node
## Vier fremde Völker: Plätze (Wüste, Schnee, Abstand), Bauplan passt, Leute erscheinen. BD_SEED je Lauf, LOOK=1 baut die beiden neuen auf und macht Bilder.
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.trickle_timer = 9999.0
	m.autosave_t = -1e9
	Game.has_axe = true
	Game.set_ui_open(false)
	m.hour = 11.0
	var rv = m.rivals
	for i in rv.camps.size():
		var c: Vector2i = rv.camps[i].at
		print("TEST ", rv.NAMES[i], " ", c, " Abstand ", roundi(Vector2(c).length()), " Schnee %.2f Sand %.2f" % [m.biome_amount(c.x, c.y, m.BIOME_SNOW), m.biome_amount(c.x, c.y, m.BIOME_DESERT)])
	print("TEST ", "ok" if rv.camps.size() == 4 and m.biome_amount(rv.camps[2].at.x, rv.camps[2].at.y, m.BIOME_DESERT) > 0.5 and m.biome_amount(rv.camps[3].at.x, rv.camps[3].at.y, m.BIOME_SNOW) > 0.5 else "FEHLER", " Plätze, Liebling ", m.diplo.who(m.diplo.loved()), ", verhasst ", m.diplo.who(m.diplo.hated()))
	if OS.get_environment("LOOK") == "":
		get_tree().quit()
		return
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	m.player.set_physics_process(false)
	for i in [2, 3]:
		rv.camps[i].merge({"age": 6.0, "men": 7, "army": 5}, true)
		rv._upto[i] = -1
		rv._dirty[i] = true
		var o: Vector3 = rv._roots[i].position
		m.player.global_position = o + rv._local(i, 40, 6) + Vector3.UP
		m.player.hp = 1.0e6
		for k in 120:
			await get_tree().create_timer(0.5).timeout
			if not rv._dirty[i] and rv._queue[i].is_empty() and rv._folk[i].size() > 8:
				break
		print("TEST gebaut ", rv._made[i].size(), " Leute ", rv._folk[i].size(), " passt nicht ", rv.failed)
		var cam := Camera3D.new()
		add_child(cam)
		cam.make_current()
		for q in [["over", Vector3(27, 17, 16), Vector3(4, 0, 0)], ["gate", Vector3(34, 5, -8), Vector3(14, 2.5, 0)], ["king", Vector3(1.8, 1.9, 1.8), Vector3(-2, 0.9, 0)]]:
			cam.position = o + rv._local(i, q[1].x, q[1].z) + Vector3.UP * q[1].y
			cam.look_at(o + rv._local(i, q[2].x, q[2].z) + Vector3.UP * q[2].y)
			await get_tree().create_timer(2.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_folk%d_%s.jpg" % [i, q[0]])
		cam.queue_free()
	print("TEST fertig")
	get_tree().quit()
