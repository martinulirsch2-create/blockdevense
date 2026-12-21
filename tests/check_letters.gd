extends Node
## Briefe: Umschlag kommt, B öffnet, Enter legt weg; Bilder der Schritte (SHOT_DIR). Echte Auslöser: Karawane, Kundschafter, Boss-Nacht.
var main


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/letter_" + n + ".png")


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
	await get_tree().process_frame


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	main.player.set_physics_process(false)
	main.player.hp = 1.0e6
	main.hour = 9.0
	Game.has_axe = true
	var L = main.player.hud.letters
	await get_tree().create_timer(1.0).timeout
	Game.letters.clear()
	await _key(KEY_B)
	print("TEST ohne Brief offen=", L.is_open())
	var rv = main.rivals
	rv.camps[0].age = 5.0
	rv.camps[0].army = 5
	rv.camps[0].waves = 2
	rv._war(0)
	print("TEST kundschafter briefe=", Game.letters.map(func(l): return [l.title, l.from]))
	await get_tree().create_timer(1.2).timeout
	await _shot("icon")
	await _key(KEY_B)
	for s in [["fly", 0.25], ["flap", 0.4], ["rise", 0.3], ["grow", 0.3]]:
		await get_tree().create_timer(s[1]).timeout
		await _shot(s[0])
	await get_tree().create_timer(1.0).timeout
	await _shot("read")
	print("TEST offen=", L.is_open(), " icon=", L.icon.visible, " ui_open=", Game.ui_open)
	await _key(KEY_ENTER)
	await get_tree().create_timer(0.6).timeout
	print("TEST weggelegt offen=", L.is_open(), " uebrig=", Game.letters.size())
	# Kundschafter entkommt -> Brief des Königs
	var s = rv._party[0][0]
	s.set_meta("spy", 99.0)
	s.global_position = Vector3(-108, main.ground_y(-108, 0) + 0.3, 0)
	for k in 20:
		if rv.camps[0].scout == 2:
			break
		await get_tree().create_timer(0.3).timeout
	# Karawane und Boss-Nacht
	for d in range(2, 30):
		if main.caravan_comes(d):
			main.day_count = d
			break
	main.wave = 9
	main.hour = 8.5
	await get_tree().create_timer(2.5).timeout
	print("TEST briefe=", Game.letters.map(func(l): return [l.title, l.from]))
	var sv: Dictionary = main.save_data()
	print("TEST gespeichert=", sv.letters.size())
	for k in 6:
		if Game.letters.is_empty():
			break
		await _key(KEY_B)
		await get_tree().create_timer(2.6).timeout
		await _shot("text%d" % k)
		await _key(KEY_ENTER)
		await get_tree().create_timer(0.7).timeout
	print("TEST am Ende offen=", L.is_open(), " icon=", L.icon.visible, " uebrig=", Game.letters.size())
	print("TEST DONE")
	get_tree().quit()
