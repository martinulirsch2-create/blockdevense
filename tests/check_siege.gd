extends Node
## Belagerungsturm und Katapult der Orks: anfahren, andocken, über die Mauer, Stapel einreißen (SHOT_DIR).
var main


func _shot(n: String, at: Vector3, from: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = from
	cam.look_at(at)
	cam.make_current()
	await get_tree().create_timer(0.4 * Engine.time_scale).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
	cam.queue_free()


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.hour = 10.0
	main.pause_menu._unlock_all()
	print("TEST waves ", range(8, 24, 3).map(func(n): return [n, main._wave_kinds(n).count("siege_tower"), main._wave_kinds(n).count("siege_catapult")]))
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	# drei Mauern hoch quer zur Angriffsrichtung, Seite mit dem ebensten Boden
	var o := Vector3i.ZERO
	var best := 1e9
	for z in range(14, 26):
		var bad := 0.0
		for x in range(-5, 6):
			for dz in range(-2, 12):
				bad += absf(main.h_at(x, z + dz) - main.h_at(0, z))
		if bad < best:
			best = bad
			o = Vector3i(0, main.h_at(0, z), z)
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if absf(t.global_position.x) < 12.0 and t.global_position.z > 10.0 and t.global_position.z < 60.0:
				t.free()
	for x in range(-5, 6):
		var h: int = main.h_at(x, o.z)
		for k in 3:
			main.place_structure("stone_wall", Vector3i(x, h + k * 2, o.z), 0)
	var w = main.spawn_worker("Guard", {}, true)
	w.set_physics_process(false)
	w.global_position = Vector3(3.5, o.y + 6.95, o.z + 0.5)
	p.global_position = Vector3(0, o.y + 1, 4)
	print("TEST uneven ", best, " wall at ", o)
	Engine.time_scale = 3.0
	var tw = main._spawn_enemy("siege_tower", Vector3(6, main.ground_y(6, o.z + 34) + 0.2, o.z + 34))
	await _shot("sg_tower", tw.global_position + Vector3(0, 4.5, 0), tw.global_position + Vector3(-9, 5.5, -11))
	var t := 0.0
	while t < 120.0 and not tw.engine.docked:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		if int(t) % 15 == 0:
			print("TEST tower ", t, " s at ", tw.global_position, " spot=", tw.engine.spot.get("cell"), " open=", tw.engine.spot.has("open"))
	print("TEST docked=", tw.engine.docked, " after ", t, " s cell=", tw.engine.cell, " land=", tw.engine.land, " top=", tw.engine.top, " reg=", main.enemy_ladders.keys())
	await get_tree().create_timer(6.0).timeout
	await _shot("sg_dock", Vector3(tw.global_position) + Vector3(0, 5, -2), Vector3(tw.global_position) + Vector3(9, 8, 2))
	var foe = main._spawn_enemy("orc", Vector3(-9, main.ground_y(-9, o.z + 14) + 0.3, o.z + 14))
	var crown := false
	var over := 0
	for i in 40:
		await get_tree().create_timer(0.5).timeout
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.kind == "orc":
				crown = crown or e.crown_until > 0.0
		if i == 4:
			await _shot("sg_crown", Vector3(1, o.y + 6, o.z), Vector3(8, o.y + 11, o.z - 8))
	over = get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == "orc" and e.global_position.z < o.z).size()
	print("TEST crown fight=", crown, " worker hp=", w.hp if is_instance_valid(w) else -1, " orcs inside=", over, " foe ", foe.global_position if is_instance_valid(foe) else null, " crew left=", tw.engine.crew_left)
	tw.take_damage(99999.0)
	await _shot("sg_broken", Vector3(tw.global_position) + Vector3(0, 3, 0), Vector3(tw.global_position) + Vector3(9, 6, 8))
	print("TEST tower gone reg=", main.enemy_ladders.size())
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	if is_instance_valid(w):
		w.queue_free()
	var n0: int = get_tree().get_nodes_in_group("structures").size()
	var c = main._spawn_enemy("siege_catapult", Vector3(2, main.ground_y(2, o.z + 44) + 0.2, o.z + 44))
	c.set_level(6)
	t = 0.0
	var shots := 0
	while t < 120.0 and get_tree().get_nodes_in_group("structures").size() > n0 - 3:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if c.act_n > shots:
			shots = c.act_n
			if shots == 1:
				await _shot("sg_cat", c.global_position + Vector3(0, 1, 0), c.global_position + Vector3(5, 3, 4))
			print("TEST shot ", shots, " at ", t, " s, walls hurt=", get_tree().get_nodes_in_group("structures").filter(func(s): return s.hp < s.max_hp).map(func(s): return [s.cells[0] - o, roundi(s.hp)]))
	print("TEST catapult: ", n0 - get_tree().get_nodes_in_group("structures").size(), " walls down after ", t, " s")
	await _shot("sg_fallen", Vector3(o) + Vector3(0, 2, 0), Vector3(o) + Vector3(7, 6, 12))
	print("TEST DONE")
	get_tree().quit()
