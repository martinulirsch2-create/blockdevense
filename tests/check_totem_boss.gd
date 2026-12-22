extends Node
## Jeder Boss und jeder Fernkämpfer allein gegen das Totem: kommt Schaden an?

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.player.set_physics_process(false)
	main.player.global_position = Vector3(0, 80, 60)
	main.hour = 12.0
	var tot = main.get_node("Camp/Totem")
	tot.regen = 0.0
	var i := 0
	for k in ["king", "chief", "dark_knight", "troll", "ram", "rat", "orc_archer", "cultist", "witch"]:
		tot.hp = 1500.0
		var a := i * 0.7
		var e = main._spawn_enemy(k, Vector3(sin(a) * 4.5, main.CAMP_H + 0.2, cos(a) * 4.5))
		var n0: int = e.act_n
		await get_tree().create_timer(5.0).timeout
		print("TEST ", k, " schaden=", 1500.0 - tot.hp, " schlaege=", e.act_n - n0, " abstand=", e.global_position.distance_to(tot.global_position))
		e.queue_free()
		i += 1
	print("TEST DONE")
	get_tree().quit()
