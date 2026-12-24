extends Node
## Mehrspieler: Abgaben an den König (mit mp_tax_join). Der Gast zahlt aus seinem Rucksack und nimmt danach die Soldaten.

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(get_tree().quit)
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 8.0
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(4.0).timeout
	Game.add_money(500)
	main.camp_level = 3
	Game.camp_level = 3
	main.day_count = 6
	main.hour = 9.0
	await get_tree().create_timer(1.5).timeout
	main.tax.d.merge({"favour": 5.0, "owed": {"gold": 100, "wood": 7}, "next": 7}, true)
	main.tax._share()
	main.day_count = 7
	main.hour = 8.7
	for i in 40:
		await get_tree().create_timer(0.3).timeout
		if main.tax.d.state == "here":
			break
	main.hour = 12.0
	var g0: int = Game.money
	await get_tree().create_timer(9.0).timeout
	print("TEST host stand=", main.tax.d.state, " gold=", Game.money - g0, " angebot=", main.tax.d.offer, " soldaten=", main.tax.guests().size(), " stelle=", main.tax.get_node("Collector").global_position.round())
	await get_tree().create_timer(6.0).timeout
	print("TEST DONE")
	get_tree().quit()
