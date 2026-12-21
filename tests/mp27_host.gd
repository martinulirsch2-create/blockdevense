extends Node
## Mehrspieler (Host): Gift und Einleitung nur beim Betroffenen, Karawane bei beiden, dann eine ganze Nacht. Partner: mp27_join.
var log := []


func _has(t: String) -> int:
	return log.filter(func(x): return t.to_lower() in x.to_lower()).size()


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	Game.notified.connect(func(t): log.append(t))
	Game.announced.connect(func(t): log.append(t))
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	for id in ["storage", "food_storage", "ammo_depot"]:
		main.place_structure(id, main.plot_cell(id), 0)
	var z := 16
	for x in range(-8, 9):
		main.place_structure("stone_wall", Vector3i(x, main.h_at(x, z), z), 0)
	for i in 6:
		main.place_structure("stone_wall", Vector3i(9 + i, main.h_at(9 + i, z - 1 - i), z - 1 - i), 5)
	var w = main.spawn_worker("Holz", {}, true)
	w.set_job("wood", true)
	main.player.set_physics_process(false)
	main.player.global_position = Vector3(-6, main.h_at(-6, 0) + 0.3, 0)
	print("TEST host ready")
	var t := 0.0
	while Net.remotes.is_empty() and t < 100.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(5.0).timeout
	var r = Net.remotes.values()[0]
	log.clear()
	# 1. echte Spinne beim Mitspieler
	var sp = main._spawn_enemy("spider", r.global_position + Vector3(1.5, 0.3, 0))
	await get_tree().create_timer(6.0).timeout
	print("TEST host poison messages here=", _has("poisoned"), " (soll 0)")
	if is_instance_valid(sp):
		sp.queue_free()
	# 2. der Mitspieler schließt die Einleitung ab (er tut es bei Sekunde 8 selbst)
	await get_tree().create_timer(6.0).timeout
	print("TEST host intro complete=", _has("Introduction complete"), " (soll 0) named=", _has("Gast finished"), " xp=", Game.xp_unlocked)
	# 3. Karawane
	var day := 2
	while main.caravan_plan(day).is_empty() and day < 30:
		day += 1
	main.day_count = day
	main.hour = 7.95
	await get_tree().create_timer(8.0).timeout
	print("TEST host caravan day=", day, " told=", _has("caravan has been"))
	# 4. ganze Nacht im Zeitraffer
	Game.has_axe = true
	main.hour = 19.6
	Engine.time_scale = 4.0
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	main.player.hp = 1.0e6
	t = 0.0
	var most := 0
	while t < 560.0 and not (main.day_count > day and main.hour > 6.6 and main.hour < 12.0):
		await get_tree().create_timer(4.0).timeout
		t += 4.0
		most = maxi(most, get_tree().get_nodes_in_group("enemies").size())
		if int(t) % 60 == 0:
			print("TEST host night h=", snappedf(main.hour, 0.1), " wave=", main.wave, " alive=", main.wave_alive, " enemies=", get_tree().get_nodes_in_group("enemies").size(), " workers=", get_tree().get_nodes_in_group("workers").size(), " remotes=", Net.remotes.size())
	print("TEST host morning day=", main.day_count, " h=", snappedf(main.hour, 0.1), " wave=", main.wave, " paid=", main.wave_paid, " most=", most, " over=", main.game_over, " worker job=", w.job if is_instance_valid(w) else "dead", " structures=", main.structures.size())
	Engine.time_scale = 1.0
	await get_tree().create_timer(6.0).timeout
	print("TEST DONE")
	get_tree().quit()
