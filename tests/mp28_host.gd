extends Node
## Mehrspieler (Host): fremde Lager und Heizen. Der Mitspieler geht allein zum roten Lager und besiegt den König. Partner: mp28_join.


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	Game.has_axe = true
	main.place_structure("storage", main.plot_cell("storage"), 0)
	main.spawn_worker("Holz", {}, true)
	main.player.set_physics_process(false)
	main.player.hp = 1.0e6
	var rv = main.rivals
	rv.camps[0].merge({"step": 7, "men": 4, "army": 2}, true)
	rv._show(0, true)
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(9.0).timeout
	rv.camps[0].left = 0.01   # ein Bau wird fertig
	rv._economy(0, 0.05)
	for k in 22:
		await get_tree().create_timer(2.0).timeout
		if k == 1 or rv.camps[0].dead:
			print("TEST host at=", rv.camps[0].at, " step=", rv.camps[0].step, " folk=", rv._folk[0].size(), " dead=", rv.camps[0].dead, " heat=", main.heating.mode, " warm=", main.heating.warm)
		if rv.camps[0].dead:
			break
	await get_tree().create_timer(5.0).timeout
	print("TEST DONE")
	get_tree().quit()
