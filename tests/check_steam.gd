extends Node
## Profil, Geschichte und Enden, Tastenbelegung, Controller, Übersetzung – ohne Bild. Schreibt nur test_*.cfg.
func ok(b: bool, t: String) -> void:
	print("TEST ", "OK   " if b else "FAIL ", t)


func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _ready() -> void:
	var P := Game.Profile
	P._d = {"worlds": {1: {"nights": 9, "lost": 1, "castles": 1}}, "ach": {}}
	ok(P.echoes() == 16 and P.has("stone") and not P.has("merchant"), "Echos %d" % P.echoes())
	# Tasten
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F
	Game.bind_key("interact", ev)
	ok(Game.key_text("interact") == "F" and Game.key_text("build_menu") == "E", "Tausch %s/%s" % [Game.key_text("interact"), Game.key_text("build_menu")])
	ok(Game.fit_keys("[E] x [F]") == "[F] x [E]", Game.fit_keys("[E] x [F]"))
	Game.load_settings()
	ok(Game.key_text("interact") == "F", "Belegung gespeichert")
	key(KEY_F)
	ok(Input.is_action_pressed("interact"), "neue Taste wirkt")
	key(KEY_F, false)
	Game.reset_keys()
	ok(Game.key_text("interact") == "E", "zurückgesetzt")
	# Welt
	Game.reset()
	Game.rules = Game.default_rules()
	Game.rules.merge({"totem": "stone", "world": "winter", "kit": "hunter"}, true)
	var w: Node = load("res://main.tscn").instantiate()
	add_child(w)
	await get_tree().create_timer(1.0).timeout
	var tot = w.get_node("Camp/Totem")
	ok(tot.max_hp == 750.0 and tot.hp == 750.0, "Steintotem %d" % tot.hp)
	ok(w.season_index() == 3, "Winter")
	ok(Game.count("bow") == 1 and Game.count("arrow") == 25 and "bow" in Game.hotbar, "Jägerausrüstung")
	# Controller
	var pad: Node = Game.get_children().filter(func(n): return n.has_method("drive"))[0]
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	pad._button(JOY_BUTTON_A, true)
	Input.flush_buffered_events()
	print("Maus ", Input.mouse_mode, "  Springen ", Input.is_action_pressed("jump"))
	pad._button(JOY_BUTTON_A, false)
	# Geschichte
	var st: Node = w.story
	Game.has_axe = true
	Game.npc_progress["Totem"] = [tot.quests.size(), false]
	ok(not st.has_lore(), "noch keine Geschichte")
	Game.waves_done = 9
	st.seen = 10
	st.given = 8
	var said := []
	Game.message.connect(func(t): said.append(t))
	for i in 3:
		tot.interact(w.player)
	ok(said.size() == 3 and "You give, and I grow" in said[2], "drei Geschichten, genährt")
	ok(not st.ready_to_choose(), "Wahl noch zu")
	Game.waves_done = 20
	w.wave = 20
	w.wave_paid = 20
	st.tell(); st.tell()
	ok(st.ready_to_choose() and st.why_not("burn") != "" and st.why_not("feed") == "", "Wahl offen, Zerbrechen gesperrt")
	st.choose("burn")
	ok(st.finale == "", "gesperrtes Ende bleibt gesperrt")
	st.choose("feed")
	ok(st.finale == "feed" and w.nights.tonight() == "blood", "letzte Nacht: Blutmond")
	var sv: Dictionary = w.save_data()
	ok(sv.story.finale == "feed" and sv.rules.totem == "stone", "im Spielstand")
	w.wave = 21
	w._pay_wave()
	ok(st.ending == "feed" and w.player.hud.end_panel != null and "end_feed" in Game.achievements, "Ende gezeigt")
	ok(P.total("ended") == 1 and P.total("nights") == 9 + 21, "Profil %d Nächte" % P.total("nights"))
	w.player.hud.close_end()
	st.ending = "burn"
	w._start_wave()
	ok(w.wave == 21 and not w.pact_open(), "nach dem Zerbrechen keine Wellen")
	st.load_from(sv.story)
	ok(st.finale == "feed" and st.ending == "", "geladen")
	st.finale = ""
	# Grafikstufen
	for q in 3:
		Game.set_setting("quality", float(q))
		ok(w.env.glow_enabled == (q > 0), "Stufe %d" % q)
	Game.set_setting("quality", 1.0)
	# Übersetzung
	Game.set_language("de")
	for t in ["Day 5 dawns", "[E] Repair (40 %) – 3 Wood, 2 Stone\nHold E: repair everything nearby", "+3 Wood", "Warrior", "Night 4 repelled! Orc Band + Rat Swarm\nThe totem holds 72 gold for you.", "Totem: " + st.LORE[0][1], "Spring · Day 3 · 09:05  ☾", "Level 7", "Tonight: Blood Moon  –  Orc Band"]:
		ok(tr(t) != t, tr(t).replace("\n", " | "))
	var miss := []
	for f in ["game", "world", "hud", "totem", "story", "profile", "options", "nights"]:
		pass
	for d in [Game.ITEM_NAMES, Game.STAT_NAMES]:
		for k in d:
			if tr(d[k]) == d[k]:
				miss.append(d[k])
	for a in Game.ACHIEVEMENTS + P.UNLOCKS.map(func(u): return [0, u[3], u[4]]) + Game.BINDS.map(func(b): return [0, b[1], b[1]]):
		for i in [1, 2]:
			if tr(a[i]) == a[i]:
				miss.append(a[i])
	print("TEST gleich geblieben: ", miss)
	var t0 := Time.get_ticks_usec()
	for i in 200:
		tr("[E] Open Material Storage  (%d %% full)" % i)
	print("TEST Mikrosekunden je neuem Text: ", (Time.get_ticks_usec() - t0) / 200)
	print("TEST DONE")
	get_tree().quit()
