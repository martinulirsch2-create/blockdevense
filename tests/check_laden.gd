extends Node
## Speichern, laden, wieder speichern: jedes Feld muss gleich bleiben (was sich von selbst bewegt, darf leicht abweichen).
var bad := 0


## Unterschiede als Liste [Weg, vorher, nachher]
func diff(a, b, at: String, out: Array) -> void:
	if a is float or b is float:
		if absf(float(a) - float(b)) > maxf(0.6, absf(float(a)) * 0.02):
			out.append([at, a, b])
	elif typeof(a) != typeof(b):
		out.append([at, a, b])
	elif a is Dictionary:
		for k in a:
			if not b.has(k):
				out.append([at + "/" + str(k), a[k], "FEHLT"])
			else:
				diff(a[k], b[k], at + "/" + str(k), out)
		for k in b:
			if not a.has(k):
				out.append([at + "/" + str(k), "FEHLT", b[k]])
	elif a is Array:
		if a.size() != b.size():
			out.append([at, "%d Stück" % a.size(), "%d Stück" % b.size()])
		else:
			for i in a.size():
				diff(a[i], b[i], "%s[%d]" % [at, i], out)
	elif a is Vector3 or a is Vector2:
		if a.distance_to(b) > 0.8:
			out.append([at, a, b])
	elif a != b:
		out.append([at, a, b])


## Einfache Skriptwerte eines Knotens (Zahlen, Texte, Listen daraus).
func plain(v) -> bool:
	if v is Array:
		return v.all(plain)
	if v is Dictionary:
		return v.keys().all(plain) and v.values().all(plain)
	return typeof(v) in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR2I, TYPE_VECTOR3I]


func vars(n: Object) -> Dictionary:
	var out := {}
	for p in n.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and plain(n.get(p.name)):
			var v = n.get(p.name)
			out[p.name] = v.duplicate(true) if v is Array or v is Dictionary else v
	for k in n.get_meta_list():
		if plain(n.get_meta(k)):
			out["meta " + k] = n.get_meta(k)
	return out


func live(m: Node) -> Dictionary:
	var out := {"welt": vars(m), "spieler": vars(m.player), "Game": vars(Game)}
	for k in m.get_property_list().map(func(p): return p.name).filter(func(n): return m.get(n) is Node and m.get(n).get_script() != null and n not in ["player", "owner"]):
		out["teil " + k] = vars(m.get(k))
	for s in get_tree().get_nodes_in_group("structures"):
		if not s.is_queued_for_deletion() and not s.has_meta("rival"):
			out["bau %s %s" % [s.id, s.cells[0]]] = vars(s)
	for w in get_tree().get_nodes_in_group("workers"):
		out["arbeiter " + w.worker_name] = vars(w)
	return out


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	m.day_count = 9
	m.hour = 11.0
	m.weather = "clear"
	Game.camp_level = 3
	m.camp_level = 3
	var spot := 0
	for id in ["storage", "food_storage", "ammo_depot", "hut", "house", "workbench", "well", "water_barrel", "farmhouse", "smelter", "archer_tower", "altar", "stable", "campfire", "mill", "sawmill", "stonemason", "foundry", "charcoal_kiln", "arrow_workshop", "smokehouse", "watermill", "beehive", "brazier", "torch", "cauldron", "catapult", "ballista", "watchtower", "log_trap", "sheep_pen", "chicken_coop"]:
		if Game.BLUEPRINTS.has(id):   # jedes auf eigenem Platz im Kreis ums Lager
			var c := Vector3(cos(TAU * spot / 33.0), 0, sin(TAU * spot / 33.0)) * 32.0
			m.place_structure(id, Vector3i(roundi(c.x), m.h_at(roundi(c.x), roundi(c.z)), roundi(c.z)), 1)
			spot += 1
	for s in get_tree().get_nodes_in_group("storages"):
		s.inv.add("wood", 33)
	for s in get_tree().get_nodes_in_group("structures"):
		if s.max_hp > 20.0:
			s.hp = s.max_hp * 0.7
	for job in ["wood", "warrior", "craft", ""]:
		var w: Node = m.spawn_worker("Test " + job, {}, true)
		w.set_job(job, true)
		w.carry = {"wood": 5, "iron": 2}
		w.fights = 6
		w.hunger = 80.0
	m._make_plot(Vector2i(20, 3))   # gegossenes Beet
	m.plant_crop("wheat", Vector3(20.5, m.h_at(20, 3), 3.5))
	m.water_crops(Vector3(20.5, m.h_at(20, 3), 3.5))
	print("TEST gegossen ", m.planted[Vector2i(20, 3)].wet)
	Game.add_item("wood", 21)
	Game.add_money(77)
	Game.wear["axe"] = 5
	m.trade_sold = {"wood": 12}
	m.drop_items(Vector3(6, m.CAMP_H + 1.0, 6), {"stone": 4})
	var tw: Node = m._wave_spawn("siege_tower", Vector3(90, m.ground_y(90, 0), 0))   # Turm mit Rest-Besatzung
	tw.set_physics_process(false)
	tw.engine.crew_left = 1
	m.road.start("wagon", Vector3(-90, m.ground_y(-90, 20), 20))   # überfallener Wagen, ein Räuber ist schon tot
	m.road.events[-1].guards[0].hp = 0.0
	await get_tree().create_timer(1.0).timeout
	var a: Dictionary = m.save_data().duplicate(true)
	var la := live(m)
	var path := "user://test_laden.dat"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_var(a)
	f.close()
	f = FileAccess.open(path, FileAccess.READ)
	Game.load_data = f.get_var()
	f.close()
	DirAccess.remove_absolute(path)
	m.free()
	await get_tree().process_frame
	Game.load_pending = true
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var b: Dictionary = m.save_data().duplicate(true)
	var out := []
	diff(a, b, "", out)
	out = out.filter(func(o): return not ["/blueprints", "/hint", "/letters", "/mood", "/xp/", "/work"].any(func(s): return o[0].contains(s)))   # läuft in der ersten Sekunde weiter
	print("TEST Felder ", a.size(), " Fehler ", out.size())
	for o in out.slice(0, 70):
		print("TEST ", o[0], "  ", str(o[1]).left(90), "  ->  ", str(o[2]).left(90))
	var l2 := []
	var lb := live(m)
	for q in [la, lb]:   # Zwischenspeicher
		for k in q.welt.keys():
			if k.begins_with("nav") or k.begins_with("_") or k == "enemy_nav":
				q.welt.erase(k)
	diff(la, lb, "", l2)
	print("TEST lebend, nur zum Ansehen: ", l2.size())
	for o in l2:
		print("LEBEND ", o[0], "  ", str(o[1]).left(60), "  ->  ", str(o[2]).left(60))
	print("TEST DONE")
	get_tree().quit()
