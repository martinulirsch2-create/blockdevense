extends Node
## Jahreszeitensymbol, Rüstungspunkte, Körpertemperatur/Kälteschaden, Elemente am Opferaltar.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.trickle_timer = 99999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	# Rüstung
	for it in ["fur_vest", "fur_boots", "iron_helmet", "iron_legs"]:
		Game.add_item(it, 1)
		Game.equip_player(it)
	print("TEST ruestung punkte=", Game.player_armor_points(), " schutz=", snappedf(Game.player_armor(), 0.001), " waerme=", Game.player_warmth())
	# Temperatur: Winternacht weit weg vom Feuer
	main.day_count = 13
	main.hour = 23.0
	p.global_position = Vector3(40, main.h_at(40, 40) + 1.0, 40)
	await get_tree().create_timer(1.0).timeout
	print("TEST winter luft=", snappedf(p.air_temp(), 0.1), " gefuehlt=", snappedf(Game.felt_temp, 0.1), " jahreszeit=", main.season_index())
	for it in ["fur_vest", "fur_boots", "iron_helmet", "iron_legs"]:
		Game.unequip_player(Game.gear_slot(it))
	Game.body_temp = 35.2
	var hp0: float = p.hp
	Engine.time_scale = 4.0
	await get_tree().create_timer(40.0).timeout
	Engine.time_scale = 1.0
	print("TEST ohne kleidung koerper=", snappedf(Game.body_temp, 0.01), " hp ", hp0, " -> ", p.hp)
	main.hour = 12.0
	main.day_count = 2
	p.global_position = Vector3(2, main.h_at(2, 2) + 1.0, 3)
	var b0 := Game.body_temp
	await get_tree().create_timer(3.0).timeout
	print("TEST am feuer koerper ", snappedf(b0, 0.01), " -> ", snappedf(Game.body_temp, 0.01))
	# Altar
	main.place_structure("altar", main.plot_cell("altar"), 0)
	var alt = main.structures[main.plot_cell("altar")]
	for it in ["stone", "fish", "feather", "coal", "iron_sword"]:
		print("TEST elemente ", it, " ", Game.item_elements(it), " wert ", Game.item_value(it))
	Game.add_item("stone", 10)
	Game.hotbar[0] = "stone"
	Game.selected = 0
	print("TEST prompt vorher: ", alt.get_prompt())
	alt.interact(p)
	Game.add_item("stone", 5)
	Game.hotbar[0] = "stone"
	print("TEST prompt nachher: ", alt.get_prompt())
	print("TEST elemente jetzt ", Game.elements, " geopfert ", Game.sacrificed.keys())
	Game.elements.earth += 200
	print("TEST forschung masonry element=", Game.research_element("masonry"), " bezahlt=", Game.pay_research_points("masonry"), " erde uebrig=", Game.elements.earth)
	# Bilder: Jahreszeiten-Symbol (Winter) und Inventar
	main.day_count = 13
	Game.equip_player("fur_vest")
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/season.png")
	p.hud.toggle_inventory()
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/inv_armor.png")
	print("TEST DONE")
	get_tree().quit()
