extends Node
## Inventarfenster passt um die Hotbar (Bild), Hotbar unten 5 % kleiner.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var hud = main.player.hud
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/inv_closed.png")
	hud.toggle_inventory()
	await get_tree().create_timer(0.5).timeout
	print("TEST panel=", hud.inv_panel.get_global_rect(), " hotbar=", hud.hotbar_box.get_global_rect())
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/inv_open.png")
	print("TEST DONE")
	get_tree().quit()
