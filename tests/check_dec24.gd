extends Node
## Bauernhof-Modell mit Feldern ringsum, Werkzeug aus dem Munitionslager, Spieß in drei Stufen, höhere Scharte, Dreieckträger erst mit Plattform (SHOT_DIR).
var main


func _shot(n: String, at: Vector3, from: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = from
	cam.look_at(at)
	cam.make_current()
	main.player.visible = false
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
	cam.queue_free()


func _clear(c: Vector3, r: float) -> void:
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - c.x, t.global_position.z - c.z).length() < r:
				t.free()


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.hour = 11.0
	main.pause_menu._unlock_all()
	main.player.set_physics_process(false)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	# Bauernhof auf möglichst ebenem Grund
	var fc := Vector3i.ZERO
	var best := 1e9
	for x in range(-45, 40, 3):
		for z in range(-45, 40, 3):
			var c := Vector3i(x, 0, z)
			if Vector2(x, z).length() < 20.0:
				continue
			c.y = main.anchor_height("farmhouse", c)
			var bad := 0.0
			for dx in range(-5, 10, 2):
				for dz in range(-5, 9, 2):
					bad += absf(main.h_at(x + dx, z + dz) - c.y) + (5.0 if main.water_level(x + dx, z + dz) > -INF else 0.0)
			if bad < best:
				best = bad
				fc = c
	_clear(Vector3(fc) + Vector3(2.5, 0, 2), 13.0)
	main.place_structure("farmhouse", fc, 0)
	for id in ["storage", "food_storage", "ammo_depot"]:
		main.place_structure(id, main.plot_cell(id), 0)
	await get_tree().process_frame
	var depot = get_tree().get_nodes_in_group("ammo_depots")[0]
	print("TEST depot accepts hoe=", depot.inv.accepts("hoe"), " axe=", depot.inv.accepts("iron_axe"), " wood=", depot.inv.accepts("wood"), " arrow=", depot.inv.accepts("arrow"))
	depot.inv.add("hoe", 1)
	depot.inv.add("wood_axe", 1)
	var fs = get_tree().get_nodes_in_group("food_storages")[0]
	fs.inv.add("seed_wheat", 40)
	var w = main.spawn_worker("Farmer", {"speed": 9, "farm": 9}, true)
	w.set_job("farm", true)
	var lum = main.spawn_worker("Lumberjack", {"speed": 9, "wood": 9}, true)
	lum.set_job("wood", true)
	var t := 0.0
	var tool_t := -1.0
	while t < 110.0 and main.farmland.size() < 8:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if tool_t < 0.0 and w.gear.tool == "hoe" and lum.gear.tool == "wood_axe":
			tool_t = t
	print("TEST tools from depot after ", tool_t, " s  farmer=", w.gear.tool, " lumber=", lum.gear.tool, " | fields=", main.farmland.size(), " after ", t, " s, farmer: ", w.activity(), " ", w.idle_reason())
	var farm = get_tree().get_nodes_in_group("farmhouses")[0]
	print("TEST field gaps=", main.farmland.keys().map(func(c): return main._farm_gap(farm, c)), " planted=", main.planted.size())
	var t0 := Time.get_ticks_usec()
	for i in 60:
		var c: Vector2i = main.next_plot_cell(w.global_position)
		if c.x == 99999:
			break
		main._make_plot(c)
		if i == 0:
			print("TEST plot search us=", Time.get_ticks_usec() - t0)
	print("TEST full: fields=", main.farmland.size(), " farm_full=", main.farm_full(), " reason=", w.idle_reason())
	var mid: Vector3 = farm.global_position
	await _shot("d24_farm", mid + Vector3(0, 0.5, 0), mid + Vector3(7, 9, 13))
	# Spieße
	var sc := Vector3i(fc.x + 2, 0, fc.z + 13)
	_clear(Vector3(sc), 8.0)
	var sp := []
	for i in 3:
		var c := Vector3i(sc.x + i * 2, main.h_at(sc.x + i * 2, sc.z), sc.z)
		main.place_structure("spikes", c, 0)
		sp.append(main.structures[c])
		sp[i].hp = sp[i].max_hp * [1.0, 0.5, 0.2][i]
		sp[i]._shade()
	var a: Vector3 = sp[1].global_position
	await _shot("d24_spikes", a + Vector3(0, 0.4, 0), a + Vector3(-2.2, 1.8, 3.2))
	# Hurde auf zwei Blöcken, daneben ein Dreieckträger
	var hc := Vector3i(sc.x - 8, main.h_at(sc.x - 8, sc.z), sc.z)
	_clear(Vector3(hc), 7.0)
	for k in 3:
		for y in 2:
			main.place_structure("stone_block", hc + Vector3i(k, y, 0), 0)
	main.place_structure("hoarding", hc + Vector3i(0, 2, 0), 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ho = main.structures[hc + Vector3i(0, 2, 0)]
	var open := []
	for y in range(2, 22):
		var q := PhysicsRayQueryParameters3D.create(ho.to_global(Vector3(0, y * 0.1, -0.2)), ho.to_global(Vector3(0, y * 0.1, 1.2)), 1)
		if get_viewport().world_3d.direct_space_state.intersect_ray(q).is_empty():
			open.append(snappedf(y * 0.1, 0.1))
	print("TEST slit open at heights ", open)
	await _shot("d24_hoarding", ho.to_global(Vector3(0, 1.2, 0)), ho.to_global(Vector3(1.3, 1.6, 4.2)))
	await _shot("d24_hoarding_in", ho.to_global(Vector3(0, 1.5, 0.6)), ho.to_global(Vector3(0, 1.62, -1.0)))
	var bc := hc + Vector3i(3, 1, 0)
	var dirs: Array = main.bracket_dirs(bc)
	main.place_structure("bracket", bc, dirs[0])
	var up := bc + Vector3i.UP
	var far := Vector3(0, 50, 0)
	print("TEST bracket bare: layer=", main.structures[bc].collision_layer, " block=", main.can_place("stone_block", up, far), " brazier=", main.can_place("brazier", up, far), " railing=", main.high.block("railing", up, 1, far), " platform=", main.high.block("platform", bc + main.high.DECK, 0, far))
	main.place_structure("platform", bc + main.high.DECK, 0)
	await get_tree().physics_frame
	print("TEST bracket deck: block=", main.can_place("stone_block", up, far), " brazier=", main.can_place("brazier", up, far), " railing=", main.high.block("railing", up, 1, far))
	main.place_structure("brazier", up, 0)
	await _shot("d24_bracket", Vector3(up) + Vector3(0.5, 0, 0.5), Vector3(up) + Vector3(2.5, 1.5, 3.5))
	await get_tree().create_timer(1.5).timeout
	print("TEST after wait deck=", main.structures.has(bc + main.high.DECK), " brazier=", main.structures.has(up))
	# alter Stand: Träger ohne Boden, darauf steht etwas
	var d: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	d.erase("bracket_decks")
	d.structures = d.structures.filter(func(e): return e.id != "platform")
	main.free()
	Game.load_data = d
	Game.load_pending = true
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	print("TEST old save: deck=", main.structures.has(bc + main.high.DECK), " brazier=", main.structures.has(up), " fields=", main.farmland.size(), " farmer area=", get_tree().get_nodes_in_group("workers").map(func(x): return [x.job, x.area, x.gear.tool]))
	print("TEST DONE")
	get_tree().quit()
