extends Node
## Begehbare Häuser: durch die Tür hinein, Möbel sichtbar, tauschen, speichern, hinaus, Haus zerstört. Bilder s_room_*.jpg
var m


func shot(n: String, from: Vector3, to: Vector3) -> void:
	var c: Camera3D = m.player.cam
	c.top_level = true
	c.global_position = m.room.global_transform * from
	c.look_at(m.room.global_transform * to)
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_room_%s.jpg" % n)
	c.top_level = false
	c.transform = Transform3D(Basis(), Vector3(0, 1.6, 0))


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	m.hour = 12.0
	m.weather = "clear"
	var x := -24
	for e in [["hut", 0], ["house", 1], ["big_house", 2]]:
		var c := Vector3i(x, 0, 20)
		for g in ["harvest_wood", "harvest_stone"]:
			for t in get_tree().get_nodes_in_group(g):
				if Vector2(t.global_position.x - x - 2, t.global_position.z - 22).length() < 7.0:
					t.queue_free()
		c.y = m.anchor_height(e[0], c)
		m.place_structure(e[0], c, e[1])
		var s = m.structures[c]
		x += 12
		var tier: int = e[1]
		var f := {}
		for k in Game.FURNITURE:
			f[k] = Game.FURNITURE[k][tier]
		s.set_meta("furn", f)
		var d: Vector3 = m.room.door_at(s)
		var out: Vector3 = d + s.global_transform.basis.z * 1.0
		m.player.global_position = Vector3(out.x, m.ground_y(out.x, out.z) + 0.2, out.z)
		await get_tree().create_timer(0.3).timeout
		print("TEST ", e[0], " Tür: ", s.get_prompt().get_slice("\n", 1))
		s.interact(m.player)
		await get_tree().create_timer(1.3).timeout
		var r = m.room
		var z: Vector3 = r.PLAN[e[0]].size
		print("TEST drinnen ", r.inside, " Höhe ", snappedf(m.player.global_position.y, 0.1), " steht ", m.player.is_on_floor(), " Boden ", m.player._ground_kind(), " Teile ", r.get_children().filter(func(n): return n.name.begins_with("F")).size(), " save über Grund ", r.save_pos(m.player.global_position).y > -20)
		await shot(e[0] + "_a", Vector3(z.x * 0.42, z.y * 0.72, z.z * 0.44), Vector3(-0.6, 0.5, -z.z * 0.3))
		await shot(e[0] + "_b", Vector3(-z.x * 0.4, z.y * 0.7, z.z * 0.42), Vector3(z.x * 0.3, 0.5, -z.z * 0.2))
		await shot(e[0] + "_c", Vector3(z.x * 0.1, z.y * 0.6, -z.z * 0.25), Vector3(-1.6, 1.0, z.z * 0.5))
		if tier == 1:
			s.set_furn("Table", "")
			await get_tree().create_timer(0.6).timeout
			print("TEST Tisch weg ", not r.has_node("FTable"), " | ", r.get_node("SpotTable").get_prompt().replace("\n", " / "), " | ", r.get_node("Spotdoor").get_prompt())
		if tier == 2:
			s.take_damage(99999.0)
			await get_tree().create_timer(0.4).timeout
			print("TEST Haus zerstört, wieder draußen ", not r.inside, " ", m.player.global_position.y > -10)
		else:
			r.leave()
			await get_tree().create_timer(1.0).timeout
			print("TEST draußen ", not r.inside, " ", m.player.global_position.y > -10)
	get_tree().quit()
