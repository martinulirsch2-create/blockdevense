extends Node
## Menüs auf Deutsch (BD_LANG=en: Englisch): Hauptmenü, Einstellungsreiter, Neues Spiel, Erfolge. SHOT_DIR/menu_*.png
func snap(n: String) -> void:
	await get_tree().create_timer(0.35).timeout
	var im := get_viewport().get_texture().get_image()
	im.resize(960, 540)
	im.save_png(OS.get_environment("SHOT_DIR") + "/menu_%s_%s.png" % [TranslationServer.get_locale(), n])

func _ready() -> void:
	Game.set_language("en" if OS.get_environment("BD_LANG") == "en" else "de", false)
	var m: Control = load("res://menu.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(0.8).timeout
	await snap("0")
	m._open_settings()
	var o: Node = m.settings_panel
	for i in 4:
		if o:
			o._tab(i)
		await snap("s%d" % i)
	m._close_settings()
	m._open_setup(false)
	for i in m.rules_panel.pages.size():
		m.rules_panel.show_tab(i)
		await snap("r%d" % i)
	m._close_setup()
	m._open_records()
	await snap("e")
	print("TEST DONE")
	get_tree().quit()
