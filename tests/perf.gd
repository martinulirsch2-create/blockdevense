extends Node
## Leistungstest: Tag 2 Mittag mit umzäuntem Lager, Gegnern und Arbeitern; misst jede Sekunde die Bildzeit.

var main: Node3D


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	Game.waves_done = 1
	main.wave = 1
	main.day_count = 2
	main.hour = 12.0
	main.player.hp = 1.0e6
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6   # Lager soll den Test überstehen
	# Ring aus Palisaden um das Lager (Radius 9), wie ein Spieler es baut
	for a in 72:
		var x := roundi(cos(a * TAU / 72.0) * 9.0)
		var z := roundi(sin(a * TAU / 72.0) * 9.0)
		var cell := Vector3i(x, main.h_at(x, z), z)
		if not main.structures.has(cell):
			main.place_structure("palisade", cell, 0)
	print("TEST perf structs=", main.structures.size())
	var t0 := Time.get_ticks_usec()
	var r: Dictionary = main.enemy_path(Vector3(60, main.h_at(60, 0), 0), Vector3(0, 4, 0), 1.0, 0.05)
	print("TEST perf one enemy_path ms=", (Time.get_ticks_usec() - t0) / 1000.0, " pts=", r.pts.size())
	for bc in [0.05, 0.05, 0.0, 0.3]:
		t0 = Time.get_ticks_usec()
		r = main.enemy_path(Vector3(60, main.h_at(60, 0), 0), Vector3(0, 4, 0), 1.0, bc)
		print("TEST perf again bc=", bc, " ms=", (Time.get_ticks_usec() - t0) / 1000.0, " pts=", r.pts.size())
	t0 = Time.get_ticks_usec()
	r = main.enemy_path(Vector3(30, main.h_at(30, 20), 20), Vector3(0, 4, 0), 1.0, 0.05)
	print("TEST perf near ms=", (Time.get_ticks_usec() - t0) / 1000.0, " pts=", r.pts.size())
	if OS.get_environment("PERF_QUICK") != "":
		get_tree().quit()
		return
	t0 = Time.get_ticks_usec()
	var fp: Array = main.find_path(Vector3(1, 4, 1), Vector3(60, main.h_at(60, 0), 0))
	print("TEST perf one find_path(out of camp) ms=", (Time.get_ticks_usec() - t0) / 1000.0, " pts=", fp.size())
	for i in 15:
		var a := i * TAU / 15.0
		var x := roundi(cos(a) * 28.0)
		var z := roundi(sin(a) * 28.0)
		main._spawn_enemy(["orc", "rat", "skeleton"][i % 3], Vector3(x + 0.5, main.h_at(x, z) + 0.5, z + 0.5))
	for s in 40:
		var frames := Engine.get_frames_drawn()
		var worst := 0.0
		var t := 0.0
		while t < 1.0:
			await get_tree().process_frame
			var d := get_process_delta_time()
			worst = maxf(worst, d)
			t += d
		print("TEST perf s=%d fps=%d worst_ms=%d enemies=%d workers=%d nodes=%d phys_ms=%.1f proc_ms=%.1f" % [s, Engine.get_frames_drawn() - frames, worst * 1000.0,
			get_tree().get_nodes_in_group("enemies").size(), get_tree().get_nodes_in_group("workers").size(),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	get_tree().quit()
