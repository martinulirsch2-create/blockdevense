extends Node
## Straßenbrücken: jedes Ende sitzt auf seinem Ufer (keine Luft), das Deck bleibt über dem Wasser. Bilder: SHOT_DIR/roadbridge_N.png
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.hour = 12.0
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var list: Array = main.road_bridges.duplicate()
	list.sort_custom(func(p, q): return absf(p.ya - p.yb) > absf(q.ya - q.yb))
	print("TEST bridges=", list.size())
	var n := 0
	for br in list:
		var d: Vector2 = (br.b - br.a).normalized()
		var s := Vector2(-d.y, d.x)
		var full: float = br.a.distance_to(br.b) + 4.0
		var air := 0.0
		var air_old := 0.0
		for e in [[br.a - d * 2.0, br.ya], [br.b + d * 2.0, br.yb]]:
			for k in [-1.4, 0.0, 1.4]:
				var g: float = main.ground_y(e[0].x + s.x * k, e[0].y + s.y * k)
				air = maxf(air, e[1] - g)
				air_old = maxf(air_old, br.y - 0.25 - g)
		var low := INF   # kleinster Abstand Deck zu Wasser
		var bury := 0.0   # Boden über dem Deck
		var t := 0.0
		while t <= full:
			var p: Vector2 = br.a - d * 2.0 + d * t
			var deck: float = main.bridge_y(p.x, p.y)
			var wl: float = main.water_level(p.x, p.y)
			if wl > -100.0:
				low = minf(low, deck - wl)
			bury = maxf(bury, main.ground_y(p.x, p.y) - deck)
			t += 0.5
		print("TEST bruecke %s len=%.1f gefaelle=%.2f luft=%.2f frueher=%.2f wasser=%.2f boden_ueber=%.2f %s" % [br.a.round(), full, br.yb - br.ya, air, air_old, low, bury, "OK" if air < 0.3 and low > 0.0 and bury < 0.4 else "FEHLER"])
		if n < 4:
			var m: Vector2 = (br.a + br.b) * 0.5
			main.player.global_position = Vector3(m.x, main.bridge_y(m.x, m.y) + 0.5, m.y)
			cam.global_position = Vector3(m.x + s.x * 9 - d.x * 3, maxf(br.ya, br.yb) + 3.0, m.y + s.y * 9 - d.y * 3)
			cam.look_at(Vector3(m.x, (br.ya + br.yb) * 0.5, m.y))
			await get_tree().create_timer(2.5).timeout
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/roadbridge_%d.png" % n)
			var low_y: float = main.player.global_position.y
			print("TEST spieler_ueber_deck=%.2f" % (low_y - main.bridge_y(main.player.global_position.x, main.player.global_position.z)))
			n += 1
	print("TEST DONE")
	get_tree().quit()
