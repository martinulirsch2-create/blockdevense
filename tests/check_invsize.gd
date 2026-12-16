extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var h = main.player.hud
	h.toggle_inventory() if h.has_method("toggle_inventory") else h.inv_panel.show()
	await get_tree().create_timer(0.4).timeout
	print("TEST items ", h.inv_panel.size, " min ", h.inv_panel.get_combined_minimum_size())
	h.inv_tab = "skills"
	h._refresh_inventory()
	await get_tree().create_timer(0.4).timeout
	print("TEST skills ", h.inv_panel.size, " min ", h.inv_panel.get_combined_minimum_size())
	h.inv_tab = "items"
	h._refresh_inventory()
	await get_tree().create_timer(0.4).timeout
	print("TEST items wieder ", h.inv_panel.size, " pos ", h.inv_panel.position)
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/inv.png")
	print("TEST DONE")
	get_tree().quit()
