extends Node
## Zauberstäbe, Magie-Buch und Opferaltar (SHOT_DIR für Bilder).
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var p = main.player
	p.hp = 100000.0
	Game.xp_unlocked = true
	Game.level = 12
	Game.talent_points = 12
	for t in ["arcane", "arcane", "mana", "pyromancy", "pyromancy", "cryomancy"]:
		print("TEST learn ", t, " ", Game.learn_talent(t), " lock=", Game.talent_lock(t))
	print("TEST bp wands ", ["wand_arcane", "wand_fire", "wand_frost"].map(func(w): return w in Game.blueprints))
	main.hour = 20.5   # Abend: Leuchten gut sichtbar
	var base := Vector3(0, 0, 0)
	var space := main.get_world_3d().direct_space_state
	for tr in 600:   # freie Wiese: Schusslinie und Umgebung ohne Hindernis
		var c := Vector3(randf_range(-120, 120), 0, randf_range(-120, 120))
		c.y = main.ground_y(c.x, c.z)
		var ok := true
		for dx in [-1.5, 0.0, 1.5]:
			var q := PhysicsRayQueryParameters3D.create(c + Vector3(dx, 1.6, 0), c + Vector3(dx, 1.0, -10))
			if not space.intersect_ray(q).is_empty():
				ok = false
		if ok and absf(main.ground_y(c.x, c.z - 7) - c.y) < 0.6 and c.length() > 25:
			base = c
			break
	print("TEST base ", base)
	base.y = main.ground_y(base.x, base.z)
	for k in ["wand_arcane", "wand_fire", "wand_frost"]:
		Game.add_item(k, 1)
		var e = main._spawn_enemy("orc", base + Vector3(0, 0.5, -7))
		await get_tree().create_timer(0.3).timeout
		e.set_physics_process(false)
		var hp0: float = e.hp
		p.global_position = base + Vector3.UP * 0.2
		p.look_at(Vector3(e.global_position.x, p.global_position.y, e.global_position.z), Vector3.UP)   # auf den Gegner zielen
		p.cam.rotation.x = 0.0
		Game.put_in_hotbar(k)
		Game.select_slot(Game.hotbar.find(k))
		Game.mana = Game.mana_max()
		await get_tree().process_frame
		p.attack_cd = 0.0
		p._attack()
		await get_tree().create_timer(0.22).timeout
		_shot("flug_" + k)
		await get_tree().create_timer(0.5).timeout
		_shot("treffer_" + k)
		print("TEST ", k, " hp ", hp0, " -> ", e.hp if is_instance_valid(e) else -1.0, " slowed=", e.slowed if is_instance_valid(e) else 0.0, " mana=", Game.mana)
		if is_instance_valid(e):
			e.queue_free()
		await get_tree().create_timer(0.6).timeout
	# Altar
	var cell := Vector3i(int(base.x) + 3, int(base.y), int(base.z) - 3)
	main.place_structure("altar", cell)
	await get_tree().process_frame
	var alt = main.structures.get(cell)
	print("TEST altar placed=", alt != null, " bp_research=", Game.RESEARCH.altar.blueprint)
	Game.add_item("iron", 10)
	Game.put_in_hotbar("iron")
	Game.select_slot(Game.hotbar.find("iron"))
	print("TEST prompt ", alt.get_prompt())
	alt.interact(p)
	print("TEST rp ", Game.research_points, " iron_left=", Game.count("iron"))
	var owed0 := Game.research_owed("scouting")
	var spent := Game.pay_research_points("scouting")
	print("TEST pay scouting owed=", owed0, " spent=", spent, " now_owed=", Game.research_owed("scouting"), " rp=", Game.research_points)
	p.global_position = Vector3(alt.global_position.x - 0.5, alt.global_position.y, alt.global_position.z + 3.0)
	p.look_at(alt.global_position + Vector3(0.5, 0.8, 0.5), Vector3.UP)
	await get_tree().create_timer(0.5).timeout
	_shot("altar")
	p.hud.toggle_book()
	p.hud.book_mode = "magic"
	p.hud.book_sel = "pyromancy"
	p.hud._refresh_book()
	await get_tree().create_timer(0.5).timeout
	_shot("buch_magie")
	p.hud.book_mode = "research"
	p.hud.book_sel = "altar"
	p.hud._refresh_book()
	await get_tree().create_timer(0.3).timeout
	_shot("buch_altar")
	print("TEST DONE")
	get_tree().quit()
