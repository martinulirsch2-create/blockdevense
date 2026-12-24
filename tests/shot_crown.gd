extends Node
## Krone des Häuptlings und Bannermast der Königsburg: s_crown_<n>.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	m.hour = 11.0
	var k: Node3D
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.kind == "king":
			k = e
	k.set_physics_process(false)
	m.player.global_position = k.global_position + Vector3(0, 30, 0)
	k.global_position = m.player.global_position + Vector3(3, 0, 0)
	var cam := Camera3D.new()
	cam.fov = 45
	cam.far = 900
	add_child(cam)
	cam.current = true
	var n := 0
	var at: Vector3 = (k.find_children("*", "BoneAttachment3D", true, false).filter(func(b): return b.bone_name == "head" and b.get_child_count() > 0)[0].get_child(0) as Node3D).global_position
	print("TEST Kopf ", at - k.global_position)
	for d: Vector3 in [Vector3(0.6, 0.5, 2.6), Vector3(-1.6, 1.4, 1.8), Vector3(1.2, -1.0, 6.5)]:
		cam.global_position = at + d
		cam.look_at(at)
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_crown_%d.jpg" % n)
		n += 1
	cam.global_position = Vector3(177, 27, 152) + Vector3(6, 0, 6)
	cam.look_at(Vector3(177, 26, 152))
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_crown_3.jpg")
	print("TEST DONE")
	get_tree().quit()
