extends Node
## Steinhauer an jeder Höhle: kommt er hinein bis zur Steinquelle und mit Steinen wieder heraus?
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	main.trickle_timer = 99999.0
	main.place_structure("storage", main.plot_cell("storage"), 0)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	Engine.time_scale = 3.0
	var p = main.player
	var only := int(OS.get_environment("MINE")) if OS.get_environment("MINE") != "" else -1
	for mi in main.mines.size():
		if only >= 0 and mi != only:
			continue
		var m: Dictionary = main.mines[mi]
		var door: Vector3 = main.mine_door(m)
		var md := Vector3(m.dir.x, 0, m.dir.y)
		p.global_position = door - md * 3 + Vector3.UP * 1.5   # Kollision der Gegend laden
		await get_tree().create_timer(2.0).timeout
		var w = main.spawn_worker("Test%d" % mi, {"stone": 5, "speed": 5}, true)
		w.global_position = Vector3(door.x, main.ground_y(door.x - md.x * 10, door.z - md.z * 10) + 0.3, door.z) - md * 10
		w.gear.tool = "pickaxe"
		w.set_job("stone", true)
		w.set_area({"mine": mi})
		var deepest := -1
		var out_again := false
		var stuck_log := []
		var last: Vector3 = w.global_position
		var still := 0.0
		for t in (200 if only >= 0 else 90):   # 60 x 1 s (x3 Zeitraffer = 3 min Spielzeit)
			await get_tree().create_timer(1.0 * Engine.time_scale).timeout
			var q: Vector2i = Vector2i(floori(w.global_position.x), floori(w.global_position.z))
			var idx: int = m.index.get(q, -1)
			if not main.in_mine(w.global_position).is_empty():
				deepest = maxi(deepest, idx)
			elif deepest >= 0 and w._carried() > 0:
				out_again = true
			if (only >= 0 or OS.get_environment("VERB") != "") and t % 5 == 0:
				var tg = w.target
				var tp: Vector3 = tg.global_position if is_instance_valid(tg) else Vector3.INF
				print("TEST t%d idx%d %s %s ziel %s wp %s route %s deliver %s" % [t, idx, w.global_position.snapped(Vector3.ONE * 0.1), w.activity(), tp.snapped(Vector3.ONE * 0.1), w.mine_wp.snapped(Vector3.ONE * 0.1), main.route(w.global_position, tp).snapped(Vector3.ONE * 0.1) if tp != Vector3.INF else "-", w.delivering])
			if w.global_position.distance_to(last) < 0.3:
				still += 1.0
				if still == 4.0:
					stuck_log.append("t%d idx%d %s (%s)" % [t, idx, w.global_position.snapped(Vector3.ONE * 0.1), w.activity()])
			else:
				still = 0.0
			last = w.global_position
			if out_again:
				break
		print("TEST mine %d: Gang %d Felder, tiefster Index %d, mit Steinen (%d) wieder draußen=%s, steckte fest: %s" % [mi, m.path.size(), deepest, w._carried(), out_again, stuck_log])
		if is_instance_valid(w.target):
			print("TEST   Ziel ", w.target.name, " ", w.target.global_position.snapped(Vector3.ONE * 0.1), " Abstand ", snappedf(w.global_position.distance_to(w.target.global_position), 0.1), " hp ", w.target.hp, " mine ", w.target.get_meta("mine", -1), " work_t ", snappedf(w.work_t, 0.01))
		w.queue_free()
	print("TEST DONE")
	get_tree().quit()
