extends Node
## Mehrspieler: Der Host baut, gräbt, rüstet aus und verändert viel – ein Teil bevor, ein Teil nachdem der Gast da ist.
## Danach müssen beide Welten Feld für Feld gleich sein (mit mp_gleich_join; Vergleich aus check_laden).
const FILE := "user://test_gleich.dat"
const GO := "user://test_gleich.los"
var m: Node3D


func put(id: String, x: int, z: int, rot: int) -> Node:
	var c := Vector3i(x, m.h_at(x, z), z)
	m.place_structure(id, c, rot)
	return m.structures.get(c)


func village(z: int) -> void:
	for q in [["storage", -30, 0], ["farmhouse", -22, 1], ["hut", -14, 3], ["house", -6, 2], ["sawmill", 4, 1], ["stable", 14, 1], ["well", 22, 0], ["water_barrel", 27, 0], ["altar", 30, 2]]:
		put(q[0], q[1], z, q[2])
	for x in range(-10, -4):
		put("palisade", x, z + 9, 0)
	put("gate", 2, z + 9, 0)
	put("brazier", 6, z + 9, 0)
	put("archer_tower", 12, z + 9, 1)


func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(get_tree().quit)
	for f in [FILE, GO]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	m.hour = 9.0
	m.day_count = 4
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	village(26)
	for x in range(-6, 0):
		m.dig(x, 45)
	m.trade_sold = {"wood": 9}
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(5.0).timeout
	m.player.global_position = Vector3(0, m.ground_y(0, 8) + 0.5, 8)
	village(-40)
	for x in range(-6, 0):
		m.dig(x, -50)
		m.raise_ground(x, -54)
	for s in get_tree().get_nodes_in_group("structures"):
		match s.id:
			"storage", "brazier":
				s.inv.add("wood" if s.id == "storage" else "pitch", 6)
			"water_barrel":
				s.set_barrel(3)
				Net.send("meta", [s.cells[0], "water", 3])
			"palisade", "gate":
				s.take_damage(9.0)
			"house":
				Game.add_item("wood_bed", 1)
				s.set_furn("Bed", "wood_bed")
	Game.unlock_blueprint("house")
	for k in ["wood", "stone", "plank", "iron", "stone_brick", "nail"]:
		Game.add_item(k, 300)
	Game.add_money(5000)
	for s in get_tree().get_nodes_in_group("storages"):
		print("TEST Lager ausbauen: ", m.upgrade_storage(s))
	for s in get_tree().get_nodes_in_group("huts"):
		if s.id == "hut":
			print("TEST Haus ausbauen: ", m.upgrade_house(s))
	var beds := []
	for x in range(-34, -10):
		for z in range(-50, -30):
			if beds.size() < 9 and m.can_till(x, z):
				var p := Vector3(x + 0.5, m.h_at(x, z), z + 0.5)
				if m.till(p):
					beds.append([p, m.plant_crop(["seed_wheat", "wheat", "seed_potato"][beds.size() % 3], p)])
	print("TEST Beete ", beds.size(), " bepflanzt ", beds.filter(func(b): return b[1]).size())
	m.net_send("untill", [Vector2i(floori(beds[0][0].x), floori(beds[0][0].z))])
	m.untill(Vector2i(floori(beds[0][0].x), floori(beds[0][0].z)))
	for b in beds.slice(1):
		m.net_send("crop", [m.planted[Vector2i(floori(b[0].x), floori(b[0].z))].item, b[0], 0])
	m.water_crops(beds[4][0])
	Net.send("water_crops", [beds[4][0]])
	put("round_tower", 20, -31, 5)
	var cw := Vector3i(26, m.h_at(26, -30), -30)
	for y in [0, 2, 4]:   # Säule mit Ausleger: unten weg, alles fällt
		m.place_structure("stone_wall", cw + Vector3i.UP * y, 0)
		m.place_structure("stone_wall", cw + Vector3i(3, y, 0), 0)
	await get_tree().create_timer(0.5).timeout
	print("TEST Säulen ", range(26, 30).map(func(x): return [x, m.h_at(x, -30)]), " Fuß ", cw)
	m.remove_structure(m.structures[cw + Vector3i(3, 4, 0)])   # nur die Krone: der Rest der Säule bleibt bei allen
	m.remove_structure(m.structures[cw])
	m.support_lost([cw], [])
	m.start_research(Game.RESEARCH.keys()[0], true)
	for q in [["wood", "axe"], ["stone", "pickaxe"], ["warrior", ""], ["farm", "hoe"], ["", ""]]:
		var w: Node = m.spawn_worker("Test " + q[0], {}, true)
		w.set_job(q[0], true)
		if q[1] != "":
			w.gear.tool = q[1]
			w._refresh_gear()
		w.bag.add("bread", 2)
	m.set_weather("rain")
	Game.unlock_blueprint("stone_wall")
	m.diplo.d.pact[1] = 1
	m.diplo._share()
	var gone: Node = m.structures.get(Vector3i(-9, m.h_at(-9, 35), 35))
	if gone:
		gone.take_damage(1.0e6)
	for t in get_tree().get_nodes_in_group("trees").slice(0, 3):
		for i in 80:
			if is_instance_valid(t) and t.hp > 0:
				t.chop("iron_axe", false, null, 3.0, 0.0)
	await get_tree().create_timer(6.0).timeout
	FileAccess.open(GO, FileAccess.WRITE).close()
	while not FileAccess.file_exists(FILE):
		await get_tree().create_timer(0.2).timeout
	var a: Dictionary = m.save_data().duplicate(true)
	await get_tree().create_timer(1.0).timeout
	var f := FileAccess.open(FILE, FileAccess.READ)
	var b: Dictionary = f.get_var()
	f.close()
	for q in [FILE, GO]:
		DirAccess.remove_absolute(q)
	var c: Node = load("res://tests/check_laden.gd").new()
	var out := []
	for d in [a, b]:   # Reihenfolge der Bauwerke darf verschieden sein
		var by := {}
		for s in d.structures:
			by["%s %s" % [s.id, s.cell]] = s
		d.structures = by
		for k in ["fog", "player", "pick_goal", "rivals", "wild"]:   # jeder für sich oder nur beim Host gerechnet
			d.erase(k)
		for k in ["inventory", "inv_order", "thirst", "hunger", "has_book", "inv_n"]:
			d.game.erase(k)
		var men := {}
		for w in d.workers:
			men[w.name] = {"job": w.job, "gear": w.gear, "bag": w.bag, "hp": w.hp, "pos": w.pos, "carry": w.carry}
		d.workers = men
	c.diff(a, b, "", out)
	c.free()
	print("TEST Unterschiede ", out.size())
	for o in out.slice(0, 90):
		print("TEST ", o[0], "  ", str(o[1]).left(70), "  ->  ", str(o[2]).left(70))
	print("TEST DONE")
	get_tree().quit()
