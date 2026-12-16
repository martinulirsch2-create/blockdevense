extends Node
## Holzfäller: Holz je Spielminute (Echtzeit-Minute) bei Wald nahe am Lager. Mehrere Fertigkeiten/Werkzeuge.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 9.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(1.0).timeout
	var near := 999.0
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.item == "wood":
			near = minf(near, Vector2(t.global_position.x, t.global_position.z).length())
	print("TEST nearest tree ", near)
	var sc := Vector3i(6, 0, 6)
	sc.y = main.anchor_height("storage", sc)
	main.place_structure("storage", sc, 0)
	var ws := []
	var tp := Vector2.ZERO
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var q := Vector2(t.global_position.x, t.global_position.z)
		if t.item == "wood" and q.length() > 12.0 and (tp == Vector2.ZERO or q.length() < tp.length()):
			tp = q
	for cfg in [["hand_axe", 3], ["hand_axe", 5], ["axe", 5], ["axe", 8]]:
		var w = main.spawn_worker("W%s%d" % cfg, {"accuracy": 5, "speed": 5, "wood": cfg[1], "stone": 3, "farm": 2, "craft": 2})
		w.set_job("wood", true, true)
		w.gear.tool = cfg[0]
		w.set_area({"circle": tp, "r": 35.0})
		ws.append(w)
	Engine.time_scale = 4.0
	var del := [0, 0, 0, 0]
	var last := [0, 0, 0, 0]
	var T := 360.0   # 6 Spielminuten
	var el := 0.0
	while el < T:
		await get_tree().create_timer(0.25).timeout
		el += 0.25
		for i in ws.size():
			var c: int = ws[i].carry.get("wood", 0)
			if c < last[i]:
				del[i] += last[i] - c
			last[i] = c
		if int(el * 4) % 120 == 0:
			print("TEST t=", el, " ", ws[0].activity(), " | ", ws[2].activity(), " job=", ws[2].job)
	Engine.time_scale = 1.0
	for i in ws.size():
		print("TEST ", ws[i].worker_name, " stats.wood=", ws[i].stats.wood, " per_min=", (del[i] + last[i]) / (T / 60.0), " delivered_only=", del[i] / (T / 60.0))
	print("TEST DONE")
	get_tree().quit()
