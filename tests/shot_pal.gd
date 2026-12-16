extends Node
## Palisaden: Plus-Kreuzung, T-Stück, schräges Kreuz.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 11.0
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var o := Vector2i(-9, 9)
	for a in 60:
		var t := Vector2i(roundi(cos(a * 0.37) * (14 + a * 0.3)), roundi(sin(a * 0.37) * (14 + a * 0.3)))
		var ok: bool = not main._hard_cell(t.x, t.y)
		for tc in main.tree_cells:
			if Vector2(tc).distance_to(Vector2(t)) < 11.0:
				ok = false
				break
		if ok:
			o = t
			break
	var y: int = main.h_at(o.x, o.y)
	# Plus: zuerst die Reihen, Mitte zuletzt
	for i in [-2, -1, 1, 2]:
		main.place_structure("palisade", Vector3i(o.x + i, main.h_at(o.x + i, o.y), o.y), 0)
		main.place_structure("palisade", Vector3i(o.x, main.h_at(o.x, o.y + i), o.y + i), 1)
	main.place_structure("palisade", Vector3i(o.x, y, o.y), 0)
	# T-Stück daneben
	var t := o + Vector2i(6, 0)
	for i in [-2, -1, 0, 1, 2]:
		main.place_structure("palisade", Vector3i(t.x + i, main.h_at(t.x + i, t.y), t.y), 0)
	for i in [1, 2]:
		main.place_structure("palisade", Vector3i(t.x, main.h_at(t.x, t.y + i), t.y + i), 1)
	await get_tree().create_timer(0.3).timeout
	cam.global_position = Vector3(o.x + 3.5, y + 6.0, o.y + 7.0)
	cam.look_at(Vector3(o.x + 3.5, y, o.y + 0.5))
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/pal_kreuz.png")
	print("TEST DONE")
	get_tree().quit()
