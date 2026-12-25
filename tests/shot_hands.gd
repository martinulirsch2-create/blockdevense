extends Node
## Handgriffe: Faustkeil in der Ich-Ansicht (Ruhe, ausgeholt, Treffer), Mitspieler bei jeder Tätigkeit (ausgeholt / Treffer)
## und ob Holz, Erde und Acker genau beim Aufkommen des Werkzeugs nachgeben. Bilder hands_fp.png und hands.png in SHOT_DIR.

const LIST := [["hand_axe", ""], ["iron_axe", ""], ["iron_pickaxe", ""], ["hoe", "hoe"], ["shovel", "shovel"], ["", "punch"], ["wand_fire", "cast"],
	["cobble", "throw"], ["", "place"], ["", "eat"], ["bucket", "dip"], ["water_bucket", "pour"], ["", "sow"], ["", "pick"],
	["iron_sword", ""], ["iron_sword", ":guard"], ["fishing_rod", ":fish"], ["bow", ":draw"], ["ak47", ":aim"], ["", ":man"], ["bucket", ":"], ["hand_axe", ":"]]
var main: Node3D
var p: CharacterBody3D


func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.hour = 11.0
	p = main.player
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
	for id in ["hand_axe", "iron_axe", "shovel", "hoe"]:
		Game.add_item(id, 1)
	_take("hand_axe")
	p.cam.rotation.x = -0.15
	await get_tree().create_timer(0.4).timeout
	var row: Array[Image] = [await _grab()]
	for t in [0.21, 0.4]:
		p._swing_view(p.tools["hand_axe"], Callable(), "", 1.0)
		p.set_process(false)
		p._view_tw.pause()
		p._view_tw.custom_step(t)
		await get_tree().create_timer(0.1).timeout
		row.append(await _grab())
	p._view_tw.kill()
	p.set_process(true)
	_sheet(row, 3, "hands_fp")
	await _timing()
	await _others()
	print("TEST DONE")
	get_tree().quit()


func _take(id: String) -> void:
	Game.set_hotbar_slot(0, id)
	Game.select_slot(0)
	p._on_hotbar_changed()


## Zeit vom Klick bis zur Wirkung gegen die Zeit, zu der das Werkzeug aufkommt.
func _timing() -> void:
	var tree: Node3D = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if tree == null or t.global_position.distance_to(p.global_position) < tree.global_position.distance_to(p.global_position):
			tree = t
	var tp: Vector3 = tree.global_position
	p.global_position = tp + Vector3(0, 0.3, 1.5)
	p.global_position.y = main.ground_y(p.global_position.x, p.global_position.z)
	p.look_at(Vector3(tp.x, p.global_position.y, tp.z))
	p.cam.rotation.x = -0.15
	_take("iron_axe")
	await get_tree().create_timer(0.5).timeout
	var hp0: float = tree.hits + tree.prog
	p.attack_cd = 0.0
	p._attack()
	var soll: float = p.attack_cd * 0.42
	var at_once: bool = tree.hits + tree.prog != hp0
	var t0 := Time.get_ticks_msec()
	while is_equal_approx(tree.hits + tree.prog, hp0) and Time.get_ticks_msec() - t0 < 1500:
		await get_tree().process_frame
	var ist := (Time.get_ticks_msec() - t0) / 1000.0
	print("TEST Axt: Wirkung nach %.2f s, Aufprall bei %.2f s %s" % [ist, soll, "OK" if not at_once and absf(ist - soll) < 0.06 else "FEHLER"])
	p.global_position = Vector3(20.5, main.ground_y(20.5, 9.5) + 0.2, 9.5)
	p.cam.rotation.x = -0.9
	_take("shovel")
	await get_tree().create_timer(0.6).timeout
	p.attack_cd = 0.0
	p.stamina = 100.0
	var d0 := Game.count("dirt")
	var h0: float = main.h_at(floori(p._soil_point(true).x), floori(p._soil_point(true).z))
	var c := Vector2i(floori(p._soil_point(true).x), floori(p._soil_point(true).z))
	p._attack()
	soll = p.attack_cd * 0.3
	t0 = Time.get_ticks_msec()
	while main.h_at(c.x, c.y) == h0 and Time.get_ticks_msec() - t0 < 2000:
		await get_tree().process_frame
	ist = (Time.get_ticks_msec() - t0) / 1000.0 - get_process_delta_time()   # ohne die Rechenzeit des Grabens selbst
	print("TEST Schaufel: Wirkung nach %.2f s, Aufprall bei %.2f s %s" % [ist, soll, "OK" if absf(ist - soll) < 0.06 else "FEHLER"])


func _others() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 40.0
	var pics: Array[Image] = []
	var rs := []
	for i in LIST.size():
		var r := Node3D.new()
		r.set_script(preload("res://scripts/remote_player.gd"))
		main.add_child(r)
		r.setup(50 + i)
		var x := -6.0 + (i % 6) * 2.6
		var z := 8.0 + (i / 6) * 3.0
		var st := [LIST[i][1].trim_prefix(":"), 0.8] if LIST[i][1].begins_with(":") else ["", 0.0]
		r.apply(Vector3(x, main.h_at(floori(x), floori(z)), z), 0.6, LIST[i][0], 0, 100.0, "", 0.45, st, 0.0)
		r.label.visible = false
		rs.append(r)
	await get_tree().create_timer(0.6).timeout
	cam.current = true
	var only := OS.get_environment("ONLY")   # z. B. "15,18": nur diese, groß
	for i in LIST.size():
		if only != "" and str(i) not in only.split(","):
			continue
		var r: Node3D = rs[i]
		for o in rs:
			o.visible = o == r
		cam.global_position = r.global_position + Vector3(1.6, 1.5, 3.2) * (1.0 if only == "" else 0.6)
		cam.look_at(r.global_position + Vector3(0, 0.95 if only == "" else 1.2, 0))
		var held: bool = LIST[i][1].begins_with(":")
		if not held:
			r._swing(LIST[i][1], 1.0)
			r._tw.pause()
			r._tw.custom_step(0.03 if LIST[i][0] != "iron_sword" else 0.2)
		await get_tree().create_timer(0.2).timeout
		pics.append(await _grab(only == ""))
		if not held:
			r._tw.custom_step(r.SWINGS.get(LIST[i][1], r.SWINGS[""])[3] - 0.04 if LIST[i][0] != "iron_sword" else 0.2)
		await get_tree().create_timer(0.12).timeout
		pics.append(await _grab(only == ""))
	_sheet(pics, 11 if only == "" else 2, "hands")


func _grab(tile := false) -> Image:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if tile:
		im = im.get_region(Rect2i(im.get_width() / 2 - im.get_height() * 2 / 5, 0, im.get_height() * 4 / 5, im.get_height()))
		im.resize(216, 270)
	else:
		im.resize(800, 450)
	return im


func _sheet(pics: Array[Image], cols: int, n: String) -> void:
	var w := pics[0].get_width()
	var h := pics[0].get_height()
	var out := Image.create(w * cols, h * ceili(float(pics.size()) / cols), false, pics[0].get_format())
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, w, h), Vector2i(i % cols * w, i / cols * h))
	out.save_png(OS.get_environment("SHOT_DIR") + "/%s.png" % n)
