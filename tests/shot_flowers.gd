extends Node
## Blumen aus der Nähe. SHOT_DIR = Zielordner.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 10.5
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	await get_tree().create_timer(1.5).timeout
	var heads := []
	for c in main.grass_at:
		for g in main.grass_at[c]:
			var mat = g[0].material_override
			if mat is ShaderMaterial and mat.get_shader_parameter("shade") == 0.0:
				var o: Vector3 = g[0].global_transform * g[0].multimesh.get_instance_transform(g[1]).origin
				if o.length() > 20.0 and o.length() < 60.0:
					heads.append(o)
	print("TEST heads ", heads.size())
	for i in 3:
		var o: Vector3 = heads[i * 37 % heads.size()]
		p.global_position = o + Vector3(0, 5, 0)
		await get_tree().create_timer(0.8).timeout
		cam.global_position = o + Vector3(0.3, 0.22, 0.25)
		cam.look_at(o)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/flower%d.png" % i)
		cam.global_position = o + Vector3(2.5, 1.4, 2.0)
		cam.look_at(o)
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/flowerw%d.png" % i)
	print("TEST DONE")
	get_tree().quit()
