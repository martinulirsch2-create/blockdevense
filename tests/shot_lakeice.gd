extends Node
## Eissee (immer gefroren) in Augenhöhe und von oben: s_li_<n>.jpg
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var p = m.player
	p.set_physics_process(false)
	p.visible = false
	var cam := Camera3D.new()
	cam.fov = 70
	add_child(cam)
	cam.current = true
	m.hour = 10.0
	var ice: Array = m.lakes.filter(func(l): return l.get("frozen", false))
	print("TEST Eisseen ", ice.size())
	var n := 0
	for l in ice.slice(0, 2):
		var c := Vector3(l.center.x, 0, l.center.y)
		c.y = m.water_level(c.x, c.z)
		if c.y < -50.0:
			c.y = l.h
		for k in [[Vector3(l.r * 0.7, 1.8, 0), Vector3(-6, 0, 0)], [Vector3(0, 1.7, 0), Vector3(3, 0, 1)], [Vector3(l.r * 0.8, 8.0, l.r * 0.8), Vector3.ZERO]]:
			cam.look_at_from_position(c + k[0], c + k[1])
			p.global_position = c + k[0]
			await get_tree().create_timer(1.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_li_%d.jpg" % n, 0.92)
			print("TEST fps ", Engine.get_frames_per_second())
			n += 1
	get_tree().quit()
