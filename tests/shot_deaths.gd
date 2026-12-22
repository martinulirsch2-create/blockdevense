extends Node
## Zweite Todesart (nach hinten umfallen) für alle Gegner und Tiere: Mitte und Ende des Sturzes. Sammelbild deaths.png.
const AnimUtil := preload("res://scripts/anim_util.gd")


func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var w := Node3D.new()
	add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.6, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	w.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	fl.mesh = pm
	w.add_child(fl)
	var cam := Camera3D.new()
	w.add_child(cam)
	var pics: Array[Image] = []
	var names := []
	for f in OS.get_environment("MODELS").split(","):
		var m: Node3D = load("res://assets/models/%s.glb" % f).instantiate()
		w.add_child(m)
		var ap: AnimationPlayer = AnimUtil.setup(m, "melee")
		if ap == null or not ap.has_animation("dead2"):
			print("TEST ohne dead2: ", f)
			m.free()
			continue
		names.append(f)
		var box := AABB()
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
		var s := maxf(box.size.y, box.size.z)
		cam.position = Vector3(s * 1.5, s * 0.75, -s * 0.35)
		cam.look_at(Vector3(0, s * 0.25, -s * 0.35))
		ap.speed_scale = 1.0
		ap.play("dead2")
		for t in [0.45, 1.0]:
			ap.seek(ap.current_animation_length * t, true)
			ap.pause()
			await get_tree().process_frame
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.resize(320, 180)
			pics.append(im)
		m.free()
	var out := Image.create(320 * 6, 180 * ceili(pics.size() / 6.0), false, pics[0].get_format())
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, 320, 180), Vector2i(i % 6 * 320, i / 6 * 180))
	out.save_png(OS.get_environment("SHOT_DIR") + "/deaths.png")
	print("TEST reihe ", names)
	print("TEST DONE")
	get_tree().quit()
