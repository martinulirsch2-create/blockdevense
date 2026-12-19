extends Node
## Mehrspieler (Host): Bauten für oben stehen schon, der Gast baut weitere, nimmt Steine, wirft, weist einen Miner zu.
const Set := preload("res://tests/high_set.gd")


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	for i in range(1, main.fog.size(), 2):
		main.fog[i] = 0
	var b: Dictionary = Set.build(main)
	var w = main.spawn_worker("Miner", {}, true)
	w.set_job("stone", true)
	var orc = main._spawn_enemy("orc", Vector3(Set.X + 3.5, main.ground_y(Set.X + 3.5, Set.Z - 1.5) + 0.1, Set.Z - 1.5))
	orc.set_physics_process(false)
	orc.hp = 500.0
	print("TEST host seed ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(4.0).timeout
	Set.rope(main)   # ein Bau, während der Gast schon da ist
	var t := 0.0
	while t < 120.0 and not get_tree().get_nodes_in_group("structures").any(func(s): return s.id == "round_tower"):
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(5.0).timeout
	for l in Set.sig(main):
		print("SIG ", l)
	print("TEST host miner area=", w.area, " job=", w.job, " orc_hp=", orc.hp if is_instance_valid(orc) else -1)
	main.remove_structure(main.structures[b.beam])   # Einsturz: fällt bei beiden dasselbe?
	await get_tree().create_timer(5.0).timeout
	for l in Set.sig(main):
		print("SIG2 ", l)
	await get_tree().create_timer(8.0).timeout
	print("TEST DONE")
	get_tree().quit()
