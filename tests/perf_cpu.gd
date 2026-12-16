extends Node
## Rechenzeit je Gruppe: Verarbeitung abschalten und Prozess-/Physikzeit vergleichen.

func _avg(main) -> String:
	var p := 0.0
	var ph := 0.0
	for i in 60:
		await get_tree().process_frame
		p += Performance.get_monitor(Performance.TIME_PROCESS)
		ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	return "proc=%.2fms phys=%.2fms fps=%d" % [p / 60 * 1000, ph / 60 * 1000, Engine.get_frames_per_second()]


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	await get_tree().create_timer(3.0).timeout
	print("CPU base ", await _avg(main))
	var groups := {
		"enemies": get_tree().get_nodes_in_group("enemies"),
		"torch_flames": main.find_children("*", "Node3D", true, false).filter(func(n): return n.get_script() == preload("res://scripts/torch_flame.gd")),
		"animals": main.find_children("*", "CharacterBody3D", true, false).filter(func(n): return n.get_script() == preload("res://scripts/animal.gd")),
		"workers+npcs": get_tree().get_nodes_in_group("workers") + main.find_children("*", "", true, false).filter(func(n): return n.get_script() == preload("res://scripts/npc.gd")),
		"ambient_fx": main.find_children("*", "", true, false).filter(func(n): return n.get_script() == preload("res://scripts/ambient_fx.gd")),
		"anim_players": main.find_children("*", "AnimationPlayer", true, false),
	}
	for k in groups:
		var arr: Array = groups[k].filter(func(n): return is_instance_valid(n))
		for n in arr:
			n.process_mode = Node.PROCESS_MODE_DISABLED
		print("CPU without ", k, " (", arr.size(), ") ", await _avg(main))
		for n in arr:
			if is_instance_valid(n):
				n.process_mode = Node.PROCESS_MODE_INHERIT
	print("CPU main_only process off: ")
	main.set_process(false)
	print("CPU without world._process ", await _avg(main))
	get_tree().quit()
