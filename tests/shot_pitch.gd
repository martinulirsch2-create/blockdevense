extends Node
## Sichtbarer Test: Pechquelle weit draußen, Pech schöpfen, Pechnase gießt auf einen Ork,
## Brandpfeil setzt einen Ork in Brand. SHOT_DIR = Zielordner.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var pits := get_tree().get_nodes_in_group("pitch_pits")
	print("TEST pits ", pits.size(), " dist ", pits.map(func(p): return int(Vector2(p.global_position.x, p.global_position.z).length())))
	var pit: Node3D = pits[0]
	var p = main.player
	p.set_physics_process(false)
	var c: Vector3 = pit.global_position
	var out := Vector3(c.x, 0, c.z).normalized()
	p.global_position = c - out * 4.0 + Vector3.UP
	p.cam.global_position = c - out * 6.0 + Vector3.UP * 3.2
	p.cam.look_at(c + Vector3.UP * 0.2)
	await get_tree().create_timer(1.0).timeout
	_shot("pit")
	# Luftbild: karger Boden in Ringen um die Quelle
	p.cam.global_position = c - out * 13.0 + Vector3.UP * 12.0
	p.cam.look_at(c)
	await get_tree().create_timer(0.4).timeout
	_shot("pit_area")
	# Pechsammler-Platz an der fernsten Quelle (dort steht die Truhe)
	for ch in main.get_children():
		if ch.get("blueprint") == "pitch_nose":
			var cc: Vector3 = ch.global_position
			var fp: Vector3 = Vector3.ZERO
			for q in pits:
				if q.global_position.distance_to(cc) < 6.0:
					fp = q.global_position
			var o2 := Vector3(fp.x, 0, fp.z).normalized()
			var sd := Vector3(-o2.z, 0, o2.x)
			var campp: Vector3 = fp + sd * 5.3
			p.cam.global_position = campp + o2 * 4.0 + sd * 2.5 + Vector3.UP * 2.5
			p.cam.look_at(campp + Vector3.UP * 0.4)
			await get_tree().create_timer(0.4).timeout
			_shot("camp")
	pit.interact(p)
	print("TEST without bucket pitch=", Game.count("pitch"))
	Game.add_item("bucket", 1)
	pit.interact(p)
	pit.interact(p)
	# Gift: Spieler steht mitten im Pech
	var hp_before: float = p.hp
	p.global_position = c + Vector3.UP * -0.6
	pit.poison_t = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	print("TEST poison hp ", int(hp_before), " -> ", int(p.hp), " slow=", p.tar_slow > 0.0)
	p.global_position = c - out * 4.0 + Vector3.UP
	# Arbeiter als Pechsammler
	var w = null
	for n in get_tree().get_nodes_in_group("workers"):
		w = n
	if w == null:
		w = main.spawn_worker("Testarbeiter", {"accuracy": 5, "speed": 8, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5}, true)
	if w:
		w.global_position = c - out * 6.0 + Vector3.UP
		Game.add_item("bucket", 1)
		w.set_job("pitch", true)
		print("TEST worker missing before equip: ", w._missing())
		w.equip("bucket")
		pit.spot.found = true
		for i in 240:
			await get_tree().physics_frame
		print("TEST worker activity=", w.activity(), " carry=", w.carry, " pit charges=", pit.charges)
	else:
		print("TEST no worker available")
	print("TEST pitch=", Game.count("pitch"), " charges=", pit.charges, " bp after pit=", "pitch_nose" in Game.blueprints)
	# Truhe an der fernsten Quelle
	for ch in main.get_children():
		if ch.get("blueprint") == "pitch_nose":
			ch.interact(p)
			print("TEST chest bp=", "pitch_nose" in Game.blueprints, "fire_arrows" in Game.blueprints, " guards near=", get_tree().get_nodes_in_group("enemies").filter(func(e): return e.global_position.distance_to(ch.global_position) < 12).size())
	# Alter Mann: späterer Auftrag gesperrt, bis genug Wellen überstanden sind
	var om = null
	for n in get_tree().get_nodes_in_group("inhabitants"):
		if n.npc_name == "Alter Mann":
			om = n
	om.stage = 5
	om.talked = false
	Game.waves_done = 1
	om.interact(p)
	print("TEST oldman quests=", om.quests.size(), " gated talked=", om.talked)
	Game.waves_done = 2
	om.interact(p)
	print("TEST oldman open talked=", om.talked)
	# Pechnase neben der Quelle, Ork läuft darunter
	var side := Vector3(-out.z, 0, out.x)
	var nc: Vector3 = c + side * 5.0
	var cell := Vector3i(floori(nc.x), main.h_at(floori(nc.x), floori(nc.z)), floori(nc.z))
	main.place_structure("stone_wall", cell, 0)
	main.place_structure("pitch_nose", cell + Vector3i(0, 2, 0), 0)
	var nose: Node3D = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "pitch_nose":
			nose = s
	Game.add_item("pitch", 5)
	nose.interact(p)
	print("TEST nose pitch=", nose.get_meta("pitch"))
	var ep: Vector3 = Vector3(cell) + Vector3(0.5, 0, 0.5) + side * 2.0
	ep.y = main.h_at(floori(ep.x), floori(ep.z)) + 0.1
	var orc = main._spawn_enemy("orc", ep)
	orc.set_physics_process(false)
	var hp0: float = orc.hp
	p.cam.global_position = Vector3(cell) + side * 2.0 - out * 7.0 + Vector3.UP * 4.0
	p.cam.look_at(Vector3(cell) + side * 1.2 + Vector3.UP * 1.0)
	await get_tree().create_timer(0.55).timeout
	_shot("pour")
	await get_tree().create_timer(0.8).timeout
	_shot("puddle")
	print("TEST orc hp ", int(hp0), " -> ", int(orc.hp), " burning=", orc.get_node_or_null("Burning") != null, " nose pitch=", nose.get_meta("pitch"))
	# Brandpfeil
	var o2: Vector3 = ep + side * 5.0
	o2.y = main.h_at(floori(o2.x), floori(o2.z)) + 0.1
	var orc2 = main._spawn_enemy("orc", o2)
	orc2.set_physics_process(false)
	await get_tree().process_frame
	var pr := Area3D.new()
	pr.set_script(preload("res://scripts/projectile.gd"))
	pr.hit_enemies = true
	main.add_child(pr)
	var to: Vector3 = orc2.global_position + Vector3.UP * 1.0
	pr.setup(to - out * 6.0 + Vector3.UP * 0.6, to, 30.0, 10.0, Color(0.6, 0.45, 0.25), 0.06, false)
	pr.make_burning()
	await get_tree().create_timer(0.6).timeout
	p.cam.global_position = orc2.global_position - out * 4.0 + Vector3.UP * 2.0
	p.cam.look_at(orc2.global_position + Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	_shot("fire_arrow")
	print("TEST orc2 burning=", orc2.get_node_or_null("Burning") != null, " hp ", int(orc2.hp))
	print("TEST sounds ", Sfx.sounds.size(), " mood ", Sfx.mood)
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
