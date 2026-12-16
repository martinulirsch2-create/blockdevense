extends Node
## Baum-Hitbox = Stamm: Größe je Art, und ein Strahl auf die Stammmitte trifft, 0,6 m daneben nicht.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	for k in main._tree_norm:
		print("TEST art ", k, " ", main._tree_norm[k].get("trunk_r", -1.0), " ", main._tree_norm[k].get("trunk_c", Vector2.ZERO))
	var n := 0
	var hit_mid := 0
	var hit_side := 0
	var space := main.get_world_3d().direct_space_state
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if n >= 40:
			break
		var cs = t.get_children().filter(func(c): return c is CollisionShape3D)
		if cs.is_empty():
			continue
		n += 1
		var mid: Vector3 = cs[0].global_position + Vector3(0, 0, 0)
		mid.y = t.global_position.y + 1.2
		# Stammmitte aus dem Modell: Mittelpunkt der Box
		var q := PhysicsRayQueryParameters3D.create(mid + Vector3(3, 0, 0), mid - Vector3(3, 0, 0))
		var r := space.intersect_ray(q)
		if r and r.collider == t:
			hit_mid += 1
		q = PhysicsRayQueryParameters3D.create(mid + Vector3(3, 0, 0.6), mid + Vector3(-3, 0, 0.6))
		r = space.intersect_ray(q)
		if r and r.collider == t:
			hit_side += 1
		if n <= 5:
			print("TEST box ", cs[0].shape.size, " off ", cs[0].position)
	print("TEST baeume=", n, " mitte_getroffen=", hit_mid, " 0.6m_daneben=", hit_side)
	print("TEST DONE")
	get_tree().quit()
