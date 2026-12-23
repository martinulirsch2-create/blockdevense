extends Node
## Neue Texte auf Deutsch: gibt Original und Übersetzung aus. Dazu ein Bild des Hausfensters und des Möbel-Reiters.
func _ready() -> void:
	var L = load("res://scripts/lang.gd").new()
	for t in ["House (0/2): empty", "House (1/2): occupied – Tom (at the window)\n[E] Furnish and upgrade", "Residents: Tom, Ida", "Residents: none", "Furniture: +3 of 8 happiness", "Furniture is made at the workbench. Better pieces only fit into a bigger house.",
		"Upgrade to Town House – 20 Wood", "[E] Take 3 Mehl, 2 Honig", "[E] Put in 4 Weizen", "Windmill\nWaits for wheat in the food storage", "Beehives\nThe bees stay inside", "Someone is standing on the drawbridge", "Healing Potion (Honey)", "Windmill can now be built"]:
		print("TEST ", t.replace("\n", " | "), "  ->  ", String(L._get_message(t, "")).replace("\n", " | "))
	Game.reset()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	TranslationServer.set_locale("de")
	for id in ["straw_bed", "wood_bed", "dining_table", "hide_rug", "wool_carpet", "stick_shelf"]:
		Game.add_item(id, 1)
	for b in Game.BLUEPRINTS:
		Game.unlock_blueprint(b)
	var c := Vector3i(-24, 0, -12)
	c.y = main.anchor_height("house", c)
	main.place_structure("house", c, 0)
	var h = main.structures[c]
	h.set_furn("Bed", "wood_bed")
	h.set_furn("Comfort", "hide_rug")
	main.player.hud.open_building(h)
	await _snap("haus")
	main.player.hud.close_menus()
	var wb := Vector3i(-30, 0, -4)
	wb.y = main.anchor_height("workbench", wb)
	main.place_structure("workbench", wb, 0)
	main.player.global_position = Vector3(wb) + Vector3(0.5, 0.5, 2.5)
	main.player.hud.open_workbench()
	for b in main.player.hud.find_children("*", "Button", true, false):
		if b.text == "Furniture":
			b.pressed.emit()
			break
	await _snap("reiter")
	print("TEST DONE")
	get_tree().quit()


func _snap(n: String) -> void:
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_lang_%s.jpg" % n)
