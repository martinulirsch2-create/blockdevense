extends Node
## Rundbilder der Berufe fürs Dorffenster: SHOT_DIR/face_<Figur>.png (nach assets/ui/faces kopieren).
const AnimUtil := preload("res://scripts/anim_util.gd")


func _ready() -> void:
	var names := {"worker_idle": 1}
	for k in preload("res://scripts/worker.gd").JOB_MODELS.values():
		names[k] = 1
	for a in ["chicken", "sheep"]:   # Bauernhof: ganzes Tier
		names[a] = 1
	for n in names:
		if not ResourceLoader.exists("res://assets/models/%s.glb" % n):
			continue
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.size = Vector2i(160, 160)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var we := WorldEnvironment.new()
		we.environment = Environment.new()
		we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		we.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
		we.environment.ambient_light_energy = 0.55
		vp.add_child(we)
		for q in [[Vector3(-28, 40, 0), 1.5, Color(1, 0.93, 0.8)], [Vector3(-15, -140, 0), 0.8, Color(0.8, 0.88, 1.0)]]:
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = q[0]
			sun.light_energy = q[1]
			sun.light_color = q[2]
			vp.add_child(sun)
		var fig: Node3D = load("res://assets/models/%s.glb" % n).instantiate()
		vp.add_child(fig)
		if n in ["chicken", "sheep"]:
			var box := AABB()
			for mi in fig.find_children("*", "MeshInstance3D", true, false):
				box = box.merge(mi.global_transform * mi.get_aabb())
			var c := Camera3D.new()
			c.fov = 24.0
			vp.add_child(c)
			vp.size = Vector2i(320, 240)
			c.look_at_from_position(box.get_center() + Vector3(0.75, 0.25, 0.75).normalized() * box.size.length() * 2.1, box.get_center())
			await get_tree().create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/face_%s.png" % n)
			print("TEST Tier ", n, " ", box.size)
			vp.queue_free()
			continue
		AnimUtil.setup(fig, "worker")
		var sk: Skeleton3D = fig.find_children("*", "Skeleton3D", true, false)[0]
		var cam := Camera3D.new()
		cam.fov = 24.0
		vp.add_child(cam)
		await get_tree().create_timer(0.4).timeout
		var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin + Vector3(0, 0.07, 0)
		cam.look_at_from_position(head + Vector3(0.35, 0.06, 1.25), head)
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/face_%s.png" % n)
		print("TEST Gesicht ", n)
		vp.queue_free()
	print("TEST DONE")
	get_tree().quit()
