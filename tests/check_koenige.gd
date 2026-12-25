extends Node
## Fremde Könige und Osric: Uhr über Mitternacht, gemeinsamer Überfall hält die Vorhersage ein, Laden nach der Plünderung bringt
## keinen zweiten Straftrupp, ein unpassendes Stück fehlt nur in seinem Lager, harter Treffer unterbricht Schützen.
var bad := 0


func ok(what: String, good: bool, more := "") -> void:
	bad += int(not good)
	print("TEST ", "OK " if good else "FEHLER ", what, " ", more)


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	m.set_process(false)
	for n in [m.tax, m.diplo, m.rivals]:
		n.set_process(false)
	m.day_count = 8
	m.hour = 23.9
	var late: float = m.rivals._now()
	m.hour = 0.1
	var after: float = m.rivals._now()
	m.day_count = 9
	m.hour = 6.0
	ok("Uhr", after > late and m.rivals._now() > after and after - late < 0.5, "%.1f %.1f %.1f" % [late, after, m.rivals._now()])
	var h0 := -1.0
	var sum := 0.0
	m.day_count = 9
	m.hour = 6.0
	for k in 24 * 60:   # ein Tag in Minuten: genau 24 Stunden, nie rückwärts (Futter, Eier, Berufssperre)
		var now: float = m.clock()
		if h0 >= 0.0:
			sum += clampf(now - h0, 0.0, 12.0)
		h0 = now
		m.hour = 6.0 + (k + 1) / 60.0
		if m.hour >= 24.0:
			m.hour -= 24.0
			if m.hour >= 6.0:
				m.day_count = 10
	ok("Tag hat 24 Stunden", absf(sum - 24.0) < 0.05, "%.2f" % sum)
	m.day_count = 9
	m.hour = 6.0
	m.rivals.failed = [[0, 3]]
	ok("Stück fehlt nur im eigenen Lager", [0, 3] in m.rivals.failed and not [1, 3] in m.rivals.failed)
	var dp = m.diplo
	dp.d.met = true
	dp.d.pact = [3, 0, 0, 0]
	dp.d.rep = [70.0, 0.0, 0.0, 0.0]
	Game.money = 500
	var foe: int = dp.common_foe(0)
	var want: Array = dp.forecast(0, "strike")
	var before: Array = dp.d.rep.duplicate()
	dp.act(0, "strike")
	ok("Überfall wie vorhergesagt", foe >= 0 and want[0] > 0.0 and want[foe] <= -15.0 and range(4).all(func(k): return is_equal_approx(dp.d.rep[k], before[k] + want[k])), str(want))
	var t = m.tax
	m.hour = 18.5
	t.d.merge({"on": true, "next": 12, "strikes": 1, "army": 9, "sent": true, "debt": {"gold": 10}, "owed": {"gold": 90}}, true)
	t._seize()
	t.load_state(t.save())
	ok("nach der Plünderung kein zweiter Zug", t.d.army == -1 and not t.d.sent)
	t.d.merge({"army": 9, "sent": true, "debt": {"gold": 10}}, true)
	t.load_state(t.save())
	ok("vor der Plünderung kommen sie wieder", t.d.army == 9 and not t.d.sent)
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(8, m.CAMP_H + 0.1, 8)
	for hit in [false, true]:
		var e = m._spawn_enemy("orc_archer", Vector3(8, m.CAMP_H + 0.3, 16))
		e.set_physics_process(false)
		e.look_at(m.player.global_position, Vector3.UP, true)
		await get_tree().physics_frame
		e._shoot_arrow(m.player)
		await get_tree().create_timer(0.6).timeout
		if hit:
			e._stagger()
		await get_tree().create_timer(0.25).timeout
		var flying := get_tree().current_scene.find_children("*", "Area3D", true, false).filter(func(a): return a.get("source") == e).size()
		ok("Treffer unterbricht" if hit else "ohne Treffer fliegt der Pfeil", (flying == 0) == hit, str(flying))
		e.queue_free()
		await get_tree().process_frame
	print("TEST Fehler ", bad)
	print("TEST DONE")
	get_tree().quit()
