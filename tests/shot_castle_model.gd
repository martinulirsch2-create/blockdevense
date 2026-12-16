extends Node3D
## Burg-Modell vermessen: Höhenraster per Strahl (lokal, Grundfläche ~26 m) und Bilder von allen Seiten.
const SIZE := 26.0
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	add_child(sun)
	var img := Image.create(16 * 26, 16, false, Image.FORMAT_RGB8)
	for x in 16 * 26:
		for y in 16:
			img.set_pixel(x, y, Color(0.5, 0.5, 0.52) if (x % 16 == 0 or y % 8 == 0) else Color(0.75, 0.74, 0.7))
	add_child(preload("res://scripts/castle_model.gd").make(SIZE, ImageTexture.create_from_image(img), 26.0, 4.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var half := SIZE / 2.0
	for zi in range(-13, 14):
		var row := ""
		for xi in range(-13, 14):
			var q := PhysicsRayQueryParameters3D.create(Vector3(xi, 40, zi), Vector3(xi, -5, zi))
			var r := space.intersect_ray(q)
			var y: float = r.position.y if r else -1.0
			row += "%3d" % roundi(y * 2.0)
		print("H z=%3d %s" % [zi, row])
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var views := {"front": Vector3(0, 9, 30), "back": Vector3(0, 12, -30), "left": Vector3(-30, 10, 4), "right": Vector3(30, 10, 4), "top": Vector3(0.1, 45, 2), "yard": Vector3(4, 6, 6), "house": Vector3(2, 8, 2), "gate": Vector3(3, 3, 13), "house_back": Vector3(-20, 9, -18)}
	for n in views:
		cam.position = views[n]
		var tgt := {"yard": Vector3(-4, 2, -6), "house": Vector3(-9, 7, -8), "gate": Vector3(0, 2, 4), "house_back": Vector3(-9, 7, -8)}
		cam.look_at(tgt.get(n, Vector3(0, 2, 0)))
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/cm_%s.png" % n)
	print("TEST DONE")
	get_tree().quit()
