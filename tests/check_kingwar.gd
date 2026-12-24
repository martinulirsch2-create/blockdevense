extends "res://tests/check_raid.gd"
## Kriegführung der vier Könige (rival.gd STYLE), Diebesgut, Rückzug; dazu die Erinnerung der Gegner an Todesstellen (nav_dread).

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 10.0
	m.day_count = 7
	m.player.hp = 1e6
	m.player.global_position = Vector3(3, m.CAMP_H + 1, 60)
	m.player.set_physics_process(false)
	Game.notified.connect(func(t): print("TEST meldung ", t))
	# Todesstelle: der Weg von Osten führt danach außen herum, für Skelette nicht
	var from := Vector3(40.5, m.ground_y(40.5, 0.5), 0.5)
	var to := Vector3(8.5, m.ground_y(8.5, 0.5), 0.5)
	var mid := Vector2.ZERO
	var first := []
	for wary in [false, true]:
		if wary:
			for k in 6:
				for dx in [-3, 0, 3]:
					for dz in [-3, 0, 3]:
						m.note_death(Vector3(mid.x + dx, 0, mid.y + dz))
		m.path_wary = wary
		m._nav_obstacles()
		var r: Dictionary = m.enemy_path(from, to, 1.0, 1.0)
		m.path_wary = false
		var close := 0
		var at := Vector2(from.x, from.z)
		for q in r.pts:   # Strecke abtasten: wie viel davon liegt im Todesfeld?
			var b := Vector2(q.x, q.z)
			for s in 20:
				if m.dread_at(Vector2i(at.lerp(b, s / 20.0).floor())) >= 3.0:
					close += 1
			at = b
		if not wary:
			at = Vector2(from.x, from.z)
			for q in r.pts:   # Mitte der ersten Strecke: dorthin kommt gleich das Todesfeld
				var b := Vector2(q.x, q.z)
				for s in 20:
					var c := at.lerp(b, s / 20.0)
					if absf(c.length() - 24.0) < 1.0:
						mid = c
				at = b
			first = r.pts
		else:
			at = Vector2(from.x, from.z)
			var old := 0
			for q in first:
				var b := Vector2(q.x, q.z)
				for s in 20:
					if m.dread_at(Vector2i(at.lerp(b, s / 20.0).floor())) >= 3.0:
						old += 1
				at = b
			print("TEST der alte Weg führte ", old, " Schritte durchs Todesfeld")
		print("TEST vorsichtig=", wary, " Punkte=", r.pts.size(), " Schritte im Todesfeld=", close, " gefunden=", r.found)
	m.nav_dread.clear()
	var food := put("food_storage", 12, 8)
	food.inv.add("bread", 30)
	var store := put("storage", -12, -8)
	store.inv.add("wood", 60)
	put("hut", -14, 6)
	put("ballista", -10, -14)
	for i in m.rivals.camps.size():
		m.rivals.camps[i].at = m.rivals.camps[i].at
		m.rivals._send(i, 5)
		var men: Array = m.rivals._party[i].duplicate()
		print("TEST König ", i, " Seiten=", m.rivals.camps[i].sides.map(func(a): return m.rivals._side(Vector2.from_angle(a))), " Ziele=", men.map(func(e): return e.raid))
		for e in men:   # kürzerer Anmarsch
			var d := Vector2(e.global_position.x, e.global_position.z).normalized() * 34.0
			e.global_position = Vector3(d.x + randf(), m.ground_y(d.x, d.y) + 0.6, d.y + randf())
		Engine.time_scale = 3.0
		var t := 0
		while t < 90 and men.any(func(e): return is_instance_valid(e) and e.hp > 0):
			await get_tree().create_timer(1.0).timeout
			t += 1
			m.hour = 10.0
			m.wave_near = false
			if t == 20 and i in [0, 1]:   # zwei Drittel fallen
				for k in 3:
					if is_instance_valid(men[k]):
						men[k].take_damage(1e5)
			if t % 5 == 0:
				m.rivals._withdraw(i)
		Engine.time_scale = 1.0
		print("TEST König %d nach %d s: noch da %d, heim %d, Brot %s, Holz %s" % [i, t, men.filter(func(e): return is_instance_valid(e)).size(),
			men.filter(func(e): return is_instance_valid(e) and e.has_meta("back")).size(), food.inv.count("bread") if is_instance_valid(food) else "-", store.inv.count("wood") if is_instance_valid(store) else "-"])
		for e in men:
			if is_instance_valid(e):
				e.queue_free()
		m.rivals._party[i].clear()
	print("TEST DONE")
	get_tree().quit()
