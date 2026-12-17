extends Node
## Mehrspieler-Abgleich (Host): Lager füllt sich ohne Spieler, Bauwerke werden beschädigt/zerstört,
## Auftrags-Fortschritt des Hosts. Zusammen mit tests/mp_sync_join.tscn (gleiches BD_PORT).
func _ready() -> void:
	get_tree().create_timer(320.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	Game.give_axe()
	var npc = get_tree().get_nodes_in_group("inhabitants")[0]
	npc.stage = 2   # Host hat schon zwei Aufträge erledigt
	main.place_structure("storage", Vector3i(1, main.anchor_height("storage", Vector3i(1, 0, -7)), -7), 0)
	main.place_structure("palisade", Vector3i(14, main.h_at(14, 3), 3), 0)
	main.place_structure("stone_wall", Vector3i(16, main.h_at(16, 3), 3), 0)
	var t := 0.0
	while Net.remotes.is_empty() and t < 200.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	print("TEST host remotes=", Net.remotes.size())
	print("TEST world quarries=", main.quarries, " lakes=", main.lakes.map(func(l): return snappedf(l.r, 0.1)), " streams=", main.stream_cells.size())
	if OS.get_environment("BD_IDLE") != "":   # nur dastehen (Messung beim Mitspieler)
		await get_tree().create_timer(60.0).timeout
		get_tree().quit()
		return
	await get_tree().create_timer(6.0).timeout
	var st = get_tree().get_nodes_in_group("storages")[0]
	print("TEST host store_cells=", st.cells.slice(0, 2))
	st.inv.add("wood", 5)   # wie ein Arbeiter: kein net_store von Hand
	main.structures.get(Vector3i(14, main.h_at(14, 3), 3)).take_damage(50.0)
	main.structures.get(Vector3i(16, main.h_at(16, 3), 3)).take_damage(99999.0)
	print("TEST host did: wood=", get_tree().get_nodes_in_group("storages").map(func(x): return x.inv.count("wood")), " npc=", npc.npc_name, " stage=", npc.stage)
	await get_tree().create_timer(40.0).timeout   # Mitspieler prüft erst ~15 s nach dem Laden
	print("TEST DONE")
	get_tree().quit()
