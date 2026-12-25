extends Node
## Rundturm neben einer Steinmauer: von außen, nah an der Schießscharte, oben auf der Plattform. s_rt_*.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.hour = 10.5
	Game.ui_open = true
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x, t.global_position.z).length() < 30.0:
				t.free()
	var c := Vector3i(8, 0, 14)
	c.y = m.anchor_height("round_tower", c)
	m.place_structure("round_tower", c, 0)
	for i in 5:
		m.place_structure("stone_wall", Vector3i(12 + i, m.h_at(12 + i, 15), 15), 0)
	var t0 := Time.get_ticks_msec()
	preload("res://scripts/tower_mesh.gd").walls(6, 1.6)
	print("TEST Netz mit Lücke %d ms, Dreiecke %d" % [Time.get_ticks_msec() - t0, preload("res://scripts/tower_mesh.gd").walls(0, 1.6).surface_get_array_index_len(0) / 3])
	m.player.hud.hide()
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var o: Vector3 = m.structure_center("round_tower", c)
	var n := 0
	for e in [[Vector3(5, 2.0, 9), Vector3(1.5, 3.2, 0), 60.0], [Vector3(-7, 1.7, -4), Vector3(0, 3.6, 0), 60.0], [Vector3(3.2, 2.0, -1.6), Vector3(0, 1.8, 0), 60.0], [Vector3(0, 7.7, 0.9), Vector3(0.6, 6.4, -1.6), 75.0], [Vector3(4, 9, 5), Vector3(0, 6, 0), 50.0]]:
		cam.fov = e[2]
		cam.look_at_from_position(o + e[0], o + e[1])
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_rt_%d.jpg" % n, 0.92)
		n += 1
	print("TEST DONE")
	get_tree().quit()
