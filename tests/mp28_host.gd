extends Node
## Mehrspieler (Host): fremde Lager und Heizen. Der Mitspieler geht allein zum roten Lager und besiegt den König. Partner: mp28_join.


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	Game.rules.merge(Game.DIFFICULTIES[0][1], true)   # leicht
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
	rv.camps[0].merge({"age": 5.6, "men": 4, "army": 2}, true)
	rv._dirty[0] = true
	if OS.get_environment("BD_CODE_FILE") != "":   # über die Vermittlung im Internet statt über 127.0.0.1
		for k in 40:
			if Net.code != "":
				break
			await get_tree().create_timer(0.5).timeout
		var f := FileAccess.open(OS.get_environment("BD_CODE_FILE"), FileAccess.WRITE)
		f.store_string(Net.code)
		f.close()
		print("TEST host code da=", Net.code != "")
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(9.0).timeout
	Game.letter_all("A spy at our camp", "Test", "The Boy, on lookout", Color(0.5, 0.36, 0.16))
	main.pause_menu.open()   # im laufenden Spiel auf schwer
	main.pause_menu._open_rules()
	main.pause_menu.rules_box.find_child("Rules", true, false).pick(Game.DIFFICULTIES[2][1])
	main.pause_menu.close()
	print("TEST host regeln=", Game.difficulty_name())
	rv.camps[0].age = 6.2   # weitergebaut
	rv._economy(0, 0.05)
	for k in 22:
		await get_tree().create_timer(2.0).timeout
		if k == 1 or rv.camps[0].dead:
			print("TEST host at=", rv.camps[0].at, " age=", snappedf(rv.camps[0].age, 0.01), " made=", rv._made[0].size(), " gone=", rv.camps[0].gone.map(func(g): return rv.plans[0][g[0]].id), " folk=", rv._folk[0].size(), " dead=", rv.camps[0].dead, " heat=", main.heating.mode, " warm=", main.heating.warm)
		if rv.camps[0].dead:
			break
	await get_tree().create_timer(5.0).timeout
	print("TEST DONE")
	get_tree().quit()
