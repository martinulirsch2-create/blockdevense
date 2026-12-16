extends Node
## Kosten: Lager-Aussehen neu, Netz-Lager-Nachricht, Mauer zerstört.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.place_structure("storage", Vector3i(1, main.anchor_height("storage", Vector3i(1, 0, -7)), -7), 0)
	main.place_structure("stone_wall", Vector3i(16, main.h_at(16, 3), 3), 0)
	await get_tree().create_timer(1.0).timeout
	var st = get_tree().get_nodes_in_group("storages")[0]
	for k in 3:
		var t0 := Time.get_ticks_usec()
		st.inv.add("wood", 30)
		print("TEST inv_add+refresh_ms=", (Time.get_ticks_usec() - t0) / 1000.0)
	var t1 := Time.get_ticks_usec()
	main.net_quiet = true
	main.net_apply("store", [st.cells[0], st.inv.slots.duplicate(true), st.level])
	print("TEST net_store_apply_ms=", (Time.get_ticks_usec() - t1) / 1000.0)
	var w = main.structures.get(Vector3i(16, main.h_at(16, 3), 3))
	var t2 := Time.get_ticks_usec()
	w.take_damage(99999.0)
	print("TEST wall_destroy_ms=", (Time.get_ticks_usec() - t2) / 1000.0)
	var t3 := Time.get_ticks_usec()
	await get_tree().process_frame
	await get_tree().process_frame
	print("TEST next2frames_ms=", (Time.get_ticks_usec() - t3) / 1000.0)
	var t4 := Time.get_ticks_usec()
	main.rebuild_house_paths()
	print("TEST house_paths_ms=", (Time.get_ticks_usec() - t4) / 1000.0)
	get_tree().quit()
