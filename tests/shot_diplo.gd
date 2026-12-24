extends "res://tests/shot_tax.gd"
## Diplomatie: Brief, Geschenke, Verträge, Frieden (keine Wachen, kein Schaden, kein Überfall), Ware, Hilfe, Krieg, Osrics Liebling. s_diplo_*.jpg


func _pic(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await w(1.2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_diplo_%s.jpg" % n)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(2.0)
	m.trickle_timer = 9999.0
	Game.player_class = "bauer"
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	Game.set_ui_open(false)
	for c in m.player.hud.get_children():
		if c.name.contains("Class"):
			c.queue_free()
	var p = m.player
	var dp = m.diplo
	var hud = p.hud
	p.set_physics_process(false)
	hud.toggle_diplomacy()
	ok(hud.diplo_panel == null, "vor dem Brief kein Menü")
	await to(3, 10.0)
	ok(dp.d.met and Game.letters.any(func(l): return l.title == "Two kings in one valley"), "Brief über die beiden Könige")
	var lv: int = dp.loved()
	print("TEST Liebling: ", dp.who(lv), " verhasst: ", dp.who(1 - lv))
	Game.money = 3000
	for id in ["stone_brick", "iron", "plank", "wool"]:
		Game.add_item(id, 20)
	for l in Game.letters.duplicate():
		Game.letters.erase(l)
	hud.toggle_diplomacy()
	await _pic("start")
	var r0: float = dp.d.rep[0]
	var r1: float = dp.d.rep[1]
	var gold: int = Game.money
	dp.choose(0, "gift2")
	ok(dp.d.rep[0] > r0 + 15 and dp.d.rep[1] < r1 and Game.money == gold - 200, "großes Geschenk: %.0f -> %.0f, der andere %.0f -> %.0f" % [r0, dp.d.rep[0], r1, dp.d.rep[1]])
	dp.choose(0, "gift1")
	ok(Game.money == gold - 200, "nur ein Geschenk am Tag")
	dp.choose(0, "sign")
	ok(dp.d.pact[0] == 0, "ohne Vertrauen keine Unterschrift")
	dp.d.rep[0] = 10.0
	dp.choose(0, "sign")
	ok(dp.d.pact[0] == 1 and Game.money == gold - 300, "Waffenstillstand")
	await _pic("truce")
	# Frieden im Lager: hingehen, Wachen bleiben ruhig, nichts nimmt Schaden
	hud.close_menus()
	var c0: Vector2i = m.rivals.camps[0].at
	p.global_position = Vector3(c0.x + 6, m.rivals._lm(0).h + 1.0, c0.y + 6)
	for i in 80:
		await w(0.5)
		if get_tree().get_nodes_in_group("enemies").filter(func(e): return e.has_meta("rival")).size() >= 4:
			break
	var folk := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.has_meta("rival"))
	var hp0: float = Game.player_hp if "player_hp" in Game else p.hp
	await w(6.0)
	print("TEST leben ", hp0, " -> ", p.hp, " wachsam ", folk.filter(func(e): return is_instance_valid(e) and e.alerted).map(func(e): return e.kind))
	ok(folk.size() >= 4 and p.hp >= hp0 - 0.5 and not folk.any(func(e): return is_instance_valid(e) and e.alerted), "%d Leute im Lager, keiner greift an" % folk.size())
	var f = folk[0]
	var fh: float = f.hp
	f.take_damage(30.0)
	ok(f.hp == fh, "im Frieden kein Schaden")
	ok(not preload("res://scripts/foes.gd").awake(get_tree()).has(f), "Türme und Krieger zielen nicht auf sie")
	await _pic("lager")
	p.global_position = Vector3(3, m.CAMP_H + 0.2, 6)
	# Handel, Bündnis, Hilfe
	dp.d.rep[0] = 35.0
	dp.choose(0, "sign")
	dp.choose(0, "buy0")
	ok(dp.d.pact[0] == 2 and dp.d.wares[0] == m.day_count, "Handelsvertrag und Ware gekauft")
	dp.d.rep[0] = 65.0
	dp.choose(0, "sign")
	dp.choose(0, "help")
	await w(1.0)
	ok(dp.d.pact[0] == 3 and m.tax.guests(1).size() == 4 and m.tax.guests(0).is_empty(), "Bündnis, vier Krieger")
	print("TEST ", m.tax.guests(1)[0].get_prompt())
	hud.toggle_diplomacy()
	await _pic("ally")
	hud.close_menus()
	p.global_position = Vector3(0, m.CAMP_H + 0.2, 7)
	await _pic("warriors")
	# Kein Überfall trotz fertigem Heer
	var c = m.rivals.camps[0]
	c.merge({"scout": 2, "next": 0, "army": 40, "age": 5.0}, true)
	ok(not m.rivals.ready_to_attack(0), "Verbündeter greift nie an")
	dp.choose(0, "war")
	c.merge({"scout": 2, "next": 0}, true)
	ok(dp.d.pact[0] == 0 and m.rivals.ready_to_attack(0) == not (lv == 0 and m.tax.protects()), "nach der Kriegserklärung schon")
	# Osric
	m.tax.d.merge({"on": true, "next": 9, "owed": {"gold": 100, "wood": 40}, "favour": 8.0, "streak": 2}, true)
	hud.toggle_diplomacy()
	hud.diplo_panel._pick(2)
	await _pic("osric")
	ok(not m.rivals.ready_to_attack(lv), "Osrics Liebling bleibt daheim, solange man pünktlich zahlt")
	dp.choose(2, "ease")
	ok(m.tax.d.owed.gold == 50 and m.tax.d.favour == 5.0, "halbe Steuer für Gunst")
	dp.choose(2, "men")
	await w(1.0)
	ok(m.tax.guests(0).size() == 4 and m.tax.d.favour == 1.0, "Soldaten erbeten")
	hud.close_menus()
	# Wunsch und Kündigung
	dp.d.wish[1] = {"id": "wood", "n": 20, "until": 20}
	Game.add_item("wood", 20)
	var q: float = dp.d.rep[1]
	dp.choose(1, "wish")
	ok(dp.d.rep[1] >= q + 14.0 and dp.d.wish[1].is_empty(), "Wunsch erfüllt")
	dp.d.pact[1] = 2
	dp.d.rep[1] = 5.0
	await w(1.5)
	ok(dp.d.pact[1] == 1, "bei schlechtem Ruf kündigt er eine Stufe")
	# Speichern
	var s: Dictionary = dp.save()
	dp.load_state(s)
	ok(dp.d.pact[1] == 1 and dp.d.pact[1] is int, "Spielstand")
	# Der Liebling fällt
	dp.d.pact = [0, 0]
	m.tax.d.army = -1
	m.rivals.fall(lv)
	ok(m.tax.d.army == m.day_count + 1 and m.tax.d.favour == 0.0, "Liebling gefallen: Osric schickt Soldaten")
	hud.toggle_diplomacy()
	hud.diplo_panel._pick(lv)
	await _pic("fallen")
	print("TEST fertig")
	get_tree().quit()
