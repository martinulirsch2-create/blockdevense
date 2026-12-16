extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var hud = main.player.hud
	hud.toggle_inventory()   # Inventar auf und zu: Hotbar wird neu eingehängt
	await get_tree().process_frame
	hud.close_menus()
	await get_tree().process_frame
	hud.toggle_book()
	await get_tree().create_timer(0.5).timeout
	print("TEST book_above_hotbar=", hud.book_panel.get_index() > hud.hotbar_box.get_index())
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/buch.png")
	print("TEST DONE")
	get_tree().quit()
