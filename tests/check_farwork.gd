extends Node
## Baupläne auf der Karte, weiter Weg am fremden Dorf vorbei (ohne Ruckler), Flucht der Tiere, Hunger. Ziel: fehler=0
var main
var bad := 0


func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 9.0
	_plans()
	await _far()
	_flee()
	_ok("Hunger 15 min", is_equal_approx(preload("res://scripts/worker.gd").HUNGER_RATE, 100.0 / 900.0))
	print("TEST DONE fehler=", bad)
	get_tree().quit()


func _ok(what: String, good: bool, info = "") -> void:
	bad += 0 if good else 1
	print("TEST ", "ok   " if good else "FAIL ", what, " ", info)


func _plans() -> void:
	var found := []
	for n in main.find_children("*", "StaticBody3D", true, false):
		if n.get_script() == main.ChestScript and n.blueprint != "":
			found.append(n.blueprint)
	found.sort()
	_ok("Truhen nur Kanone und Katapult", found == ["cannon", "catapult"], found)
	var keep := Game.blueprints.duplicate()
	for pair in [["workbench", "torch"], ["palisade", "watchtower"], ["crossbow_tower", "ballista"]]:
		Game.blueprints.clear()
		Game.unlock_blueprint(pair[0], false)
		_ok("%s bringt %s" % pair, pair[1] in Game.blueprints)
	Game.blueprints.assign(keep)


## Vom Lager quer durch das fremde Dorf zu einem Punkt dahinter.
func _far() -> void:
	var c: Vector2i = main.rivals.camps[0].at
	var dir := Vector2(c).normalized()
	var q := Vector2i((Vector2(c) + dir * 45.0).round())
	var from := Vector3(9.5, main.h_at(9, 9) + 0.1, 9.5)
	var to := Vector3(q.x + 0.5, main.h_at(q.x, q.y), q.y + 0.5)
	var t0 := Time.get_ticks_msec()
	var whole: Array = main.find_path(from, to, 1.5)
	var once := Time.get_ticks_msec() - t0
	main.nav_obst_t = -99.0
	var st := {"done": false, "p": []}
	var run := func():
		st.p = await main.find_path_sliced(from, to, 1.5)
		st.done = true
	run.call()
	var frames := 0
	var worst := 0
	var last := Time.get_ticks_msec()
	while not st.done and frames < 1500:
		await get_tree().physics_frame
		frames += 1
		worst = maxi(worst, Time.get_ticks_msec() - last)
		last = Time.get_ticks_msec()
	_ok("Suche verteilt", st.done and frames > 1 and not main.way_busy, "am Stueck ms=%d, verteilt ms=%d, Bilder=%d, laengstes Bild ms=%d, gefunden=%s, Punkte=%d/%d" % [once, main.way_cost, frames, worst, main.nav_found, st.p.size(), whole.size()])
	var near := INF
	for i in range(1, st.p.size()):
		for s in 11:
			var p: Vector3 = st.p[i - 1].lerp(st.p[i], s / 10.0)
			near = minf(near, Vector2(p.x, p.z).distance_to(Vector2(c)))
	_ok("Bogen um das Dorf", near > main.rivals.SITE_R, "Abstand zur Mitte=%.1f" % near)
	# ein echter Arbeiter plant und läuft los
	var k = main.spawn_worker("Test", {}, true)
	k.global_position = from
	k.idle_spot = to
	k.job = ""
	for i in 600:
		await get_tree().physics_frame
	_ok("Arbeiter laeuft los", k.global_position.distance_to(from) > 4.0, "m=%.1f" % k.global_position.distance_to(from))
	k.queue_free()


func _flee() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var gain := 0.0
	var n := 0
	var worst := 0
	for i in 300:
		var x := r.randi_range(-120, 120)
		var z := r.randi_range(-120, 120)
		if n >= 60 or not main._flee_free(Vector2i(x, z)) or main.nav_h(Vector2i(x, z)) != main.h_at(x, z):
			continue
		var a := Vector3(x + 0.5, main.h_at(x, z), z + 0.5)
		var foe := a + Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU) * 4.0
		var t := Time.get_ticks_usec()
		var p: Array = main.flee_path(a, foe)
		worst = maxi(worst, Time.get_ticks_usec() - t)
		n += 1
		gain += (p[-1] if not p.is_empty() else a).distance_to(foe) - 4.0
	_ok("Flucht", n > 20 and gain / maxi(n, 1) > 5.0, "Plaetze=%d, Gewinn im Schnitt m=%.1f, laengste Suche ms=%.1f" % [n, gain / maxi(n, 1), worst / 1000.0])
