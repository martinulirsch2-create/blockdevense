extends Node
## Bildschirmfoto vom Baumenü (nicht headless starten).

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for id in ["wood_block", "stone_block", "palisade", "spikes", "torch", "workbench", "sword", "bow", "arrows", "pickaxe"]:
		Game.unlock_blueprint(id)
	Game.add_item("wood", 5)
	Game.add_item("stick", 2)
	var hud: CanvasLayer = main.get_children().filter(func(n): return n is CanvasLayer and n.has_method("toggle_build_menu"))[0]
	hud.build_cat = "Verteidigung"
	hud.toggle_build_menu()
	await get_tree().create_timer(0.5).timeout
	# Maus über die erste Kachel: Info-Text aktualisieren
	var tiles: Array = hud.build_list.find_children("*", "Button", true, false)
	if tiles.size() > 0:
		tiles[0].mouse_entered.emit()
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_PATH"))
	print("SHOT saved tiles=", tiles.size())
	get_tree().quit()
