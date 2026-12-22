extends Node
## Balken (gerade und schräg) mit Blöcken darauf, Bauregeln und Namen vor Wolken (SHOT_DIR).
var main
var p


func _shot(n: String) -> void:
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _col(x: int, z: int, top: int, id := "stone_block") -> void:
	for y in range(main.h_at(x, z), top + 1):
		main.place_structure(id, Vector3i(x, y, z), 0)


## Wie der Spieler: hinsehen, klicken.
func _click(at: Vector3) -> void:
	p.look_at(Vector3(at.x, p.global_position.y, at.z))
	p.cam.rotation.x = 0.0
	p.cam.look_at(at)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("TEST   aim cell=", p.ghost_cell, " end=", p.beam_end, " active=", p.line_active)
	p._place()


func _beams() -> int:
	return get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "beam").size()


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	p = main.player
	var far := Vector3(0, 60, 0)
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - 24, t.global_position.z - 8).length() < 12:
				t.free()
	# Bauregeln
	var h := func(x, z): return main.h_at(x, z)
	for x in [-14, -13, -12, -11, -8]:
		var c := Vector3i(x, 0, -3)
		c.y = main.anchor_height("sawmill", c)
		print("TEST sawmill x=", x, " reaches=", x + 5, " ok=", main.can_place("sawmill", c, far), " ground_ok=", main.footprint_ok("sawmill", c))
	var gx := 20
	var gz := 4
	var top: int = 0
	for x in range(20, 29):
		for z in range(4, 12):
			top = maxi(top, main.h_at(x, z))
	top += 2
	_col(gx, gz, top)
	_col(gx + 6, gz, top)
	_col(gx + 5, gz + 6, top)
	for id in ["wood_block", "ballista", "stone_wall", "torch", "crossbow_tower", "watchtower"]:
		print("TEST ", id, " beside=", main.can_place(id, Vector3i(gx + 1, top, gz), far), " on_top=", main.can_place(id, Vector3i(gx, top + 1, gz), far), " ground=", main.can_place(id, Vector3i(gx + 3, main.h_at(gx + 3, gz + 2), gz + 2), far))
	print("TEST why height: ", main.beam_plan(Vector3i(gx, top, gz), Vector3i(gx + 6, top - 1, gz), far).why, " | none: ", main.beam_plan(Vector3i(gx, top, gz), Vector3i(gx + 4, top, gz), far).why)
	# gerade Balken per Klick wie im Spiel
	Game.add_item("beam", 30)
	Game.unlock_blueprint("beam")
	Game.put_in_hotbar("beam")
	Game.selected = Game.hotbar.find("beam")
	Game.hotbar_changed.emit()
	p.set_physics_process(true)
	p.global_position = Vector3(gx + 2.5, main.h_at(gx + 2, gz + 4) + 0.2, gz + 4.5)
	await get_tree().create_timer(0.6).timeout
	await _click(Vector3(gx + 0.8, top + 0.5, gz + 1.0))
	p.look_at(Vector3(gx + 6, p.global_position.y, gz))
	p.cam.look_at(Vector3(gx + 6.2, top + 0.5, gz + 1.0))
	await _shot("beam_preview")
	await _click(Vector3(gx + 6.2, top + 0.5, gz + 1.0))
	print("TEST straight beams=", _beams(), " left=", Game.count("beam"), " ghost=", p.ghost_id)
	# schräg (krummer Winkel)
	await _click(Vector3(gx + 0.8, top + 0.5, gz + 1.0))
	await _click(Vector3(gx + 5.2, top + 0.5, gz + 6.0))
	print("TEST slanted beams=", _beams(), " left=", Game.count("beam"), " ghost=", p.ghost_id, " hotbar=", Game.hotbar)
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "beam":
			print("TEST beam cells=", s.cells, " yaw=", s.rotation.y, " refund=", s.get_demolish_refund())
	p.global_position = Vector3(gx + 9.0, top + 3.5, gz + 8.0)
	p.set_physics_process(false)
	p.look_at(Vector3(gx + 3, p.global_position.y, gz + 2))
	p.cam.look_at(Vector3(gx + 3, top, gz + 2.5))
	await _shot("beams_bare")
	# Blöcke darauf: auf blanken Balken nicht, mit Boden schon
	print("TEST block_on_bare=", main.can_place("wood_block", Vector3i(gx + 3, top + 1, gz), far))
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "beam":
			preload("res://tests/high_set.gd").floor_on(main, s.cells[0])
	var ok := 0
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "beam":
			for c in s.cells.slice(0, 3):
				if main.can_place("wood_block", c + Vector3i.UP, far):
					ok += 1
					main.place_structure("wood_block", c + Vector3i.UP, 0)
	print("TEST blocks_on_beams=", ok, " ballista_on_beam=", main.can_place("ballista", Vector3i(gx + 4, top + 1, gz), far), " free_next=", main.can_place("wood_block", Vector3i(gx + 4, top + 1, gz - 1), far))
	await _shot("beams_blocks")
	p.global_position = Vector3(gx + 3.0, main.h_at(gx + 3, gz + 8) + 0.2, gz + 8.5)
	p.look_at(Vector3(gx + 3, p.global_position.y, gz))
	p.cam.look_at(Vector3(gx + 3, top + 0.5, gz + 2))
	await _shot("beams_below")
	# auf der Mauerkrone (0,3 höher) und darüber laufen
	for z in [14, 18]:
		main.place_structure("stone_wall", Vector3i(22, main.h_at(22, 14), z), 0)
	var wy: int = main.h_at(22, 14) + 1
	var pl: Dictionary = main.beam_plan(Vector3i(22, wy, 14), Vector3i(22, wy, 18), far)
	print("TEST wall beam why='", pl.why, "'")
	if pl.why == "":
		main.place_structure("beam", pl.cell, pl.rot)
		preload("res://tests/high_set.gd").floor_on(main, pl.cell)
		p.set_physics_process(true)
		p.global_position = Vector3(22.5, wy + 2.5, 16.5)
		await get_tree().create_timer(1.0).timeout
		print("TEST stand_on_beam dy=", snappedf(p.global_position.y - wy - 1.0, 0.01), " (0.3)")
		p.set_physics_process(false)
	# Spielstand
	var d: Dictionary = main.save_data()
	print("TEST saved beams=", d.structures.filter(func(e): return e.id == "beam").map(func(e): return [e.cell, e.rot]))
	var bs = get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "beam")[1]
	var old := [bs.cells.duplicate(), bs.position]
	var rot: int = bs.get_meta("beam")
	main.remove_structure(bs)
	await get_tree().process_frame
	main.place_structure("beam", old[0][0], rot)
	print("TEST rebuilt same=", main.structures[old[0][0]].cells == old[0] and main.structures[old[0][0]].position == old[1])
	# Name vor Wolke
	var boy = main.get_node("Camp/Totem")
	p.global_position = boy.global_position + Vector3(0, -0.9, 3.0)
	p.look_at(Vector3(boy.global_position.x, p.global_position.y, boy.global_position.z))
	p.cam.look_at(boy.label.global_position)
	var cd: Vector3 = -p.cam.global_basis.z
	for i in 12:
		main.clouds[i].position = p.cam.global_position + cd * (50.0 + i * 3.0) + Vector3(-24 + i * 4, -5, 0)
	await _shot("name_cloud")
	print("TEST DONE")
	get_tree().quit()
