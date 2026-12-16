extends Node
## Glattes Gelände: Mauer und Acker am Hang, Graben; Spieler läuft den Hang hinauf. SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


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
	# Hangzelle suchen: weich, Ecken unterschiedlich, frei, in 30-45 m Entfernung
	var found := Vector2i(9999, 0)
	for r in range(30, 60):
		for a in 64:
			var x := roundi(cos(a * TAU / 64.0) * r)
			var z := roundi(sin(a * TAU / 64.0) * r)
			var cn: PackedFloat32Array = main.cell_corners(x, z)
			var ok := cn[0] != cn[2] or cn[1] != cn[3]
			for dz in range(-2, 3):
				for dx in range(-3, 4):
					if main._hard_cell(x + dx, z + dz) or main.water_level(x + dx + 0.5, z + dz + 0.5) > -INF:
						ok = false
			if ok:
				found = Vector2i(x, z)
				break
		if found.x != 9999:
			break
	print("TEST slope cell ", found, " corners ", main.cell_corners(found.x, found.y))
	var p = main.player
	var cam: Camera3D = get_viewport().get_camera_3d()
	var tgt := Vector3(found.x + 0.5, main.ground_y(found.x + 0.5, found.y + 0.5), found.y + 0.5)
	var eye := tgt + Vector3(5, 3.5, 5)
	p.global_position = eye
	p.set_physics_process(false)
	await get_tree().process_frame
	cam.global_position = eye
	cam.look_at(tgt)
	await _shot("slope_0_before", 0.4)
	# Mauer über drei Zellen und ein Acker daneben
	for dx in [-1, 0, 1]:
		main.place_structure("stone_wall" if Game.BLUEPRINTS.has("stone_wall") else Game.BLUEPRINTS.keys()[0], Vector3i(found.x + dx, main.h_at(found.x + dx, found.y), found.y))
	main._make_plot(Vector2i(found.x, found.y + 2))
	await _shot("slope_1_built", 0.5)
	# graben daneben
	print("TEST dig ", main.dig(found.x + 2, found.y - 1), " ", main.dig(found.x + 2, found.y - 1))
	await _shot("slope_2_dug", 0.5)
	var dc := Vector3(found.x + 2.5, main.h_at(found.x + 2, found.y - 1), found.y - 0.5)
	cam.global_position = dc + Vector3(1.5, 5.0, 2.5)
	cam.look_at(dc)
	await _shot("slope_3_hole", 0.3)
	print("TEST hole corners ", main.cell_corners(found.x + 2, found.y - 1), " h=", main.h_at(found.x + 2, found.y - 1))
	for dz in [-1, 0, 1]:
		var row := []
		for dx in [-1, 0, 1]:
			row.append(main.h_at(found.x + 2 + dx, found.y - 1 + dz))
		print("TEST hgrid ", row)
	# Spieler läuft hangaufwärts: vom tiefsten Nachbarn zum höchsten
	p.set_physics_process(true)
	var lo := Vector3(found.x - 6 + 0.5, 0, found.y + 0.5)
	lo.y = main.ground_y(lo.x, lo.z) + 0.2
	p.global_position = lo
	var hi := Vector3(found.x + 6 + 0.5, 0, found.y - 4 + 0.5)
	var start_y: float = p.global_position.y
	for i in 120:
		var d: Vector3 = hi - p.global_position
		d.y = 0
		p.velocity.x = d.normalized().x * 4.0
		p.velocity.z = d.normalized().z * 4.0
		await get_tree().physics_frame
	print("TEST walk from ", lo, " to ", p.global_position, " ground_there=", main.ground_y(p.global_position.x, p.global_position.z))
	print("TEST DONE")
	get_tree().quit()
