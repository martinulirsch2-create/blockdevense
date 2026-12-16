extends Node
## FPS-Messung: Grundwert, dann einzelne Bremsen abschalten (jeweils 4 s messen).
var main: Node3D

func _measure(label: String) -> void:
	await get_tree().create_timer(1.0).timeout
	var f := 0
	var tp := 0.0
	var tph := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000:
		await get_tree().process_frame
		f += 1
		tp += Performance.get_monitor(Performance.TIME_PROCESS)
		tph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("PERF %-28s fps=%5.1f  process=%5.1f ms  physics=%5.1f ms  draws=%d  objs=%d  nodes=%d  prims=%dk" % [label, f / secs, tp / f * 1000.0, tph / f * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

func _set_group(g: String, on: bool) -> void:
	for n in get_tree().get_nodes_in_group(g):
		n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED

func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	main.trickle_timer = 99999.0
	var p = main.player
	p.global_position = Vector3(3, main.CAMP_H + 1.0, 8)
	await _measure("lager")
	var grid := {}
	for t in main.find_children("*", "StaticBody3D", true, false):
		if t.get_script() and str(t.get_script().resource_path).ends_with("tree.gd") and t.get("item") == "wood":
			var d: float = t.global_position.length()
			if d > 60.0 and d < 120.0:
				var k := Vector2i(floori(t.global_position.x / 15.0), floori(t.global_position.z / 15.0))
				grid[k] = grid.get(k, []) + [t]
	var bk = null
	for k in grid:
		if bk == null or grid[k].size() > grid[bk].size():
			bk = k
	var best: Node3D = grid[bk][0]
	best.set_meta("_n", grid[bk].size())
	var tp: Vector3 = best.global_position + Vector3(2.5, 0, 0)
	p.global_position = Vector3(tp.x, main.h_at(tp.x, tp.z) + 1.5, tp.z)
	print("PERF wald bei ", p.global_position, " baeume im umkreis 15 m: ", best.get_meta("_n"))
	await _measure("wald")
	p.rotation.y += PI / 2
	await _measure("wald gedreht")
	get_viewport().scaling_3d_scale = 0.7
	await _measure("wald 3d 70%")
	get_viewport().scaling_3d_scale = Game.settings.res3d
	var dir := OS.get_environment("SHOT_DIR")
	if dir != "":
		for h in [10.0, 18.5, 22.0]:
			main.hour = h
			await get_tree().create_timer(1.5).timeout
			get_viewport().get_texture().get_image().save_png("%s/perf_%s_%d.png" % [dir, OS.get_environment("TAG"), int(h)])
	print("TEST DONE")
	get_tree().quit()
