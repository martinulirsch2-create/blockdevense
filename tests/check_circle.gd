extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var p = main.player
	var ci := -1
	for i in main.landmarks.size():
		if main.landmarks[i].kind == "circle":
			ci = i
			break
	print("TEST circle ", ci)
	for k in main.CIRCLE_POOL[-1] + ["skeleton", "wraith"]:
		var at: Vector3 = p.global_position + Vector3(4, 0.5, 0)
		main._circle_guard(ci, k, at)
		var e = main.get_tree().get_nodes_in_group("circle_foes")[-1]
		await get_tree().create_timer(0.3).timeout
		e.take_damage(9999.0)
		await get_tree().create_timer(3.0).timeout
		print("TEST ", k, " hp=", e.hp if is_instance_valid(e) else -1, " valid=", is_instance_valid(e), " phys=", e.is_physics_processing() if is_instance_valid(e) else false, " anim=", e.anim.current_animation if is_instance_valid(e) and e.anim else "")
	print("TEST DONE")
	get_tree().quit()
