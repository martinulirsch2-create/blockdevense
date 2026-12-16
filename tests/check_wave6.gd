extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var said := []
	Game.announced.connect(func(t): said.append(t))
	Game.give_axe()
	main.wave = 3
	main._start_wave()
	await get_tree().create_timer(0.5).timeout
	print("TEST said=", said)
	print("TEST wave_foes=", get_tree().get_nodes_in_group("wave_foes").size(), " alive=", main.wave_alive)
	var g0 := Game.money
	var n: int = main.clear_wave_foes()
	await get_tree().process_frame
	print("TEST cleared=", n, " alive=", main.wave_alive, " left=", get_tree().get_nodes_in_group("wave_foes").size(), " said_last=", said[-1], " gold+=", Game.money - g0, " paid=", main.wave_paid)
	var g1 := Game.money
	main.clear_wave_foes()
	print("TEST second_clear gold+=", Game.money - g1)
	Sfx.play("headshot", null, 0.0)
	print("TEST headshot ok")
	get_tree().quit()
