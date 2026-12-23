extends Node
## Spielregeln. BD_PART = ui (Fenster in Menü und Pause, Bilder nach SHOT_DIR) | fight (Probekampf; BD_DIFF = Easy/Normal/Hard) | old (Regeln alter Spielstände)
var main


func _diff(n: String) -> Dictionary:
	for d in Game.DIFFICULTIES:
		if d[0] == n:
			return d[1]
	return {}


func _shot(n: String) -> void:
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/rules_" + n + ".png")


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)
		await get_tree().process_frame


func _ready() -> void:
	await call("_part_" + OS.get_environment("BD_PART"))
	print("TEST DONE")
	get_tree().quit()


func _world() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	Game.has_axe = true
	main.hour = 10.0


func _part_ui() -> void:
	var menu: Control = load("res://menu.tscn").instantiate()
	add_child(menu)
	await get_tree().create_timer(0.8).timeout
	menu._open_setup(false)
	await get_tree().create_timer(0.3).timeout
	var P = menu.rules_panel
	print("TEST start stufe=", P.diff_buttons.filter(func(b): return b.button_pressed).map(func(b): return b.text), " sichtbar=", P.diff_buttons.filter(func(b): return b.visible).map(func(b): return b.text))
	for i in 4:
		await _click(P.tab_buttons[i].get_global_rect().get_center())
		print("TEST reiter ", P.tab_buttons[i].text, " offen=", P.pages.map(func(p): return p.visible), " passt=", get_viewport().get_visible_rect().encloses(menu.rules_panel.get_parent().get_parent().get_global_rect()), " rollt=", P.pages[i].size.y > P.pages[i].get_parent().get_parent().size.y + 1.0)
		await _shot("menu%d" % i)
	for d in ["Hard", "Easy", "Advanced", "Normal"]:
		for b in P.diff_buttons:
			if b.text == d:
				await _click(b.get_global_rect().get_center())
		print("TEST ", d, " -> ", Game.difficulty_name(menu.setup_rules), " regler=", P.values.rv_often.text, " / ", P.values.rv_size.text, " / ", P.values.count.text)
	await _click(P.tab_buttons[1].get_global_rect().get_center())
	var s: HSlider = P.sliders.rv_size
	await _click(s.get_global_rect().position + Vector2(s.size.x - 3, s.size.y * 0.5))
	print("TEST regler per maus rv_size=", menu.setup_rules.rv_size, " name=", Game.difficulty_name(menu.setup_rules), " text=", P.diff_label.text)
	await _shot("custom")
	Game.rules = menu.setup_rules.duplicate()
	menu.queue_free()
	await _world()
	await get_tree().create_timer(1.0).timeout
	print("TEST im spiel rv_size=", Game.rule("rv_size"), " gespeichert=", main.save_data().rules == Game.rules)
	main.pause_menu.open()
	await _shot("pause")
	main.pause_menu._open_rules()
	var R = main.pause_menu.rules_box.find_child("Rules", true, false)
	await get_tree().create_timer(0.3).timeout
	for b in R.diff_buttons:
		if b.text == "Hard":
			await _click(b.get_global_rect().get_center())
	await _shot("pause_rules")
	print("TEST pause -> ", Game.difficulty_name())
	for k in 2:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ESCAPE
		e.keycode = KEY_ESCAPE
		e.pressed = true
		get_viewport().push_input(e, true)
		await get_tree().process_frame
		await get_tree().process_frame
		print("TEST esc ", k + 1, " regeln offen=", is_instance_valid(main.pause_menu.rules_box), " pause offen=", main.pause_menu.is_open(), " angehalten=", get_tree().paused)
	# Wirkung auf neue Gegner
	for d in ["Easy", "Normal", "Advanced", "Hard"]:
		Game.rules.merge(_diff(d), true)
		var o = main._spawn_enemy("orc", Vector3(70, 20, 0))
		var r = main._spawn_enemy("r0_warrior", Vector3(74, 20, 0))
		print("TEST ", d, " ork=", snappedf(o.hp, 0.1), "/", snappedf(o.damage, 0.1), " krieger=", snappedf(r.hp, 0.1), "/", snappedf(r.damage, 0.1), " welle4=", main._wave_kinds(4).size(), " easy_mode=", Game.easy_mode())
		o.free()
		r.free()


func _part_old() -> void:
	var full := Game.rules_from_save({"count": 0.8, "hp": 0.8, "dmg": 0.75, "roam": 0.5, "gold": 1.3, "map": 0.0, "tempo": 1.4, "grow": 1.0, "death": 1.0})
	print("TEST alt leicht -> ", Game.difficulty_name(full), " rv_size=", full.rv_size, " tempo=", full.tempo)
	print("TEST alt schwer -> ", Game.difficulty_name(Game.rules_from_save({"count": 1.25, "hp": 1.3, "dmg": 1.3, "roam": 1.6, "gold": 0.8, "map": 1.0})))
	print("TEST alt eigen -> ", Game.difficulty_name(Game.rules_from_save({"count": 1.25, "hp": 1.0, "dmg": 1.0, "roam": 1.0, "gold": 1.0, "map": 1.0})))
	print("TEST ohne regeln -> ", Game.difficulty_name(Game.rules_from_save({})))
	for p in Game.SAVE_SLOTS + [Game.AUTO_SAVE]:   # nur lesen
		if FileAccess.file_exists(p):
			var d: Dictionary = Game.read_save(p)
			print("TEST ", p, " tag=", d.get("day"), " stufe=", Game.difficulty_name(Game.rules_from_save(d.get("rules", {}))), " roh=", d.get("rules", {}))


## Einer mit Schwert gegen die Krieger eines Angriffs, ohne Mauern, Arbeiter, Rüstung oder Blocken: wie knapp wird es?
func _part_fight() -> void:
	await _world()
	Game.rules.merge(_diff(OS.get_environment("BD_DIFF")), true)
	for n in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("inhabitants"):
		n.queue_free()
	var p = main.player
	var rv = main.rivals
	rv.set_process(false)
	main.set_process(false)
	await get_tree().process_frame
	Engine.time_scale = 3.0
	for w in [0, 1, 2, 4, 6]:
		var out := []
		for sword in ["sword", "iron_sword"]:
			Game.inventory[sword] = 1
			Game.hotbar[0] = sword
			Game.selected = 0
			p._on_hotbar_changed()
			p.hp = Game.hp_max()
			p.stamina = p.stamina_max()
			p.downed = 0.0
			p.global_position = Vector3(8, main.ground_y(8, 8) + 0.2, 8)
			rv.camps[0].waves = w
			var foes := []
			var many: int = rv.band(0)
			for k in many:
				var a := 0.5 * k
				var at: Vector3 = p.global_position + Vector3(cos(a), 0, sin(a)) * 12.0
				at.y = main.ground_y(at.x, at.z) + 0.5
				var e = main._spawn_enemy("r0_warrior", at)
				e.set_level(1 + w / 3)
				foes.append(e)
			var n := foes.size()
			var t := 0.0
			var low: float = p.hp
			while t < 60.0 and low > 0.0 and not foes.is_empty():
				await get_tree().physics_frame
				t += get_physics_process_delta_time()
				foes = foes.filter(func(e): return is_instance_valid(e) and e.hp > 0)
				low = minf(low, p.hp)
				var best: Node3D = null
				for e in foes:
					if best == null or e.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
						best = e
				if best:
					var to: Vector3 = best.global_position + Vector3.UP * 1.0 - p.cam.global_position
					p.rotation.y = atan2(-to.x, -to.z)
					p.cam.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
					if to.length() < 2.9:
						p._attack()
			out.append("%s: %d Krieger, besiegt %d, Leben %d, %d s" % [sword, n, n - foes.size(), maxi(0, int(low)), int(t)])
			for e in get_tree().get_nodes_in_group("enemies"):
				e.queue_free()
			await get_tree().process_frame
			if p.hp <= 0.0 or low <= 0.0:
				p.hp = 100.0
				Game.set_ui_open(false)
			await get_tree().create_timer(1.0).timeout
		print("TEST ", OS.get_environment("BD_DIFF"), " Angriff ", w + 1, "  ", "  |  ".join(out))
