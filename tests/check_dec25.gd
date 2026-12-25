extends Node
## Prüft die Punkte vom 25. Dezember: Schatzkarte, vergrabene Truhe, Bauring, Signalfeuer, Felder am Kanal, Fallgrube, Esc.
var m: Node3D
var bad := 0


func shot(n: String) -> void:
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_%s.jpg" % n)


func check(what: String, ok: bool, more = "") -> void:
	if not ok:
		bad += 1
	print("TEST ", "ok   " if ok else "FALSCH ", what, " ", more)


func esc() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_ESCAPE
	e.keycode = KEY_ESCAPE
	e.pressed = true
	get_viewport().push_input(e)
	await get_tree().process_frame


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.hour = 12.0
	Game.give_axe()
	Game.xp_unlocked = true
	Game.player_class = "krieger"
	var p: Node3D = m.player
	var tot: Node = m.get_node("Camp/Totem")
	# Feuer
	var f := []
	for h in [12.0, 18.0, 20.0, 22.0, 23.9, 0.5, 3.0, 5.5, 7.5]:
		m.hour = h
		f.append(snappedf(m.totem_fire(), 0.01))
	check("Feuer die ganze Nacht, Gipfel Mitternacht", f[0] == 0.0 and f[2] > 0.3 and f[4] > 0.95 and f[7] > 0.3 and f[8] == 0.0, f)
	m.hour = 12.0
	# Bauring
	check("nichts im Ring", not m.can_place("workbench", Vector3i(3, m.h_at(3, 3), 3), Vector3(20, 0, 20)) and m.can_place("workbench", Vector3i(8, m.h_at(8, 8), 8), Vector3(20, 0, 20)))
	# Phasen
	var ph := []
	for k in [1.0, 0.76, 0.7, 0.45, 0.2]:
		tot.hp = tot.max_hp * k
		ph.append([tot.phase(), tot.lure()])
	check("vier Phasen", ph[0][0] == 0 and ph[1][0] == 0 and ph[2][0] == 1 and ph[3][0] == 2 and ph[4][0] == 3, ph)
	tot.hp = tot.max_hp
	Game.rules = Game.new_rules()
	var sizes := []
	for n in range(1, 11):
		var c := 0
		for tr_ in m._wave_troops(n):
			c += tr_[1].size()
		sizes.append(c)
	print("TEST Wellen Normal ", sizes)
	# Schatz
	m.day_count = 7
	m.road.events.append_array([])
	p.global_position = Vector3(20, m.ground_y(20, 20) + 0.5, 20)
	var had: int = m.road.treasures().size()
	m.road.new_treasure(-1)
	var ok: bool = m.road.treasures().size() == had + 1
	check("Schatz vergraben", ok)
	if ok:
		var e: Dictionary = m.road.treasures()[-1]
		var c := Vector2i(floori(e.pos.x), floori(e.pos.z))
		check("drei Schichten tief", roundi(m.h_at(c.x, c.y) - e.pos.y) == 3, m.h_at(c.x, c.y) - e.pos.y)
		Game.add_item("treasure_map")
		Game.hotbar[4] = "treasure_map"
		p.global_position = Vector3(c.x + 0.5, m.h_at(c.x, c.y) + 0.3, c.y + 2.6)
		p.rotation.y = 0.0
		p.cam.rotation.x = -0.15
		Game.select_slot(4)
		await shot("karte")
		Game.select_slot(5)
		p.cam.rotation.x = -0.9
		for i in 3:
			await shot("truhe%d" % i)
			var why: String = m.dig(c.x, c.y)
			check("graben %d" % i, why == "" and e.node._bare() == (i == 2), why)
		await shot("truhe3")
		e.node.interact(p)
		check("Karte weg", Game.count("treasure_map") == 0)
	# Kanal und Feld
	var spot := Vector2i(26, 26)
	for z in range(20, 60):
		var flat := true
		for dx in 6:
			for dz in 4:
				flat = flat and m.h_at(30 + dx, z + dz) == m.h_at(30, z) and m.terrain_locked(30 + dx, z + dz) == "" and m._ground_free(30 + dx, z + dz)
		if flat:
			spot = Vector2i(30, z)
			break
	check("kein Feld ohne Wasser", not m.near_flow(spot.x, spot.y + 1))
	# Fallgrube
	var h: int = m.h_at(spot.x, spot.y)
	for i in 2:
		for q in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)]:
			m._dig_apply(spot.x + q.x, spot.y + q.y, h - 1 - i)
	var cell: Vector3i = m.pit_spot(Vector3(spot.x + 2, h, spot.y + 2))
	check("Grube 2x2", m.pit_why(cell) == "", [cell, m.pit_why(cell)])
	m._dig_apply(spot.x + 3, spot.y + 1, h - 2)
	m._dig_apply(spot.x + 3, spot.y + 2, h - 2)
	cell = m.pit_spot(Vector3(spot.x + 2, h, spot.y + 2))
	check("Grube 3x2 geht nicht", m.pit_why(cell) != "", m.pit_why(cell))
	# Feld anlegen und wieder einebnen
	var fc := Vector2i(spot.x, spot.y)
	m._make_plot(fc)
	m.plant_crop("seed_wheat", Vector3(fc.x + 0.5, h, fc.y + 0.5))
	await get_tree().create_timer(0.3).timeout
	check("bepflanzt", m.farmland.has(fc) and m.planted.has(fc))
	m.untill(fc)
	await get_tree().create_timer(0.3).timeout
	check("Feld zerstört", not m.farmland.has(fc) and not m.planted.has(fc))
	if not m.stream_cells.is_empty():
		var n := 0
		for s in m.stream_cells:
			if m.near_flow(s.x + 2, s.y):
				n += 1
		check("Felder am Bach", n > m.stream_cells.size() / 3, [n, m.stream_cells.size()])
	# Leiste über den Fenstern
	p.global_position = Vector3(8, m.ground_y(8, 8) + 0.4, 8)
	for k in 4:
		tot.hp = tot.max_hp * (0.98 - k * 0.25)
		await get_tree().create_timer(0.15).timeout
		if k == 0:
			await shot("leiste_spiel")
		p.hud.toggle_inventory() if not Game.ui_open else null
		await shot("leiste%d" % k)
	await esc()
	check("Esc schließt Inventar", not Game.ui_open)
	m.diplo.d.met = true   # sonst geht die Diplomatie nicht auf und Esc öffnet das Pausenmenü
	for o in ["toggle_workers", "toggle_map", "toggle_book", "toggle_diplomacy", "toggle_production", "toggle_build_menu"]:
		p.hud.call(o)
		await get_tree().create_timer(0.2).timeout
		var was: bool = Game.ui_open
		await esc()
		check("Esc " + o, was and not Game.ui_open, was)
	print("TEST Fehler: ", bad)
	print("TEST DONE")
	get_tree().quit()
