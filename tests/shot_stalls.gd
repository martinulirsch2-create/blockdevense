extends Node
## Die drei Händler im Stand (vorn, von oben, von der Seite: nichts steckt in Tresen oder Regal) und der fremde König am Platz.
const W := 640
const H := 400
var pics: Array[Image] = []
var main: Node3D
var cam: Camera3D


func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	Engine.max_fps = 30
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 11.0
	main.weather_t = 9999.0
	var p: Node3D = main.player
	p.hud.visible = false
	p.set_physics_process(false)
	cam = Camera3D.new()
	main.add_child(cam)
	cam.current = true
	main.place_structure("market_post", main.find_spot("market_post", Vector2(-22, 6)), 0)
	main._market_tick()
	var mc: Vector3 = main.market_center()
	var k := 0
	for id in [] if OS.get_environment("ONLY") == "king" else ["worker_stall", "resource_stall", "arms_stall"]:
		var sp: Vector3i = main.find_spot(id, Vector2(mc.x - 7 + k * 7, mc.z + 3))
		main.place_structure(id, sp, 0)
		main._trader_arrives(main.stall(id), true)
		await _s(0.5)
		var st: Node3D = main.stall(id)
		await _look(st.to_global(Vector3(0.3, 1.65, 1.9)), st.to_global(Vector3(0, 1.3, 0)))
		await _look(st.to_global(Vector3(-0.1, 1.45, 1.0)), st.to_global(Vector3(-0.2, 0.9, 0.2)))
		await _look(st.to_global(Vector3(0.9, 1.4, 2.4)), st.to_global(Vector3(0.1, 0.7, 0.3)))
		await _look(st.to_global(Vector3(1.0, 1.2, -0.25)), st.to_global(Vector3(0, 1.05, -0.28)))
		k += 1
	for i in 0 if OS.get_environment("ONLY") == "goods" else 2:
		var at := Vector3(4 + i * 3, main.top_y(4 + i * 3, 10) + 0.05, 10)
		var e: Node3D = main._spawn_enemy("r%d_king" % i, at)
		e.set_physics_process(false)
		e.rotation.y = 0.0
		await _s(0.8)
		await _look(e.to_global(Vector3(0.7, 1.2, 1.7)), e.to_global(Vector3(0, 0.75, 0)))
		await _look(e.to_global(Vector3(-1.7, 0.9, 0.3)), e.to_global(Vector3(0, 0.75, 0)))
	for ax in 0 if OS.get_environment("ONLY") == "goods" else 2:   # beide Todesarten
		var at := Vector3(4 + ax * 3, main.top_y(4 + ax * 3, 13) + 0.05, 13)
		var e: Node3D = main._spawn_enemy("r%d_king" % ax, at)
		e.set_physics_process(false)
		e.rotation.y = 0.0
		seed([3, 4][ax])
		e._death_fx()
		await _s(0.5)
		await _look(e.to_global(Vector3(-1.6, 1.3, 1.6)), e.to_global(Vector3(0, 0.4, -0.3)))
	var out := Image.create(W * 4, H * ceili(pics.size() / 4.0), false, Image.FORMAT_RGB8)
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, W, H), Vector2i(i % 4 * W, i / 4 * H))
	out.save_png(OS.get_environment("SHOT_DIR") + "/stalls.png")
	print("TEST ENDE")
	get_tree().quit()


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _look(from: Vector3, to: Vector3) -> void:
	cam.global_position = Vector3(from.x, maxf(from.y, main.top_y(from.x, from.z) + 0.6), from.z)
	cam.look_at(to)
	await _s(0.6)
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(W, H, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_RGB8)
	pics.append(im)
