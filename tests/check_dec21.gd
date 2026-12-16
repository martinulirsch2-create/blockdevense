extends Node
## Neuer Talentbaum: Knoten lernen, Wirkungen, Magie-Knoten (Gold/Elemente), Zauber ohne Stabbindung,
## Stab-Ladung und Opferaltar (Fach + Mana), Pfeile durch Geister, Bild des Baums.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	Game.xp_unlocked = true
	Game.level = 20
	Game.talent_points = 12
	Game.money = 2000
	for el in Game.ELEMENTS:
		Game.elements[el] = 500
	var nd := Game.tree_data()
	var kinds := {}
	for id in nd:
		kinds[nd[id].kind] = int(kinds.get(nd[id].kind, 0)) + 1
	print("TEST nodes=", nd.size(), " kinds=", kinds)
	# Weg: Mitte -> Handwerk -> Holzertrag-Ast
	print("TEST lock far=", Game.tree_lock("craft_4_3"))
	for id in ["craft_t", "craft_hub", "craft_4_0", "craft_4_1", "craft_4_2", "craft_4_3"]:
		print("TEST learn ", id, " ok=", Game.learn_node(id), " pts=", Game.talent_points)
	print("TEST wood_yield=", snappedf(Game.ts("wood_yield"), 0.001), " wood_speed(extra -4%)=", Game.ts("wood_speed"), " hp_max=", Game.ts("hp_max"), " hpmax=", Game.hp_max())
	print("TEST axis craft_hub=", nd["craft_hub"].pos.round(), " magic_hub=", nd["magic_hub"].pos.round(), " easy=", Game.easy_mode())
	var expl := 0
	for id in nd:
		if nd[id].stat == "explore":
			expl += 1
	print("TEST explore nodes=", expl)
	# Magie: Weg zum Blitz
	print("TEST spell lock vorher=", Game.spell_lock("lightning", "wand_frost"))
	var g0 := Game.money
	for id in ["magic_t", "magic_hub", "magic_4_0"]:
		print("TEST learn ", id, " ok=", Game.learn_node(id), " cost=", Game.tree_cost_text(id))
	print("TEST gold spent=", g0 - Game.money, " spell lock blitz opal=", Game.spell_lock("lightning", "wand_frost"), " | hasel=", Game.spell_lock("lightning", "wand_arcane"))
	print("TEST dmg hasel=", Game.spell_damage("primitive", "wand_arcane"), " opal=", Game.spell_damage("primitive", "wand_frost"))
	pass
	# Stab leer zaubern
	Game.add_item("wand_fire", 1)
	Game.use_tool("wand_fire", 999)
	print("TEST wand count=", Game.count("wand_fire"), " dur=", Game.durability("wand_fire"))
	# Altar: Stab einlegen, laden, herausnehmen
	var c := Vector3i(-6, main.anchor_height("altar", Vector3i(-6, 0, -1)), -1)
	main.place_structure("altar", c, 1)
	var alt = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "altar":
			alt = s
	Game.selected = Game.hotbar.find("wand_fire") if Game.hotbar.has("wand_fire") else Game.selected
	alt.altar_put("wand_fire")
	var m0: float = alt.altar_mana()
	await get_tree().create_timer(3.0).timeout
	print("TEST altar mana ", snappedf(m0, 0.1), " -> ", snappedf(alt.altar_mana(), 0.1), " slot charge=", snappedf(alt.slot_charge(0), 0.01))
	print("TEST prompt=", alt.get_prompt().replace("\n", " | "))
	var hud0 = main.player.hud
	hud0.open_altar(alt)
	await get_tree().create_timer(0.4).timeout
	_shot("altar_menu")
	hud0.close_menus()
	alt.altar_take(0)
	print("TEST taken count=", Game.count("wand_fire"), " dur=", snappedf(Game.durability("wand_fire"), 0.01))
	print("TEST free=", Game.ts("craft_free"), " xp_rate=", Game.XP_RATE)
	hud0.open_research(null)
	await get_tree().create_timer(0.4).timeout
	_shot("research")
	hud0.close_menus()
	hud0.open_spell_wheel("wand_frost")
	await get_tree().create_timer(0.3).timeout
	_shot("spell_wheel")
	hud0.close_arrow_wheel()
	# Pfeil durch Geist
	var w: Node3D = load("res://scripts/enemy.gd").new()
	print("TEST ghost script ok=", w != null)
	w.free()
	# Baum zeigen
	var hud = main.player.hud
	hud.toggle_book()
	await get_tree().create_timer(0.6).timeout
	print("TEST tree visible=", hud.tree_panel != null and hud.tree_panel.visible)
	var cnt := [0, 0, 0]
	for v in hud.tree_panel._vis().values():
		cnt[v] += 1
	print("TEST vis hidden/symbol/full=", cnt)
	_shot("tree_full")
	hud.tree_panel.zoom = 1.5
	hud.tree_panel.offset = -Game.tree_data()["craft_hub"].pos * 1.5
	hud.tree_panel.hover = "craft_4_3"
	await get_tree().create_timer(0.4).timeout
	_shot("tree_craft")
	hud.tree_panel.offset = -Game.tree_data()["magic_hub"].pos * 1.5
	hud.tree_panel.hover = "magic_4_1"
	await get_tree().create_timer(0.4).timeout
	_shot("tree_magic")
	Game.rules = Game.DIFFICULTIES[0][1].duplicate()
	hud.tree_panel._vis_cache = {}
	hud.tree_panel._center()
	await get_tree().create_timer(0.4).timeout
	_shot("tree_easy")
	var ndm = Game.tree_data()
	hud.tree_panel.zoom = 1.3
	hud.tree_panel.offset = -(ndm["melee_hub"].pos + ndm["armor_hub"].pos) * 0.5 * 1.3
	hud.tree_panel.hover = ""
	await get_tree().create_timer(0.4).timeout
	_shot("tree_melee")
	print("TEST dodge links=", ndm["evade_d"].links)
	hud.close_menus()
	hud.inv_panel.show()
	hud._refresh_inventory()
	await get_tree().create_timer(0.4).timeout
	_shot("inv_vitals")
	hud.close_menus()
	Game.notify("Not enough material: 3 Wood")
	Game.notify("+2 Wood")
	hud._fill_news()
	hud.news_panel.show()
	await get_tree().create_timer(0.4).timeout
	_shot("news")
	print("TEST news=", hud.news_label.text.replace("\n", " | "), " size=", hud.news_panel.size, " bad=", hud.bad_feed.get_child_count())
	print("TEST DONE")
	get_tree().quit()
