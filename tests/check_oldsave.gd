extends Node
## Echten alten Spielstand laden (nur lesen, nie zurückschreiben) und eine Weile laufen lassen, auch durch die Nacht.
var main


func _ready() -> void:
	Game.save_path = "user://test_oldsave.dat"
	var src := OS.get_environment("SAVE")
	Game.load_data = Game.read_save(src if src != "" else "user://autosave.dat")
	Game.load_pending = true
	print("TEST read keys=", Game.load_data.keys().size())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	var ids := {}
	for s in get_tree().get_nodes_in_group("structures"):
		ids[s.id] = ids.get(s.id, 0) + 1
	print("TEST Lager ", main.rivals.camps.map(func(c): return [c.at, main.biome(c.at.x, c.at.y)]), " Diplo ", main.diplo.d.rep, main.diplo.d.word)
	print("TEST loaded night=", Game.get("night"), " hour=", main.hour, " structures=", ids)
	print("TEST animals=", get_tree().get_nodes_in_group("livestock").size(), " workers=", get_tree().get_nodes_in_group("workers").size())
	main.player.hp = 1.0e6
	Engine.time_scale = 4.0
	main.hour = 19.5
	for i in 45:
		await get_tree().create_timer(2.0).timeout
		if i % 6 == 0:
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/old_%d.png" % i)
	print("TEST after hour=", main.hour, " enemies=", get_tree().get_nodes_in_group("enemies").size(), " ladders=", main.enemy_ladders.size(), " fps=", Engine.get_frames_per_second())
	Engine.time_scale = 1.0
	print("TEST DONE")
	get_tree().quit()
