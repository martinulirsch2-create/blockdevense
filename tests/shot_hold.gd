extends Node
## Sichtbarer Test: Linksklick halten baut durchgehend ab, erster See 50 m vom Lager,
## Bäume nur auf Gras, vor der ersten Welle kommen keine Gegner.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var p = main.player
	# Seen
	var d := []
	for l in main.lakes:
		d.append(int(round(Vector2(l.center).length())))
	print("TEST lake distances ", d)
	# Bäume nur auf Gras
	var bad := 0
	var n := 0
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var x := floori(t.global_position.x)
		var z := floori(t.global_position.z)
		n += 1
		if not main.is_grass(x, z):
			bad += 1
	print("TEST trees=", n, " not on grass=", bad)
	# Keine Gegner vor der ersten Welle
	Game.has_axe = true
	Game.waves_done = 0
	main.trickle_timer = 0.0
	var e0: int = get_tree().get_nodes_in_group("enemies").size()
	for i in 10:
		await get_tree().physics_frame
	print("TEST before wave 1: new enemies=", get_tree().get_nodes_in_group("enemies").size() - e0)
	Game.waves_done = 1
	main.trickle_timer = 0.0
	for i in 10:
		await get_tree().physics_frame
	print("TEST after wave 1: new enemies=", get_tree().get_nodes_in_group("enemies").size() - e0)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.trickle_timer = 9999.0
	# Linksklick halten
	var tree: Node3D = null
	var best := INF
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var dd: float = t.global_position.distance_to(p.global_position)
		if dd < best:
			best = dd
			tree = t
	var tp := tree.global_position
	p.global_position = tp + Vector3(0, 0, 1.8)
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0
	Game.set_hotbar_slot(0, "axe")
	Game.select_slot(0)
	p.stamina = 999.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var wood0: int = Game.count("wood")
	Input.action_press("attack")
	for i in 480:
		p.stamina = 999.0
		p.global_position = Vector3(tp.x, p.global_position.y, tp.z + 1.8)
		p.cam.look_at(tp + Vector3.UP * 1.2)
		await get_tree().physics_frame
	Input.action_release("attack")
	print("TEST hold 8s: wood +", Game.count("wood") - wood0, " hits=", tree.hits if is_instance_valid(tree) else -1, " prog=", tree.prog if is_instance_valid(tree) else -1.0)
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
