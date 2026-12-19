extends Node
## Q im Inventar (Rucksack und Hotbar), Speichern von Stapeln/Stäben, Bildrate mit offenem und geschlossenem Inventar.
func _fps(tag: String) -> void:
	var t := Time.get_ticks_msec()
	for i in 90:
		await get_tree().process_frame
	print("TEST fps ", tag, " = ", roundi(90000.0 / (Time.get_ticks_msec() - t)), " focus=", get_window().has_focus())


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	var hud = main.player.hud
	var P = load("res://scripts/piles.gd")
	await _fps("start")
	for id in Game.inventory.keys():
		Game.inventory[id] = 0
	Game.hotbar.fill("")
	Game.inv_order = []
	Game.add_item("wood", 41)
	Game.add_item("wand_fire", 1)
	Game.add_item("stone", 10)
	Game.hotbar[4] = "stone"
	hud.toggle_inventory()
	await get_tree().process_frame
	P.split(Game.inv_order.find("wood"))
	hud._refresh_inventory()
	await get_tree().process_frame
	for t in hud.inv_grid.get_children():
		if t.has_meta("slot") and Game.inv_n[t.get_meta("slot")] > 0 and not t.is_queued_for_deletion():
			hud.drop_one(t.get_global_rect().get_center())
			break
	hud.drop_one(hud.hotbar_slots[4].get_global_rect().get_center())
	print("TEST Q wood=", Game.count("wood"), " order=", Game.inv_order.slice(0, 5), " n=", Game.inv_n.slice(0, 5), " stone=", Game.count("stone"), " drops=", get_tree().get_nodes_in_group("drops").size())
	await _fps("inventory")
	hud.toggle_inventory()
	await _fps("closed")
	Game.wand_wear["wand_fire"] = 77
	Game.cheat_carry = true
	print("TEST saved=", main.save_game(false, "user://test_bag.dat"))
	main.free()
	Game.load_pending = true
	Game.load_path = "user://test_bag.dat"
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	print("TEST loaded n=", Game.inv_n.slice(0, 5), " wand=", Game.wand_wear, " cheat=", Game.cheat_carry, " wood=", Game.count("wood"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_bag.dat"))
	print("TEST DONE")
	get_tree().quit()
