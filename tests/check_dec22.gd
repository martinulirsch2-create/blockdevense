extends Node
## 6 Uhr: Lohn, Tag, Gegner leben weiter und stehen auf der Karte; Speichern/Laden; Werkzeugersatz aus dem Lager; letzte Lieferung vor dem Schlaf.
func _ready() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var said := []
	Game.announced.connect(func(t): said.append(t))
	Game.notified.connect(func(t): said.append(t))
	Game.alerted.connect(func(t): said.append(t))
	Game.give_axe()
	Game.blueprints.append("storage")
	var c := Vector3i(8, 0, 0)
	c.y = main.anchor_height("storage", c)
	main.place_structure("storage", c, 0)
	await get_tree().process_frame
	var st = get_tree().get_nodes_in_group("storages")[0]
	st.inv.add("axe", 1)
	st.inv.add("iron_axe", 1)
	var w = main.spawn_worker("Holzer", {"accuracy": 5, "speed": 9, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5}, true)
	w.set_job("wood", true)
	w.set_area({"circle": Vector2(25, 0), "r": 25.0})
	w.gear.tool = "axe"
	w.tool_wear = Game.max_wear("axe") * 4 - 1
	w._wear_tool()
	print("TEST broke tool='", w.gear.tool, "' ", said[-1])
	for i in 60:
		await get_tree().create_timer(0.5).timeout
		if w.gear.tool != "":
			break
	print("TEST replaced tool=", w.gear.tool, " left iron_axe=", st.inv.count("iron_axe"))
	main.hour = 19.6
	w.carry = {"wood": 7}
	w.global_position = Vector3(16, main.ground_y(16, 4) + 0.5, 4)
	var b0: int = st.inv.count("wood")
	for i in 80:
		await get_tree().create_timer(0.5).timeout
		main.hour = 19.6
		if w.sleeping > 0:
			break
	print("TEST sleep=", w.sleeping, " carry=", w.carry, " wood+=", st.inv.count("wood") - b0)
	main.hour = 5.9
	main.wave = 1
	main.wave_paid = 0
	for k in ["orc", "orc", "rat"]:
		var e = main._wave_spawn(k, Vector3(60, main.ground_y(60, 60) + 0.5, 60))
		e.rally = e.global_position
		e.rally_until = 1e12
	var g0 := Game.money
	var d0: int = main.day_count
	main.hour = 5.995
	await get_tree().create_timer(3.0).timeout
	print("TEST dawn day+=", main.day_count - d0, " hour=", main.hour, " gold+=", Game.money - g0, " alive=", main.wave_alive, " dots=", main.wave_left.size(), " said=", said.slice(-4))
	print("TEST saved foes=", main.save_data().wave_foes.size())
	var d: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	main.player.hud.toggle_map()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/wleft.png")
	main.player.hud.toggle_map()
	for e in get_tree().get_nodes_in_group("wave_foes"):
		e.take_damage(9999.0)
	await get_tree().create_timer(1.2).timeout
	print("TEST end alive=", main.wave_alive, " dots=", main.wave_left.size(), " gold+=", Game.money - g0)
	main.free()
	Game.load_data = d
	Game.load_pending = true
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	print("TEST loaded foes=", get_tree().get_nodes_in_group("wave_foes").size(), " alive=", main.wave_alive, " dots=", main.wave_left.size())
	print("TEST DONE")
	get_tree().quit()
