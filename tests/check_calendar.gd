extends Node
## Kalender: Was fällt über 36 Tage auf welchen Tag? Kein Tag mit zwei Überfällen, genug ruhige Tage. DIFF = Stufe (Vorgabe Normal).
var m


func w(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(2.0)
	var diff := OS.get_environment("DIFF") if OS.get_environment("DIFF") != "" else "Normal"
	for d in Game.DIFFICULTIES:
		if d[0] == diff:
			Game.rules.merge(d[1], true)
	m.trickle_timer = 9999.0
	Game.player_class = "bauer"
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	Game.set_ui_open(false)
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(0, 60, 0)
	var r = m.rivals
	var t = m.tax
	var raids := 0
	var visits := 0
	var quiet := 0
	var both := 0
	var run := 0
	var worst := 0
	for day in range(2, 38):
		m.day_count = day
		m.wave = day - 1
		if day == 9:
			m.camp_level = 3
			Game.camp_level = 3
		var ev := []
		for i in 2:
			r.camps[i].army = r.army_cap(i)
			r.camps[i].age = maxf(r.camps[i].age, 3.3)
		for h in [8.2, 9.2, 9.8, 12.0, 14.5, 17.2, 18.3]:
			m.hour = h
			m.player.hp = 100.0
			await w(0.65)
			for i in 2:
				for e in r._party[i].duplicate():
					if not is_instance_valid(e) or e.is_queued_for_deletion():
						continue
					var tag := "Späher%d" % i if e.base_kind == "rival_scout" else "Überfall%d(%d)" % [i, r._party[i].size()]
					if not tag in ev:
						ev.append(tag)
					if e.base_kind == "rival_scout":
						r.camps[i].scout = 2
						r.camps[i].next = day + 1
				for e in r._party[i]:
					if is_instance_valid(e):
						e.queue_free()
				r._party[i] = []
			if t.d.state == "here" and h >= 12.0:
				ev.append("Steuer")
				for id in t.d.owed:
					if id != "gold":
						Game.add_item(id, t.d.owed[id])
				Game.money = 2000
				t.choose("refuse" if t.d.visits == 3 else "pay")
				if t.d.offer >= 0:
					ev.append("Angebot%d" % t.d.offer)
					t.choose("decline")
			if not t.men.is_empty():
				ev.append("Strafe(%d)" % t.men.size())
				for e in t.men.duplicate():
					e.take_damage(1.0e6)
		if m.caravan_comes(day):
			ev.append("Karawane")
		m.hour = 20.0
		if m.boss_wave(m.wave + 1):
			ev.append("BOSSNACHT")
		elif m.nights.tonight() != "":
			ev.append("Nacht:" + m.nights.tonight())
		var hit: int = ev.filter(func(x): return x.begins_with("Überfall") or x.begins_with("Strafe")).size()
		raids += hit
		both += 1 if hit > 1 or hit == 1 and "Steuer" in ev else 0
		visits += 1 if "Steuer" in ev else 0
		run = run + 1 if hit > 0 else 0
		worst = maxi(worst, run)
		quiet += 1 if hit == 0 and not "Steuer" in ev else 0
		print("TEST Tag %d %s: %s" % [day, m.SEASONS[m.season_index()] if "SEASONS" in m else "", ", ".join(PackedStringArray(ev))])
	print("TEST %s Überfälle=%d Besuche=%d ruhige Tage=%d doppelt=%d längste Serie=%d" % [diff, raids, visits, quiet, both, worst])
	print("TEST ", "ok" if both == 0 and quiet >= 10 else "FEHLER", " Kalender")
	get_tree().quit()
