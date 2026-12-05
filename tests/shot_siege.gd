extends Node
## Geschütze testen + Bildschirmfotos (nicht headless starten). SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.pause_menu._unlock_all()
	Game.add_item("arrow", 50)
	Game.add_item("stone_ball", 50)
	print("TEST unlock money=", Game.money, " plans=", Game.blueprints.size(), "/", Game.BLUEPRINTS.size(), " merchant=", main.has_node("Haendler"))
	var p = main.player
	var base := Vector3i(8, 0, 4)
	# Schussbahn freiräumen (Bäume und Felsen)
	for g in ["harvest_wood", "harvest_stone", "harvest_iron"]:
		for t in get_tree().get_nodes_in_group(g):
			var q: Vector3 = t.global_position
			if q.x > base.x - 4 and q.x < base.x + 16 and q.z > base.z - 34 and q.z < base.z + 10:
				t.free()
	var ids := ["ballista", "crossbow_tower", "catapult", "cannon"]
	var guns := []
	for i in ids.size():
		var c := Vector3i(base.x + i * 3, 0, base.z)
		c.y = main.h_at(c.x, c.z)
		main.place_structure(ids[i], c, 0)
	await get_tree().process_frame
	for s in get_tree().get_nodes_in_group("ballistas"):
		guns.append(s)
	print("TEST placed=", guns.size())
	# Gegner weit vor den Geschützen (in -Z), stehen still
	var foes := []
	for i in 3:
		var pos := Vector3(base.x + 4 + i * 1.5, 0, base.z - 26)
		pos.y = main.h_at(floori(pos.x), floori(pos.z)) + 0.1
		var e = main._spawn_enemy("orc", pos)
		e.set_physics_process(false)
		e.global_position = pos
		foes.append(e)
	await get_tree().physics_frame
	var hp0 := 0.0
	for e in foes:
		hp0 += e.hp
	get_tree().node_added.connect(func(n):
		if n is Area3D and "fall" in n:
			n.tree_exiting.connect(func(): print("TEST impact ", n.fall, " at ", n.global_position)))
	for g in guns:
		if g.id in ["catapult", "cannon"]:
			g.cd = 0
			print("TEST fire ", g.id, " ok=", g.fire(g._launch_dir(foes[1].global_position + Vector3.UP * 0.9)))
	await get_tree().create_timer(3.0).timeout
	var hp1 := 0.0
	for e in foes:
		hp1 += e.hp if is_instance_valid(e) else 0.0
	print("TEST splash_damage=", hp0 - hp1)
	# Spieler bemannt den Turm
	var tower = guns.filter(func(g): return g.id == "crossbow_tower")[0]
	p.man(tower)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("TEST tower_seat_y=", p.global_position.y - tower.global_position.y)
	p.unman()
	print("TEST after_unman_y=", p.global_position.y - tower.global_position.y)
	# Foto von hinten
	p.global_position = Vector3(base.x + 4.5, main.h_at(base.x + 4, base.z + 8) + 0.5, base.z + 8)
	p.rotation.y = 0
	p.cam.rotation.x = -0.15
	var cat = guns.filter(func(g): return g.id == "catapult")[0]
	cat.cd = 0
	cat.fire(cat._launch_dir(Vector3(base.x + 6, 4, base.z - 40)))
	await get_tree().create_timer(0.35).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/siege.png")
	p.global_position = Vector3(base.x + 4.5, main.h_at(base.x + 4, base.z - 6) + 0.5, base.z - 6)
	p.rotation.y = PI
	p.cam.rotation.x = -0.1
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/siege_front.png")
	main.pause_menu.open()
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/pause2.png")
	print("SHOT done")
	get_tree().quit()
