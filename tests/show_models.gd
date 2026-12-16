extends Node3D
## Modelle aus MODELS (Komma-getrennt, res://-Pfade) einzeln schräg von vorn rendern -> SHOT_DIR/model_<name>.png
func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	for path in OS.get_environment("MODELS").split(","):
		var m: Node3D = load(path).instantiate()
		add_child(m)
		var ab := AABB()
		var first := true
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = mi.global_transform * mi.mesh.get_aabb()
			ab = b if first else ab.merge(b)
			first = false
		var c := ab.get_center()
		var r := ab.size.length()
		var views := [["a", Vector3(0.9, 0.7, 1.2)], ["b", Vector3(-1.1, 0.6, -0.9)]]
		if OS.get_environment("HEAD") != "":   # Gesicht von vorn (+Z) aus der Nähe
			c = Vector3(c.x, ab.end.y - ab.size.y * 0.09, c.z)
			r = ab.size.y * 0.3
			views = [["head", Vector3(0.15, 0.05, 1.0)]]
		for v in views:
			cam.global_position = c + v[1].normalized() * r * 1.1
			cam.look_at(c)
			await get_tree().create_timer(0.4).timeout
			get_viewport().get_texture().get_image().save_png("%s/model_%s_%s.png" % [OS.get_environment("SHOT_DIR"), path.get_file().get_basename(), v[0]])
		m.queue_free()
		await get_tree().process_frame
	get_tree().quit()
