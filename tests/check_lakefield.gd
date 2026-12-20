extends Node
## Felder am See: liegen auf trockenem Boden am echten Ufer (nicht im Wasser). SHOT_DIR für ein Bild.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var l: Dictionary = main.lakes[0]
	var surf: float = l.h - 0.15
	var made := 0
	var wet := 0
	var far := 0
	for i in 12:
		var cell := Vector2i(99999, 0)
		for a in 720:
			var q: Vector2 = Vector2(l.center) + Vector2.from_angle(a * 0.35) * (l.r + (a / 90))
			if cell.x == 99999 and main.can_till(floori(q.x), floori(q.y)):
				cell = Vector2i(q.floor())
		if cell.x == 99999:
			break
		if main.till(Vector3(cell.x + 0.5, main.h_at(cell.x, cell.y), cell.y + 0.5)):
			made += 1
			if main._cell_wet(cell.x, cell.y, surf):
				wet += 1
			var near := false
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					if main._cell_wet(cell.x + dx, cell.y + dz, surf):
						near = true
			if not near:
				far += 1
	print("TEST felder ", made, " im_wasser ", wet, " zu_weit ", far)
	# Spieler-Hacke mitten im See: darf nicht gehen
	var cc: Vector2i = l.center
	print("TEST mitte erlaubt ", main.can_till(cc.x, cc.y))
	if dir != "":
		for n in main.find_children("*", "CanvasLayer", true, false):
			n.visible = false
		var p = main.player
		p.set_physics_process(false)
		p.visible = false
		var cam: Camera3D = get_viewport().get_camera_3d()
		var c := Vector3(l.center.x, l.h, l.center.y)
		cam.global_position = c + Vector3(0, l.r + 8.0, l.r + 10.0)
		cam.look_at(c)
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/lakefield.png")
	print("TEST DONE")
	get_tree().quit()
