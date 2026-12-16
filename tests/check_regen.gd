extends Node
## Prüft: Stöcke/Kiesel/Felsen wachsen nach (weit weg von Gebäuden); Laubfleck eines gefällten Baums verblasst.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var tree := get_tree()
	var ps: Array = tree.get_nodes_in_group("pickups")
	main._regen_t = 99.0
	main._regen_tick(0.1)
	print("TEST goal ", main._pick_goal, " rocks ", main._rock_goal)
	for i in 40:
		ps[i].free()
	var rs: Array = tree.get_nodes_in_group("field_rocks")
	for i in 10:
		rs[i].free()
	for i in 10:
		main._regen_t = 99.0
		main._regen_tick(0.1)
	var have := {}
	for p in tree.get_nodes_in_group("pickups"):
		have[p.item_id] = have.get(p.item_id, 0) + 1
	print("TEST nach regen ", have, " rocks ", tree.get_nodes_in_group("field_rocks").size())
	var near := 99.0
	for p in tree.get_nodes_in_group("pickups"):
		for s in tree.get_nodes_in_group("structures"):
			near = minf(near, Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(s.global_position.x, s.global_position.z)) if p.get_index() > 0 else 99.0)
	# Laubfleck
	var t: Node3D = tree.get_nodes_in_group("harvest_wood")[5]
	var c := Vector2i(floori(t.global_position.x), floori(t.global_position.z))
	var r0: float = main.splat_img.get_pixel(c.x + main.HALF, c.y + main.HALF).r
	main.tree_felled(t.global_position)
	for i in 200:
		main._leaf_tick(2.0)
	print("TEST laub ", r0, " -> ", main.splat_img.get_pixel(c.x + main.HALF, c.y + main.HALF).r, " offen ", main._leaf_fade.size())
	print("TEST DONE")
	get_tree().quit()
