extends Node
## Heilerin, Feuer mit Brennstoff, Tränke und Essen, Klassenwerte, freies Bauen, Magier ab Start.
var main
var p


func _hold(id: String, n := 1) -> void:
	Game.add_item(id, n)
	for i in Game.hotbar.size():
		if Game.hotbar[i] == id:
			Game.select_slot(i)
			return
	Game.hotbar[0] = id
	Game.select_slot(0)


func _ready() -> void:
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.0
	p = main.player
	# --- Bauen: zwei Werkbänke und Öfen im früher gesperrten Bereich, Mauer dort weiter verboten
	var y := func(x, z): return main.h_at(x, z)
	var c1 := Vector3i(6, y.call(6, 6), 6)
	var c2 := Vector3i(8, y.call(8, 6), 6)
	print("TEST bauen bank1=", main.can_place("workbench", c1, Vector3.ZERO), " bank_in_der_mitte=", main.can_place("workbench", Vector3i(3, y.call(3, 3), 3), Vector3.ZERO), " mauer_dort=", main.can_place("stone_wall", Vector3i(3, y.call(3, 3), 3), Vector3.ZERO))
	main.place_structure("workbench", c1, 0)
	print("TEST bank2=", main.can_place("workbench", c2, Vector3.ZERO), " am_totem=", main.can_place("workbench", Vector3i(1, y.call(1, 1), 1), Vector3.ZERO))
	# --- Lagerfeuer
	var f := Vector3i(-7, y.call(-7, 6), 6)
	main.place_structure("campfire", f, 0)
	await get_tree().create_timer(0.3).timeout
	var s = main.structures[f]
	print("TEST feuer an=", s.is_lit(), " warm=", s.warm_dist(), " rest=", s.get_meta("burn", -1))
	s.set_meta("burn", 0.05)
	await get_tree().create_timer(0.4).timeout
	print("TEST feuer leer an=", s.is_lit(), " warm=", s.warm_dist(), " text=", s.prompt() if s.has_method("prompt") else "?")
	s.inv.add("coal", 1)
	await get_tree().create_timer(0.4).timeout
	print("TEST feuer kohle an=", s.is_lit(), " rest=", s.get_meta("burn", -1), " text=", s.prompt() if s.has_method("prompt") else "?")
	p.global_position = Vector3(-6.0, y.call(-7, 7) + 0.2, 8.5)
	await get_tree().create_timer(0.3).timeout
	print("TEST spieler warm=", p._near_heat())
	var rk = null
	for t in main.find_children("*", "StaticBody3D", true, false):
		if t.get("item") == "stone" and t.has_method("chop") and t.get_children().any(func(c): return c is MeshInstance3D and c.material_override is ShaderMaterial):
			rk = t
			break
	if rk:
		var rm = rk.get_children().filter(func(c): return c is MeshInstance3D)[0]
		var m0b = rm.material_override
		rk._shake(0.06)
		await get_tree().create_timer(0.06).timeout
		var own: bool = rm.material_override != m0b
		await get_tree().create_timer(0.4).timeout
		print("TEST stein eigenes material=", own, " zurueck=", rm.material_override == m0b, " neigung=", rk.rotation.z == rk._rest)
	# --- Klassen
	for c in Game.CLASSES:
		Game.player_class = c
		print("TEST klasse ", c, " hp=", Game.hp_max(), " nah=", Game.cls("melee"), " bogen=", Game.cls("bow"), " tempo=", Game.cls("speed"), " arbeit=", Game.cls("work"), " magie=", Game.magic_unlocked())
	# --- Tränke, Essen
	Game.player_class = "magier"
	p.hp = 20.0
	_hold("heal_potion")
	await get_tree().create_timer(0.2).timeout
	p.attack_cd = 0.0
	p._quaff("heal_potion")
	await get_tree().create_timer(1.8).timeout
	print("TEST heiltrank hp=", p.hp, " uebrig=", Game.count("heal_potion"))
	_hold("wand_arcane")
	await get_tree().create_timer(0.2).timeout
	p.attack_cd = 0.0
	var m0: float = Game.wand_mana("wand_arcane")
	p._cast("wand_arcane")
	Game.wear["wand_arcane"] = Game.max_wear("wand_arcane") * 0.9
	print("TEST zauber stufe=", Game.level, " mana vorher=", m0, " cd=", p.attack_cd)
	_hold("mana_potion")
	await get_tree().create_timer(0.8).timeout
	p.attack_cd = 0.0
	var m1: float = Game.wand_mana("wand_arcane")
	p._quaff("mana_potion")
	await get_tree().create_timer(1.8).timeout
	print("TEST manatrank ", m1, " -> ", Game.wand_mana("wand_arcane"))
	var ac := Vector3i(-7, y.call(-7, -6), -6)
	main.place_structure("altar", ac, 0)
	print("TEST altar aufladen erlaubt=", main.structures[ac].altar_put("wand_arcane"), " stab da=", Game.count("wand_arcane"))
	Game.hunger = 40.0
	_hold("bread")
	await get_tree().create_timer(0.2).timeout
	p.attack_cd = 0.0
	p._eat("bread")
	await get_tree().create_timer(1.8).timeout
	print("TEST brot noch=", snappedf(Game.food_left, 0.1), " leben noch=", snappedf(p.food_heal, 0.1), " symbole=", p.hud._active_effects())
	# --- Heilerin
	var st := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "fish": 5, "cook": 5, "fight": 5, "craft": 5}
	var h = main.spawn_worker("Heil", st, true)
	h.set_job("healer", true, true)
	var w = main.spawn_worker("Krieg", st, true)
	w.set_job("warrior", true, true)
	print("TEST berufe ", h.job, " ", w.job)
	h.global_position = Vector3(-5, y.call(-5, 4) + 0.3, 4)
	w.global_position = Vector3(12, y.call(12, 10) + 0.3, 10)
	w.hp = w.MAX_HP * 0.2
	p.hp = 30.0
	p.food_heal = 0.0
	p.set_physics_process(false)
	for i in 14:
		await get_tree().create_timer(1.5).timeout
		print("TEST ", i, " krieger hp=", roundi(w.hp), "/", w.MAX_HP, " tut=", w.activity(), " abst=", snappedf(w.global_position.distance_to(h.global_position), 0.1), " | heilerin ", h.activity(), " schlaf=", h.sleeping)
		if w.hp >= w.MAX_HP * 0.95 and not w.mending:
			break
	var h0: float = p.hp
	p.global_position = h.global_position + Vector3(1.5, 0.2, 0)
	await get_tree().create_timer(2.0).timeout
	print("TEST spieler bei heilerin ", snappedf(h0, 0.1), " -> ", snappedf(p.hp, 0.1), " symbole=", p.hud._active_effects(), " tut=", h.activity())
	main.hour = 1.0   # nachts: sie schläft, steht aber für Verletzte auf
	await get_tree().create_timer(4.0).timeout
	var sl: int = h.sleeping
	w.hp = w.MAX_HP * 0.2
	await get_tree().create_timer(3.0).timeout
	print("TEST nacht schlief=", sl, " jetzt=", h.sleeping, " krieger=", w.activity())
	print("TEST DONE")
	get_tree().quit()
