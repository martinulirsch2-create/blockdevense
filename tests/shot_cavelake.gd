extends Node
## Höhlensee: Wasser, Fische, Wasserfall (BD_PART = Höhle). Bilder s_la_<n>.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var no := int(OS.get_environment("BD_PART"))
	var bc = m.bigcave
	bc._settle()
	bc._build(no)
	bc.enter(no)
	await get_tree().create_timer(2.5).timeout
	var p = m.player
	p.hp = 1e7
	p.set_physics_process(false)
	p.visible = false
	var cam := Camera3D.new()
	cam.fov = 75
	add_child(cam)
	cam.current = true
	var P: Dictionary = bc.sites[no].pts
	var w: Vector3 = P.X_water
	var sh: Vector3 = P.P_shore
	print("TEST Tiefe ", range(-9, 10, 3).map(func(k): return snappedf(w.y - bc.bed(Vector3(w.x + k, w.y, w.z)), 0.1)), " Ufer ", sh - w)
	var dir := (sh - w) * Vector3(1, 0, 1)
	dir = dir.normalized()
	p.global_position = sh
	var views := [[sh + Vector3.UP * 1.7, w], [w + dir * 7.0 + Vector3.UP * 1.3, w + dir * 2.0 + Vector3.DOWN * 0.4], [w + dir * 5.0 + Vector3.UP * 3.0, w + Vector3.DOWN * 0.4], [w + Vector3.UP * 1.0, w - dir * 9.0 + Vector3.UP * 0.8]]
	for n in views.size():
		if n == 3:
			p.global_position = w
		cam.global_position = views[n][0]
		cam.look_at(views[n][1])
		await get_tree().create_timer(1.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_la_%d.jpg" % n, 0.92)
		print("TEST fps ", Engine.get_frames_per_second())
	get_tree().quit()
