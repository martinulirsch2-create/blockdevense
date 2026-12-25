extends Node
## Volles Dorf mit allen Bauwerken und Berufen, Rundgang auf Augenhöhe: s_dg_<BD_PART><n>.jpg. BD_PART 0 = Mittag, 1 = Abend, 2 = Nacht, 3 = Winter
var m: Node3D


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	var part := int(OS.get_environment("BD_PART"))
	m.hour = [11.0, 20.0, 22.5, 11.0][part]
	if part == 3:
		m.day_count = 14
	Game.give_axe()
	m.player.hp = 1.0e6
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hud.visible = false
	m.player.cam.visible = false
	var r := 8.0
	var a := 0.0
	var spots := []
	for id in Game.BLUEPRINTS:
		if Game.BLUEPRINTS[id].has("item") or id in ["rope_bridge", "wood_block", "dirt_block"]:
			continue
		for tries in 120:
			a += 0.37
			r = 8.0 + fmod(r - 8.0 + 0.13, 30.0)
			var c := Vector3i(roundi(cos(a) * r), 0, roundi(sin(a) * r))
			c.y = m.h_at(c.x, c.z)
			if m.can_place(id, c, Vector3(999, 0, 999)):
				m.place_structure(id, c, 0)
				spots.append([id, c])
				break
	for j in load("res://scripts/worker.gd").JOBS:
		var w = m.spawn_worker("W" + j, {}, true)
		w.global_position = Vector3(randf_range(-5, 5), m.CAMP_H + 1.0, randf_range(-5, 5))
		w.set_job(j, true)
	print("TEST gebaut ", spots.size())
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	await get_tree().create_timer(14.0).timeout
	for i in 8:
		var d := Vector2.from_angle(i * TAU / 8.0)
		var from := d * (6.0 if i % 2 == 0 else 36.0)
		var to := d * (20.0 if i % 2 == 0 else 10.0)
		cam.global_position = Vector3(from.x, m.ground_y(from.x, from.y) + (1.75 if i % 2 == 0 else 5.0), from.y)
		cam.look_at(Vector3(to.x, m.ground_y(to.x, to.y) + 1.2, to.y))
		await get_tree().create_timer(1.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_dg_%d%d.jpg" % [part, i], 0.92)
		print("TEST bild ", i, " fps ", Engine.get_frames_per_second())
	get_tree().quit()
