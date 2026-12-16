extends Node
## Hauptmenü-Knöpfe, Minimap-Rahmen, Eimer ausschütten (Rechtsklick), "Alles bekommen", Mauszeiger am Spielende.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _ready() -> void:
	var menu: Control = load("res://menu.tscn").instantiate()
	add_child(menu)
	await get_tree().create_timer(1.5).timeout
	_shot("menu")
	menu.queue_free()
	await get_tree().process_frame
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var p = main.player
	_shot("minimap")
	# Eimer
	Game.add_item("water_bucket", 1)
	Game.put_in_hotbar("water_bucket")
	Game.select_slot(Game.hotbar.find("water_bucket"))
	await get_tree().process_frame
	var ev := InputEventAction.new()
	ev.action = "demolish"
	ev.pressed = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	p._unhandled_input(ev)
	print("TEST bucket water=", Game.count("water_bucket"), " empty=", Game.count("bucket"))
	# Alles bekommen
	preload("res://scripts/pause_menu.gd").cheat_items()
	print("TEST cheat silver_ore=", Game.count("silver_ore"), " silver_bar=", Game.count("silver_bar"), " wands=", Game.count("wand_fire"), " slots=", Game.used_slots())
	# Spielende
	main._show_end("Testling", main.end_stats())
	await get_tree().create_timer(1.0).timeout
	print("TEST end mouse_visible=", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	_shot("ende")
	print("TEST DONE")
	get_tree().quit()
