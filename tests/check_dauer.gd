extends Node
## Dauerlauf: volles Dorf, mehrere Tage im Zeitraffer. Wächst etwas ständig an (Knoten, Objekte, Speicher)? BD_SEK = echte Sekunden
var m: Node3D


func _count(n: Node, d: Dictionary) -> void:
	var s: Script = n.get_script()
	var k: String = s.resource_path.get_file() if s else n.get_class() + " in " + (n.get_parent().get_script().resource_path.get_file() if n.get_parent() and n.get_parent().get_script() else ("" if n.get_parent() == null else str(n.get_parent().name).rstrip("0123456789")))
	d[k] = d.get(k, 0) + 1
	for c in n.get_children(true):
		_count(c, d)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	Game.give_axe()
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(0, m.CAMP_H + 30.0, 0)   # außer Reichweite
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
	for s in get_tree().get_nodes_in_group("food_storages"):
		s.inv.add("bread", 200)
	print("TEST gebaut ", spots.size())
	Game.rules["tempo"] = 4.0   # ein Tag etwa eine Minute
	Engine.time_scale = 6.0
	Engine.max_physics_steps_per_frame = 40
	var secs := float(OS.get_environment("BD_SEK") if OS.get_environment("BD_SEK") != "" else "200")
	var t0 := Time.get_ticks_msec()
	var first := {}
	var day := -1
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		await get_tree().create_timer(5.0).timeout
		m.get_node("Camp/Totem").hp = m.get_node("Camp/Totem").max_hp
		m.player.hp = 100.0
		if m.day_count == day or m.hour < 11.0 or m.hour > 20.0:
			continue
		day = m.day_count
		var d := {}
		_count(get_tree().root, d)
		print("TEST Tag ", day, " Knoten ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " verwaist ", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), " Objekte ", Performance.get_monitor(Performance.OBJECT_COUNT), " MB ", int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6), " Leute ", get_tree().get_nodes_in_group("workers").size(), " Feinde ", get_tree().get_nodes_in_group("enemies").size())
		if first.is_empty():
			first = d
			continue
		var up := []
		for k in d:
			if d[k] - first.get(k, 0) > 8:
				up.append([d[k] - first.get(k, 0), k])
		up.sort_custom(func(a, b): return a[0] > b[0])
		print("TEST   mehr als am ersten Tag: ", up.slice(0, 14))
	print("TEST DONE")
	get_tree().quit()
