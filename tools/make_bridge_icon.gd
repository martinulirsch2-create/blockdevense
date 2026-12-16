extends Node
## Rendert assets/icons/bridge.png (128 px, durchsichtig) aus dem Brückenmodell.
func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var m: Node3D = load("res://assets/models/Brücke_lp.glb").instantiate()
	root.add_child(m)
	var ab := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	m.position = -ab.get_center()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.72, 0.68)
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ab.size.x * 1.05
	root.add_child(cam)
	cam.position = Vector3(ab.size.x * 0.6, ab.size.x * 0.55, ab.size.x * 0.9)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	for i in 6:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://assets/icons/bridge.png")
	print("TEST icon saved ", ab.size)
	get_tree().quit()
