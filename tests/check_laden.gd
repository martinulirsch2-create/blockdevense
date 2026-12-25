extends Node
## Volles Dorf speichern, laden, wieder speichern: was sich unterscheidet, geht beim Laden verloren.
## Vergleicht den Spielstand und dazu die einfachen Variablen und Metas von Bauten, Arbeitern, Welt, Spieler und Game.
var m: Node3D
var n := 0


func _vars(o: Object) -> Dictionary:
	var d := {}
	for p in o.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2I, TYPE_VECTOR3I]:
			d[p.name] = o.get(p.name)
	for k in o.get_meta_list():
		var v = o.get_meta(k)
		if not (v is Object or v is Callable or v is Array and v.any(func(x): return x is Object)):
			d["meta_" + k] = v
	return d


func _state() -> Dictionary:
	var d := {"welt": _vars(m), "spieler": _vars(m.player), "Game": _vars(Game), "bau": {}, "leute": {}}
	for s in get_tree().get_nodes_in_group("structures"):
		if not s.cells.is_empty():
			d.bau["%s %s" % [s.id, s.cells[0]]] = _vars(s)
	for w in get_tree().get_nodes_in_group("workers"):
		d.leute[w.worker_name] = _vars(w)
	return d


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	m = load("res://main.tscn").instantiate()
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	Game.give_axe()
	Game.add_money(777)
	for id in ["wood", "stone", "bread", "iron_ingot"]:
		Game.add_item(id, 20)
	m.player.hp = 71.0
	Game.hunger = 61.0
	Game.thirst = 52.0
	seed(5)
	var r := 8.0
	var a := 0.0
	var spots := []
	for id in Game.BLUEPRINTS:
		if Game.BLUEPRINTS[id].has("item") or id in ["rope_bridge", "wood_block", "dirt_block"]:
			continue
		for tries in 120:
			a += 0.37
			r = 8.0 + fmod(r - 8.0 + 0.13, 30.0)
			var c := Vector3i(roundi(cos(a) * r), 0, roundi(sin(a) * r))
			c.y = m.h_at(c.x, c.z)
			if m.can_place(id, c, Vector3(999, 0, 999)):
				m.place_structure(id, c, 0)
				spots.append([id, c])
				break
	for j in load("res://scripts/worker.gd").JOBS:
		var w = m.spawn_worker("W" + j, {}, true)
		w.global_position = Vector3(randf_range(-5, 5), m.CAMP_H + 1.0, randf_range(-5, 5))
		w.set_job(j, true)
	print("TEST gebaut ", spots.size())
	m.drop_items(Vector3(6, m.CAMP_H + 1.0, 6), {"wood": 7})
	await get_tree().create_timer(40.0).timeout
	get_tree().paused = true
	var old: Dictionary = bytes_to_var(var_to_bytes(m.save_data()))
	var va := _state()
	m.queue_free()
	get_tree().paused = false
	await get_tree().create_timer(1.0).timeout
	Game.reset()
	Game.load_data = old.duplicate(true)
	Game.load_pending = true
	m = load("res://main.tscn").instantiate()
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(m)
	for i in 5:
		await get_tree().process_frame
	get_tree().paused = true
	var b: Dictionary = bytes_to_var(var_to_bytes(m.save_data()))
	print("TEST ", "ok   " if get_tree().get_nodes_in_group("drops").any(func(o): return o.item == "wood" and o.amount == 7 and o.landed) else "FEHLER ", "was am Boden lag, liegt noch da")
	print("TEST == Spielstand")
	diff("", old, b)
	print("TEST == Variablen")
	var vb := _state()
	diff("", va, vb)
	print("TEST Unterschiede ", n)
	print("TEST DONE")
	get_tree().quit()


func out(p: String, a, b) -> void:
	n += 1
	if n <= int(OS.get_environment("BD_ZEIGE") if OS.get_environment("BD_ZEIGE") != "" else "400"):
		print("TEST diff ", p, "  VOR ", str(a).left(150), "  NACH ", str(b).left(150))


## Listen werden als Mengen verglichen (die Reihenfolge ist egal), Zahlen mit etwas Spielraum.
func diff(p: String, a, b) -> void:
	if a is PackedInt32Array or a is PackedFloat32Array or a is PackedVector3Array:
		a = Array(a)
		b = Array(b)
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				out(p + "." + str(k), a[k], "fehlt")
			else:
				diff(p + "." + str(k), a[k], b[k])
		for k in b:
			if not a.has(k):
				out(p + "." + str(k), "fehlt", b[k])
	elif a is Array and b is Array:
		var rest: Array = b.duplicate()
		var ra := []
		for x in a:
			var i := rest.find(x)
			if i >= 0:
				rest.remove_at(i)
			else:
				ra.append(x)
		if ra.all(func(x): return x is Array and x.size() > 1) and rest.all(func(x): return x is Array and x.size() > 1):   # Einträge mit Schlüssel vorn (Zelle, Art)
			var by := {}
			for x in rest:
				by[str(x[0])] = x
			for x in ra:
				if by.has(str(x[0])):
					for i in range(1, x.size()):
						diff(p + "[%s][%d]" % [x[0], i], x[i], by[str(x[0])][i])
					by.erase(str(x[0]))
				else:
					out(p + "[]", x, "–")
			for x in by.values():
				out(p + "[]", "–", x)
		elif ra.size() == rest.size():
			for i in ra.size():
				diff(p + "[%d]" % i, ra[i], rest[i])
		else:
			for x in ra:
				out(p + "[]", x, "–")
			for x in rest:
				out(p + "[]", "–", x)
	elif (a is float or a is int) and (b is float or b is int):
		if absf(a - b) > maxf(1.0, absf(a) * 0.05):
			out(p, a, b)
	elif a is Vector3 and b is Vector3:
		if a.distance_to(b) > 3.0:
			out(p, a, b)
	elif typeof(a) != typeof(b) or a != b:
		out(p, a, b)
