extends Node
var m
var checker := false
var n := 0


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await wait(2.0)
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	while true:
		await wait(0.5)
		m = get_tree().current_scene
		if m and m.has_method("save_data") and m.player:
			break
	await wait(35.0)
	if OS.get_environment("BD_GAST") != "":
		_play()
	await wait(40.0)
	var dir := OS.get_environment("SHOT_DIR")
	FileAccess.open(dir + "/abgleich.jetzt", FileAccess.WRITE).close()
	while not FileAccess.file_exists(dir + "/abgleich.bin"):
		await wait(0.1)
	var mine: Dictionary = m.save_data()
	var f := FileAccess.open(dir + "/abgleich.bin", FileAccess.READ)
	var host: Dictionary = f.get_var()
	for k in host:
		n = 0
		diff(str(k), host[k], mine.get(k))
		if n > 6:
			print("TEST diff ", k, " … insgesamt ", n)
	print("TEST DONE")
	get_tree().quit()


## Der Gast verändert die Welt: bauen, abreißen, graben, Lager, Möbel, Baum schlagen, säen.
func _play() -> void:
	for i in 5:
		var c := Vector3i(34 + i, 0, -8)
		c.y = m.anchor_height("palisade", c)
		m.place_structure("palisade", c, 0)
	var w := Vector3i(-28, 0, 4)
	w.y = m.anchor_height("workbench", w)
	m.place_structure("workbench", w, 1)
	await wait(1.0)
	var pal = m.structures.get(Vector3i(36, m.anchor_height("palisade", Vector3i(36, 0, -8)), -8))
	if pal:
		m.remove_structure(pal)
	var why := []
	for i in 4:
		why.append(m.dig(40, 4 + i))
	var st = get_tree().get_nodes_in_group("storages")[0]
	st.inv.add("wax", 7)
	st.inv.take("stick", 5)
	Game.add_item("wood_bed")
	var house = get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "house")[0]
	house.set_furn("Bed", "wood_bed")
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.global_position.length() > 60.0 and t.global_position.length() < 90.0:
			for k in 30:
				t.chop("iron_axe")
			break
	print("TEST j gespielt, graben ", why, " Palisade ", pal != null, " Bett ", house.furn())


func out(p: String, a, b) -> void:
	n += 1
	if n <= int(OS.get_environment("BD_ZEIGE") if OS.get_environment("BD_ZEIGE") != "" else "6"):
		print("TEST diff ", p, "  HOST ", str(a).left(150), "  GAST ", str(b).left(150))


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
