extends Node
## Einleitung -> Erfahrung, Umrechnung alter Spielstände, Talentreihenfolge, Gelehrten-Rabatt, Kaktus, Brückenpfosten.
## Bilder: SHOT_DIR/intro_shelf.png (ohne Flasche), xp_pop.png, map_biomes.png
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var dir := OS.get_environment("SHOT_DIR")
	main.hour = 12.0
	Game.add_xp("wood", 50.0)
	print("TEST before_intro xp=", Game.xp, " unlocked=", Game.xp_unlocked)
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/intro_shelf.png")
	Game.npc_progress["Junge"] = [4, false]
	Game.npc_progress["Alter Mann"] = [2, false]
	Game.check_intro()
	print("TEST old_man_2 unlocked=", Game.xp_unlocked)
	Game.npc_progress["Alter Mann"] = [3, false]
	Game.check_intro()
	Game.add_xp("wood", 6.0)
	print("TEST after_intro unlocked=", Game.xp_unlocked, " xp=", Game.xp)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/xp_pop.png")
	# alter Spielstand umrechnen
	var st: Dictionary = Game.save_state()
	st.erase("quest_ver")
	st.erase("xp_unlocked")
	st["npc_progress"] = {"Junge": [6, false], "Alter Mann": [1, true]}
	st["level"] = 5
	st["talents"] = {"mining": 3, "crafting": 1}
	st["talent_points"] = 0
	st.blueprints = []
	Game.load_state(st)
	print("TEST convert boy=", Game.npc_progress["Junge"], " old=", Game.npc_progress["Alter Mann"], " sword=", "sword" in Game.blueprints, " bread=", "bread" in Game.blueprints, " unlocked=", Game.xp_unlocked)
	print("TEST talent_fix talents=", Game.talents, " pts=", Game.talent_points)
	# Gelehrter zahlt weniger, gutgeschrieben wird voll
	Game.player_class = "gelehrter"
	Game.research_paid.clear()
	Game.add_item("wood", 100)
	var before := Game.count("wood")
	var n := Game.pay_research("arrow_workshop", "wood")
	print("TEST scholar_pay credited=", n, " paid=", before - Game.count("wood"), " owed=", Game.research_owed("arrow_workshop").get("wood", 0))
	# Kaktus
	var cac: Node3D = null
	for cc in get_tree().get_nodes_in_group("cacti"):   # einer auf ebenem Boden (keine Geländestufe dazwischen)
		var q: Vector3 = cc.global_position
		var flat := true
		for d in [Vector2(1.5, 0), Vector2(0.75, 0), Vector2(0, 0.75), Vector2(-0.75, 0), Vector2(0, -0.75)]:
			if absf(main.top_y(q.x + d.x, q.z + d.y) - q.y) > 0.05:
				flat = false
		if flat:
			cac = cc
			break
	var p = main.player
	p.hp = 100.0
	p.global_position = cac.global_position + Vector3(1.2, 0.3, 0)
	p.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	for i in 30:
		p.knock = (cac.global_position - p.global_position).normalized() * 5.0
		p.knock.y = 0
		await get_tree().physics_frame
	var cols := []
	for i in p.get_slide_collision_count():
		cols.append(p.get_slide_collision(i).get_collider())
	print("TEST cols=", cols, " cac=", cac, " ct=", p._cactus_t)
	print("TEST cactus hp=", p.hp, " dist=", Vector2(p.global_position.x - cac.global_position.x, p.global_position.z - cac.global_position.z).length(), " py=", p.global_position.y, " cy=", cac.global_position.y, " layer=", cac.collision_layer, " mask=", p.collision_mask)
	# Brücke: Pfosten, wenn ein Ende hängt
	var posts := 0
	var bridges := 0
	for c in main.stream_cells:
		var cell := Vector3i(c.x, main.h_at(c.x, c.y), c.y)
		if bridges < 12 and Vector2(c).length() > 25 and not main.bridge_span(cell).is_empty() and main.can_place("bridge", cell, Vector3(999, 0, 999)):
			main.place_structure("bridge", cell, 0)
			bridges += 1
	for s in get_tree().get_nodes_in_group("structures"):
		if s.get("id") == "bridge":
			for ch in s.get_children():
				if ch.name.begins_with("Post"):
					posts += 1
	print("TEST bridges=", bridges, " posts=", posts)
	main.player.hud.toggle_map()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/map_biomes.png")
	main.player.hud.map_tex.get_image().save_png(dir + "/map_raw.png")
	get_tree().quit()
