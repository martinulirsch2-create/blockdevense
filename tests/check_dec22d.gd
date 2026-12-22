extends Node
## Schütze trinkt nur außerhalb der Schicht, Arbeiter trinken aus Gräben, Werkzeugmeldung ruhig, nie zwei Kundschafter zugleich.
## BD_LOAD = Kopie eines Spielstands mit umgeleitetem Wasser am Lager.
var main: Node
func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ready() -> void:
	get_tree().create_timer(75.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Game.load_path = OS.get_environment("BD_LOAD")
	Game.load_pending = Game.load_path != ""
	Game.save_path = "user://test_save_tmp.dat"
	main = load("res://main.tscn").instantiate()
	add_child(main)
	main.autosave_t = -1e9
	await _s(1.0)
	main.trickle_timer = 9999.0
	main.hour = 12.0
	main.player.hp = 1e6
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	for i in 100:
		if main.live_water.running:
			break
		await _s(0.2)
	var alerts := []
	var notes := []
	Game.alerted.connect(func(t): alerts.append(t))
	Game.notified.connect(func(t): notes.append(t))
	var stats := {"accuracy": 5, "speed": 9, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5}
	print("TEST wasser ", main.live_water.running, " graben ", main.ditch_spot(Vector3.ZERO, 45.0), " brunnen/fass ", get_tree().get_nodes_in_group("water_sources").size())
	var t0 := Time.get_ticks_usec()
	main.ditch_spot(Vector3(150, 0, 150), 45.0)
	print("TEST suche ohne fund ms ", (Time.get_ticks_usec() - t0) / 1000.0)
	# --- Arbeiter ohne Beruf, durstig
	var w = main.spawn_worker("Durst", stats, true)
	for s in get_tree().get_nodes_in_group("water_sources"):
		w.ignore[s.get_instance_id()] = 1e9
	w.thirst = 10.0
	var seen := ""
	for i in 60:
		await _s(0.5)
		main.hour = 12.0
		w.hunger = 100.0
		for s in get_tree().get_nodes_in_group("water_sources"):
			w.ignore[s.get_instance_id()] = 1e9
		if w.errand.get("kind") == "drink":
			seen = w.status() if w.has_method("status") else str(w.errand)
		if w.thirst > 90.0:
			break
	print("TEST arbeiter durst ", snappedf(w.thirst, 1), " weg: ", seen)
	# --- Werkzeug
	w.gear.tool = "axe"
	w.job = "wood"
	w.tool_wear = 1000000
	alerts.clear()
	notes.clear()
	w._wear_tool()
	print("TEST werkzeug warnung ", alerts, " meldung ", notes, " rot ", main.player.hud._is_bad(notes[-1]))
	# --- Schütze: Dienst um 20 Uhr, Feierabend um 10 Uhr
	main.hour = 20.0
	w.job = "ballista"
	w.area = {}
	w.errand = {}
	w.thirst = 10.0
	w.drink_check = 0.0
	var drank := false
	for i in 14:
		await _s(0.5)
		main.hour = 20.0
		w.hunger = 100.0
		drank = drank or w.errand.get("kind") == "drink"
	print("TEST schuetze im dienst trinkt ", drank, " durst ", snappedf(w.thirst, 0.1))
	for i in 50:
		main.hour = 10.0
		main.wave_near = false
		w.threat_t = 0.0
		await _s(0.5)
		main.hour = 10.0
		w.hunger = 100.0
		if w.sleeping > 0:
			break
	print("TEST schuetze nach der schicht durst ", snappedf(w.thirst, 1), " schlaeft ", w.sleeping > 0)
	# --- Kundschafter
	var rv = main.rivals
	for c in rv.camps:
		c.merge({"age": 9.0, "army": 5, "men": 4, "scout": 0, "scout_day": 0, "dead": false, "spied": -1}, true)
	main.day_count = maxi(main.day_count, 9)
	main.wave_near = false
	main.hour = 10.0
	var days := []
	for day in 3:
		for k in 2:
			for i in rv.camps.size():
				rv._war(i)
		days.append(rv._party.map(func(p): return p.filter(func(e): return is_instance_valid(e) and e.base_kind == "rival_scout").size()))
		for i in rv.camps.size():
			for e in rv._party[i]:
				rv.camps[i].scout = 2 if e.base_kind == "rival_scout" else rv.camps[i].scout
				rv.camps[i].next = 999
				e.free()
			rv._party[i].clear()
		main.day_count += 1
	print("TEST kundschafter je tag und lager ", days)
	print("TEST DONE")
	get_tree().quit()
