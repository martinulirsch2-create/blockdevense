extends Node
## Leistungsmessung: Bildrate, Zeichenaufrufe, Objekte, Dreiecke; zählt Knoten nach Art und Gruppen.

func _mon() -> String:
	return "fps=%d draws=%d objs=%d prims=%dk  cpu_ms=%.1f" % [Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0]


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	print("PERF load_ms=", Time.get_ticks_msec() - t0)
	main.hour = 12.0
	await get_tree().create_timer(3.0).timeout
	var p = main.player
	var counts := {}
	var tris := {}
	var lights := 0
	var shadow_lights := 0
	var nodes := 0
	for n in main.find_children("*", "", true, false):
		nodes += 1
		var c := n.get_class()
		if n is MeshInstance3D and n.mesh:
			var key := String(n.get_parent().name).left(18) if n.get_script() == null else c
			key = c + ":" + (n.mesh.resource_path.get_file() if n.mesh.resource_path != "" else String(n.name).left(14))
			counts[key] = counts.get(key, 0) + 1
		elif n is MultiMeshInstance3D:
			counts["MultiMesh:" + String(n.name).left(16)] = counts.get("MultiMesh:" + String(n.name).left(16), 0) + 1
		if n is Light3D:
			lights += 1
			if n.shadow_enabled:
				shadow_lights += 1
		if n is GPUParticles3D or n is CPUParticles3D:
			counts["Particles"] = counts.get("Particles", 0) + 1
	print("PERF nodes=", nodes, " lights=", lights, " shadow_lights=", shadow_lights)
	var arr := counts.keys()
	arr.sort_custom(func(a, b): return counts[a] > counts[b])
	for k in arr.slice(0, 25):
		print("PERF count ", counts[k], "  ", k)
	print("PERF groups enemies=", get_tree().get_nodes_in_group("enemies").size())
	for view in [["camp", p.global_position, 0.0], ["turn", p.global_position, PI], ["high", p.global_position + Vector3(0, 40, 0), 0.0]]:
		p.global_position = view[1]
		p.rotation.y = view[2]
		await get_tree().create_timer(2.0).timeout
		print("PERF ", view[0], " ", _mon())
	# Anteil je Gruppe: ausblenden, messen, wieder einblenden
	p.global_position = main.player.global_position
	p.rotation.y = 0.0
	var cats := {
		"enemies": get_tree().get_nodes_in_group("enemies"),
		"primitive boxes/spheres": main.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n.mesh is PrimitiveMesh),
		"generated arraymesh": main.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n.mesh is ArrayMesh and n.mesh.resource_path == ""),
		"stick/pebble": main.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n.mesh and (n.mesh.resource_path.contains("stick.glb") or n.mesh.resource_path.contains("pebble.glb"))),
		"multimesh": main.find_children("*", "MultiMeshInstance3D", true, false),
		"particles": main.find_children("*", "GPUParticles3D", true, false) + main.find_children("*", "CPUParticles3D", true, false),
	}
	await get_tree().create_timer(1.0).timeout
	print("PERF base ", _mon())
	for k in cats:
		cats[k] = cats[k].filter(func(n): return is_instance_valid(n))
		for n in cats[k]:
			n.visible = false
		await get_tree().create_timer(1.0).timeout
		print("PERF without ", k, " (", cats[k].size(), ") ", _mon())
		for n in cats[k]:
			if is_instance_valid(n):
				n.visible = true
	# erzeugte Netze nach Elternknoten zusammengefasst
	var grp := {}
	for n in main.find_children("*", "MeshInstance3D", true, false):
		if n.mesh is ArrayMesh and n.mesh.resource_path == "" or n.mesh is PrimitiveMesh:
			var par := String(n.get_parent().name)
			par = par.left(par.find("@")) if par.find("@") > 0 else par.left(14)
			var key2 := ("PRIM " if n.mesh is PrimitiveMesh else "GEN ") + par + (" rng" if n.visibility_range_end > 0 else "")
			if not grp.has(key2):
				grp[key2] = [0, 0]
			grp[key2][0] += 1
			grp[key2][1] += n.mesh.get_faces().size() / 3
	var ks := grp.keys()
	ks.sort_custom(func(a, b): return grp[a][1] > grp[b][1])
	for k in ks.slice(0, 22):
		print("PERF grp ", k, " n=", grp[k][0], " tris=", grp[k][1])
	print("PERF time phys_ms=", Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, " proc_ms=", Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	# Gelände: größte Einzelnetze
	var big := main.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n.mesh and n.mesh.get_surface_count() > 0)
	big.sort_custom(func(a, b): return a.mesh.get_faces().size() > b.mesh.get_faces().size())
	for n in big.slice(0, 12):
		print("PERF big ", n.mesh.get_faces().size() / 3, " tris  ", n.get_path().get_concatenated_names().right(60), " range_end=", n.visibility_range_end)
	# Profil: welche Skripte kosten in _process am meisten? grob über Gruppen
	print("PERF static_mem_MB=", Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		" vram_MB=", Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		" phys_active=", Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		" phys_pairs=", Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))
	get_tree().quit()
