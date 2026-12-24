extends "res://tests/check_raid.gd"
## Balance: ausgebautes Dorf (Mauerring mit Toren, 6 Geschütze, 5 Krieger) übersteht NIGHTS="4,7,10"; Verluste je Nacht. GOALS=0: ohne eigene Ziele der Trupps.

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.pause_menu._unlock_all()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 12.0
	m.player.hp = 1e9
	m.player.global_position = Vector3(4, m.h_at(4, 4) + 1.0, 4)   # am Feuer: die Krieger stehen bei ihm
	m.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x, t.global_position.z).length() < 34.0:
				t.free()
	m.get_node("Camp/Totem").grown(3, true)   # bis dahin hat man es ausgebaut
	var n := 0
	for a in 160:   # Ring bei 27 m, vier Tore
		var p := Vector2.from_angle(a * TAU / 160.0) * 27.0
		var c := Vector3i(floori(p.x), 0, floori(p.y))
		c.y = m.h_at(c.x, c.z)
		if m.can_place("stone_wall", c, Vector3(999, 0, 999)):
			m.place_structure("stone_wall", c, 0)
			n += 1
	var depot := put("ammo_depot", 6, 10)
	var guns := []
	for a in 6:
		var p := Vector2.from_angle(a * TAU / 6.0 + 0.3) * 20.0
		var g := put("ballista", int(p.x), int(p.y))
		guns.append(g)
		put("ammo_box", int(p.x) + 1, int(p.y) + 1)
	depot.inv.add(guns[0].ammo_id(), 900)
	for g in guns:
		var b = g._box()
		if b:
			b.inv.add(g.ammo_id(), 200)
	put("hut", -10, 8)
	put("hut", -12, -4)
	var food := put("food_storage", 12, 2)
	food.inv.add("bread", 60)
	var farm := put("farmhouse", 4, -12)
	farm.set_meta("herd", {"chicken": 10, "feed": 9.0})
	put("watchtower", -4, 14)
	for i in 6:
		m.spawn_worker("G%d" % i, {}, true).set_job("ballista", true)
	for i in 5:
		var k = m.spawn_worker("K%d" % i, {}, true)
		k.set_job("warrior", true)
		k.gear.weapon = "iron_sword"
	await get_tree().create_timer(3.0).timeout
	print("TEST Mauern ", n, " Geschütze ", guns.size())
	var goals: bool = OS.get_environment("GOALS") != "0"
	for night in Array(OS.get_environment("NIGHTS").split(",")).map(func(x): return int(x)):
		for s in get_tree().get_nodes_in_group("structures"):
			s.hp = s.max_hp
		var tot = m.get_node("Camp/Totem")
		tot.hp = tot.max_hp
		var had := get_tree().get_nodes_in_group("structures").size()
		var folk := get_tree().get_nodes_in_group("workers").size()
		m.wave = night - 1
		m.day_count = night
		m.raid.lost = {}
		m.hour = 0.0
		if not goals:
			for t in m.raid.plan(night):
				t.want = ""
		m._start_wave()
		Engine.time_scale = 4.0
		Engine.physics_ticks_per_second = 120
		var t := 0.0
		var low := 1.0
		var manned := 0
		while t < 330.0:
			await get_tree().create_timer(1.0).timeout
			t += 1.0
			m.hour = 1.0
			manned = maxi(manned, guns.filter(func(g): return is_instance_valid(g) and g.operator != null).size())
			var near: Node3D = null   # der Spieler: Schwert am Signalfeuer, 45 Schaden je Sekunde
			for e in get_tree().get_nodes_in_group("wave_foes"):
				if e.hp > 0 and Vector2(e.global_position.x, e.global_position.z).length() < 12.0:
					near = e
			if near:
				near.take_damage(45.0)
			low = minf(low, tot.hp / tot.max_hp)
			if int(t) % 20 == 0:
				var kinds := {}
				for e in get_tree().get_nodes_in_group("wave_foes"):
					var r := Vector2(e.global_position.x, e.global_position.z).length()
					var where: String = e.kind + (" innen" if r < 12.0 else (" Hof" if r < 26.0 else ""))
					kinds[where] = kinds.get(where, 0) + 1
				print("TEST   %d s Feuer %d %% Leute %d %s" % [t, roundi(100.0 * tot.hp / tot.max_hp), get_tree().get_nodes_in_group("workers").size(), kinds])
			for w in get_tree().get_nodes_in_group("workers"):
				w.hunger = 100.0
				w.thirst = 100.0
			if tot.hp <= 0 or t > 60.0 and get_tree().get_nodes_in_group("wave_foes").is_empty():
				break
		var hurt := get_tree().get_nodes_in_group("structures").filter(func(s): return s.hp < s.max_hp * 0.95).size()
		print("TEST Nacht %d %s: %d s, Feuer min %d %%, Bauten weg %d, beschädigt %d, Leute weg %d, besetzt %d, übrig %d, Verluste %s" % [night, m.wave_title, t, roundi(low * 100), had - get_tree().get_nodes_in_group("structures").size(),
			hurt, folk - get_tree().get_nodes_in_group("workers").size(), manned, get_tree().get_nodes_in_group("wave_foes").size(), m.raid.lost])
		if t > 320.0:
			for e in get_tree().get_nodes_in_group("wave_foes"):
				print("TEST hängt ", e.kind, " ", e.global_position.round(), " Ziel ", e._tgt, " raid ", e.raid, " Weg ", e.path_pts.size(), " gefunden ", e.path_found, " Mauer ", e.wall_goal, " rally ", e.rally, " v ", e.velocity.round(), " flieht ", e.flee_t, " tempo ", e.speed)
		if tot.hp <= 0:
			tot.hp = tot.max_hp
			m.game_over = false
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		await get_tree().create_timer(2.0).timeout
	print("TEST DONE")
	get_tree().quit()
