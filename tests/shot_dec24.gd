extends Node
## Bilder: Angeln, Schild im Block, Gehweg, Zugbrücke, Lagerfeuer 2x2, Fahnen, Händlerstände, Werkstattfenster. BD_PART=hand|bau|fenster|burg
var main
var p
var cam: Camera3D
var dir := OS.get_environment("SHOT_DIR")


func _shot(n: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(dir + "/z_" + n + ".jpg", 0.9)
	print("TEST bild ", n)


func _look(at: Vector3, off: Vector3) -> void:
	cam.current = true
	cam.global_position = at + off
	cam.global_position.y = maxf(cam.global_position.y, main.ground_y(cam.global_position.x, cam.global_position.z) + 0.5)
	cam.look_at(at)


func _put(id: String, x: int, z: int, rot := 0) -> Node:
	var c := Vector3i(x, main.h_at(x, z), z)
	main.place_structure(id, c, rot)
	return main.structures.get(c)


func _ready() -> void:
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	p = main.player
	main.hour = 11.0
	main.trickle_timer = 1e9
	cam = Camera3D.new()
	cam.fov = 60
	add_child(cam)
	var part := OS.get_environment("BD_PART")
	if part in ["", "hand"]:
		for id in ["fishing_rod", "fine_rod"]:
			Game.add_item(id, 1)
			Game.hotbar[0] = id
			Game.selected = 0
			p._on_hotbar_changed()
			await _shot("angel_" + id, 0.7)
		Game.add_item("sword", 1)
		Game.add_item("shield", 1)
		Game.equip_player("shield")
		Game.hotbar[0] = "sword"
		p._on_hotbar_changed()
		await _shot("schild_ruhe", 0.8)
		Input.action_press("build_remove") if InputMap.has_action("build_remove") else null
		p.blocking = true
		p.set_process(false)
		p.set_physics_process(false)
		p._block_pose(p.hand, true)
		await _shot("schild_block", 0.6)
		_look(p.global_position + Vector3.UP * 1.3, p.global_basis * Vector3(-1.2, 0.6, 0.9))
		await _shot("schild_seite", 0.3)
	if part in ["", "bau"]:
		var c := Vector2i(16, 16)
		for x in 7:
			_put("path", c.x + x, c.y)
			_put("path", c.x + x, c.y + 1)
		await _shot("null", 0.1)
		_look(Vector3(c.x + 3.5, main.ground_y(c.x + 3.5, c.y + 1.0), c.y + 1.0), Vector3(0.6, 1.5, 2.6))
		await _shot("gehweg", 0.4)
		var f = _put("campfire", 12, 10)
		var b = _put("brazier", 15, 10)
		b.inv.add("pitch", 3)
		var t = _put("torch", 10, 12)
		await get_tree().create_timer(0.6).timeout
		_look(f.global_position + Vector3(1, 0.5, 0), Vector3(1.2, 2.4, 4.6))
		await _shot("feuer_an")
		for mi in f.find_children("*", "MeshInstance3D", true, false):
			print("TEST maß ", mi.name, " ", (mi.global_transform * mi.get_aabb()).size)
		print("TEST Seiten ", f.cells.size(), " brennt ", f.is_lit(), b.is_lit(), t.is_lit(), " | ", f.get_prompt(), " | ", b.get_prompt())
		for s in [f, b, t]:
			s.set_out(true)
		await _shot("feuer_aus", 0.6)
		var burn0: float = f.get_meta("burn")
		await get_tree().create_timer(0.5).timeout
		print("TEST aus ", f.is_lit(), b.is_lit(), t.is_lit(), " Holz bleibt ", is_equal_approx(burn0, f.get_meta("burn")), " | ", f.get_prompt(), " | ", b.get_prompt())
		var e: Dictionary = main.save_data()
		print("TEST gespeichert ", e.structures.filter(func(x): return x.id in ["campfire", "brazier"]), e.get("big_fires"))
		var d = _put("drawbridge", 20, 8)
		if d:
			await get_tree().create_timer(0.4).timeout
			_look(d.global_position + Vector3(0, 1.0, 1.5), Vector3(3.4, 1.8, 4.6))
			await _shot("bruecke_unten")
			d.set_meta("up", true)
			await _shot("bruecke_halb", 1.6)
			await _shot("bruecke_oben", 2.4)
		for q in [["resource_stall", 26, 16], ["arms_stall", 30, 16]]:
			_put(q[0], q[1], q[2])
		_look(Vector3(30, main.ground_y(30, 17) + 1.2, 17), Vector3(0, 1.6, 7.0))
		await _shot("staende")
	if part in ["", "fenster"]:
		_put("storage", 10, 4)
		_put("food_storage", 14, 4)
		var st := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5, "fight": 5, "craft": 5}
		var w = main.spawn_worker("Tom", st, true)
		main.spawn_worker("Greta", st, true)
		var m = _put("windmill", 14, 14)
		var saw = _put("sawmill", 22, 14)
		await get_tree().create_timer(0.5).timeout
		w.set_job("bake", true)
		m.inv.add("wheat", 12)
		saw.inv.add("wood", 20)
		Game.add_item("wheat", 30)
		p.hud.open_store(m)
		await _shot("fenster_muehle", 0.4)
		p.hud.open_store(saw)
		await _shot("fenster_saege", 0.4)
		p.hud.close_menus()
		var big = _put("house", 5, 14)
		print("TEST Möbel leer ", big.furn_mood())
		p.hud.open_building(big)
		await _shot("fenster_haus", 0.4)
	if part in ["", "burg"]:
		p.hud.close_menus()
		var fl: Array = main.find_children("Flag", "MeshInstance3D", true, false)
		print("TEST Fahnen ", fl.size())
		if not fl.is_empty():
			var at: Vector3 = fl[0].global_position
			p.set_physics_process(false)
			p.global_position = at + Vector3(0, 2, 12)
			for i in 3:
				_look(at, Vector3(5.0, 0.4, 3.0))
				await _shot("fahne_%d" % i, 1.2 if i == 0 else 0.35)
	print("TEST DONE")
	get_tree().quit()
