extends Node
## Gelehrter x1.2, Forschung pro Spieler im Spielstand, Einleitungsanzeige, Trefferzonen, Fußspuren, Gruppen-XP.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var dir := OS.get_environment("SHOT_DIR")
	main.hour = 12.0
	var hud = main.player.hud
	Game.npc_progress["Junge"] = [2, false]
	Game.npc_progress["Alter Mann"] = [1, false]
	Game.quest_changed.emit()
	await get_tree().process_frame
	print("TEST quest_text=", hud.quest.text.replace("\n", " | "))
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/intro_progress.png")
	# Gelehrter
	print("TEST cost normal=", Game.research_cost("iron_tools"))
	Game.player_class = "gelehrter"
	print("TEST cost scholar=", Game.research_cost("iron_tools"), " perk=", Game.CLASSES.gelehrter.perks[1])
	Game.research["farming"] = true
	var st: Dictionary = Game.save_state()
	print("TEST save_has_research=", st.has("research"), " ", st.research)
	print("TEST research_bp_personal=", Game.research_blueprint(Game.RESEARCH.farming.get("blueprint", [""])[0]) if not Game.RESEARCH.farming.get("blueprint", []).is_empty() else "no bp")
	# XP freischalten
	Game.npc_progress["Junge"] = [4, false]
	Game.npc_progress["Alter Mann"] = [3, false]
	Game.check_intro(true)
	# Trefferzonen
	var e = null
	for n in get_tree().get_nodes_in_group("enemies"):
		e = n
		break
	if e == null:
		main.spawn_enemy("orc", main.player.global_position + Vector3(6, 0, 0)) if main.has_method("spawn_enemy") else null
		for n in get_tree().get_nodes_in_group("enemies"):
			e = n
			break
	if e:
		var h: float = e.STATS[e.kind].height
		var y0: float = e.global_position.y
		print("TEST zones head=", Game.hit_zone(e, e.global_position + Vector3.UP * h * 0.9), " body=", Game.hit_zone(e, e.global_position + Vector3.UP * h * 0.5), " legs=", Game.hit_zone(e, e.global_position + Vector3.UP * h * 0.1))
		var xp0 := Game.xp
		print("TEST dmg head=", Game.zone_damage(e, e.global_position + Vector3.UP * h * 0.9, 10.0, false), " melee_head=", Game.zone_damage(e, e.global_position + Vector3.UP * h * 0.9, 10.0, true), " legs=", Game.zone_damage(e, e.global_position + Vector3.UP * h * 0.1, 10.0, false), " slowed=", e.slowed, " xp_bonus=", Game.xp - xp0)
	else:
		print("TEST no enemy")
	# Gruppen-XP
	var x0 := Game.xp
	Game.group_xp_pool = 0.0
	Game.add_xp("wood", 4.0)
	var pool := Game.group_xp_pool
	Game.add_group_xp(8.0)
	print("TEST group pool=", pool, " shared_in=", Game.xp - x0 - pool)
	# Fußspuren: Spieler ins Schneegebiet und laufen
	var p = main.player
	var spot := Vector2.ZERO
	for z in range(-main.HALF + 20, -150, 4):
		for x in range(-120, 120, 4):
			var free := true
			for tc in main.tree_cells:
				if absi(tc.x - x) < 9 and absi(tc.y - z) < 9:
					free = false
					break
			if free and main.biome_amount(x, z, main.BIOME_SNOW) > 0.9 and main.water_level(x, z) < main.top_y(x, z) - 0.5:
				spot = Vector2(x, z)
				break
		if spot != Vector2.ZERO:
			break
	p.global_position = Vector3(spot.x, main.top_y(spot.x, spot.y) + 0.5, spot.y)
	await get_tree().create_timer(0.5).timeout
	for i in 120:
		p.knock = Vector3(4, 0, 0)
		await get_tree().physics_frame
	var shown := 0
	if main._prints:
		for i in main.PRINT_MAX:
			if main._prints.get_instance_color(i).a > 0.5:
				shown += 1
	print("TEST prints=", shown, " at=", spot)
	for i in 3:
		print("TEST print_tf=", main._prints.get_instance_transform(i).origin, " top=", main.top_y(main._prints.get_instance_transform(i).origin.x, main._prints.get_instance_transform(i).origin.z), " player=", p.global_position)
	p.knock = Vector3.ZERO
	p.global_position += Vector3(2.5, 0, 0)
	await get_tree().physics_frame
	p.rotation.y = PI / 2   # nach -X: zurück auf die Spur
	p.cam.rotation.x = -0.75
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/prints.png")
	get_tree().quit()
