extends "res://tests/check_village.gd"
## Echte Minenarbeiter (Spitzhacke, ferne Höhle zugewiesen) laufen in das fremde Dorf, werden angegriffen und können sterben.
func _run(what: String, at: Vector2, _to: Vector3, secs: float) -> void:
	if what == "durchs Dorf":
		for p in [Vector2i(6, 9), Vector2i(9, 6)]:
			main.place_structure("storage", Vector3i(p.x, main.h_at(p.x, p.y), p.y), 0)
	var c := Vector2(main.rivals.camps[0].at)
	var far := 0
	for i in main.mines.size():
		if Vector2(main.mines[i].path[0]).distance_to(c) > Vector2(main.mines[far].path[0]).distance_to(c):
			far = i
	var ks := []
	for i in 3:
		var k = main.spawn_worker("M%d" % i, {}, true)
		k.gear.tool = "pickaxe"
		k.set_job("stone", true)
		k.set_area({"mine": far})
		var q := at + Vector2(i * 1.2, 0)
		k.global_position = Vector3(q.x, main.ground_y(q.x, q.y) + 0.2, q.y)
		ks.append(k)
	var worst := 0
	var slow := 0
	var lost := 0
	var last := Time.get_ticks_msec()
	var end := last + int(secs * 1000)
	var acts := {}
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		var ms := Time.get_ticks_msec() - last
		last = Time.get_ticks_msec()
		worst = maxi(worst, ms)
		if ms > 60:
			slow += 1
			lost += ms
		for k in ks:
			if is_instance_valid(k) and k.is_alive():
				acts[k.activity() + (" flieht" if k.fleeing else "")] = true
	print("TEST Miner %s: laengstes Bild ms=%d, Bilder ueber 60 ms=%d (zusammen %d ms), leben=%d, Taten=%s" % [what, worst, slow, lost, ks.filter(func(k): return is_instance_valid(k) and k.is_alive()).size(), acts.keys()])
	for k in ks:
		if is_instance_valid(k):
			k.queue_free()
