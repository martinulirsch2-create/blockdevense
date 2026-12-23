extends Node
## Betriebe mit Fächern: Bäcker holt Weizen, trägt Mehl weg, backt; Räucherer und Schreiner arbeiten mit Fächern.
var m


func ok(b: bool, what: String, info = "") -> void:
	print("TEST ", "OK " if b else "FEHLER ", what, " ", info)


func _put(id: String, x: int, z: int) -> Node:
	var c := Vector3i(x, m.h_at(x, z), z)
	m.place_structure(id, c, 0)
	return m.structures.get(c)


func _ready() -> void:
	Game.reset()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.trickle_timer = 1e9
	m.hour = 8.0
	var fs = _put("food_storage", 8, 4)
	var st = _put("storage", 12, 4)
	var mill = _put("windmill", 10, 14)
	var smo = _put("smokehouse", 18, 10)
	var saw = _put("sawmill", 18, 2)
	_put("oven", 6, 9)
	fs.inv.add("wheat", 60)
	fs.inv.add("meat", 24)
	fs.inv.add("fish", 12)
	st.inv.add("wood", 80)
	var stats := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5, "fight": 5, "craft": 5}
	var W := preload("res://scripts/worker.gd")
	var ws := {}
	for s in [mill, smo, saw]:
		var w = m.spawn_worker("T_" + s.id, stats, true)
		w.global_position = Vector3(12, m.ground_y(12, 8) + 1.0, 8)
		w.set_job(W.job_for(s.id), true)
		w.area = {"site": [s.cells[0].x, s.cells[0].y, s.cells[0].z]}
		ws[s.id] = w
	Engine.time_scale = 8.0
	Engine.max_physics_steps_per_frame = 32
	for i in 7:
		await get_tree().create_timer(48.0).timeout
		for w in ws.values():
			w.hunger = 100.0
			w.thirst = 100.0
		m.hour = minf(m.hour, 15.0)
		print("TEST ", ws.keys().map(func(k): return k + ": " + ws[k].activity()), " | ", mill.inv.contents(), smo.inv.contents(), saw.inv.contents())
	Engine.time_scale = 1.0
	print("TEST Lager ", fs.inv.contents(), " ", st.inv.contents())
	ok(fs.inv.count("flour") + fs.inv.count("bread") > 0, "Mehl oder Brot im Lager")
	ok(fs.inv.count("smoked_meat") + fs.inv.count("smoked_fish") > 0, "Geräuchertes im Lager")
	ok(st.inv.count("plank") + st.inv.count("planks") > 0, "Bretter im Lager")
	print("TEST DONE")
	get_tree().quit()
