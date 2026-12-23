extends Node
## Oasen in der Wüste (Palmen, Seen), Brunnen und die drei Händler im Stand.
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
	var oases: Array = main.lakes.filter(func(l): return main.biome_amount(l.center.x, l.center.y, main.BIOME_DESERT) > 0.5)
	print("TEST Wüstenseen ", oases.map(func(l): return [l.name, l.center, snappedf(l.r, 0.1), l.h]), " Palmen=", main.palm_count, " Kakteen=", main.cacti_count)
	var wet := 0
	for b in get_tree().get_nodes_in_group("palms"):
		if main.water_level(b.global_position.x, b.global_position.z) > b.global_position.y:
			wet += 1
	print("TEST ", "OK   " if oases.size() >= 2 and main.palm_count >= 10 and wet == 0 else "FAIL ", "zwei Oasen mit Palmen, keine im Wasser (", wet, ")")
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
		return
	var p: Node3D = main.player
	p.hud.visible = false
	p.set_physics_process(false)
	cam = Camera3D.new()
	main.add_child(cam)
	cam.current = true
	for l in oases.slice(0, 2):
		var c := Vector3(l.center.x, l.h, l.center.y)
		p.global_position = c + Vector3(l.r + 9, 3, 0)
		await _s(2.5)
		await _look(c + Vector3(l.r + 14, 6, 6), c + Vector3(0, 1.5, 0))
		await _look(c + Vector3(-2, 3.0, l.r + 7), c + Vector3(3, 2.5, -4))
	var last: Dictionary = oases[-1]
	await _look(Vector3(last.center.x + 70, last.h + 14, last.center.y + 20), Vector3(last.center.x, last.h + 3, last.center.y))
	# Dorf: Brunnen, Stände
	p.global_position = Vector3(0, main.top_y(0, 8) + 0.2, 8)
	await _s(1.0)
	var wc: Vector3i = main.find_spot("well", Vector2(14, 14))
	main.place_structure("well", wc, 0)
	var w: Vector3 = main.structure_center("well", wc)
	await _look(w + Vector3(2.6, 2.6, 3.4), w + Vector3(0, 1.2, 0))
	await _look(w + Vector3(-0.6, 1.7, 2.2), w + Vector3(0, 0.8, 0))
	var post: Vector3i = main.find_spot("market_post", Vector2(-22, 6))
	main.place_structure("market_post", post, 0)
	main._market_tick()
	var mc: Vector3 = main.market_center()
	var k := 0
	for id in ["worker_stall", "resource_stall", "arms_stall"]:
		var sp: Vector3i = main.find_spot(id, Vector2(mc.x - 7 + k * 7, mc.z + 3))
		main.place_structure(id, sp, 0)
		main._trader_arrives(main.stall(id), true)
		await _s(0.6)
		var s: Vector3 = main.stall(id).position
		await _look(main.stall(id).to_global(Vector3(0.3, 1.65, 2.0)), main.stall(id).to_global(Vector3(0, 1.35, 0)))
		k += 1
	var out := Image.create(W * 4, H * 3, false, Image.FORMAT_RGB8)
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, W, H), Vector2i(i % 4 * W, i / 4 * H))
	out.save_png(OS.get_environment("SHOT_DIR") + "/oasis.png")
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
