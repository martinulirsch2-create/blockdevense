extends Node
## Bildschirmfoto: Werkzeug-Symbole (aus den Blender-Modellen) in der Schnellleiste.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for id in ["axe", "iron_axe", "pickaxe", "iron_pickaxe", "sword", "iron_sword", "bow", "wood", "stone"]:
		Game.add_item(id, 1)
		Game.put_in_hotbar(id)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/icons_hotbar.png")
	print("SHOT hotbar=", Game.hotbar)
	get_tree().quit()
