extends Node
## Versorgung: misst im Zeitraffer, was Bauer, Jäger und Fischer am Tag bringen, und rechnet 40 Spieltage mit den neuen Gebäuden.
const SCALE := 8.0
var m


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.trickle_timer = 1e9
	m.hour = 8.0
	var h := func(x: int, z: int) -> Vector3i: return Vector3i(x, m.h_at(x, z), z)
	m.place_structure("food_storage", h.call(8, 4), 0)
	m.place_structure("storage", h.call(12, 4), 0)
	m.place_structure("farmhouse", h.call(9, 12), 0)
	m.place_structure("ammo_depot", h.call(16, 4), 0)
	get_tree().get_nodes_in_group("food_storages")[0].inv.add("seed_wheat", 40)
	get_tree().get_nodes_in_group("ammo_depots")[0].inv.add("arrow", 60)
	m._map_open = true
	m.reveal(0, 0, 330)
	var n := 0
	for z in range(20, 27):
		for x in range(4, 16):
			m.till(Vector3(x + 0.5, m.h_at(x, z), z + 0.5))
			if m.plant_crop("wheat", Vector3(x + 0.5, m.ground_y(x + 0.5, z + 0.5), z + 0.5)):
				n += 1
	for c in get_tree().get_nodes_in_group("crops"):
		if c.planted:
			c.grow_left = 1.0
	var st := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5, "fight": 5, "craft": 5}
	var ws := {}
	for j in ["farm", "hunt", "fish"]:
		var w = m.spawn_worker("T" + j, st, true)
		w.global_position = Vector3(6 + ws.size() * 2, m.ground_y(6, 9) + 1.0, 9)
		w.job = j
		if j == "hunt":
			w.area = {"circle": Vector2(0, 0), "r": 120.0}
		w.gear.tool = {"farm": "hoe", "hunt": "bow", "fish": "fishing_rod"}[j]
		ws[j] = w
	m.day_yield.clear()
	# Räucherei: sechs rohe Stücke geben drei
	m.place_structure("smokehouse", h.call(20, 10), 0)
	for c in m.structures:
		var sm = m.structures[c]
		if sm.id == "smokehouse":
			sm.set_meta("work", {"in": {"meat": 6}, "fuel": 9})
			for i in 6:
				sm.get_node("Works")._step()
			print("TEST Räucherei 6 roh -> ", sm.get_meta("work"), " Lager ", get_tree().get_nodes_in_group("food_storages")[0].inv.count("smoked_meat"))
			sm.set_meta("work", {})
			sm.process_mode = Node.PROCESS_MODE_DISABLED
			break
	Engine.time_scale = SCALE
	Engine.max_physics_steps_per_frame = 32
	var h0: float = m.hour
	for i in 13:
		await get_tree().create_timer(5.0 * SCALE).timeout
		for w in ws.values():
			w.hunger = 100.0
			w.thirst = 100.0
		if m.hour > 17.5:
			break
	Engine.time_scale = 1.0
	var span: float = m.hour - h0
	print("TEST Acker ", n, " Pflanzen, gemessen ", snappedf(span, 0.1), " h, Ertrag ", m.day_yield, " | ", ws.values().map(func(w): return w.activity()))
	# Arbeitstag rund 12 Stunden
	var k := 12.0 / maxf(span, 0.1)
	var wheat: float = m.day_yield.get("wheat", 0) * k
	var meat: float = m.day_yield.get("meat", 0) * k
	var fish: float = m.day_yield.get("fish", 0) * k
	var W = preload("res://scripts/works.gd")
	var need: float = m.DAY_LENGTH * preload("res://scripts/worker.gd").HUNGER_RATE / 1.3
	var nut := func(id: String) -> float: return Game.NUTRITION[id]
	var flour: float = m.DAY_LENGTH / W.SECS.windmill
	print("TEST Bedarf je Bewohner und Tag ", roundi(need), " Sattheit = ", snappedf(need / nut.call("bread"), 0.1), " Brote")
	print("TEST je Arbeiter am Tag: Weizen %d Fleisch %d Fisch %d" % [wheat, meat, fish])
	print("TEST Bauer ernährt %.1f ohne Mühle, %.1f mit Mühle" % [wheat / Game.BLUEPRINTS.bread.cost.wheat * nut.call("bread") / need, wheat / Game.BLUEPRINTS.flour_bread.cost.flour * nut.call("bread") / need])
	print("TEST Jäger ernährt %.1f gebraten, %.1f geräuchert | Fischer %.1f / %.1f" % [meat / 2.0 * nut.call("cooked_meat") / need, meat / 2.0 * nut.call("smoked_meat") / need, fish / 2.0 * nut.call("cooked_fish") / need, fish / 2.0 * nut.call("smoked_fish") / need])
	print("TEST Mühle schafft %.1f Bewohner, Räucherei %.1f, Bienen %.1f" % [flour / Game.BLUEPRINTS.flour_bread.cost.flour * nut.call("bread") / need, m.DAY_LENGTH / 2.0 / W.SECS.smokehouse * nut.call("smoked_meat") / need, m.DAY_LENGTH * 0.6 / W.SECS.beehives * 0.67 * nut.call("honey") / need])
	# 40 Tage: das Dorf wächst alle vier Tage um einen Bewohner; ein Drittel arbeitet für das Essen
	for works in [false, true]:
		var food := 600.0
		var low := 0
		var out := []
		for day in range(1, 41):
			var men := 2 + day / 4
			var hands := maxi(1, ceili(men / 3.0))
			for i in hands:
				var kind: int = i % 3
				if kind == 0:
					food += minf(wheat, flour) / Game.BLUEPRINTS.flour_bread.cost.flour * nut.call("bread") if works and day >= 8 else wheat / Game.BLUEPRINTS.bread.cost.wheat * nut.call("bread")
				else:
					var raw: float = meat if kind == 1 else fish
					var id: String = "meat" if kind == 1 else "fish"
					food += raw / 2.0 * nut.call("smoked_" + id) if works and day >= 10 else raw / 2.0 * nut.call("cooked_" + id)
			food -= men * need
			if food < 0.0:
				low += 1
				food = 0.0
			if day % 8 == 0:
				out.append("%d:%d" % [day, food / (men * need) * 10])
		print("TEST 40 Tage ", "mit" if works else "ohne", " neuen Gebäuden: Hungertage ", low, ", Vorrat in Zehnteltagen ", out)
	get_tree().quit()
