extends Node
## Kälte im Winterbiom (kurz draußen schadet nicht, lange schon), Feuer startet leer, Pflasterweg in einer Reihe. s_cf_*.jpg
var m


func _ok(what: String, k: bool) -> void:
	print("TEST ", "OK " if k else "FEHLER ", what)


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_cf_%s.jpg" % n)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.trickle_timer = 9999.0
	m.autosave_t = -1e9
	m.hour = 11.0
	m.pause_menu._unlock_all()
	var p = m.player
	p.set_physics_process(false)
	# Feuer
	var c := Vector3i(16, 0, 16)
	for id in ["torch", "campfire"]:
		c.y = m.h_at(c.x, c.z)
		m.place_structure(id, c, 0)
		await get_tree().process_frame
		var s = m.structures.get(c)
		_ok(id + " startet leer und aus", s != null and not s.is_lit() and not s.can_burn())
		print("TEST Hinweis ", s.get_prompt())
		var fl = s.find_child("Flame", true, false)
		_ok(id + " ohne Flamme", fl == null or not fl.visible)
		s.inv.add("wood", 2)
		s.set_out(false)
		await get_tree().create_timer(1.2).timeout
		_ok(id + " brennt mit Holz", s.is_lit() and fl.visible)
		c.x += 4
	# Weg
	Game.add_item("stone_brick", 200)
	Game.add_item("pebble", 200)
	p.global_position = Vector3(18, m.ground_y(18, 26) + 0.1, 26)
	Game.set_hotbar_slot(0, "path")
	Game.select_slot(0)
	p._on_hotbar_changed()
	p.set_process(false)
	await get_tree().process_frame
	print("TEST Bauplan in der Hand: ", p.ghost_id)
	p.line_start = Vector3i(12, m.h_at(12, 22), 22)
	for e in [Vector3i(24, 0, 22), Vector3i(19, 0, 29)]:
		p.line_active = true
		p.ghost_cell = Vector3i(e.x, m.h_at(e.x, e.z), e.z)
		var want: int = p._line_cells().size()
		var n0 := get_tree().get_nodes_in_group("structures").size()
		p._place_line()
		await get_tree().process_frame
		_ok("Weg gezogen: %d von %d Feldern" % [get_tree().get_nodes_in_group("structures").size() - n0, want], get_tree().get_nodes_in_group("structures").size() - n0 >= want - 2)
	if DisplayServer.get_name() != "headless":
		m.player.hud.visible = false
		var cam := Camera3D.new()
		m.add_child(cam)
		cam.current = true
		cam.global_position = Vector3(16, m.ground_y(16, 27) + 3.0, 28)
		cam.look_at(Vector3(18, m.ground_y(18, 22), 21))
		await get_tree().create_timer(1.0).timeout
		await _shot("weg")
	# Kälte: Frühling, Tag, Schneeland, ohne Kleidung
	for x in range(-480, 480, 12):
		var hit := false
		for z in range(-480, 480, 12):
			if m.season_amount(x, z, m.BIOME_SNOW) > 0.99 and m.h_at(x, z) > 2:
				p.global_position = Vector3(x, m.h_at(x, z) + 1, z)
				hit = true
				break
		if hit:
			break
	print("TEST Luft im Schnee ", p.air_temp(), " Ort ", p.global_position)
	Game.body_temp = 37.0
	p._freeze_t = 0.0
	var t := 0.0
	var first := -1.0
	var hp0: float = p.hp
	while t < 900.0 and first < 0.0:
		p._body_temp(0.5)
		t += 0.5
		if p.hp < hp0:
			first = t
	print("TEST erster Schaden nach ", first, " s, Körper ", Game.body_temp)
	_ok("erst nach einer Weile", first > 60.0 and first < 400.0)
	p.global_position = Vector3(20, m.ground_y(20, 24), 24)
	var h1: float = p.hp
	for i in 40:
		p._body_temp(0.5)
	_ok("draußen aus der Kälte kein Schaden mehr", p.hp >= h1)
	get_tree().quit()
