extends Node
## Mehrspieler (Host): Belagerungsturm, Katapult, Streife, Vieh, Mindestvorrat. Partner: mp26_join.
func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	main.hour = 20.0
	main.pause_menu._unlock_all()
	for id in ["storage", "food_storage", "ammo_depot"]:
		main.place_structure(id, main.plot_cell(id), 0)
	get_tree().get_nodes_in_group("ammo_depots")[0].inv.add("arrow", 60)
	main.place_structure("farmhouse", Vector3i(-22, main.h_at(-22, 8), 8), 0)
	await get_tree().process_frame
	var st = get_tree().get_nodes_in_group("farmhouses")[0].get_node("Stock")
	for x in range(-17, -11):   # Weide 5 x 4 neben dem Hof
		for z2 in [7, 12]:
			main.place_structure("fence", Vector3i(x, main.h_at(x, z2), z2), 0)
	for z2 in range(8, 12):
		main.place_structure("fence", Vector3i(-12, main.h_at(-12, z2), z2), 0)
	print("TEST host sheep ", st.change("sheep", 1), " area=", st.area)
	var z := 20
	for x in range(-5, 6):
		for k in 3:
			main.place_structure("stone_wall", Vector3i(x, main.h_at(x, z) + k * 2, z), 0)
	for i in 6:   # schräge Mauer und Wehrgang für die Ork-Leiter
		main.place_structure("stone_wall", Vector3i(14 + i, main.h_at(14 + i, 4 + i), 4 + i), 4)
		main.place_structure("rampart", Vector3i(14 + i, main.h_at(14 + i, 12 + i), 12 + i), 4)
	var w = main.spawn_worker("Guard", {"speed": 8, "accuracy": 8}, true)
	w.set_job("ballista", true)
	main.player.set_physics_process(false)
	print("TEST host ready")
	var t := 0.0
	while Net.remotes.is_empty() and t < 200.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(5.0).timeout
	var tw = main._spawn_enemy("siege_tower", Vector3(4, main.ground_y(4, z + 16) + 0.2, z + 16))
	var ca = main._spawn_enemy("siege_catapult", Vector3(-8, main.ground_y(-8, z + 26) + 0.2, z + 26))
	var lc = main._spawn_enemy("ladder", Vector3(22.5, main.ground_y(22.5, 3.5) + 0.3, 3.5))
	lc.hp = 1.0e6
	var dw = main._wall_near(Vector3i(16, main.h_at(16, 6), 6))   # Ork-Leiter direkt an die schräge Mauer (geht übers Netz)
	var from := Vector3(16.5, 0, 6.5) + Vector3(1, 0, -1).normalized() * 1.6
	var el = main.place_enemy_ladder(Vector3(from.x, main.ground_y(from.x, from.z), from.z), dw)
	print("TEST host eladder ", el != null, " lean=", el.lean if el else null, " pos=", el.position if el else null)
	for i in 12:
		await get_tree().create_timer(5.0).timeout
		print("TEST host ", i, " docked=", tw.engine.docked if is_instance_valid(tw) else null, " cat=", ca.global_position.round() if is_instance_valid(ca) else null, " shots=", ca.act_n if is_instance_valid(ca) else -1, " lob=", ca.engine._lob if is_instance_valid(ca) else null, " wallhp=", main.structures.values().filter(func(s): return is_instance_valid(s) and s.id == "stone_wall").reduce(func(a, s): return a + s.hp, 0.0), " walls=", main.structures.values().filter(func(s): return is_instance_valid(s) and s.id == "stone_wall").size(), " eladders=", main.enemy_ladders.keys(), " carrier=", lc.global_position.round() if is_instance_valid(lc) else null, " guard ", w.global_position.round(), " ", w.activity(), " area=", w.area.keys(), " herd=", st.herd(), " want=", get_tree().get_nodes_in_group("ammo_depots")[0].get_meta("want", {}))
	get_tree().quit()
