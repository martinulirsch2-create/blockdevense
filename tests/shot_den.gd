extends Node
## Höhleneingänge von außen: Tierbau und große Höhle, Mittag und Nacht: Bogen s_den.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.bigcave._settle()
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hp = 1e7
	var cam := Camera3D.new()
	cam.fov = 65
	add_child(cam)
	cam.current = true
	var sheet := Image.create(853 * 3, 480 * 2, false, Image.FORMAT_RGB8)
	var spots := []
	for s in m.bigcave.sites:
		spots.append([s.at, s.rot])
	if m.wildlife.dens.is_empty():
		var at: Vector3 = m.road.find_place(Vector3.ZERO, 60.0, 140.0, Vector3(9, 2, 9))
		m.wildlife.add_den([at, 0.7])
	if true:
		spots.append([m.wildlife.dens[0][0], m.wildlife.dens[0][1]])
	var n := 0
	var land := OS.get_environment("BD_PART")   # 1 / 2 = Fels wie im Schneeland / in der Wüste zeigen
	if land != "":
		for x in m.find_children("*", "MeshInstance3D", true, false):
			if x.mesh == m.wildlife._mesh:
				x.material_override = preload("res://scripts/den_look.gd").rock(int(land))
	for h in [12.0, 23.5] if land == "" else [12.0]:
		for s in spots.slice(0, 3):
			m.hour = h
			var b := Basis(Vector3.UP, s[1])
			var eye: Vector3 = s[0] + b * Vector3(2.5, 2.2, 9.0)
			m.player.global_position = eye + Vector3.UP * 0.5
			cam.look_at_from_position(eye, s[0] + Vector3.UP * 1.6)
			await get_tree().create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			var g := get_viewport().get_texture().get_image()
			g.resize(853, 480, Image.INTERPOLATE_LANCZOS)
			g.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(g, Rect2i(0, 0, 853, 480), Vector2i(n % 3 * 853, n / 3 * 480))
			n += 1
	sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_den.jpg", 0.92)
	print("TEST DONE ", spots.size())
	get_tree().quit()
