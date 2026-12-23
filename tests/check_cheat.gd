extends Node
## "Alles bekommen": jede Ware echt und bekannt, alles im Rucksack, Rezepte und Bauten damit bezahlbar; Rucksack öffnet ohne Fehler
func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	var P = load("res://scripts/pause_menu.gd")
	main.pause_menu._unlock_all()
	var all: Array = P.CHEAT_STUFF + P.CHEAT_MEALS + P.CHEAT_GEAR
	var bad := all.filter(func(id): return not Game.ITEM_NAMES.has(id) or Game.count(id) <= 0)
	print("TEST waren ", "OK " if bad.is_empty() else "FEHLER ", bad, " ", all.size())
	var poor := {}
	for id in Game.BLUEPRINTS:
		var bp: Dictionary = Game.BLUEPRINTS[id]
		if bp.get("hidden", false):
			continue
		for k in bp.get("cost", {}):
			if k != "gold" and Game.count(k) < bp.cost[k]:
				poor["%s: %s" % [id, k]] = bp.cost[k]
	print("TEST bezahlbar ", "OK" if poor.is_empty() else "OFFEN ", poor)
	P.cheat_items()
	print("TEST zweimal ", "OK" if Game.count("bow") == 1 and Game.count("wheat") == 200 else "FEHLER", " Weizen ", Game.count("wheat"))
	main.player.hud.toggle_inventory() if main.player.hud.has_method("toggle_inventory") else null
	await get_tree().create_timer(1.0).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/cheat.jpg")
	print("TEST DONE")
	get_tree().quit()
