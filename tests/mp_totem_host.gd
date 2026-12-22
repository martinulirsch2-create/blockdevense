extends Node
## Mehrspieler: Totem-Leben, Offenbarung, Marktstand und Händler beim Mitspieler (mit mp_totem_join).

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(get_tree().quit)
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 10.0
	main.place_structure("market_post", main.find_spot("market_post", Vector2(-18, 8)), 0)
	var c: Vector3i = main.find_spot("worker_stall", Vector2(-18, 4))
	main.place_structure("worker_stall", c, 1)
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(6.0).timeout
	var tot = main.get_node("Camp/Totem")
	tot.hp = 100.0
	tot.interact(main.player)
	Game.add_item("wood", 10)
	tot.interact(main.player)
	print("TEST host stage=", tot.stage, " hp=", tot.hp)
	main.stall("worker_stall").set_meta("built", main.clock() - 23.9)
	main.net_send("meta", [c, "built", main.clock() - 23.9])
	await get_tree().create_timer(12.0).timeout
	main._set_totem_gold(55, false)   # der Gast holt den Lohn ab
	var g0: int = Game.money
	await get_tree().create_timer(5.0).timeout
	print("TEST host gold kasse+=", Game.money - g0, " bereit=", main.totem_gold, " aus=", main.fire_out)
	print("TEST host haendler=", main.has_node("Haendler"))
	var ld: Node = main.nights.spawn_leader(0.0, [])
	print("TEST host anführer=", ld.get_meta("boss_name"), " ", roundi(ld.hp))
	main.hour = 20.0   # der Gast bittet um einen Segen
	await get_tree().create_timer(6.0).timeout
	print("TEST host opfer=", main.pact, " stunde=", snappedf(main.hour, 0.1))
	tot.hp = 5.0
	tot.take_damage(20.0)
	await get_tree().create_timer(4.0).timeout
	print("TEST DONE")
	get_tree().quit()
