extends Node
## Zwei Spieler: Möbel, Zugbrücke, Werke, Zuflucht und Marktboden kommen beim Mitspieler an (mit mp_pack_join, gleiches BD_PORT).
func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.autosave_t = -1e9
	main.hour = 10.0
	var at := {}
	for e in [["big_house", -24, -12], ["windmill", -40, -14], ["drawbridge", 0, 26], ["market_post", 4, -24]]:
		for g in ["harvest_wood", "harvest_stone"]:
			for t in get_tree().get_nodes_in_group(g):
				if Vector2(t.global_position.x - e[1] - 2, t.global_position.z - e[2] - 2).length() < 9.0:
					t.queue_free()
		var c := Vector3i(e[1], 0, e[2])
		c.y = main.anchor_height(e[0], c)
		main.place_structure(e[0], c, 0)
		at[e[0]] = main.structures[c]
	main.set_camp_level(3)
	print("host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(5.0).timeout
	Game.add_item("canopy_bed", 1)
	at.big_house.set_furn("Bed", "canopy_bed")
	at.big_house.take_damage(at.big_house.max_hp * 0.8)
	at.drawbridge.set_meta("up", true)
	Net.send("meta", [at.drawbridge.cells[0], "up", true])
	at.windmill.inv.add("wheat", 3)
	at.windmill.get_node("Works")._store({"on": true})
	var w = main.hire_worker("Test", {})
	w.home = at.big_house
	w.global_position = at.big_house.global_position + Vector3(3, 0.5, 6)
	var e = main._spawn_enemy("orc", at.big_house.global_position + Vector3(-13, 1.0, 12))
	e.set_physics_process(false)
	e.hp = 9999.0
	await get_tree().create_timer(28.0).timeout
	print("TEST host schläft-zustand ", w.sleeping)
	print("TEST DONE")
	get_tree().quit()
