extends Node
## Krieger schläft auch mittags nicht und hält das ausgerüstete Schwert in der Hand.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	Game.add_item("iron_sword", 1)
	var w = main.spawn_worker("Kriegerin", {"fight": 7}, true)
	w.set_job("warrior", true)
	w.equip("iron_sword")
	for i in 240:
		await get_tree().physics_frame
	print("TEST warrior noon sleeping=", w.sleeping, " ", w.activity(), " sword=", w.tool_holder.get_node_or_null("Sword") != null)
	p.set_physics_process(false)
	for side in [["front", Vector3(0.2, 1.3, 2.2)], ["side", Vector3(-2.2, 1.3, 0.3)]]:
		var off: Vector3 = w.global_transform.basis * side[1]
		p.cam.global_position = w.global_position + off
		p.cam.look_at(w.global_position + Vector3.UP * 1.0)
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/warrior_sword_%s.png" % side[0])
	print("TEST DONE")
	get_tree().quit()
