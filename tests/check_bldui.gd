extends Node
## Händlerfenster, Gebäudefenster (Sägewerk/Pfeilmanufaktur) und Thermometer unten links als Bild.
var main
func _shot(n: String) -> void:
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("%s/ui_%s.png" % [OS.get_environment("SHOT_DIR"), n])
func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	main.trickle_timer = 99999.0
	var hud = main.player.hud
	Game.money = 10000
	Game.body_temp = 35.2
	await _shot("thermo")
	for k in ["coal", "beam", "stone_tip", "cobble", "stick", "iron_ore"]:
		Game.add_item(k, 7)
	hud.toggle_inventory()
	await _shot("inv")
	hud.close_menus()
	main._spawn_merchant(true)
	await get_tree().create_timer(0.5).timeout
	var m = main.get_node_or_null("Haendler")
	if m:
		hud.open_shop(m)
		await _shot("shop")
		hud.close_menus()
	var x := 6
	for id in ["arrow_workshop", "sawmill"]:
		main.place_structure(id, Vector3i(x, main.CAMP_H, 14))
		x += 8
		var s = null
		for n in get_tree().get_nodes_in_group("prod_sites"):
			if n.id == id:
				s = n
		print("TEST site ", id, " ", s)
		if s:
			hud.open_building(s)
			await _shot(id)
			hud.close_menus()
	print("TEST DONE")
	get_tree().quit()
