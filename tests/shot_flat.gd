extends Node
## Planieren: großes Haus auf sanftem Hang, Ablehnung am Steilhang, Raster, Abriss mit Rückbau. SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _hgrid(main, c: Vector2i, r: int) -> Array:
	var out := []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			out.append(main.h_at(c.x + dx, c.y + dz))
	return out


func _find(main, id: String, want_ok: bool, steep: bool) -> Vector3i:
	for r in range(30, 90):
		for a in 48:
			var x := roundi(cos(a * TAU / 48.0) * r)
			var z := roundi(sin(a * TAU / 48.0) * r)
			var cell := Vector3i(x, 0, z)
			cell.y = main.anchor_height(id, cell)
			var fp: Array = main.footprint(id, cell)
			var lo := 999
			var hi := -999
			for c in fp:
				lo = mini(lo, main.h_at(c.x, c.y))
				hi = maxi(hi, main.h_at(c.x, c.y))
			if steep and hi - lo < 3:
				continue
			if not steep and hi - lo != 1:
				continue
			if main.footprint_ok(id, cell) == want_ok:
				return cell
	return Vector3i(9999, 0, 0)


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var hud = main.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var p = main.player
	p.set_physics_process(false)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var id := "big_house"
	var cell := _find(main, id, true, false)
	var steep := _find(main, id, false, true)
	print("TEST gentle ", cell, " steep ", steep, " steep_ok=", main.footprint_ok(id, steep) if steep.x != 9999 else null)
	var c2 := Vector2i(cell.x + 1, cell.z + 1)
	var before := _hgrid(main, c2, 4)
	var tgt := Vector3(cell.x + 1.5, cell.y, cell.z + 1.5)
	var eye := tgt + Vector3(7, 6, 7)
	p.global_position = eye + Vector3(0, 30, 0)
	await get_tree().process_frame
	cam.global_position = eye
	cam.look_at(tgt)
	# Raster wie bei der Bauvorschau
	for i in 10:
		main.set_build_grid(id, cell, true)
		await get_tree().process_frame
	await _shot("flat_0_grid", 0.05)
	print("TEST can_place ", main.can_place(id, cell, Vector3(9999, 0, 9999)))
	main.place_structure(id, cell, 0)
	var s = main.structures.get(cell)
	await _shot("flat_1_built", 0.8)
	print("TEST after_build ", _hgrid(main, c2, 4))
	print("TEST before      ", before)
	main.remove_structure(s)
	await _shot("flat_2_removed", 0.8)
	print("TEST reverted ", _hgrid(main, c2, 4) == before)
	if steep.x != 9999:
		var st := Vector3(steep.x + 1.5, steep.y, steep.z + 1.5)
		cam.global_position = st + Vector3(9, 14, 9)
		cam.look_at(st)
		for i in 10:
			main.set_build_grid(id, steep, main.can_place(id, steep, Vector3(9999, 0, 9999)))
			await get_tree().process_frame
		await _shot("flat_3_steep", 0.05)
	get_tree().quit()
