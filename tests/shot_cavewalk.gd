extends Node
## Gang durch die große Höhle in Augenhöhe entlang der Wege (nicht die Räume): Bogen s_cw_<BD_PART>.jpg. BD_PART = Höhle


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var i := int(OS.get_environment("BD_PART"))
	var bc = m.bigcave
	bc._settle()
	bc._build(i)
	bc.enter(i)
	await get_tree().create_timer(1.0).timeout
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hp = 1e7
	var cam := Camera3D.new()
	cam.fov = 78
	add_child(cam)
	cam.current = true
	var sheet := Image.create(640 * 4, 360 * 4, false, Image.FORMAT_RGB8)
	var walks := [["n0", "n2"], ["n2", "nest"], ["r0", "r2"], ["grot0", "grot"], ["f0", "f2"], ["u0", "u1"], ["u2", "crypt"], ["t0", "t2"], ["t3", "boss"],
		["b1", "shore"], ["lk1", "mid"], ["m0", "m2"], ["m3", "mine"], ["d1", "d3"], ["d5", "lake"], ["v0", "v2"]]
	var pts: Dictionary = bc.sites[i].pts
	for n in walks.size():
		var a: Vector3 = pts["P_" + walks[n][0]]
		var b: Vector3 = pts.get("P_" + walks[n][1], a + Vector3.FORWARD)
		m.player.global_position = a
		cam.look_at_from_position(a + Vector3.UP * 1.6, b + Vector3.UP * 1.4)
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		var g := get_viewport().get_texture().get_image()
		g.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		g.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(g, Rect2i(0, 0, 640, 360), Vector2i(n % 4 * 640, n / 4 * 360))
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_cw_%d.jpg" % i, 0.92)
	print("TEST DONE")
	get_tree().quit()
