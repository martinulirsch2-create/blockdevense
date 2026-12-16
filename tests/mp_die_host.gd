extends Node
## Mehrspieler: Gegner stirbt beim Host – fällt er beim Mitspieler um? Mit tests/mp_die_join.tscn (gleiches BD_PORT).
func _ready() -> void:
	get_tree().create_timer(200.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	Game.xp_unlocked = true   # Host hat die Einleitung hinter sich
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	var t := 0.0
	while Net.remotes.is_empty() and t < 100.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(14.0).timeout
	Game.add_research_paid("copper", "wood", 7, true)   # gemeinsame Forschung: Einzahlung und Start gehen an den Mitspieler
	main.start_research("copper")
	print("TEST host research=", Game.research_active)
	var at: Vector3 = main.player.global_position + Vector3(6, 0, 0)
	var e = main._spawn_enemy("orc", Vector3(at.x, main.h_at(at.x, at.z) + 0.5, at.z))
	e.set_physics_process(false)
	main.hour = 21.9   # Glocke (22 Uhr) braucht einen Wachturm: Ansage direkt prüfen
	Game.has_axe = true
	Game.waves_done = 1
	await get_tree().create_timer(3.0).timeout
	print("TEST host kill id=", e.net_id, " wave_text='", Game.wave_text, "'")
	e.set_physics_process(true)
	if OS.get_environment("JOIN_KILL") != "":
		e.set_physics_process(false)   # Mitspieler erledigt ihn
		await get_tree().create_timer(15.0).timeout
		print("TEST host orc hp=", e.hp if is_instance_valid(e) else -1.0)
	else:
		e.take_damage(99999.0)
	await get_tree().create_timer(5.0).timeout
	print("TEST DONE")
	get_tree().quit()
