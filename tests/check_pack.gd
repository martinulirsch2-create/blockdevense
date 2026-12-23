extends Node
## Möbel, Mühle/Räucherei/Bienen, Zugbrücke, Zuflucht im Stadthaus, Selbstreparatur, Marktboden; danach speichern und laden.
var main


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func ok(k: bool, t: String, v = "") -> void:
	print("TEST ", "OK" if k else "FEHLER", " ", t, " ", v)


func put(id: String, x: int, z: int, rot := 0) -> Node3D:
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - x - 2, t.global_position.z - z - 2).length() < 9.0:
				t.queue_free()
	var c := Vector3i(x, 0, z)
	c.y = main.anchor_height(id, c)
	main.place_structure(id, c, rot)
	var n = main.structures.get(c)
	ok(n != null and n.id == id, "steht " + id)
	return n


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.0
	main.player.set_physics_process(false)
	var hut = put("hut", -30, -12)
	var big = put("big_house", -24, -12)
	var mill = put("windmill", -40, -14)
	var smo = put("smokehouse", -40, -4)
	var bee = put("beehives", -34, -4)
	var fs = put("food_storage", -24, -4)
	var st = put("storage", -18, -4)
	# Möbel
	var tiers := {}
	for it in Game.BLUEPRINTS.keys():
		if Game.BLUEPRINTS[it].get("cat", "") == "Furniture":
			tiers[it] = Game.furn_tier(it)
	ok(tiers.size() == 12 and tiers.values().count(1) == 4 and tiers.values().count(3) == 4, "Möbel je Stufe", tiers)
	var w = main.hire_worker("Test", {})
	w.home = big
	var m0: float = w.mood_target()
	var best := tiers.keys().filter(func(i): return tiers[i] == 3)
	for it in best:
		Game.add_item(it, 1)
		var kind := ""
		for k in Game.FURNITURE:
			if it in Game.FURNITURE[k]:
				kind = k
		big.set_furn(kind, it)
	w._extras_t = -99.0
	ok(big.furn_points() == 12 and w.mood_target() > m0, "Zufriedenheit mit besten Möbeln", [m0, w.mood_target()])
	main.player.hud.open_building(big)
	await _s(0.2)
	ok(Game.ui_open, "Hausfenster offen")
	main.player.hud.close_all() if main.player.hud.has_method("close_all") else null
	# Werke
	mill.inv.add("wheat", 5)
	smo.inv.add("meat", 2)
	smo.inv.add("fish", 2)
	smo.inv.add("wood", 3)
	for i in 5:
		for b in [mill, smo, bee]:
			b.get_node("Works")._step()
	print("TEST fächer ", mill.inv.contents(), " / ", smo.inv.contents(), " / ", bee.inv.contents(), " wetter ", main.weather, " ", main.winter_k)
	ok(mill.inv.count("flour") == 5 and mill.inv.count("wheat") == 0, "Mehl")
	ok(smo.inv.count("smoked_meat") == 1 and smo.inv.count("smoked_fish") == 1 and smo.inv.count("wood") == 2, "Geräuchertes")
	ok(bee.inv.count("honey") + bee.inv.count("wax") > 0 or main.weather != "clear", "Honig und Wachs")
	fs.inv.add("smoked_meat", 1)
	main.winter_k = 1.0
	ok(main.winter_store(), "Wintervorrat")
	main.winter_k = 0.0
	mill.interact(main.player)
	await _s(0.2)
	ok(Game.ui_open, "Mühle öffnet ihre Fächer", mill.get_prompt())
	main.player.hud.close_menus()
	# Haus geht kaputt, Bewohner flicken
	big.hp = big.max_hp * 0.3
	big._shade()
	ok(big.has_node("RoofHoles") and big.get_node("RoofHoles").get_children().filter(func(h): return h.visible).size() == 2, "Dachlöcher", big.get_node("RoofHoles").get_children().map(func(h): return h.position))
	big.hurt_t = main.t - 500.0
	var h0: float = big.hp
	big.hut_refresh()
	ok(big.hp > h0, "Bewohner flicken", [h0, big.hp])
	big.hp = big.max_hp
	big._shade()
	ok(big.get_node("RoofHoles").get_children().all(func(h): return not h.visible), "Dach wieder heil")
	# Marktplatz
	put("market_post", 4, -22)
	for lv in [1, 2, 3, 4]:
		main.set_camp_level(lv)
		main._market_tick(true)
		var f = main.get_node_or_null("MarketFloor")
		print("TEST markt stufe ", lv, " ", main.market_center(), " teile ", f.get_child_count() if f else -1)
	# Zuflucht
	w.global_position = big.global_position + Vector3(3, 0.5, 9)
	w.hunger = 100.0
	w.thirst = 100.0
	var e = main._spawn_enemy("orc", big.global_position + Vector3(-13, 1.0, 12))
	e.set_physics_process(false)
	var eh: float = e.hp
	for i in 90:
		await _s(0.1)
		if w.sleeping == 3 and e.hp < eh:
			break
	ok(w.sleeping == 3 and not w.visible, "im Stadthaus", w.activity())
	ok(e.hp < eh, "Schuss aus dem Fenster trifft", [eh, e.hp])
	e.queue_free()
	await _s(1.6)
	ok(w.sleeping == 0 and w.visible, "kommt wieder heraus", w.activity())
	# Zugbrücke über den Graben
	var z := 26
	var hh: int = main.h_at(0, z)
	for x in range(-14, 15):
		for zz in range(z - 6, z + 12):
			var q := Vector2i(x, zz)
			if main.h_at(x, zz) != hh and not (zz in [z + 1, z + 2, z + 3]):
				main._dig_apply(x, zz, hh - main.h_at(x, zz)) if main.h_at(x, zz) < hh else null
	var br = put("drawbridge", 0, z)
	for x in range(-12, 13):
		if absi(x) > 1:
			main.place_structure("stone_wall", Vector3i(x, main.h_at(x, z), z), 0)
	br.set_meta("up", true)
	await _s(4.6)
	ok(br.get_node("Draw").k == 1.0, "oben")
	for x in range(-12, 13):
		for zz in [z + 1, z + 2, z + 3]:
			var r: String = main.dig(x, zz)
			if r != "" and absi(x) < 2:
				print("TEST grabe ", x, " ", zz, " ", r)
			main.dig(x, zz)
	print("TEST graben tief ", main.h_at(0, z + 2) - hh)
	var a := Vector3(0.5, main.h_at(0, z - 2), z - 2)
	var b := Vector3(0.5, main.h_at(0, z + 7), z + 7)
	main.nav_cache.clear()
	var up_path: Array = main.find_path(a, b, 1.5)
	br.set_meta("up", false)
	await _s(3.4)
	main.nav_obst_t = -100.0
	var dn_path: Array = main.find_path(a, b, 1.5)
	var over := func(p: Array) -> bool: return p.all(func(v): return absf(v.x - 0.5) < 1.6) or p.any(func(v): return absf(v.x - 0.5) < 1.6 and absf(v.z - z - 2) < 1.6)
	print("TEST brücke k ", br.get_node("Draw").k, " up ", br.get_meta("up"), " weg ", dn_path, " höhen ", range(z - 2, z + 6).map(func(q): return [q, main.h_at(0, q), main._enemy_col(Vector2i(0, q))[0]]), " von ", a, " nach ", b)
	ok(not over.call(up_path), "oben: kein Weg über den Graben", up_path.size())
	ok(over.call(dn_path), "unten: Weg über die Brücke", dn_path.size())
	w.home = null
	w.set_physics_process(false)
	w.global_position = a + Vector3(0, 0.5, 0)
	var low := 99.0
	for i in 330:
		await get_tree().physics_frame
		w._go(b, 1.5, 1.0 / 60.0, 3.0)
		w.move_and_slide()
		low = minf(low, w.global_position.y)
		if w.global_position.z > z + 5.5:
			break
	ok(w.global_position.z > z + 5.0 and low > hh - 0.7, "Arbeiter geht hinüber", [w.global_position, low, hh])
	# Speichern und laden
	br.set_meta("up", true)
	var d: Dictionary = main.save_data()
	var got := {}
	for s in d.structures:
		for k in ["furn", "work", "up"]:
			if s.has(k):
				got[s.id + "." + k] = s[k]
	print("TEST gespeichert ", got)
	for s in get_tree().get_nodes_in_group("structures"):
		if not s.has_meta("rival"):
			main.remove_structure(s)
	await get_tree().process_frame
	main._load_rest(d)
	await _s(4.6)
	var by := {}
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id in ["big_house", "windmill", "drawbridge"] and not s.has_meta("rival"):
			by[s.id] = s
	ok(by.big_house.furn_points() == 12, "Möbel geladen", by.big_house.furn())
	ok(by.windmill.inv.count("flour") == 5, "Mühle geladen", by.windmill.inv.contents())
	ok(by.drawbridge.get_meta("up", false) and by.drawbridge.get_node("Draw").k > 0.9, "Brücke geladen oben")
	print("TEST DONE")
	get_tree().quit()
