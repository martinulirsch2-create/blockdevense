extends Node
## Bauten für oben: echtes Speichern in eine Datei und Laden in eine neue Welt; schräge Balken; Orks und Schützen daran.
const Set := preload("res://tests/high_set.gd")
const FILE := "user://test_high.dat"
var main


func _shot(n: String, from: Vector3, to: Vector3) -> void:
	var p = main.player
	p.set_physics_process(false)
	p.global_position = from - Vector3(0, p.cam.position.y, 0)
	p.look_at(Vector3(to.x, p.global_position.y, to.z))
	p.cam.rotation = Vector3.ZERO
	p.cam.look_at(to)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _world() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()


func _ready() -> void:
	Game.reset()
	await _world()
	for g in ["harvest_wood", "harvest_stone"]:
		for n in get_tree().get_nodes_in_group(g):
			if Vector2(n.global_position.x - Set.X - 6, n.global_position.z - Set.Z).length() < 18:
				n.free()
	var b: Dictionary = Set.build(main)
	Set.rope(main)
	Set.tower(main)
	await get_tree().physics_frame
	main.structures[Vector3i(Set.X + 5, b.top, Set.Z)].interact(main.player)
	var o := Vector3(Set.X, b.top, Set.Z)
	main.player.hud.hide()
	await _shot("hs_slant", o + Vector3(-1.5, 3.2, 7.5), o + Vector3(3.2, 0.4, 2.6))
	await _shot("hs_slant2", o + Vector3(8.5, 2.4, -1.5), o + Vector3(3.2, 0.4, 2.6))
	var s0: Array = Set.sig(main)
	print("TEST built ", s0.size(), " cobble=", Game.count("cobble"))
	main.spawn_worker("Q", {}, true).set_area({"quarry": 0})
	print("TEST saved=", main.save_game(false, FILE))
	main.free()
	Game.load_pending = true
	Game.load_path = FILE
	await _world()
	var s1: Array = Set.sig(main)
	print("TEST loaded ", s1.size(), " diff=", Set.diff(s0, s1), " cobble=", Game.count("cobble"), " worker=", get_tree().get_nodes_in_group("workers").map(func(w): return [w.job, w.area]))
	await get_tree().create_timer(2.0).timeout
	print("TEST still standing diff=", Set.diff(s1, Set.sig(main)))
	main.player.hud.hide()
	await _shot("hs_loaded", o + Vector3(-3.0, 4.0, 9.5), o + Vector3(5, -0.5, 1.0))
	# derselbe Stand, wie ihn eine ältere Fassung geschrieben hätte: Balken ohne eigenen Boden
	var f := FileAccess.open(FILE, FileAccess.READ)
	var d = f.get_var()
	f.close()
	var want: int = d.structures.filter(func(e): return e.id == "platform").size()
	d.structures = d.structures.filter(func(e): return e.id != "platform")
	d.erase("decks")
	f = FileAccess.open(FILE, FileAccess.WRITE)
	f.store_var(d)
	f.close()
	main.free()
	Game.load_pending = true
	Game.load_path = FILE
	await _world()
	print("TEST old save: platforms=", get_tree().get_nodes_in_group("structures").filter(func(e): return e.id == "platform").size(), " want=", want, " diff=", Set.diff(s1, Set.sig(main)))
	await get_tree().create_timer(1.5).timeout
	print("TEST old save stands diff=", Set.diff(s1, Set.sig(main)))
	main.player.hud.hide()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	# begehen: schräger Balken an Geländer und Hurde entlang
	var p = main.player
	p.set_physics_process(true)
	p.global_position = o + Vector3(0.5, 0.2, 0.5)
	var goal := o + Vector3(6.5, 0, 6.5)
	p.look_at(Vector3(goal.x, p.global_position.y, goal.z))
	Input.action_press("move_forward")
	var best := INF
	for i in 500:
		await get_tree().physics_frame
		best = minf(best, p.global_position.distance_to(goal))
		if best < 0.6:
			break
	Input.action_release("move_forward")
	print("TEST slant walk rest=", snappedf(best, 0.1), " y=", snappedf(p.global_position.y - o.y, 0.1))
	p.set_physics_process(false)
	# Schütze auf dem Rundturm
	var tc: Vector3i = get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "round_tower")[0].cells[0]
	main.place_structure("ballista", tc + Vector3i(1, 6, 1), 0)
	var bc := Vector3i(tc.x + 2, tc.y + 6, tc.z + 1)
	main.place_structure("ammo_box", bc, 0)
	for k in ["arrow", "bolt", "stone_ball"]:
		main.structures[bc].inv.add(k, 20)
	print("TEST turret ammo=", main.structures[tc + Vector3i(1, 6, 1)].ammo_count())
	var m = main.spawn_worker("Schuetze", {}, true)
	m.set_job("ballista", true)
	main.hour = 17.0
	for r in get_tree().get_nodes_in_group("workers"):
		if r != m:
			r.free()
	m.global_position = Vector3(tc.x + 1.5, main.ground_y(tc.x + 1.5, tc.z + 6.5) + 0.2, tc.z + 6.5)
	for i in 8:
		await get_tree().create_timer(3.0).timeout
		print("TEST marksman ", i, " ", m.activity(), " ", m.global_position.snappedf(0.1), " manning=", m.manning != null, " hour=", snappedf(main.hour, 0.1))
	var orc2 = main._spawn_enemy("orc", Vector3(tc.x + 1.5, main.ground_y(tc.x + 1.5, tc.z - 12.5) + 0.2, tc.z - 12.5))
	orc2.set_physics_process(false)
	orc2.hp = 5000.0
	await get_tree().create_timer(8.0).timeout
	var bl = main.structures[tc + Vector3i(1, 6, 1)]
	var fr: Vector3 = bl._muzzle()
	var rh: Dictionary = bl.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(fr, orc2.global_position + Vector3.UP, 1, [bl.get_rid()]))
	print("TEST turret sees=", bl.can_see(orc2), " manned=", bl.operator != null, " ammo=", bl.ammo_count(), " target=", bl._nearest_enemy(), " orc_y=", orc2.global_position.snappedf(0.1), " from=", fr.snappedf(0.1), " ray=", [rh.collider.get("id") if "id" in rh.collider else rh.collider.name, rh.position.snappedf(0.1)] if not rh.is_empty() else "free")
	print("TEST tower ballista hit orc: ", 5000.0 - orc2.hp, " ", m.activity())
	orc2.free()
	m.free()
	# Arbeiter über die Treppe auf den Gang
	var sw = main.spawn_worker("Treppe", {}, true)
	var si: Dictionary = main.high.info("stairs", get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "stairs")[0].cells[0], get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "stairs")[0].get_meta("hb"))
	var dd: Vector3 = Basis(Vector3.UP, si.yaw).x
	var foot: Vector3 = si.pos - dd * (si.n + 2.0)
	sw.global_position = Vector3(foot.x, main.ground_y(foot.x, foot.z) + 0.2, foot.z)
	sw.set_physics_process(false)
	var there := false
	var up := o + Vector3(2.5, 0, 0.5)
	print("TEST stairs path ", main.find_path(sw.global_position, up, 0.9))
	for i in 900:
		await get_tree().physics_frame
		sw.velocity.y -= 20.0 / 60.0
		there = sw._go(up, 0.5, 1.0 / 60.0, 0.6)
		sw.move_and_slide()
		if there:
			break
	print("TEST worker up stairs there=", there, " at=", (sw.global_position - o).snappedf(0.1))
	for i in 900:
		await get_tree().physics_frame
		sw.velocity.y -= 20.0 / 60.0
		there = sw._go(Vector3(foot.x, main.ground_y(foot.x, foot.z), foot.z), 0.5, 1.0 / 60.0, 1.0)
		sw.move_and_slide()
		if there:
			break
	print("TEST worker down again there=", there)
	sw.free()
	for n in get_tree().get_nodes_in_group("workers") + get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	# Orks: einer vor der Treppe, einer im Turm-Schussfeld; der Spieler steht oben auf dem Gang
	p.global_position = o + Vector3(2.5, 0.1, 0.5)
	p.hp = 1.0e6
	var orcs := []
	for at in [Vector2(Set.X - 7, Set.Z), Vector2(Set.X + 3, Set.Z + 9)]:
		var e = main._spawn_enemy("orc", Vector3(at.x + 0.5, main.ground_y(at.x + 0.5, at.y + 0.5) + 0.3, at.y + 0.5))
		e.hp = 5000.0
		orcs.append(e)
	var hp := {}
	for s in get_tree().get_nodes_in_group("structures"):
		hp[s] = [s.id, s.hp]
	for i in 8:
		await get_tree().create_timer(4.0).timeout
		print("TEST ", i, " orcs=", orcs.map(func(e): return [e.global_position.snappedf(0.1), snappedf(e.hp, 1)] if is_instance_valid(e) else "-"))
	var hit := []
	for s in hp:
		if not is_instance_valid(s):
			hit.append(hp[s][0] + " DESTROYED")
		elif s.hp < hp[s][1] - 0.5:
			hit.append("%s %d/%d" % [hp[s][0], s.hp, hp[s][1]])
	print("TEST player hp lost=", 1.0e6 - p.hp, " damaged=", hit)
	await _shot("hs_orcs", o + Vector3(-5.0, 4.0, 9.5), o + Vector3(2, -2.0, 1.0))
	print("TEST DONE")
	get_tree().quit()
