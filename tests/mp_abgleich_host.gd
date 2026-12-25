extends "res://tests/mp_jobs_host.gd"
## Host und Gast spielen eine Weile mit allen Berufen, dann vergleicht der Gast beide Spielstände (save_data) Feld für Feld.


func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	DirAccess.remove_absolute(dir + "/abgleich.bin")
	DirAccess.remove_absolute(dir + "/abgleich.jetzt")
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.pause_menu._unlock_all()
	main.player.hp = 1.0e6
	main.hour = 8.0
	for i in range(1, main.fog.size(), 2):
		main.fog[i] = 0
	main.reveal(0, 0, 400)
	for id in ["storage", "food_storage", "ammo_depot", "oven"]:
		main.place_structure(id, main.plot_cell(id), main.OLD_PLOTS[id].rot)
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.2).timeout
	# ab hier muss alles beim Gast ankommen, auch was während seines Ladens passiert
	for s in [["sawmill", -16, 12], ["stonemason", 14, 14], ["arrow_workshop", 4, 20], ["charcoal_kiln", -6, 22], ["farmhouse", -18, 24], ["hut", 20, 4], ["house", 24, 16]]:
		_site(s[0], s[1], s[2])
	var st = get_tree().get_nodes_in_group("storages")[0]
	for k in GOODS:
		st.inv.add(k, GOODS[k])
	get_tree().get_nodes_in_group("food_storages")[0].inv.add("seed_wheat", 30)
	for j in ["saw", "mason", "fletch", "coal", "cook"]:
		_man(j, j)
	_man("wood", "wood", "axe", {"circle": Vector2.ZERO, "r": 60.0})
	_man("stone", "stone", "pickaxe", {"circle": Vector2.ZERO, "r": 70.0})
	for n in ["farm", "farm2"]:
		_man(n, "farm", "hoe")
		ws[n].bag.add("seed_wheat", 8)
	var hut = get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "hut")[0]
	Game.add_item("straw_bed")
	hut.set_furn("Bed", "straw_bed")
	for i in 6:   # Graben und Aufschütten
		main.net_send("dig", [30 + i, 30, main.h_at(30 + i, 30) - 1])
		main._dig_apply(30 + i, 30, main.h_at(30 + i, 30) - 1)
	_man("fish", "fish", "fishing_rod", {"lake": 0})
	_man("hunt", "hunt", "bow", {"circle": Vector2(-34, -12), "r": 45.0})
	if OS.get_environment("BD_NACHT") != "":   # zweite Lage: Welle in der Nacht, Gegner schlagen Bauten kaputt
		main.wave = 5
		main.hour = 22.0
		Game.xp_unlocked = true
		for x in range(-6, 7):
			_site("palisade", x, -16)
	for i in 110:
		await get_tree().create_timer(1.0).timeout
		if i == 25 and OS.get_environment("BD_NACHT") != "":
			main._start_wave()
			print("TEST h Welle, Gegner ", get_tree().get_nodes_in_group("enemies").size())
		for w in ws.values():
			if is_instance_valid(w):
				w.hunger = 100.0
		if FileAccess.file_exists(dir + "/abgleich.jetzt"):
			break
	var f := FileAccess.open(dir + "/abgleich.tmp", FileAccess.WRITE)
	f.store_var(main.save_data())
	f.close()
	DirAccess.rename_absolute(dir + "/abgleich.tmp", dir + "/abgleich.bin")
	print("TEST h beete ", main.farmland.size(), " saat ", main.planted.size())
	await get_tree().create_timer(6.0).timeout
	get_tree().quit()
