extends Node
## Einsturz (Stapel, Balkenbrücke, ohne Halt gebaut) und Figur im Inventar (SHOT_DIR).
var main
var p


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _ids() -> Array:
	return main.structures.values().map(func(s): return s.id)


func _cam(from: Vector3, to: Vector3) -> void:
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	p.cam.rotation = Vector3.ZERO
	p.cam.look_at(to)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	p = main.player
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - 24, t.global_position.z - 8).length() < 14:
				t.free()
	p.set_physics_process(false)
	var h: int = 0
	for x in range(20, 29):
		h = maxi(h, main.h_at(x, 6))
	# 1) Stützen aus Stein, Balken dazwischen, darauf Blöcke, Geschütz und Mauer
	for x in [20, 25]:
		for y in range(main.h_at(x, 6), h + 3):
			main.place_structure("stone_block", Vector3i(x, y, 6), 0)
	var top := h + 2
	var pl: Dictionary = main.beam_plan(Vector3i(20, top, 6), Vector3i(25, top, 6), Vector3.ZERO)
	main.place_structure("beam", pl.cell, pl.rot)
	for x in [21, 22, 23, 24]:
		main.place_structure("wood_block" if x < 23 else "stone_block", Vector3i(x, top + 1, 6), 0)
	main.place_structure("ballista", Vector3i(22, top + 2, 6), 0)
	main.place_structure("stone_wall", Vector3i(24, top + 2, 6), 0)
	_cam(Vector3(23, h + 1.0, 15), Vector3(23, h + 2.2, 6))
	await get_tree().create_timer(1.0).timeout
	await _shot("c0")
	var before: int = _ids().size()
	var base = main.structures[Vector3i(20, top - 1, 6)]
	main.remove_structure(base)
	var t0 := Time.get_ticks_msec()
	for i in 8:
		await get_tree().create_timer(0.25).timeout
		await _shot("c%d" % (i + 1))
	print("TEST chain before=", before, " after=", main.structures.size(), " left=", _ids(), " drops=", get_tree().get_nodes_in_group("drops").size(), " ms=", Time.get_ticks_msec() - t0)
	# 2) halber Halt bleibt stehen: freistehender Turm wird nur vom Boden getragen
	main.place_structure("crossbow_tower", Vector3i(28, main.h_at(28, 6), 6), 0)
	main.place_structure("wood_block", Vector3i(29, main.h_at(29, 6), 6), 0)
	main.remove_structure(main.structures[Vector3i(29, main.h_at(29, 6), 6)])
	await get_tree().create_timer(0.5).timeout
	print("TEST neighbour_stays=", main.structures.has(Vector3i(28, main.h_at(28, 6), 6)))
	# 3) wie der Spieler: Ballista neben einem Block in die Luft setzen
	var hb: int = main.h_at(22, 8)
	for y in 3:
		main.place_structure("wood_block", Vector3i(22, hb + y, 8), 0)
	p.set_physics_process(true)
	Game.add_item("wood", 60)
	Game.add_item("iron", 60)
	Game.add_item("wood_block", 5)
	Game.add_item("copper_bar", 20)
	for id in ["wood_block", "ballista", "palisade"]:
		Game.unlock_blueprint(id)

		Game.held_bp = ""
		Game.hotbar[0] = id
		Game.selected = 0
		Game.hotbar_changed.emit()
		_cam(Vector3(22.5, main.h_at(22, 12) + 0.1, 12.2), Vector3(22.5, hb + 2.5, 9.0))
		for i in 4:
			await get_tree().physics_frame
		await get_tree().process_frame
		var cell: Vector3i = p.ghost_cell
		print("TEST air ", id, " cell=", cell, " ok=", p.ghost_ok, " loose=", p.ghost_loose)
		await _shot("air_" + id)
		var had := Game.count("wood")
		p._place()
		if p.line_active:
			await get_tree().process_frame
			p._place()
		print("TEST   placed=", main.structures.has(cell), " paid=", had - Game.count("wood"))
		await get_tree().create_timer(0.75).timeout
		await _shot("air_" + id + "_fall")
		print("TEST   gone=", not main.structures.has(cell))
	Game.hotbar[0] = ""
	Game.hotbar_changed.emit()
	var us := Time.get_ticks_usec()
	main.Collapse.crumble(main, main.structures[Vector3i(28, main.h_at(28, 6), 6)])
	print("TEST crumble tower ms=", (Time.get_ticks_usec() - us) / 1000.0)
	# 4) vom Gegner zerstört
	main.structures[Vector3i(28, main.h_at(28, 6), 6)].take_damage(99999.0)
	_cam(Vector3(28.5, h + 0.5, 12), Vector3(28.5, h + 1, 6))
	await get_tree().create_timer(0.4).timeout
	await _shot("destroyed")
	# 5) Inventar
	await get_tree().create_timer(1.0).timeout
	p.hud.toggle_inventory()
	p.hud._refresh_inventory()
	await get_tree().create_timer(0.7).timeout
	await _shot("inv_none")
	for set_ in [["iron_helmet", "armor", "iron_legs", "iron_boots", "ring_guard"], ["fur_helmet", "fur_vest", "fur_legs", "fur_boots", "ring_swift"], ["chief_helmet", "copper_armor", "copper_legs", "copper_boots", "ring_king"]]:
		for id in set_:
			Game.add_item(id, 1)
			Game.equip_player(id)
		p.hud._refresh_inventory()
		p.hud.inv_char.model.rotation.y += 0.7
		await get_tree().create_timer(0.5).timeout
		await _shot("inv_" + set_[0])
	# drehen wie mit der Maus
	var fig: Control = p.hud.inv_char.get_child(0).get_child(0)
	var r0: float = p.hud.inv_char.model.rotation.y
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.relative = Vector2(100, 0)
	fig.gui_input.emit(ev)
	print("TEST turned=", p.hud.inv_char.model.rotation.y - r0, " values=", p.hud.inv_char.values.keys().map(func(k): return k + " " + p.hud.inv_char.values[k].text))
	print("TEST DONE")
	get_tree().quit()
