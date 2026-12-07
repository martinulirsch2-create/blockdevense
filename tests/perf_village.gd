extends Node
## Leistungstest Dorf: viele Bauwerke und Arbeiter, die tagsüber herumlaufen; misst die Bildzeit.

var main: Node3D


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	main.day_count = 2
	main.hour = 8.0
	main.player.hp = 1.0e6
	main.player.set_physics_process(false)
	var placed := {}
	var mode := OS.get_environment("PERF_MODE")
	var want := ["hut", "hut", "hut", "hut", "hut", "hut", "hut", "hut", "hut", "hut", "hut", "hut", "storage", "food_storage", "oven", "workbench", "well", "watchtower"]
	var r := 7.0
	var a := 0.0
	if mode == "empty" or mode == "workers":
		want = []
	for id in want:
		var ok := false
		for tries in 200:
			a += 0.37
			r += 0.08
			var x := roundi(cos(a) * r)
			var z := roundi(sin(a) * r)
			var cell := Vector3i(x, main.h_at(x, z), z)
			if main.can_place(id, cell, Vector3(999, 0, 999)):
				main.place_structure(id, cell, 0)
				placed[id] = placed.get(id, 0) + 1
				ok = true
				break
		if not ok:
			print("TEST perfv could not place ", id)
	for i in (0 if mode in ["empty", "workers"] else 120):
		var aa := i * TAU / 120.0
		var x := roundi(cos(aa) * 24.0)
		var z := roundi(sin(aa) * 24.0)
		var cell := Vector3i(x, main.h_at(x, z), z)
		if not main.structures.has(cell):
			main.place_structure("palisade", cell, 0)
	var jobs := ["wood", "stone", "farm", "fish", "cook", "wood", "stone", "farm", "wood", "stone", "fish", "farm"]
	if mode in ["empty", "build"]:
		jobs = []
	for i in jobs.size():
		var w = main.spawn_worker("W%d" % i, {}, true)
		w.global_position = Vector3(randf_range(-4, 4), main.CAMP_H + 1.0, randf_range(-4, 4))
		w.set_job(jobs[i], true)
	print("TEST perfv placed=", placed, " structs=", main.structures.size(), " workers=", get_tree().get_nodes_in_group("workers").size())
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(0, main.CAMP_H + 14.0, 22)
	cam.look_at(Vector3(0, main.CAMP_H, 0))
	cam.current = true
	var secs := int(OS.get_environment("PERF_SECS")) if OS.get_environment("PERF_SECS") != "" else 30
	for s in secs:
		var frames := Engine.get_frames_drawn()
		var worst := 0.0
		var t := 0.0
		while t < 1.0:
			await get_tree().process_frame
			var d := get_process_delta_time()
			worst = maxf(worst, d)
			t += d
		var extra := str(main.prof) if "prof" in main else ""
		if "prof" in main:
			main.prof.clear()
		var W = load("res://scripts/worker.gd")
		if "prof" in W:
			extra = " " + str(W.prof)
			W.prof.clear()
		print("TEST perfv s=%d fps=%d worst_ms=%d nodes=%d phys_ms=%.1f proc_ms=%.1f draw=%d prims=%d%s" % [s, Engine.get_frames_drawn() - frames, worst * 1000.0,
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), extra])
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/perfv.png")
	get_tree().quit()
