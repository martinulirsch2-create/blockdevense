extends Node
## Ich-Ansicht mit der echten Spielerfigur: jedes Werkzeug in der Hand, Schläge, Bogen gespannt, Blick nach unten.
## Ein Sammelbild fp.png in SHOT_DIR.

var pics: Array[Image] = []
var p: CharacterBody3D


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.hour = 11.0
	p = main.player
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
	for id in ["iron_axe", "iron_pickaxe", "iron_sword", "bow", "crossbow", "hand_axe", "hoe", "shovel", "wand_arcane", "bucket", "fishing_rod", "cobble", "arrow"]:
		Game.add_item(id, 5 if id == "arrow" else 1)
	for id in ["iron_axe", "iron_pickaxe", "iron_sword", "bow", "crossbow", "hand_axe", "hoe", "shovel", "wand_arcane", "bucket", "fishing_rod", "cobble"]:
		await _take(id)
		await _pic()
		var g: Array = p.view_grips()
		var sk: Skeleton3D = p.get_node("Schatten").pose.get_skeleton()
		var miss := 0.0   # Handwurzel bis Griffmitte (5-7 cm sind normal; ob eine Hand im Griff steckt, misst check_hands)
		for n in 2:
			if g[n]:
				var h: Node3D = [p.get_node("Schatten").hand, p.get_node("Schatten").bow_hand][n]
				miss = maxf(miss, h.global_position.distance_to(g[n].global_position))
		print("TEST griff ", id, " ", "OK" if miss < 0.09 else "FEHLER", " %.3f" % miss)
	for id in ["iron_axe", "iron_sword"]:
		await _take(id)
		p.attack_cd = 3.0
		p._swing_view(p.tools[id])
		await get_tree().create_timer(0.6).timeout
		await _pic()
		await get_tree().create_timer(0.7).timeout
		await _pic()
		p._view_tw.kill()
	await _take("bow")
	p.set_process(false)
	p.set_physics_process(false)
	p.draw_t = 1.0
	p.bow.position = Vector3(-0.09, -0.2, -0.47)
	p.bow.rotation = Vector3(-p.BOW_AIM_PITCH, -0.1, -0.4)
	p._show_nocked(1.0)
	await _pic()
	p.draw_t = -1.0
	p._show_nocked(0.0)
	await _take("iron_axe")
	p.cam.rotation.x = -1.25
	await _pic()
	Game.set_hotbar_slot(0, "")
	Game.select_slot(0)
	p._on_hotbar_changed()
	await _pic()
	p.cam.rotation.x = -0.6
	p.punching = true
	p.hand.position = Vector3(0.08, -0.16, -0.62)
	await _pic()
	var w := pics[0].get_width()
	var h := pics[0].get_height()
	var out := Image.create(w * 5, h * 4, false, pics[0].get_format())
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, w, h), Vector2i(i % 5 * w, i / 5 * h))
	out.save_png(OS.get_environment("SHOT_DIR") + "/fp.png")
	print("TEST DONE")
	get_tree().quit()


func _take(id: String) -> void:
	Game.set_hotbar_slot(0, id)
	Game.select_slot(0)
	p._on_hotbar_changed()
	p.cam.rotation.x = -0.1
	await get_tree().create_timer(0.35).timeout


func _pic() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if p.cam.rotation.x < -1.0:
		im.save_png(OS.get_environment("SHOT_DIR") + "/fp_down.png")
	im.resize(480, 270)
	pics.append(im)
