extends Node
## Langer Spielstand (Kopie in BD_SAVE): FPS, Knotenzahl je Gruppe und was die Zeit frisst.
var main: Node3D
func _process(_d: float) -> void:
	if main:
		main.autosave_t = -1e9   # nie den echten Autosave überschreiben
func _fps(secs: float) -> float:
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	await get_tree().create_timer(secs).timeout
	return (Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0)
func _ready() -> void:
	Game.load_pending = true
	Game.load_path = OS.get_environment("BD_SAVE")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(6.0).timeout
	var groups := {}
	for n in get_tree().root.find_children("*", "", true, false):
		for g in n.get_groups():
			if not str(g).begins_with("_"):
				groups[g] = groups.get(g, 0) + 1
	var top := groups.keys()
	top.sort_custom(func(a, b): return groups[a] > groups[b])
	print("TEST nodes=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " day=", main.day_count, " groups=", top.slice(0, 25).map(func(g): return [g, groups[g]]))
	var sd := OS.get_environment("SHOT_DIR")
	if sd != "":
		get_viewport().get_texture().get_image().save_png(sd + "/imp_view.png")
		var cam := get_viewport().get_camera_3d()
		cam.global_position += Vector3(0, 25, 0)
		cam.rotation.x = -0.25
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png(sd + "/imp_high.png")
		cam.global_position -= Vector3(0, 25, 0)
		cam.rotation.x = 0.0
	print("TEST fps base=", snappedf(await _fps(5.0), 0.1), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " proc_ms=", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000, 0.01), " phys_ms=", snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, 0.01))
	var avg := func():
		var tot := 0.0
		for i in 60:
			await get_tree().process_frame
			tot += Performance.get_monitor(Performance.TIME_PROCESS)
		return snappedf(tot / 60.0 * 1000.0, 0.1)
	await get_tree().create_timer(4.0).timeout
	var tor := get_tree().root.find_children("*", "", true, false).filter(func(n): return n.get_script() and n.get_script().resource_path.get_file() == "torch_flame.gd")
	print("TEST torches awake=", tor.filter(func(n): return n._awake).size(), "/", tor.size(), " fps2=", snappedf(await _fps(5.0), 0.1), " fps3=", snappedf(await _fps(5.0), 0.1))
	var ens := get_tree().get_nodes_in_group("enemies")
	for e in ens.filter(func(e): return not e._asleep):
		var t0 := Time.get_ticks_usec()
		for i in 10:
			e._physics_process(1.0 / 60.0)
		print("TEST awake ", e.kind, " guard=", e.guard, " alerted=", e.alerted, " dist=", snappedf(e.global_position.distance_to(main.player.global_position), 1), " us/tick=", (Time.get_ticks_usec() - t0) / 10, " pos=", e.global_position)
	for rep in 2:
		print("TEST AB on fps=", snappedf(await _fps(4.0), 0.1))
		for e in ens:
			e.process_mode = Node.PROCESS_MODE_DISABLED
		await get_tree().create_timer(0.6).timeout
		print("TEST AB off fps=", snappedf(await _fps(4.0), 0.1), " asleep-now=", ens.filter(func(e): return e._asleep).size())
		for e in ens:
			e.process_mode = Node.PROCESS_MODE_INHERIT
		await get_tree().create_timer(1.5).timeout
	print("TEST asleep=", ens.filter(func(e): return e._asleep).size(), "/", ens.size())
	for e in ens:
		for c in e.get_children():
			c.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.5).timeout
	print("TEST enemy-children-off fps=", snappedf(await _fps(4.0), 0.1))
	for e in ens:
		for c in e.get_children():
			c.process_mode = Node.PROCESS_MODE_INHERIT
		e.set_physics_process(false)
	await get_tree().create_timer(0.5).timeout
	print("TEST enemy-physproc-off fps=", snappedf(await _fps(4.0), 0.1))
	for e in ens:
		e.set_physics_process(true)
	var ek := {}
	for c in ens[0].find_children("*", "", true, false):
		ek[c.get_class()] = ek.get(c.get_class(), 0) + 1
	print("TEST enemy0 subtree ", ek)
	var all := get_tree().root.find_children("*", "", true, false)
	for k in ["enemy.gd", "castle_gun.gd", "spike_trap.gd", "torch_flame.gd", "animal.gd", "crop.gd", "worker.gd", "npc.gd", "merchant.gd", "structure.gd", "landmark.gd", "lava.gd", "pitch_pit.gd", "ambient_fx.gd", "hud.gd", "player.gd"]:
		for n in all:
			if is_instance_valid(n) and n.get_script() and n.get_script().resource_path.get_file() == k:
				n.process_mode = Node.PROCESS_MODE_DISABLED
		await get_tree().create_timer(0.3).timeout
		print("TEST cum-off +", k, " fps=", snappedf(await _fps(3.0), 0.1))
	main.set_process(false)
	main.set_physics_process(false)
	await get_tree().create_timer(0.3).timeout
	print("TEST cum-off +world fps=", snappedf(await _fps(3.0), 0.1))
	for c in main.get_children():
		c.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.3).timeout
	print("TEST cum-off +all children fps=", snappedf(await _fps(3.0), 0.1))
	print("TEST DONE")
	get_tree().quit()
	return
	main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	await get_tree().create_timer(0.5).timeout
	print("TEST shadow2 fps=", snappedf(await _fps(3.0), 0.1), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	main.sun.shadow_enabled = false
	await get_tree().create_timer(0.5).timeout
	print("TEST noshadow fps=", snappedf(await _fps(3.0), 0.1), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	main.sun.shadow_enabled = true
	main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var mon := func(): return " draws=%d prims=%d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
	for g in ["harvest_wood", "harvest_stone", "field_rocks", "pickups", "cacti", "enemies", "foe_guns", "animals"]:
		var ns := get_tree().get_nodes_in_group(g).filter(func(n): return n is Node3D and n.visible)
		for n in ns:
			n.visible = false
		await get_tree().create_timer(0.4).timeout
		print("TEST hide ", g, " (", ns.size(), ") fps=", snappedf(await _fps(2.0), 0.1), mon.call())
		for n in ns:
			n.visible = true
	# Wurzelkinder der Welt nach Klasse: was ist sonst noch da?
	var kinds := {}
	for c in main.get_children():
		var k: String = c.get_class() + ":" + str(c.name).left(10)
		kinds[c.get_class()] = kinds.get(c.get_class(), 0) + 1
	print("TEST world children ", kinds)
	var big := []
	for c in main.get_children():
		if c is Node3D and c.visible and c.get_child_count() == 0 and c is MeshInstance3D and c.mesh:
			big.append([c.mesh.get_faces().size() / 3, str(c.name)])
	big.sort()
	print("TEST biggest meshes ", big.slice(-10))
	print("TEST DONE")
	get_tree().quit()
