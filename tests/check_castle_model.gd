extends Node
## Burg-Modell (kleine Burgen): stehen Wächter, Schützen, Geschütze und Truhen auf dem Modell?
## Schließt das Gelände an den Mauerfuß an? Burgherr besiegbar? Fotos vor dem Tor. BD_SEED, SHOT_DIR.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().physics_frame
	var space := main.get_world_3d().direct_space_state
	var skip: Array[RID] = []
	for g in main.castle_guns:
		skip.append(g.get_rid())
	for e in get_tree().get_nodes_in_group("enemies"):
		skip.append(e.get_rid())
	var down := func(p: Vector3) -> float:
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 6.0)
		q.collision_mask = 1
		q.exclude = skip
		var hit := space.intersect_ray(q)
		return (p.y - hit.position.y) if hit else 99.0
	for ci in main.caves.size():
		var cave: Dictionary = main.caves[ci]
		if cave.get("style", "") == "royal" or not main.has_method("castle_style"):
			continue
		var model := main.get_node_or_null("Burg%d" % (ci + 1))
		if model == null or not model.name.begins_with("Burg") or model is StaticBody3D:
			continue
		var c := Vector2(cave.center)
		var bad := []
		var n := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			if Vector2(e.global_position.x, e.global_position.z).distance_to(c) < 22.0:
				n += 1
				var g: float = down.call(e.home if e.get("home") != null else e.global_position)
				if absf(g) > 0.8:
					bad.append("%s %.1f at %s" % [e.kind, g, model.to_local(e.global_position) / model.scale.x])
		for g in main.castle_guns:
			if g.castle == ci and absf(down.call(g.position)) > 0.6:
				bad.append("gun %.1f" % down.call(g.position))
		# Gelände um den Mauerfuß: Abstand Boden - Modellfuß (positiv = Gelände höher, negativ = Spalt darunter)
		var st: Dictionary = main.castle_style(cave)
		var R: float = st.r + 1.5
		var gaps := []
		for k in 16:
			var a := k * TAU / 16.0
			var p := c + Vector2(cos(a), sin(a)) * R * 1.05
			gaps.append(snappedf(main.ground_y(p.x, p.y) - model.global_position.y, 0.1))
		print("TEST castle ", ci, " ", cave.style, " enemies=", n, " off-model=", bad, " ground-vs-base=", gaps)
		# Foto vor dem Tor
		var gate: Vector3 = model.global_transform * Vector3(0, 2.0, 16.0)
		var cam: Camera3D = get_viewport().get_camera_3d()
		cam.global_position = gate + Vector3(0, 3, 0)
		cam.look_at(model.global_position + Vector3.UP * 3.0)
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/cmw_%s_%d.png" % [OS.get_environment("BD_SEED"), ci])
	var boss = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_meta("castle") and e.get_meta("castle") == 0:
			boss = e
	if boss:
		boss.take_damage(999999.0)
		await get_tree().create_timer(0.5).timeout
		print("TEST boss0 down, trader=", main.get_node_or_null("Rohstoffhaendler0") != null)
	print("TEST DONE")
	get_tree().quit()
