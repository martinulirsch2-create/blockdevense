extends Node
## Kosten des Laub-Verblassens nach vielen gefällten Bäumen.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var cells: Array = main.tree_cells.duplicate()
	print("TEST trees=", cells.size())
	for i in 25:
		main.tree_felled(Vector3(cells[i * 7].x + 0.5, 0, cells[i * 7].y + 0.5))
	for c in main._leaf_fade:
		main._leaf_fade[c] = main.LEAF_DELAY + 10.0
	var t0 := Time.get_ticks_usec()
	main._leaf_t = 2.0
	main._leaf_tick(0.0)
	print("TEST leaf_tick_ms=", (Time.get_ticks_usec() - t0) / 1000.0)
	var t1 := Time.get_ticks_usec()
	main.splat_tex.update(main.splat_img)
	print("TEST splat_update_ms=", (Time.get_ticks_usec() - t1) / 1000.0)
	get_tree().quit()
