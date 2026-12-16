extends Node
## Mehrspieler-XP beim Holzfällen: Host fällt einen Baum (echter Schlagweg _attack), Mitspieler steht daneben;
## danach fällt der Mitspieler einen (tests/mp_chop_join.gd). Gibt XP beider Seiten aus. BD_PORT setzen.
func _ready() -> void:
	get_tree().create_timer(230.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	Game.xp_unlocked = OS.get_environment("REVERSE") == ""   # REVERSE: der Mitspieler schafft die Einleitung
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.trickle_timer = 99999.0
	var t := 0.0
	while Net.remotes.is_empty() and t < 100.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(30.0).timeout
	var tree = null
	var p = main.player
	for tr in get_tree().get_nodes_in_group("harvest_wood"):
		if tr.hp > 0 and (tree == null or tr.global_position.distance_to(p.global_position) < tree.global_position.distance_to(p.global_position)):
			tree = tr
	Game.add_item("iron_axe", 1)
	Game.hotbar[0] = "iron_axe"
	Game.selected = 0
	Game.hotbar_changed.emit()
	var tp: Vector3 = tree.global_position
	p.global_position = tp + Vector3(1.4, 0, 0)
	p.global_position.y = main.ground_y(p.global_position.x, p.global_position.z)
	p.look_at(Vector3(tp.x, p.global_position.y, tp.z))
	p.cam.rotation.x = -0.15
	await get_tree().create_timer(1.0).timeout
	print("TEST host unlocked before chop=", Game.xp_unlocked)
	var xp0: float = Game.xp
	var lv0: int = Game.level
	for i in 60:
		if tree.hp <= 0:
			break
		p.attack_cd = 0.0
		p.stamina = 999.0
		p._attack()
		await get_tree().create_timer(0.15).timeout
	print("TEST host chop tree hp=", tree.hp, " ray=", p.ray.get_collider(), " xp ", xp0, "/", lv0, " -> ", Game.xp, "/", Game.level, " pool=", Game.group_xp_pool)
	await get_tree().create_timer(25.0).timeout
	print("TEST host after guest chop xp=", Game.xp, " level=", Game.level)
	print("TEST DONE")
	get_tree().quit()
