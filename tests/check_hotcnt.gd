extends Node
## Hotbar zeigt die Anzahl (Brot) und Brotkorb beim Auffüllen.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var hud = main.player.hud
	Game.add_item("bread", 7)
	Game.hotbar[2] = "bread"
	Game.hunger = 97.0
	Game.inventory_changed.emit()
	await get_tree().create_timer(0.5).timeout
	var cnt: Label = hud.hotbar_slots[2].get_child(0).get_node("Count")
	print("TEST count text='", cnt.text, "' rect=", cnt.get_global_rect(), " slot=", hud.hotbar_slots[2].get_global_rect(), " vis=", cnt.is_visible_in_tree())
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/hotcnt.png")
	print("TEST DONE")
	get_tree().quit()
