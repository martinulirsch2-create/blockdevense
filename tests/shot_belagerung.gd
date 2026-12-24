extends "res://tests/check_raid.gd"
## Belagerung aus Spielersicht: Dorf mit Mauerring, Nacht 8; Blick von der Mauer dorthin, wo die meisten Gegner sind. s_bl_*.jpg

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.pause_menu._unlock_all()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 12.0
	m.player.hp = 1e9
	m.player.global_position = Vector3(4, m.h_at(4, 4) + 1.0, 4)   # am Feuer: die Krieger stehen bei ihm
	m.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x, t.global_position.z).length() < 34.0:
				t.free()
	m.get_node("Camp/Totem").grown(3, true)   # bis dahin hat man es ausgebaut
	var n := 0
	for a in 160:   # Ring bei 27 m, vier Tore
		var p := Vector2.from_angle(a * TAU / 160.0) * 27.0
		var c := Vector3i(floori(p.x), 0, floori(p.y))
		c.y = m.h_at(c.x, c.z)
		if m.can_place("stone_wall", c, Vector3(999, 0, 999)):
			m.place_structure("stone_wall", c, 0)
			n += 1
	var depot := put("ammo_depot", 6, 10)
	var guns := []
	for a in 6:
		var p := Vector2.from_angle(a * TAU / 6.0 + 0.3) * 20.0
		var g := put("ballista", int(p.x), int(p.y))
		guns.append(g)
		put("ammo_box", int(p.x) + 1, int(p.y) + 1)
	depot.inv.add(guns[0].ammo_id(), 900)
	for g in guns:
		var b = g._box()
		if b:
			b.inv.add(g.ammo_id(), 200)
	put("hut", -10, 8)
	put("hut", -12, -4)
	var food := put("food_storage", 12, 2)
	food.inv.add("bread", 60)
	var farm := put("farmhouse", 4, -12)
	farm.set_meta("herd", {"chicken": 10, "feed": 9.0})
	put("watchtower", -4, 14)
	for i in 6:
		m.spawn_worker("G%d" % i, {}, true).set_job("ballista", true)
	for i in 5:
		var k = m.spawn_worker("K%d" % i, {}, true)
		k.set_job("warrior", true)
		k.gear.weapon = "iron_sword"
	await get_tree().create_timer(3.0).timeout
	m.wave = 7
	m.day_count = 8
	m.hour = 0.0
	m._start_wave()
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 900
	m.add_child(cam)
	Engine.time_scale = 2.0
	var t := 0.0
	var pic := 0
	while pic < 12 and t < 150.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		var foes := get_tree().get_nodes_in_group("wave_foes").filter(func(e): return is_instance_valid(e) and e.hp > 0)
		foes.sort_custom(func(a, b): return a.global_position.length_squared() < b.global_position.length_squared())
		if foes.is_empty() or foes[0].global_position.length() > 48.0 or int(t) % 6 != 0:
			continue
		var f: Vector3 = foes[0].global_position
		var d := Vector2(f.x, f.z).normalized()
		var side := d.rotated(0.35)
		var from := Vector3(side.x * 26.5, 0, side.y * 26.5) if pic % 3 < 2 else Vector3(d.x * 15.0, 0, d.y * 15.0)
		from.y = m.ground_y(from.x, from.z) + (4.1 if pic % 3 < 2 else 1.7)
		cam.global_position = from
		cam.look_at(f + Vector3.UP * 1.0)
		cam.current = true
		m.player.hud.visible = false
		m.player.cam.visible = false
		Engine.time_scale = 1.0
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_bl_%02d.jpg" % pic, 0.92)
		print("TEST bild %d nach %d s, %d Gegner, fps %d" % [pic, t, foes.size(), Engine.get_frames_per_second()])
		Engine.time_scale = 2.0
		pic += 1
	Engine.time_scale = 1.0
	print("TEST DONE")
	get_tree().quit()
