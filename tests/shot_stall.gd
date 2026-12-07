extends Node
## Bildschirmfoto: Händlerstand von vorn und von der Seite (Händler im Tresen?). SHOT_DIR = Zielordner.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var m := StaticBody3D.new()
	m.set_script(preload("res://scripts/merchant.gd"))
	add_child(m)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.65, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-50, 30, 0)
	add_child(l)
	var cam := Camera3D.new()
	add_child(cam)
	await get_tree().process_frame
	var bodies: Array = []
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		bodies.append(mi)
	for v in [["front", Vector3(0.3, 1.7, 2.6)], ["side", Vector3(2.6, 1.4, -0.1)], ["top", Vector3(0.01, 3.2, 0.3)]]:
		cam.position = v[1]
		cam.look_at(Vector3(0, 0.9, -0.1))
		await get_tree().create_timer(0.3).timeout
		get_viewport().get_texture().get_image().save_png("%s/stall_%s.png" % [dir, v[0]])
	get_tree().quit()
