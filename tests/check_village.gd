extends Node
## Arbeiter mit Ziel in einer fernen Höhle läuft in ein fremdes Dorf und wird dort angegriffen: Bildzeiten messen.
var main


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 9.0
	Game.has_axe = true
	var c := Vector2(main.rivals.camps[0].at)
	main.player.set_physics_process(false)   # schwebt über dem Dorf: sonst stehen dort keine Leute
	main.player.global_position = Vector3(c.x, 90, c.y)
	var rc: Dictionary = main.rivals.camps[0]
	rc.age = 6.0
	rc.men = 6
	rc.army = 8
	main.rivals._dirty[0] = true
	for i in 40:   # Dorf wird aufgebaut
		await get_tree().create_timer(0.5).timeout
		if main.rivals._queue[0].is_empty() and main.rivals._folk[0].size() >= 12:
			break
	print("TEST Dorf Felder=", main.rivals.cells.size(), " Leute=", main.rivals._folk[0].size())
	var m: Dictionary = main.mines[0]
	for q in main.mines:   # die Höhle, die am weitesten weg ist
		if Vector2(q.path[0]).distance_to(c) > Vector2(m.path[0]).distance_to(c):
			m = q
	var deep: Vector3 = main._cell_point(m, m.path[m.path.size() / 2])
	var away := (c - Vector2(deep.x, deep.z)).normalized()
	await _run("durchs Dorf", c + away * 26.0, deep, 12.0)
	await _run("mitten im Dorf", c + Vector2(5.5, 1.5), deep, 14.0)
	print("TEST DONE")
	get_tree().quit()


func _run(what: String, at: Vector2, to: Vector3, secs: float) -> void:
	var k = main.spawn_worker("Test", {}, true)
	k.global_position = Vector3(at.x, main.ground_y(at.x, at.y) + 0.2, at.y)
	k.idle_spot = to
	k.job = ""
	var from: Vector3 = k.global_position
	var worst := 0
	var slow := 0
	var lost := 0
	var fled := 0
	var last := Time.get_ticks_msec()
	var end := last + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		var ms := Time.get_ticks_msec() - last
		last = Time.get_ticks_msec()
		worst = maxi(worst, ms)
		if ms > 60:
			slow += 1
			lost += ms
		k.hp = 100.0
		fled += 1 if k.fleeing else 0
	print("TEST %s: laengstes Bild ms=%d, Bilder ueber 60 ms=%d (zusammen %d ms), auf der Flucht Bilder=%d, gelaufen m=%.1f" % [what, worst, slow, lost, fled, k.global_position.distance_to(from)])
	k.queue_free()
