extends Node
## Bilder: Boden nah, Schmiede und Lagerfeuer, Essen in der Hand, Symbole mit Zahlen, Klassenauswahl.
var main
var dir := OS.get_environment("SHOT_DIR")


func _shot(n: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(dir + "/z_" + n + ".jpg", 0.9)


func _fps() -> float:
	var t0 := Time.get_ticks_usec()
	for i in 60:
		await get_tree().process_frame
	return 60e6 / (Time.get_ticks_usec() - t0)


func _hold(id: String) -> void:
	Game.add_item(id, 2)
	Game.hotbar[0] = id
	Game.select_slot(0)


func _ready() -> void:
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.5
	var p = main.player
	p.set_physics_process(false)
	for x in range(5, 16):
		main.wear[Vector2i(x, 9)] = 220
		main._wear_pixel(Vector2i(x, 9))
	main.splat_tex.update(main.splat_img)
	for e in [["forge", Vector3i(7, 0, 5)], ["campfire", Vector3i(10, 0, 5)], ["torch", Vector3i(12, 0, 5)]]:
		var c: Vector3i = e[1]
		c.y = main.h_at(c.x, c.z)
		main.place_structure(e[0], c, 0)
	var cam := Camera3D.new()
	add_child(cam)
	p.hud.visible = false
	p.global_position = Vector3(9, main.ground_y(9, 12), 14)
	var look := func(at: Vector3, off: Vector3):
		cam.global_position = at + off
		cam.look_at(at)
	cam.current = true
	for t in get_tree().get_nodes_in_group("trees") + main.find_children("*", "StaticBody3D", true, false):
		if t.get("item") == "wood" and Vector2(t.global_position.x, t.global_position.z).length() < 26.0:
			t.free()
	look.call(Vector3(9.5, main.ground_y(9, 9), 9), Vector3(0.6, 1.5, 2.2))
	await _shot("boden_nah", 1.5)
	var a: float = await _fps()
	main._terrain_material().set_shader_parameter("relief", 0.0)
	await _shot("boden_ohne", 0.3)
	var b: float = await _fps()
	main.apply_quality()
	print("TEST fps mit tiefe=", snappedf(a, 0.1), " ohne=", snappedf(b, 0.1), " grafik=", Game.settings.quality)
	look.call(Vector3(12, main.ground_y(12, 9), 7), Vector3(-4, 2.6, 7))
	await _shot("boden_weit")
	look.call(Vector3(7.5, main.ground_y(7, 5) + 0.9, 5.5), Vector3(0.9, 0.7, 2.6))
	await _shot("schmiede")
	look.call(Vector3(7.5, main.ground_y(7, 5) + 0.9, 5.5), Vector3(2.8, 0.8, 0.3))
	await _shot("schmiede_seite")
	look.call(Vector3(10.5, main.ground_y(10, 5) + 0.3, 5.5), Vector3(0.6, 1.1, 2.2))
	await _shot("feuer")
	cam.current = false
	p.cam.current = true
	p.hud.visible = true
	p.set_physics_process(true)
	p.hp = 40.0
	Game.hunger = 30.0
	Game.thirst = 40.0
	for it in ["bread"]:
		_hold(it)
		await get_tree().create_timer(0.7).timeout
		await _shot("hand_" + it, 0.0)
		p.attack_cd = 0.0
		if it == "heal_potion":
			p._quaff(it)
		else:
			p._eat(it)
		await _shot("mund_" + it, 0.6)
		await get_tree().create_timer(1.0).timeout
	Game.drink_left = 25.0
	await _shot("symbole", 0.1)
	Game.player_class = ""
	p.hud.open_class_select()
	await _shot("klassen", 0.6)
	var cards: Array = p.hud.find_children("*", "Panel", true, false).filter(func(c): return c.has_meta("show"))
	print("TEST karten=", cards.size())
	cards[1].mouse_entered.emit()
	await _shot("klassen_2", 0.7)
	cards[3].mouse_entered.emit()
	await _shot("klassen_4", 0.7)
	p.hud._pick_class("krieger")
	print("TEST krieger hp=", p.hp, " ", Game.player_class)
	print("TEST DONE")
	get_tree().quit()
