extends Node
## Dungeons (Kultistentempel, Zwergenmine): Eingang und Räume fotografieren, Treppe prüfen, Tür mit Schlüssel öffnen.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 12.0
	main.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	var cam := Camera3D.new()
	cam.far = 900
	main.add_child(cam)
	cam.current = true
	print("TEST dungeons=", main.dungeons.size(), " doors=", main.dungeon_doors.size())
	for d in main.dungeons:
		# Stufen der Treppe höchstens 1 Block
		var worst := 0
		for u in range(-main.DG_RAMP - 2, 2):
			var p1: Vector3 = main._dg_pos(d, u, 0, 0)
			var p2: Vector3 = main._dg_pos(d, u + 1, 0, 0)
			worst = maxi(worst, absi(main.h_at(floori(p1.x), floori(p1.z)) - main.h_at(floori(p2.x), floori(p2.z))))
		print("TEST dungeon ", d.kind, " at ", d.origin, " fwd ", d.fwd, " h=", d.h, " floor=", main.h_at(floori(main._dg_pos(d, 4, 0, 0).x), floori(main._dg_pos(d, 4, 0, 0).z)), " ramp_step_max=", worst)
		var t0 := Time.get_ticks_msec()
		if not d.has("dressed"):
			main.DungeonDeco.dress(main, d)
		print("TEST dress ms=", Time.get_ticks_msec() - t0)
		var ent: Vector3 = main._dg_pos(d, -main.DG_RAMP - 1, 0, d.h)
		cam.global_position = main._dg_pos(d, -main.DG_RAMP - 12, 5, d.h + 6)
		cam.look_at(ent + Vector3.UP * 1.0)
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/dg_%s_entrance.png" % d.kind)
		cam.global_position = main._dg_pos(d, -main.DG_RAMP - 18, 0, d.h + 22)
		cam.look_at(main._dg_pos(d, 15, 0, d.h))
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/dg_%s_above.png" % d.kind)
		var f: float = main._dg_floor(d)
		cam.global_position = main._dg_pos(d, -main.DG_RAMP, 0.5, d.h + 1.2)
		cam.look_at(main._dg_pos(d, 0, 0, f + 2.0))
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/dg_%s_stair.png" % d.kind)
		if d.kind == "dwarf":
			for uu in range(31, 39):
				var q: Vector3 = main._dg_pos(d, uu, 3, 0)
				if uu == 34: print("TEST lava u=", uu, " typ=", main._dg_lava(d, uu, 3), " h=", main.h_at(floori(q.x), floori(q.z)), " ecken=", main.cell_corners(floori(q.x), floori(q.z)))
			cam.global_position = main._dg_pos(d, 2 * (main._dg_rl(d) + 1) + 2.0, 4.0, f + 2.8)
			cam.look_at(main._dg_pos(d, 2 * (main._dg_rl(d) + 1) + 6.0, 0, f - 0.4))
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/dg_lava.png")
			cam.global_position = main._dg_pos(d, 3 * (main._dg_rl(d) + 1) + 7.4, -2.2, f + 2.4)
			cam.look_at(main._dg_pos(d, 3 * (main._dg_rl(d) + 1) + 11.3, 1.0, f + 1.6))
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/dg_throne.png")
		else:
			cam.global_position = main._dg_pos(d, 3 * (main._dg_rl(d) + 1) + 3.2, 1.6, f + 2.0)
			cam.look_at(main._dg_pos(d, 3 * (main._dg_rl(d) + 1) + 7.0, 0, f + 1.3))
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/dg_altar.png")
		for r in main.DG_ROOMS:
			var u0: float = r * (main._dg_rl(d) + 1)
			cam.global_position = main._dg_pos(d, u0 + 0.2, 0, f + 2.6)
			cam.look_at(main._dg_pos(d, u0 + main._dg_rl(d) - 0.5, 0, f + 1.0))
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/dg_%s_room%d.png" % [d.kind, r])
			print("TEST fps ", d.kind, r, " ", Engine.get_frames_per_second())
			cam.global_position = main._dg_pos(d, u0 + main._dg_rl(d) - 1.6, 2.2, f + 2.2)
			cam.look_at(main._dg_pos(d, u0 + 1.0, -main._dg_hw(d), f + 1.2))
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/dg_%s_back%d.png" % [d.kind, r])
	# Tür aufschließen
	var door = main.dungeon_doors[0]
	var player = main.player
	print("TEST door prompt_locked='", door.get_prompt(), "'")
	Game.add_item(door.key_id, 1)
	print("TEST door prompt_key='", door.get_prompt(), "'")
	door.interact(player)
	await get_tree().create_timer(2.6).timeout
	var cs_off := true
	for c in door.get_children():
		if c is CollisionShape3D and not c.disabled:
			cs_off = false
	print("TEST door opened=", door.opened, " collision_off=", cs_off, " key_left=", Game.count(door.key_id))
	var sd: Dictionary = main.save_data()
	print("TEST save dg_doors=", sd.get("dg_doors"))
	var d0: Dictionary = main.dungeons[0]
	cam.global_position = main._dg_pos(d0, 5, 0, main._dg_floor(d0) + 2.2)
	cam.look_at(main._dg_pos(d0, 14, 0, main._dg_floor(d0) + 1.5))
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/dg_door_open.png")
	# Im Dungeon wird es dunkler
	player.global_position = main._dg_pos(d0, 4, 0, main._dg_floor(d0) + 0.1)
	await get_tree().create_timer(1.5).timeout
	print("TEST in_dungeon=", not main.in_dungeon(player.global_position).is_empty(), " cave_dim=", snappedf(main.cave_dim, 0.01))
	print("TEST DONE")
	get_tree().quit()
