extends Node
## Alle Bauwerke nebeneinander (Bild je 24 Stück): s_all_<n>.jpg
const COLS := 6
const ROWS := 4


func _ready() -> void:
	var W: Node3D = load("res://scripts/world.gd").new()
	var ids: Array = Game.BLUEPRINTS.keys().filter(func(id): return not Game.BLUEPRINTS[id].has("item") and not Game.BLUEPRINTS[id].get("hidden", false) and (OS.get_environment("ONLY") == "" or id in OS.get_environment("ONLY").split(",")))
	print("TEST Bauwerke ", ids.size(), " ", ids)
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 270)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.52, 0.45)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.85, 1)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.light_energy = 1.5
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35
	vp.add_child(cam)
	for n in ceili(ids.size() / float(COLS * ROWS)):
		var sheet := Image.create(320 * COLS, 270 * ROWS, false, Image.FORMAT_RGB8)
		for i in COLS * ROWS:
			var k := n * COLS * ROWS + i
			if k >= ids.size():
				break
			var v: Node3D = W.make_visual(ids[k])
			if v == null:
				continue
			W.merge_parts(v)
			vp.add_child(v)
			var ab := AABB()
			for mi in v.find_children("*", "VisualInstance3D", true, false):
				if mi is MeshInstance3D and mi.is_visible_in_tree():
					var b: AABB = mi.global_transform * mi.get_aabb()
					ab = b if ab.size == Vector3.ZERO else ab.merge(b)
			var r := maxf(ab.size.length() * 0.5, 0.3)
			var c := ab.get_center()
			cam.position = c + Vector3(0.75, 0.55, 1.0).normalized() * r * 3.5
			cam.look_at(c)
			for q in 3:
				await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(0, 0, 320, 270), Vector2i(i % COLS * 320, i / COLS * 270))
			v.free()
		sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_all_%d.jpg" % n)
		print("TEST Bild ", n, " ", ids.slice(n * COLS * ROWS, (n + 1) * COLS * ROWS))
	W.free()
	get_tree().quit()
