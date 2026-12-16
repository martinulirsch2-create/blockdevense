extends Node
## Bachmündungen in Seen: von beiden Ufern und von oben. SHOT_DIR, MOUTHS (Anzahl, Standard 3).
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var sc: Dictionary = main.stream_cells
	var mouths := []
	for c: Vector2i in sc:
		for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not sc.has(c + nb) and main._in_lake(c + nb, 0.0):
				if mouths.all(func(m): return Vector2(m[0]).distance_to(Vector2(c)) > 12.0):
					mouths.append([c, nb])
	mouths.sort_custom(func(a, b): return Vector2(a[0]).length() < Vector2(b[0]).length())
	var want := int(OS.get_environment("MOUTHS")) if OS.get_environment("MOUTHS") != "" else 3
	print("TEST muendungen ", mouths.size())
	for i in mini(want, mouths.size()):
		var c: Vector2i = mouths[i][0]
		var nb: Vector2i = mouths[i][1]
		var y: float = sc[c]
		var at := Vector3(c.x + 0.5 + nb.x * 1.0, y, c.y + 0.5 + nb.y * 1.0)
		var fwd := Vector3(nb.x, 0, nb.y)
		var side := fwd.cross(Vector3.UP)
		p.global_position = at + Vector3(0, 3, 0)
		await get_tree().create_timer(1.2).timeout
		var shots := [["l", side * 5.0 - fwd * 2.0 + Vector3(0, 2.2, 0)], ["r", -side * 5.0 - fwd * 2.0 + Vector3(0, 2.2, 0)],
			["lake", fwd * 7.0 + Vector3(0, 2.5, 0)], ["top", Vector3(0.01, 9.0, 0.0)]]
		for s in shots:
			cam.global_position = at + s[1]
			cam.look_at(at, Vector3.UP if s[0] != "top" else Vector3(fwd.x, 0, fwd.z))
			await get_tree().create_timer(0.4).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/mouth%d_%s.png" % [i, s[0]])
		var line := ""
		for k in range(-3, 4):
			var q: Vector2i = c + nb * k
			var row := ""
			for j in range(-3, 4):
				var r: Vector2i = q + Vector2i(nb.y, nb.x) * j
				row += "%3d%s" % [main.h_at(r.x, r.y), "w" if sc.has(r) else ("L" if main._in_lake(r, 0.0) else " ")]
			line += row + " | "
		print("TEST muendung ", i, " ", c, " bach=", y, " hoehen: ", line)
	print("TEST DONE")
	get_tree().quit()
