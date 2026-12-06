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
	menu.queue_free()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.pause_menu.open()
	var paused_ok := get_tree().paused
	main.pause_menu._show_slots(true)
	await get_tree().create_timer(0.5).timeout   # Timer laufen auch pausiert
	get_viewport().get_texture().get_image().save_png(dir + "/pause.png")
	main.pause_menu.close()
	print("SHOT paused_ok=", paused_ok, " resumed=", not get_tree().paused)
	get_tree().quit()
