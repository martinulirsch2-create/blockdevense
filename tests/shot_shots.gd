extends Node
## Alle Geschosse im Flug und beim Einschlag auf einem Bogen: shots_fly.png, shots_hit.png. BD_HOUR = Uhrzeit.
const PROJ := preload("res://scripts/projectile.gd")
const LIST := ["curse", "witch", "volley", "chief", "arcane", "fire", "frost", "poison", "primitive", "lightning", "arrow", "burning", "silver", "bolt", "ballista", "cannon", "catapult", "cobble"]
const W := 420
const H := 280
var main: Node3D
var cam: Camera3D


func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = float(OS.get_environment("BD_HOUR")) if OS.get_environment("BD_HOUR") != "" else 17.0
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var at := Vector3(34, 0, 30)
	at.y = main.ground_y(at.x, at.z) + 1.6
	main.player.global_position = at + Vector3(0, -1.5, 9)
	cam = Camera3D.new()
	cam.fov = 50.0
	main.add_child(cam)
	cam.current = true
	await get_tree().create_timer(1.5).timeout
	var cols := 6
	var rows := ceili(LIST.size() / float(cols))
	var fly := Image.create(W * cols, H * rows, false, Image.FORMAT_RGB8)
	var hit := fly.duplicate()
	for i in LIST.size():
		var p: Node3D = _spawn(LIST[i], at + Vector3(-7, 0, 0), at + Vector3(12, 0, 0))
		var near: float = {"ballista": 2.6, "catapult": 3.0, "cannon": 2.6, "chief": 3.4, "fire": 2.8}.get(LIST[i], 1.9)
		for k in 400:
			await get_tree().physics_frame
			if not is_instance_valid(p):
				break
			cam.global_position = p.global_position + Vector3(-0.35, 0.35, near)
			cam.look_at(p.global_position + Vector3(-0.35, 0, 0))
			if p.global_position.x > at.x:
				break
		if not is_instance_valid(p):
			print("TEST ", LIST[i], " FEHLT")
			continue
		await RenderingServer.frame_post_draw
		_paste(fly, i, cols)
		# Einschlag: Boden 1,6 m vor der Kamera
		p.free()
		var r2: Vector2 = main.caravan_routes[1].rest
		var g := Vector3(r2.x, main.ground_y(r2.x, r2.y), r2.y)
		main.player.global_position = g + Vector3(0, 0.1, 12)
		cam.global_position = g + Vector3(0, 1.7, 3.0)
		cam.look_at(g + Vector3(0, 0.35, 0))
		p = _spawn(LIST[i], g + Vector3(-2.5, 2.2, 0), g)
		for k in 200:
			await get_tree().physics_frame
			if not is_instance_valid(p) or p.is_queued_for_deletion() or p.get("done") == true:
				break
		await get_tree().create_timer(0.1).timeout
		await RenderingServer.frame_post_draw
		_paste(hit, i, cols)
		await get_tree().create_timer(0.3).timeout
	fly.save_png(OS.get_environment("SHOT_DIR") + "/shots_fly.png")
	hit.save_png(OS.get_environment("SHOT_DIR") + "/shots_hit.png")
	# Last: 30 Flüche zugleich
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	cam.global_position = at + Vector3(0, 3, 14)
	cam.look_at(at)
	await get_tree().create_timer(1.2).timeout
	await _time("leer")
	for i in 30:
		_spawn("curse", at + Vector3(-9 + i % 6, 0.5 + i / 6 * 0.6, 0), at + Vector3(20, 3, 0))
	await _time("30_fluesche")
	print("TEST DONE")
	get_tree().quit()


func _time(n: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	var g := 0.0
	var c := 0.0
	var t0 := Time.get_ticks_usec()
	for k in 60:
		await RenderingServer.frame_post_draw
		g += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		c += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	print("TEST zeit ", n, " gpu=%.2f cpu=%.2f bild=%.2f ms" % [g / 60, c / 60, (Time.get_ticks_usec() - t0) / 60000.0])


func _paste(to: Image, i: int, cols: int) -> void:
	var im := get_viewport().get_texture().get_image()
	var s := im.get_size()
	var w := int(s.y * float(W) / H)
	im = im.get_region(Rect2i((s.x - w) / 2, 0, w, s.y))
	im.resize(W, H, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_RGB8)
	to.blit_rect(im, Rect2i(0, 0, W, H), Vector2i(i % cols * W, i / cols * H))


func _spawn(k: String, a: Vector3, b: Vector3) -> Node3D:
	var p := Area3D.new()
	if k == "chief":
		p.set_script(load("res://scripts/fireball.gd"))
		main.add_child(p)
		p.setup(a, b, 15.0, 0.0)
		return p
	if k in ["arcane", "fire", "frost", "poison", "primitive", "lightning"]:
		p.set_script(load("res://scripts/spell.gd"))
		main.add_child(p)
		p.setup(a, (b - a).normalized() * 18.0, k)
		return p
	p.set_script(PROJ)
	p.hit_enemies = not k in ["curse", "witch", "volley"]
	get_tree().current_scene.add_child(p)
	match k:
		"curse": p.setup(a, b, 11.0, 0.0, Color(0.65, 0.15, 1.0))
		"witch": p.setup(a, b, 11.0, 0.0, Color(0.35, 1.0, 0.3))
		"volley": p.setup(a, b, 11.0, 0.0, Color(0.95, 0.35, 1.0))
		"arrow": p.setup(a, b, 30.0, 0.0, Color(0.6, 0.45, 0.25), 0.06, false)
		"burning":
			p.setup(a, b, 30.0, 0.0, Color(0.6, 0.45, 0.25), 0.06, false)
			p.make_burning()
		"silver":
			p.setup(a, b, 30.0, 0.0, Color(0.6, 0.45, 0.25), 0.06, false)
			p.silver = true
		"bolt": p.setup(a, b, 44.0, 0.0, Color(0.3, 0.3, 0.32), 0.06, false)
		"ballista": p.setup(a, b, 46.0, 0.0, Color(0.35, 0.25, 0.15), 0.1, false)
		"cannon":
			p.splash = 0.1
			p.setup(a, b, 55.0, 0.0, Color(0.12, 0.12, 0.13), 0.18, false, true)
		"catapult":
			p.splash = 0.1
			p.setup(a, b, 30.0, 0.0, Color(0.5, 0.48, 0.45), 0.32, false, true)
		"cobble":
			p.source = main.player
			p.setup(a, b, 15.0, 0.0, Color(0.45, 0.44, 0.43), 0.11, false, true)
	return p
