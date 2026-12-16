extends Node
## Dez 16: Wellen-Ansage in der ersten Nacht (ohne Wachturm), Gewicht/Traglast, Lebenskugel unter dem Regal.
func _ready() -> void:
	var S := OS.get_environment("SHOT_DIR")
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var said := []
	Game.announced.connect(func(t): said.append(t))
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	Game.has_axe = true
	Game.waves_done = 0
	main.hour = 17.95
	await get_tree().create_timer(1.5).timeout
	print("TEST evening wave_text='", Game.wave_text, "'")
	main.hour = 21.98
	await get_tree().create_timer(1.5).timeout
	print("TEST 22h towers=", get_tree().get_nodes_in_group("watchtowers").size(), " said=", said)
	# Gewicht
	var p = main.player
	Game.inventory.clear()
	Game.add_item("axe", 1)
	Game.add_item("bread", 5)
	print("TEST light w=", Game.carried_weight(), " mult=", Game.weight_mult())
	Game.add_item("stone", 60)
	print("TEST heavy w=", Game.carried_weight(), " max=", Game.carry_max(), " mult=", snappedf(Game.weight_mult(), 0.01))
	Game.add_item("stone", 200)
	print("TEST overloaded mult=", snappedf(Game.weight_mult(), 0.01))
	Game.xp_unlocked = true
	main.hour = 12.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = true
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(S + "/dec16_hud.png")
	var hud = null
	for c in main.find_children("*", "CanvasLayer", true, false):
		if c.has_method("toggle_inventory"):
			hud = c
	hud.toggle_inventory()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(S + "/dec16_inv.png")
	print("TEST orb=", hud.orb.offset_left, "..", hud.orb.offset_right)
	print("TEST DONE")
	get_tree().quit()
