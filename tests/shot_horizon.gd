extends Node
## Horizont von einem hohen Punkt aus zu verschiedenen Zeiten (kein harter Streifen unter dem Himmel): s_hor_<n>.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = m.player
	p.set_physics_process(false)
	p.visible = false
	p.cam.visible = false
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = Game.gfx_view()
	print("TEST Sicht ", cam.far)
	add_child(cam)
	cam.current = true
	var n := 0
	for h in [6.6, 11.0, 18.6, 23.0]:
		m.hour = h
		for at: Vector3 in [Vector3(150, 45, 120), Vector3(-200, 12, m.HALF - 30.0)]:
			p.global_position = at
			cam.global_position = at
			cam.look_at(at + Vector3(0.8, -0.1, 1.0))
			await get_tree().create_timer(1.2).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_hor_%d.jpg" % n)
			n += 1
	print("TEST DONE")
	get_tree().quit()
