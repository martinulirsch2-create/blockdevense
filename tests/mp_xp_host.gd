extends Node
## Mehrspieler-XP: Host schafft die Einleitung NACH dem Beitritt -> Mitspieler bekommt Erfahrung frei,
## danach erledigt der Mitspieler einen Ork und bekommt Kill-XP. Mit tests/mp_xp_join.tscn (gleiches BD_PORT).
func _ready() -> void:
	get_tree().create_timer(220.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	Game.xp_unlocked = false
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var t := 0.0
	while Net.remotes.is_empty() and t < 100.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(30.0).timeout   # Mitspieler lädt noch die Welt
	# Einleitung beim Host geschafft (wie npc.gd nach dem letzten Auftrag)
	Game.npc_progress["Boy"] = [Game.INTRO_BOY, false]
	Game.npc_progress["Old Man"] = [Game.INTRO_OLD_MAN, false]
	Game.check_intro()
	var npc: Node = null
	for n in get_tree().get_nodes_in_group("inhabitants"):
		if n.has_method("share_intro_unlock"):
			npc = n
	print("TEST host unlocked=", Game.xp_unlocked, " shared=", npc.share_intro_unlock() if npc else "no npc")
	await get_tree().create_timer(3.0).timeout
	if npc:
		npc.take_damage(1.0)   # Bewohner angegriffen: Mitspieler soll gewarnt werden
	var at: Vector3 = main.player.global_position + Vector3(6, 0, 0)
	var e = main._spawn_enemy("orc", Vector3(at.x, main.h_at(at.x, at.z) + 0.5, at.z))
	e.set_physics_process(false)   # Mitspieler erledigt ihn
	await get_tree().create_timer(15.0).timeout
	print("TEST host orc alive=", is_instance_valid(e) and e.hp > 0)
	print("TEST DONE")
	get_tree().quit()
