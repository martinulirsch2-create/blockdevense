extends Node
## Bildrate in der großen Höhle: je Raum erste halbe Sekunde (Gegner erscheinen) und danach; längste Bilder.
func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	var bc: Node = m.bigcave
	bc._settle()
	bc.enter(0)
	await get_tree().create_timer(2.0).timeout
	m.player.set_physics_process(false)
	var P: Dictionary = bc.sites[0].pts
	for k in ["P_hall", "P_n2", "P_mid", "P_f2", "P_wood", "P_crypt", "P_grot"]:
		m.player.hp = 1e7
		m.player.global_position = P[k] + Vector3.UP * 0.3
		for phase in 2:
			var worst := 0.0
			var n := 0
			var phys := 0.0
			var proc := 0.0
			var t0 := Time.get_ticks_usec()
			var last := t0
			while Time.get_ticks_usec() - t0 < (1200000 if phase == 0 else 2500000):
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				worst = maxf(worst, (now - last) / 1000.0)
				last = now
				n += 1
				phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
				proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			print("TEST %s %s fps %d schlimmstes %d ms physik %.1f prozess %.1f gegner %d zeichnen %d" % [k, ["ankunft", "danach"][phase], n * 1e6 / (last - t0), worst, phys / n, proc / n, bc.sites[0].foes.size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	var foes: Array = bc.sites[0].foes.values().filter(func(e): return is_instance_valid(e))
	var measure := func(what: String) -> void:
		await get_tree().create_timer(0.4).timeout
		var sum := 0.0
		for f in 40:
			await get_tree().physics_frame
			sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		print("TEST ohne %s: physik %.1f ms" % [what, sum / 40.0])
	await measure.call("nichts")
	for e in foes:
		if e.has_node("HitBody"):
			e.get_node("HitBody").set_physics_process(false)
	await measure.call("Trefferkaesten")
	for e in foes:
		e.set_physics_process(false)
	await measure.call("Gegner")
	for e in foes:
		e.set_physics_process(false)
		if e.anim:
			e.anim.active = false
	await measure.call("Animation")
	for w in get_tree().get_nodes_in_group("workers") + get_tree().get_nodes_in_group("animals"):
		w.process_mode = Node.PROCESS_MODE_DISABLED
	await measure.call("Tiere")
	m.set_physics_process(false)
	await measure.call("Welt")
	get_tree().quit()
