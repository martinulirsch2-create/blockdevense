extends Node
## Balance: wie viel Schaden nimmt das Totem in Nacht NIGHT, wenn GUARDS Türme (je 22 Schaden/s, 26 m) und ein Spieler (45/s, 12 m) verteidigen?
## GUARDS=-1: niemand verteidigt.

func _ready() -> void:
	var n := int(OS.get_environment("NIGHT"))
	var guards := int(OS.get_environment("GUARDS"))
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 1e9
	main.autosave_t = -1e9
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	p.set_physics_process(false)
	p.global_position = Vector3(0, 60, 0)
	var tot = main.get_node("Camp/Totem")
	tot.max_hp = 1e6
	tot.hp = 1e6
	tot.regen = 0.0
	main.hour = 0.0
	main.day_count = n
	main.wave = n - 1
	main._start_wave()
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 120
	var spots := []
	for i in maxi(0, guards):
		var a := TAU * i / guards
		spots.append([Vector3(cos(a) * 9.0, 3, sin(a) * 9.0), 26.0, 22.0])
	if guards >= 0:
		spots.append([Vector3(0, 3, 0), 12.0, 45.0])
	var t := 0.0
	var first := -1.0
	var marks := {}
	var peak := 0
	var last := 1e6
	var top := 0.0
	var seen := {}
	while t < 260.0:
		await get_tree().create_timer(0.5).timeout   # Spielzeit
		t += 0.5
		main.hour = 1.0
		var foes := get_tree().get_nodes_in_group("wave_foes").filter(func(e): return e.hp > 0)
		for e in foes:
			seen[e.get_instance_id()] = e.kind
		peak = maxi(peak, foes.size())
		for s in spots:
			var best = null
			var bd: float = s[1]
			for e in foes:
				var d: float = Vector2(e.global_position.x - s[0].x, e.global_position.z - s[0].z).length()
				if e.hp > 0 and d < bd:
					bd = d
					best = e
			if best:
				best.take_damage(s[2] * 0.5)
		var lost: float = 1e6 - tot.hp
		top = maxf(top, (last - tot.hp) / 0.5)
		last = tot.hp
		if lost > 0 and first < 0:
			first = t
		for m in [500, 1000, 2000]:
			if lost >= m and not marks.has(m):
				marks[m] = snappedf(t - first, 0.5)
		if main.wave_alive <= 0 and foes.is_empty():
			break
	print("TEST nacht=", n, " tuerme=", guards, " gegner=", seen.size(), " gleichzeitig=", peak, " ende=", t, " erster treffer=", first, " schaden=", roundi(1e6 - tot.hp), " spitze/s=", roundi(top), " s bis ", marks, " ", main.wave_title, " alive=", main.wave_alive, " übrig=", get_tree().get_nodes_in_group("wave_foes").filter(func(e): return e.hp > 0).slice(0, 5).map(func(e): return [e.kind, Vector3i(e.global_position), roundi(e.hp)]))
	print("TEST DONE")
	get_tree().quit()
