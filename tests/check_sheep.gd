extends Node
## Schaf: schaut der Kopf in Laufrichtung? Draufsicht-Bild beim Gehen. SHOT_DIR = Zielordner.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var A := preload("res://scripts/animal.gd")
	var s := CharacterBody3D.new()
	s.set_script(A)
	s.setup("sheep")
	s.set_physics_process(false)
	s.set_process(false)
	add_child(s)
	s.rotation.y = 0.0   # Laufrichtung +Z
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.2
	cam.position = Vector3(0, 5, 0)
	add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.FORWARD)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-60, 30, 0)
	add_child(l)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.65, 0.85)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var sk: Skeleton3D = s.body.find_children("*", "Skeleton3D", true, false)[0]
	for a in ["idle", "walk"]:
		s.anim.play(a)
		for i in 4:
			s.anim.seek(s.anim.current_animation_length * i / 4.0, true)
			await get_tree().process_frame
			await get_tree().process_frame
			var bones := []
			for b in ["head", "neck", "hips", "spine", "tail"]:
				var bi := sk.find_bone(b)
				if bi != -1:
					var gp: Vector3 = sk.global_transform * sk.get_bone_global_pose(bi).origin
					bones.append("%s(%.2f,%.2f,%.2f)" % [b, gp.x, gp.y, gp.z])
			print("TEST sheep %s %d %s" % [a, i, " ".join(bones)])
			get_viewport().get_texture().get_image().save_png("%s/sheep_top_%s_%d.png" % [dir, a, i])
	var names := []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
	print("TEST bones ", names)
	get_tree().quit()
