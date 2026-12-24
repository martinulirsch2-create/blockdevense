extends Node
## Kleine Bauwerke im Spiel: Zaunreihe am Hang, Fackel, Pechkübel mit Füllung, Pechnase, Mühle, Marktpfahl. s_small*.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 15.0
	m.weather = "clear"
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x + 14, t.global_position.z - 22).length() < 17.0:
				t.queue_free()
	var put := func(id: String, x: int, z: int) -> Node3D:
		var c := Vector3i(x, 0, z)
		c.y = m.anchor_height(id, c)
		m.place_structure(id, c, 0)
		return m.structures.get(c)
	for x in range(-22, -8):
		put.call("fence", x, 18)
	for z in range(19, 24):
		put.call("fence", -22, z)
	put.call("torch", -11, 20)
	put.call("pitch_nose", -13, 20)
	var b = put.call("pitch_bucket", -14, 20)
	b.inv.add("pitch", 6)
	put.call("research_table", -16, 20)
	put.call("market_post", -19, 21)
	put.call("windmill", -18, 25)
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	m.player.visible = false
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(-14, m.ground_y(-14, 12), 12)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var y: float = m.ground_y(-14, 20)
	var i := 0
	for q in [[Vector3(-11, y + 2.4, 24.5), Vector3(-15.5, y + 0.7, 19)], [Vector3(-12, y + 1.7, 22.2), Vector3(-13.2, y + 0.5, 20.4)], [Vector3(-10, y + 3.0, 33), Vector3(-17.5, y + 3.0, 25)]]:
		cam.global_position = q[0]
		cam.look_at(q[1])
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_small%d.jpg" % i)
		i += 1
	print("TEST fertig")
	get_tree().quit()
