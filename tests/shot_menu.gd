extends Node
## Bildschirmfotos: Hauptmenü und Pausenmenü (nicht headless starten).

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var menu: Control = load("res://menu.tscn").instantiate()
	add_child(menu)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/menu.png")
	menu._multiplayer()
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/menu_mp.png")
	menu._multiplayer()
	# Neues Spiel: Schwierigkeit und Spielregeln
	menu._open_setup(false)
	await get_tree().create_timer(0.3).timeout
	var normal_pressed := false
	for b in menu.rules_panel.diff_buttons:
		if b.button_pressed:
			normal_pressed = b.text == "Normal"
	menu.rules_panel.pick(Game.DIFFICULTIES[2][1])   # schwer
	menu.rules_panel.sliders.tempo.value += 1
	menu.rules_panel.sliders.grow.value -= 1
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/menu_setup.png")
	print("TEST setup normal_first=", normal_pressed, " rules=", menu.setup_rules, " name=", Game.difficulty_name(menu.setup_rules), " tempo_text=", menu.rules_panel.values.tempo.text)
	Game.rules = menu.setup_rules.duplicate()
	menu.queue_free()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	# Regeln wirken: Gegnerleben/-schaden, Wellengröße, Tempo; und sie stecken im Spielstand
	var orc = main._spawn_enemy("orc", main.player.global_position + Vector3(30, 2, 0))
	var base_n: int = main._wave_kinds_base(3).size()
	print("TEST rules orc_hp=", orc.hp, " (", orc.STATS.orc.hp, ") dmg=", orc.damage, " (", orc.STATS.orc.damage, ") wave3=", main._wave_kinds(3).size(), " base=", base_n,
		" saved=", main.save_data().rules == Game.rules)
	orc.free()
	Game.rules = Game.default_rules()
	main.pause_menu.open()
	var paused_ok := get_tree().paused
	main.pause_menu._show_slots(true)
	await get_tree().create_timer(0.5).timeout   # Timer laufen auch pausiert
	get_viewport().get_texture().get_image().save_png(dir + "/pause.png")
	main.pause_menu.close()
	print("SHOT paused_ok=", paused_ok, " resumed=", not get_tree().paused)
	get_tree().quit()
