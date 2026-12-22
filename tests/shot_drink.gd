extends Node
## Trinken, Eimer füllen und ausgießen: oben Ich-Ansicht, darunter wie es Mitspieler sehen (drink.png in SHOT_DIR).
## Dazu: ein durstiger Arbeiter findet einen Bach ohne Brunnen, beugt sich und trinkt.
var pics: Array[Image] = []


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _pic() -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(640, 360)
	pics.append(im)


func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 11.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	var spot: Vector3 = main.ditch_spot(Vector3.ZERO, 100.0)
	print("TEST bach ", spot)
	if spot == Vector3.INF:
		get_tree().quit()
		return
	var wet := Vector3.ZERO
	for q in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		if main._drinkable(Vector2i(floori(spot.x + q.x), floori(spot.z + q.z))):
			wet = q
	p.global_position = spot + Vector3.UP * 0.6
	p.rotation.y = atan2(-wet.x, -wet.z)
	p.cam.rotation.x = -0.35
	Game.add_item("bucket", 1)
	Game.set_hotbar_slot(0, "bucket")
	Game.select_slot(0)
	await _s(1.5)
	var r := Node3D.new()
	r.set_script(preload("res://scripts/remote_player.gd"))
	main.add_child(r)
	r.setup(77)
	var cam := Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	var side := wet.cross(Vector3.UP)
	Game.thirst = 20.0
	var n := 0
	for a in ["drink", "dip", "pour"]:
		p.attack_cd = 0.0
		var ok := true
		match a:
			"drink": ok = p._drink()
			"dip": p._bucket_fill("water_bucket", "splash")
			"pour": p._bucket_done("water_bucket", "Bucket emptied", "splash")
		var last := 0.0
		for t in ([0.4, 0.75, 1.2] if a == "drink" else [0.3, 0.5, 0.85]):
			await _s(t - last)
			await _pic()
			last = t
		await _s(1.0)
		print("TEST ", a, " ", ok, " durst ", roundi(Game.thirst), " eimer ", Game.count("bucket"), " voll ", Game.count("water_bucket"), " fertig ", p.busy == "", " kamera ", snappedf(p.cam.position.y, 0.01), " werkzeug ", p.view.visible)
	# dasselbe bei einem Mitspieler
	p.global_position = spot - wet * 12.0 + Vector3.UP * 3.0
	p.set_physics_process(false)
	cam.current = true
	cam.global_position = spot + side * 3.6 - wet * 0.6 + Vector3.UP * 1.3
	cam.look_at(spot + wet * 0.3 + Vector3.UP * 0.75)
	var held := "bucket"
	var rot := atan2(wet.x, wet.z)
	r.apply(spot, rot, held, 0, 100.0)
	await _s(0.5)
	for a in ["drink", "dip", "pour"]:
		held = "water_bucket" if a == "pour" else "bucket"
		n += 1
		r.apply(spot, rot, held, n, 100.0, a, 1.6 if a == "drink" else 1.1)
		var last := 0.0
		for t in ([0.4, 0.75, 1.2] if a == "drink" else [0.3, 0.52, 0.8]):
			await _s(t - last)
			await _pic()
			last = t
		await _s(0.8)
	r.queue_free()
	# Arbeiter ohne Brunnen
	var w = main.spawn_worker("Durst", {}, true)
	w.global_position = spot - wet * 6.0 + Vector3.UP
	w.global_position.y = main.h_at(floori(w.global_position.x), floori(w.global_position.z)) + 0.5
	w.thirst = 10.0
	w.drink_check = 0.0
	var bowed := false
	for i in 60:
		await _s(0.25)
		main.hour = 11.0
		w.hunger = 100.0
		if w.errand.has("t") and not bowed and w.errand.t > 0.8:
			bowed = true
			cam.global_position = w.global_position + Vector3(sin(w.errand.face + 1.2), 0, cos(w.errand.face + 1.2)) * 2.6 + Vector3.UP * 1.5
			cam.look_at(w.global_position + Vector3.UP * 0.7)
			await _pic()
			await _s(0.55)
			await _pic()
		if w.thirst > 90.0:
			break
	await _s(0.6)
	print("TEST arbeiter durst ", roundi(w.thirst), " gebueckt ", bowed, " danach ", w.pose.act == "", " werkzeug ", w.tool_holder.visible)
	var out := Image.create(640 * 3, 360 * ceili(pics.size() / 3.0), false, pics[0].get_format())
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, 640, 360), Vector2i(i % 3 * 640, i / 3 * 360))
	out.save_png(OS.get_environment("SHOT_DIR") + "/drink.png")
	print("TEST DONE")
	get_tree().quit()
