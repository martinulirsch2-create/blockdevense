extends Node
## Sichtbarer Test: Hotbar mit Symbolen, Krieger folgt und kämpft, Spitzpfahl in Stufen,
## Spieler bemannt Kanone/Katapult/Armbrustgeschütz mit Munitionskiste, Burgherr lässt Helm fallen.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 18.0   # Krieger sind abends wach (tagsüber schlafen sie)
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	Game.has_axe = true
	for id in ["stick", "pebble", "arrow", "stone_ball", "iron_sword", "armor", "bread", "sword"]:
		Game.add_item(id, 20 if id in ["stick", "pebble", "arrow", "stone_ball", "bread"] else 2)
	var hb := ["axe", "stick", "pebble", "arrow", "spikes", "stone_ball", "bread", "sword", "torch"]
	for i in hb.size():
		Game.set_hotbar_slot(i, hb[i])
	# Krieger
	var w = main.spawn_worker("Kriegerin", {"fight": 7}, true)
	w.set_job("warrior", true)
	Game.add_item("chief_helmet", 1)
	for id in ["iron_sword", "armor", "chief_helmet"]:
		w.equip(id)
	print("TEST warrior gear ", w.gear, " armor=", w.armor_value())
	var base: Vector3 = p.global_position
	p.global_position = base + Vector3(10, 0, 10)
	for i in 720:
		await get_tree().physics_frame
	print("TEST warrior follows dist=", snappedf(w.global_position.distance_to(p.global_position), 0.1), " ", w.activity())
	# steht der Spieler still, steht auch der Krieger still (kein Hin-und-her-Rutschen)
	var wp0: Vector3 = w.global_position
	var drift := 0.0
	for i in 90:
		await get_tree().physics_frame
		drift = maxf(drift, Vector2(w.global_position.x - wp0.x, w.global_position.z - wp0.z).length())
	print("TEST warrior still drift=", snappedf(drift, 0.01), " vel=", snappedf(Vector2(w.velocity.x, w.velocity.z).length(), 0.01))
	var orc = main._spawn_enemy("orc", p.global_position + Vector3(5, 0.5, 0))
	orc.set_physics_process(false)
	var ohp: float = orc.hp
	for i in 150:
		await get_tree().physics_frame
	print("TEST warrior fights orc hp ", int(ohp), " -> ", int(orc.hp) if is_instance_valid(orc) else -1, " ", w.activity())
	p.cam.global_position = w.global_position + Vector3(1.6, 1.4, 2.2)
	p.cam.look_at(w.global_position + Vector3.UP * 1.0)
	await get_tree().create_timer(0.3).timeout
	_shot("warrior")
	if is_instance_valid(orc):
		orc.free()
	w.set_job("", true)
	# Spitzpfahl in Stufen
	p.set_physics_process(false)
	var cell := Vector3i(0, main.h_at(0, -13), -13)
	main.place_structure("spikes", cell, 0)
	var sp = main.structures[cell]
	var spos: Vector3 = sp.global_position
	p.global_position = spos + Vector3(0, 2, 6)
	p.cam.global_position = spos + Vector3(1.3, 1.0, 1.3)
	p.cam.look_at(spos + Vector3.UP * 0.35)
	await get_tree().create_timer(0.4).timeout
	_shot("spike_0")
	for n in 6:
		var e = main._spawn_enemy("rat", spos + Vector3(0, 0.3, 0))
		e.set_physics_process(false)
		for i in 3:
			await get_tree().physics_frame
		e.free()
		await get_tree().physics_frame
		if n == 1 or n == 3:
			await get_tree().create_timer(0.3).timeout
			_shot("spike_%d" % (n + 1))
	print("TEST spike after 6: valid=", is_instance_valid(sp))
	# Geschütze bemannen, Munitionskiste per Inventar füllen
	for wid in ["cannon", "catapult", "ballista"]:
		Game.unlock_blueprint(wid)
		var c2 := Vector3i(6, main.h_at(6, -6), -6)
		main.place_structure(wid, c2, 0)
		var turret = main.structures[c2]
		main.place_structure("ammo_box", c2 + Vector3i(1, 0, 0), 0)
		var box = main.structures.get(c2 + Vector3i(1, 0, 0))
		var aid: String = turret.ammo_id()
		if box and box.inv:
			box.inv.add(aid, 5)
		Game.remove_items({aid: Game.count(aid)})
		turret.interact(p)
		var manned: bool = p.manning == turret
		turret.cd = 0.0
		var ok: bool = turret.fire(Vector3(0, 0.2, -1).normalized())
		print("TEST ", wid, " manned=", manned, " fired=", ok, " docked=", turret.ammo_box == box, " box ", aid, "=", box.inv.count(aid) if box else -1)
		if wid == "cannon":
			p.cam.global_position = turret.global_position + Vector3(2.5, 2.0, 2.5)
			p.cam.look_at(turret.global_position + Vector3.UP * 0.5)
			await get_tree().create_timer(0.3).timeout
			_shot("cannon_box")
		p.unman()
		box.interact(p)
		print("TEST ", wid, " ammo box opens store=", p.hud.store_panel != null and p.hud.store_panel.visible)
		p.hud.close_menus()
		main.remove_structure(box)
		main.remove_structure(turret)
		await get_tree().physics_frame
	# Burgherr fällt
	var chief = main._spawn_enemy("chief", base + Vector3(0, 0.5, 20))
	chief.guard = true
	chief.take_damage(99999.0)
	print("TEST chief drop helmet=", Game.count("chief_helmet"), " cannon_bp=", "cannon" in Game.blueprints)
	# Hotbar
	p.cam.global_position = base + Vector3(0, 3, 6)
	p.cam.look_at(base)
	await get_tree().create_timer(0.3).timeout
	_shot("hotbar")
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
