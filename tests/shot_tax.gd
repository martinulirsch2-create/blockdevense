extends Node
## Königliche Abgaben: Brief, Forderung, Besuch, Zahlen, Gunst mit Angeboten, geliehene Soldaten, Weigerung, Strafexpedition, Freiheit. s_tax_*.jpg
var m


func _shot(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_tax_%s.jpg" % n)


func ok(c: bool, s: String) -> void:
	print("TEST ", "ok " if c else "FEHLER ", s)


func w(s: float) -> void:
	await get_tree().create_timer(s).timeout


func to(day: int, h: float) -> void:
	m.day_count = day
	m.hour = h
	m._update_daylight()
	await w(1.3)


## Besuch abwarten: Morgen des Tages, Weg gesucht, dann Mittag.
func visit() -> void:
	await to(m.tax.d.next, 8.7)
	for i in 60:
		if m.tax.d.state == "here":
			break
		await w(0.5)
	await to(m.tax.d.next, 12.0)


func fill() -> void:
	Game.money = 5000
	for id in m.tax.d.owed:
		if id != "gold":
			Game.add_item(id, m.tax.d.owed[id])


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
	var t = m.tax
	p.set_physics_process(false)
	await to(5, 10.0)
	ok(not t.d.on, "vor der Stufe Dorf kein Brief")
	Game.camp_level = 3
	m.camp_level = 3
	await w(1.5)
	ok(t.d.on and t.d.next == 7, "Brief vom König, erster Besuch Tag %d" % t.d.next)
	print("TEST Forderung ", t.d.owed)
	await _shot("0_brief")
	await to(6, 9.0)
	ok(t.d.told, "Brief mit der Forderung am Vortag")
	for i in 5:   # alle Briefe lesen, Bilder der beiden vom König
		p.hud.letters.open()
		await w(2.2)
		await _shot("b%d" % i)
		p.hud.letters.put_away()
		await w(1.0)
	Game.set_ui_open(false)
	p.hud.close_menus()
	fill()
	await visit()
	var c = t.get_node_or_null("Collector")
	ok(c != null and t.waiting(), "Steuereintreiber da, Weg %d Punkte" % t.d.path.size())
	if c == null:
		get_tree().quit()
		return
	var at: Vector3 = c.global_position
	print("TEST steht bei ", at, " angekommen ", c.arrived())
	var out := Vector3(at.x, 0, at.z).normalized()
	p.global_position = at - out * 2.6 + Vector3(0.6, 0.2, 0)
	p.look_at(Vector3(at.x, p.global_position.y, at.z))
	p.cam.rotation.x = -0.02
	await w(1.5)
	await _shot("1_besuch")
	print("TEST Pergament: ", p.hud.quest.text.replace("\n", " | "))
	c.interact(p)
	await w(0.6)
	ok(t.can_pay(), "genug da")
	await _shot("2_fenster")
	var g0: int = Game.money
	var owed: Dictionary = t.d.owed.duplicate()
	p.hud.close_menus()
	t.choose("pay")
	await w(0.7)
	ok(t.d.state == "paid" and Game.money == g0 - owed.gold and t.d.streak == 1 and t.d.favour == 1.0, "bezahlt, Gunst %s" % t.d.favour)
	for id in owed:
		if id != "gold" and Game.count(id) != 0:
			print("TEST Rest ", id, " ", Game.count(id))
	await to(t.d.next, 18.5)
	ok(t.d.state == "" and t.d.visits == 1 and t.d.next == 11, "nächster Besuch Tag %d" % t.d.next)
	# zweiter Besuch: Aufschub
	fill()
	await visit()
	var o2: Dictionary = t.d.owed.duplicate()
	t.choose("late")
	await to(t.d.next, 18.5)
	ok(t.d.next == 12 and t.d.owed.gold > o2.gold and t.d.streak == 0, "Aufschub: morgen, %s statt %s Gold" % [t.d.owed.gold, o2.gold])
	fill()
	await visit()
	t.choose("late")
	ok(t.d.state == "here", "kein zweiter Aufschub")
	t.choose("pay")
	await to(t.d.next, 18.5)
	# treu zahlen bis zum Angebot
	var paid := 0
	while t.d.offer < 0 and paid < 6:
		fill()
		await visit()
		t.choose("pay")
		paid += 1
		if t.d.offer < 0:
			await to(t.d.next, 18.5)
	ok(t.d.offer == 0, "Angebot nach %d pünktlichen Zahlungen, Gunst %s" % [paid, t.d.favour])
	c = t.get_node_or_null("Collector")
	c.interact(p)
	await w(0.6)
	await _shot("3_angebot")
	p.hud.close_menus()
	var f0: float = t.d.favour
	t.choose("decline")
	ok(t.d.favour > f0, "abgelehnt: Gunst %s -> %s" % [f0, t.d.favour])
	await to(t.d.next, 18.5)
	fill()
	await visit()
	t.choose("pay")
	await w(0.3)
	ok(t.d.offer == 1, "danach größeres Angebot (%d)" % t.d.offer)
	var huts: int = m.crew().size()
	t.choose("troops")
	await w(2.0)
	var gs: Array = t.guests()
	ok(gs.size() == 6 and m.crew().size() == huts, "%d Soldaten geliehen, zählen nicht als Arbeiter" % gs.size())
	print("TEST Rückgabe ", gs[0].get_prompt())
	if gs.size() > 0:
		p.global_position = gs[0].global_position - out * 4.0 + Vector3(0, 0.3, 0)
		p.look_at(Vector3(gs[0].global_position.x, p.global_position.y, gs[0].global_position.z))
		await w(0.4)
		await _shot("4_soldaten")
	var sv: Dictionary = m.save_data()
	ok(sv.has("tax") and sv.tax.streak == t.d.streak and str(sv.workers).contains("guest"), "Spielstand enthält Abgaben und Soldaten")
	var until: int = gs[0].guest()
	# Weigerung
	await to(t.d.next, 18.5)
	fill()
	Game.money = 700
	await visit()
	t.choose("refuse")
	await w(0.6)
	ok(t.guests().is_empty() and t.d.favour == 0.0 and t.d.army == m.day_count + 1, "geweigert (Soldaten blieben bis Tag %d)" % until)
	p.hud.close_menus()
	await to(t.d.army, 9.7)
	ok(t.men.size() == t.army_size(), "Strafexpedition: %d Soldaten" % t.men.size())
	if not t.men.is_empty():
		var e = t.men[0]
		var away := Vector3(e.global_position.x, 0, e.global_position.z).normalized()
		p.global_position = e.global_position - away * 7.0 + Vector3.UP * 1.5
		p.look_at(e.global_position + Vector3.UP * 0.6)
		await w(1.2)
		await _shot("5_strafe")
		var d0 := Vector2(e.global_position.x, e.global_position.z).length()
		await w(8.0)
		if is_instance_valid(e):
			print("TEST Hauptmann Abstand ", d0, " -> ", Vector2(e.global_position.x, e.global_position.z).length())
		await _shot("6_marsch")
	await to(m.day_count, 18.2)
	ok(Game.money < 700, "am Abend geplündert, Gold %d" % Game.money)
	await to(m.day_count, 22.6)
	ok(t.d.army == -1 and t.men.is_empty(), "Soldaten abgezogen")
	# dreimal abwehren
	for i in 3:
		fill()
		await visit()
		t.choose("refuse")
		await to(t.d.next, 18.6)
		await to(t.d.army, 9.7)
		for e in t.men.duplicate():
			e.take_damage(99999.0)
		await w(1.5)
		ok(t.d.beaten == i + 1, "Zug %d abgewehrt" % (i + 1))
	ok(t.d.free, "der König gibt auf")
	await w(0.5)
	await _shot("7_frei")
	print("TEST fertig")
	get_tree().quit()
