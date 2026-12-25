extends Node
## Figuren von ganz nah im Tageslicht (Bildkompression der Haut- und Fellbilder), dazu der Bedarf an Grafikspeicher: s_haut_<BD_NAME>.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.hour = 11.0
	m.set_process(false)
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hud.visible = false
	m.player.cam.visible = false
	var cam := Camera3D.new()
	cam.fov = 50
	m.add_child(cam)
	cam.current = true
	await get_tree().create_timer(5.0).timeout
	print("TEST Texturen MB ", int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6), " Netze MB ", int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1e6))
	var out := Image.create(4 * 480, 3 * 480, false, Image.FORMAT_RGB8)
	var i := 0
	for k in ["witch", "wolf", "skeleton", "dwarf", "troll", "cultist", "dark_knight", "chief", "wraith", "spider", "rat", "orc"]:
		var e: Node3D = m._spawn_enemy(k, Vector3(8, m.CAMP_H + 0.2, 8))
		e.set_physics_process(false)
		e.set_process(false)
		e.rotation.y = PI
		var ap: AnimationPlayer = e.anim
		await get_tree().process_frame
		if ap and ap.has_animation("idle"):
			ap.play("idle", 0.0)
			ap.seek(0.0, true)
			ap.speed_scale = 0.0
		var h: float = {"wolf": 0.75, "spider": 0.5, "rat": 0.3, "troll": 2.2, "chief": 1.9, "dwarf": 1.1}.get(k, 1.5)
		var d: float = {"rat": 0.8, "troll": 2.2, "chief": 1.8, "wolf": 1.7, "spider": 1.6}.get(k, 1.3)
		cam.global_position = e.global_position + Vector3(0.35, h + 0.1, -d)
		cam.look_at(e.global_position + Vector3(0, h, 0))
		await get_tree().create_timer(0.7).timeout
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im = im.get_region(Rect2i((im.get_width() - im.get_height()) / 2, 0, im.get_height(), im.get_height()))
		im.resize(480, 480, Image.INTERPOLATE_LANCZOS)
		im.convert(Image.FORMAT_RGB8)
		out.blit_rect(im, Rect2i(0, 0, 480, 480), Vector2i(i % 4, i / 4) * 480)
		e.free()
		i += 1
	out.save_jpg(OS.get_environment("SHOT_DIR") + "/s_haut_%s.jpg" % OS.get_environment("BD_NAME"), 0.95)
	print("TEST DONE")
	get_tree().quit()
