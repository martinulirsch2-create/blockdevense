extends Node
## Birken im Spiel: aus mittlerer Entfernung und von nah (Laubkarten). SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var birch: Mesh = main._new_tree_model(1)
	var found := []
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		for c in t.get_children():
			if c is MeshInstance3D and c.mesh == birch:
				found.append(t)
	found.sort_custom(func(a, b): return a.global_position.length() < b.global_position.length())
	print("TEST birken ", found.size())
	for i in mini(2, found.size()):
		var tp: Vector3 = found[i * 3].global_position if found.size() > i * 3 else found[i].global_position
		p.global_position = tp + Vector3(0, 2, 10)
		await get_tree().create_timer(1.0).timeout
		cam.global_position = tp + Vector3(9.0, 3.0, 11.0)
		cam.look_at(tp + Vector3(0, 4.5, 0))
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/birch_far%d.png" % i)
		cam.global_position = tp + Vector3(2.2, 2.0, 2.8)
		cam.look_at(tp + Vector3(0, 5.5, 0))
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/birch_near%d.png" % i)
	print("TEST DONE")
	get_tree().quit()
