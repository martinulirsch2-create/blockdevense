extends Node
## Karawane: hält unterwegs beim Spieler an (held wächst, Position bleibt), Ware je Strecke; Inventarbild mit Schild (SHOT_DIR).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var d := 2
	while main.caravan_plan(d).is_empty():
		d += 1
	main.day_count = d
	main.hour = 8.0
	main._caravan_t = 0.0
	await get_tree().create_timer(1.5).timeout
	var car = main.get_node_or_null("Karawane")
	print("TEST caravan road=", car.plan.road, " sell=", car.wares().keys(), " buy=", car.BASE.keys())
	var p = main.player
	p.global_position = car.global_position + Vector3(3, 1, 0)
	await get_tree().process_frame
	var pos0: Vector3 = car.global_position
	for i in 20:
		main.hour += 0.05
		await get_tree().process_frame
	print("TEST caravan held=", car.held, " moved=", car.global_position.distance_to(pos0))
	p.global_position += Vector3(40, 0, 0)
	for i in 10:
		main.hour += 0.05
		await get_tree().process_frame
	print("TEST caravan after_leave moved=", car.global_position.distance_to(pos0))
	for r in car.ROADS:
		for id in car.ROADS[r].sell.keys() + car.ROADS[r].buy.keys():
			if Game.item_name(id) == id:
				print("TEST unknown item ", id)
	Game.player_gear.chest = "armor"
	p.hud.toggle_inventory()
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/inv.png")
	print("TEST DONE")
	get_tree().quit()
