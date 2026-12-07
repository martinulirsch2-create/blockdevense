extends Node
## Schräg gezogene Reihen: Palisade (mit Ecke an gerader Reihe), Steinmauer und Wehrmauer als Treppe.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 11.0
	var pl = main.player
	pl.set_physics_process(false)
	var base := Vector3i(floori(pl.global_position.x) + 4, 0, floori(pl.global_position.z) - 14)
	var rows := [["palisade", Vector3i(0, 0, 0), Vector3i(6, 0, 6)], ["palisade", Vector3i(0, 0, 0), Vector3i(-5, 0, 0)],
		["stone_wall", Vector3i(-8, 0, 3), Vector3i(-3, 0, 8)], ["rampart", Vector3i(2, 0, -2), Vector3i(7, 0, -7)]]
	for r in rows:
		var a: Vector3i = base + r[1]
		a.y = int(main.h_at(a.x, a.z))
		pl.ghost_id = r[0]
		pl.line_start = a
		pl.ghost_cell = base + r[2]
		var cells: Array = pl._line_cells()
		var rot: int = pl._line_rot()
		if r[1] == Vector3i.ZERO and r[2].x < 0:
			cells = cells.slice(1)   # gerade Reihe stößt an die schräge
		for c in cells:
			if main.structures.has(c):
				continue
			main.place_structure(r[0], c, rot)
		print("TEST row ", r[0], " cells ", cells.size(), " rot ", rot)
	pl.ghost_id = ""
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var c0 := Vector3(base) + Vector3(0, main.h_at(base.x, base.z), 0)
	cam.global_position = c0 + Vector3(-2, 11, 12)
	cam.look_at(c0 + Vector3(0, 0, 0))
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/diag_top.png")
	cam.global_position = c0 + Vector3(7, 2.5, 1)
	cam.look_at(c0 + Vector3(2, 1, 2))
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/diag_close.png")
	var rots := {}
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "palisade":
			var r: int = s.get_meta("axis", 0) + (2 if s.get_meta("axis", 0) >= 2 else 0) + (2 if s.get_meta("inner", 1) < 0 else 0)
			rots[r] = rots.get(r, 0) + 1
	print("TEST palisade rots ", rots)
	print("TEST DONE")
	get_tree().quit()
