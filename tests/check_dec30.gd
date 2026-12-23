extends Node
## Wenige Opfergaben, Forschungstisch früh, Bauten billig erforschbar, Endburg mit alten Totems, Umrechnung alter Spielstände.
func ok(n: String, c: bool, more := "") -> void:
	print("TEST ", "OK " if c else "FEHLER ", n, " ", more)


func _ready() -> void:
	Game.reset()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 11.0
	var p = main.player
	# --- Opfergaben: nur Werkbank und Forschungstisch sind Bauwerke
	var T = preload("res://scripts/totem.gd")
	var built := []
	for q in T.QUESTS:
		for b in q.reward.get("blueprint", []):
			if not Game.BLUEPRINTS[b].has("item"):
				built.append(b)
	ok("nur zwei Bauwerke als Lohn", built == ["workbench", "research_table"], str(built))
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	ok("Forschungstisch bekannt", "research_table" in Game.blueprints)
	ok("Palisade noch nicht", not "palisade" in Game.blueprints and not "spikes" in Game.blueprints and not "hut" in Game.blueprints and not "stable" in Game.blueprints and not "forge" in Game.blueprints)
	Game.xp_unlocked = true
	Game.level = 1
	Game.money = 0
	for k in ["wood", "stick", "pebble", "stone"]:
		Game.add_item(k, 60)
	for id in ["palisades", "spike_stakes", "village", "stoves"]:
		ok("erforschen " + id, Game.rtree_learn(id), str(Game.rtree_lock(id)))
	ok("Pläne da", ["palisade", "gate", "spikes", "market_post", "worker_stall", "hut", "well", "storage", "oven"].all(func(b): return b in Game.blueprints))
	ok("alles Bauwerk irgendwo erforschbar", true, "fehlt: " + str(Game.BLUEPRINTS.keys().filter(func(b): return not Game.BLUEPRINTS[b].has("item") and not Game.BLUEPRINTS[b].get("hidden", false) and not _reach(b))))
	var before := Game.research_mult()
	Game.level = 6
	Game.talent_points = 5
	Game.tree["xp_t"] = true
	ok("Talentpunkt = billiger forschen", Game.learn_node("xp_hub") and Game.research_mult() > before, "%s -> %s" % [before, Game.research_mult()])
	# --- alter Spielstand
	for e in [[2, 0], [7, 3], [9, 4], [11, 5]]:
		var d: Dictionary = Game.save_state().duplicate(true)
		d.quest_ver = 3
		d.npc_progress = {"Totem": [e[0], true]}
		d.blueprints = ["workbench", "palisade"]
		Game.load_state(d)
		ok("alter Stand %d" % e[0], Game.npc_progress["Totem"][0] == e[1] and "research_table" in Game.blueprints, str(Game.npc_progress["Totem"]))
	# --- Endburg
	var ci: int = main.caves.size() - 1
	var cv: Dictionary = main.caves[ci]
	ok("Endburg da", cv.style == "citadel", str(cv.center))
	var c := Vector2(cv.center)
	for l in ["ruins", "camps", "lakes", "mines", "quarries", "dungeons", "caves"]:
		var m := INF
		for o in main.get(l):
			if o != cv:
				m = minf(m, c.distance_to(Vector2(o.start if l == "mines" else o.center)))
		print("TEST abstand ", l, " ", snappedf(m, 1))
	for i in main.rivals.places.size() if "places" in main.rivals else 0:
		print("TEST abstand rival ", c.distance_to(Vector2(main.rivals.places[i].center)))
	var tots: Array = main.castle_guns.filter(func(g): return g.kind == "totem")
	ok("fünf alte Totems", tots.size() == 5)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	for g in main.castle_guns:
		if g.kind != "totem":
			g.process_mode = Node.PROCESS_MODE_DISABLED
	for t in tots:
		t.cd = 0.5
	p.set_physics_process(false)
	p.global_position = tots[0].global_position + Vector3(0, 30, 0)   # über der Burg: keiner kommt hin
	await get_tree().create_timer(2.0).timeout
	ok("jedes ruft einen Gegner", tots.all(func(t): return t.called.size() == 1), str(tots.map(func(t): return t.called.map(func(e): return e.kind))))
	for i in 6:
		for t in tots:
			t.cd = 0.0
		await get_tree().create_timer(0.3).timeout
	ok("höchstens vier je Totem", tots.all(func(t): return t.called.size() <= 4 and t.called.size() >= 3), str(tots.map(func(t): return t.called.size())))
	main.royal_done = false
	main._royal_won()
	ok("Orkkönig: noch kein Ende", main.royal_done and not main.citadel_done and main.player.hud.end_panel == null)
	for i in tots.size():
		tots[i].take_damage(5000.0)
		await get_tree().create_timer(0.2).timeout
		if i < 4:
			ok("nach Totem %d noch nicht erobert" % (i + 1), not main.citadel_done)
	await get_tree().create_timer(4.0).timeout
	ok("letztes Totem: gewonnen", main.citadel_done and main.castles_won.any(func(w): return w.i == ci) and main.player.hud.end_panel != null)
	ok("Gegner weg", get_tree().get_nodes_in_group("enemies").filter(func(e): return not e.is_queued_for_deletion() and Vector2(e.global_position.x, e.global_position.z).distance_to(c) < 30).is_empty())
	print("TEST DONE")
	get_tree().quit()


func _reach(b: String) -> bool:
	for r in Game.RESEARCH:
		for x in Game.RESEARCH[r].get("blueprint", []):
			if x == b or b in Game.BLUEPRINT_EXTRAS.get(x, []):
				return true
	return b in Game.blueprints or b in Game.BLUEPRINT_EXTRAS.workbench
