extends Node
## Die drei Lagerarten innen, je zwei Blicke: s_cl_<n>.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.hour = 11.0
	m.player.set_physics_process(false)
	m.player.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.visible = false
		e.set_physics_process(false)
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 75
	add_child(cam)
	cam.current = true
	var k := 0
	for d in get_tree().get_nodes_in_group("camp_deco"):
		for v in [[Vector3(0, 2.6, 10.5), Vector3(0, 1.0, 0)], [Vector3(0.6, 1.9, -3.2), Vector3(-3.6, 0.9, 1.4)], [Vector3(-0.6, 1.9, -3.2), Vector3(3.6, 0.9, 1.4)], [Vector3(-1.2, 1.7, 2.6), Vector3(-4.0, 1.0, 1.6)], [Vector3(0.2, 1.7, 2.6), Vector3(3.6, 1.0, 2.2)], [Vector3(-0.4, 1.7, 2.6), Vector3(-2.4, 1.7, 7.0)]]:
			cam.global_position = d.to_global(v[0])
			cam.look_at(d.to_global(v[1]))
			m.player.global_position = d.global_position
			await get_tree().create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_camp_%d.jpg" % k)
			k += 1
		if k >= 18:
			break
	print("TEST DONE ", k, " fps ", Engine.get_frames_per_second())
	get_tree().quit()
