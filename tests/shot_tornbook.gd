extends Node
## Zerrissenes Buch: liegt am Feuer, aufheben, blättern, Baupläne lernen, Meldung, lose Seite, weglegen. s_tornbook_*.jpg
var m


func _shot(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_tornbook_%s.jpg" % n)


func _key(k: Key) -> void:
	for d in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = d
		Input.parse_input_event(e)


func ok(c: bool, s: String) -> void:
	print("TEST ", "ok " if c else "FEHLER ", s)


func w(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(2.0)
	m.trickle_timer = 9999.0
	m.hour = 11.0
	m._update_daylight()
	Game.player_class = "bauer"
	Game.set_ui_open(false)
	for c in m.player.hud.get_children():
		if c.name.contains("Class"):
			c.queue_free()
	var p = m.player
	p.set_physics_process(false)
	var prop = m.get_node("Camp/TornBook")
	var at: Vector3 = prop.global_position
	p.global_position = at + Vector3(0.5, 0.3, 1.7)
	p.look_at(Vector3(at.x, p.global_position.y, at.z))
	p.cam.rotation.x = -0.6
	await w(3.0)
	ok(prop.visible and not Game.has_book, "Buch liegt am Feuer: " + prop.get_prompt())
	print("TEST Pergament: ", p.hud.quest.text.replace("\n", " | "))
	await _shot("0_liegt")
	_key(KEY_L)
	await w(0.2)
	ok(not p.hud.book.is_open(), "ohne Buch passiert bei L nichts")
	prop.interact(p)
	await w(0.7)
	await _shot("1_oeffnet")
	await w(1.4)
	ok(not prop.visible and p.hud.book.is_open(), "aufgehoben und aufgeschlagen")
	await _shot("2_titel")
	_key(KEY_RIGHT)
	await w(0.3)
	await _shot("3_blaettert")
	await w(1.4)
	ok(p.hud.book.known() == 0, "ohne Rohstoffe lernt man nichts")
	await _shot("4_leer")
	Game.add_item("stick", 6)
	Game.add_item("pebble", 4)
	await w(1.3)
	ok("axe" in Game.blueprints and not "pickaxe" in Game.blueprints and Game.count("stick") == 6, "mit Stöcken und Kieseln Axt gelernt, nichts verbraucht, Spitzhacke nicht")
	await _shot("4_axt")
	for id in p.hud.book.plans():
		for k in Game.BLUEPRINTS[id].cost:
			Game.add_item(k, 20)
	await w(1.3)
	for i in 4:
		_key(KEY_RIGHT)
		await w(1.1)
		if i == 2:
			await _shot("5_pfeile")
	ok(p.hud.book.known() == p.hud.book.plans().size(), "alle Baupläne gelernt: %d" % p.hud.book.known())
	print("TEST Pergament: ", p.hud.quest.text.replace("\n", " | "))
	_key(KEY_LEFT)
	await w(0.35)
	await _shot("6_zurueck")
	await w(1.0)
	_key(KEY_ENTER)
	await w(0.8)
	ok(not p.hud.book.is_open() and p.hud.book.icon.visible, "weggelegt, Zeichen am Rand")
	Game.npc_progress["Totem"] = [3, false]
	Game.waves_done = 6
	Game.letter("Test", "Hallo", "Jemand")
	await w(1.6)
	ok(Game.lore.size() == 2, "zwei lose Seiten")
	await _shot("7_rand")
	_key(KEY_L)
	await w(2.0)
	await _shot("8_lose")
	ok(p.hud.book.spread == 6, "lose Seite liegt obenauf (%d)" % p.hud.book.spread)
	var d: Dictionary = Game.save_state()
	ok(d.has_book and d.lore.size() == 2, "gespeichert")
	print("TEST DONE")
	get_tree().quit()
