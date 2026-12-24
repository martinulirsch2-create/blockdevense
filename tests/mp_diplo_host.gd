extends Node
## Mehrspieler: Diplomatie (mit mp_diplo_join). Der Gast schenkt, unterschreibt und erklärt Krieg; der Host entscheidet.

func _ready() -> void:
	get_tree().create_timer(190.0).timeout.connect(get_tree().quit)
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
	Game.add_money(1000)
	main.day_count = 3
	main.hour = 10.0
	await get_tree().create_timer(2.0).timeout
	main.diplo.d.rep = [15.0, -15.0, 5.0, -5.0]
	main.diplo._share()
	main.wave = 5
	main.raid.show_plan(main.raid.plan(6))
	main.net_send("wplan", [main.raid.shown])
	print("TEST host plan=", main.raid.shown.map(func(t): return t.name))
	var g0: int = Game.money
	for i in 100:
		await get_tree().create_timer(0.3).timeout
		if main.diplo.d.pact[0] == 1:
			break
	print("TEST host vertrag=", main.diplo.d.pact, " ruf=", main.diplo.d.rep, " gold=", Game.money - g0)
	for i in 60:
		await get_tree().create_timer(0.3).timeout
		if main.diplo.d.pact[0] == 0:
			break
	print("TEST host krieg=", main.diplo.d.pact, " ruf=", main.diplo.d.rep)
	await get_tree().create_timer(3.0).timeout
	print("TEST DONE")
	get_tree().quit()
