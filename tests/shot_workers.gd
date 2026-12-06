extends Node
## Mine, Lager, Arbeiter beim Arbeiten, Arbeiterübersicht und drehende Kanone (nicht headless).
## SHOT_DIR = Zielordner.

var dir := ""
var main: Node3D


func _shot(name: String) -> void:
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	var p = main.player
	var m: Dictionary = main.mines[0]
	var md := Vector3(m.dir.x, 0, m.dir.y)
	var door := Vector3(m.start.x + 0.5, m.h0, m.start.y + 0.5)
	# Schaufel: Erde abgraben, Erde landet im Inventar (nicht in der Hotbar)
	var dx := 14
	var dz := 14
	var h0: int = main.h_at(dx, dz)
	var why: String = main.dig(dx, dz)
	print("TEST dig why='", why, "' h ", h0, "->", main.h_at(dx, dz), " camp_dig='", main.dig(1, 1), "'")
	Game.add_item("stick", 4)
	Game.add_item("pebble", 2)
	Game.unlock_blueprint("arrows")
	Game.craft("arrows", false)
	print("TEST arrows_in_hotbar=", "arrow" in Game.hotbar, " arrows=", Game.count("arrow"))
	# 1) Mineneingang von außen
	p.global_position = door - md * 7 + Vector3.UP * 1.5
	p.look_at(door + md * 4 + Vector3.UP * 0.5)
	p.rotation.x = 0
	p.cam.rotation.x = -0.25
	await _shot("mine_entrance")
	# im Gang: von Stufe 5 hinab schauen
	var a: Vector3 = main._cell_point(m, m.path[5])
	var b: Vector3 = main._cell_point(m, m.path[8])
	p.global_position = a + Vector3.UP * 0.1
	p.look_at(Vector3(b.x, p.global_position.y, b.z))
	p.cam.rotation.x = -0.5
	await _shot("mine_tunnel")
	p.global_position = main._cell_point(m, m.path[14]) + Vector3.UP * 0.1
	var up: Vector3 = main._cell_point(m, m.path[10])
	p.look_at(Vector3(up.x, p.global_position.y, up.z))
	p.cam.rotation.x = 0.45
	await _shot("mine_tunnel_up")
	# 2) Lager bauen, Steinhauer in die Mine schicken
	var sc: Vector2i = m.start - m.dir * 4 + Vector2i(-m.dir.y, m.dir.x) * 3
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var store = main.structures[main.plot_cell("storage")]
	print("TEST mine0 discovered_before=", m.discovered, " cells=", m.cells.size(), " path=", m.path.size())
	m.discovered = true
	var w = main.spawn_worker("Hagen", {"accuracy": 3, "speed": 9, "wood": 4, "stone": 9, "farm": 2})
	w.global_position = door - md * 2 + Vector3.UP * 0.5
	w.set_job("stone", true)
	w.set_area({"mine": 0})
	var w2 = main.spawn_worker("Ida", {"accuracy": 8, "speed": 5, "wood": 9, "stone": 3, "farm": 4})
	w2.set_job("wood", true)
	w2.set_area({"circle": Vector2.ZERO, "r": 60.0})
	main.spawn_worker("Otto", {"accuracy": 5, "speed": 5, "wood": 2, "stone": 2, "farm": 9}).set_job("farm", true)
	for g in get_tree().get_nodes_in_group("enemies"):   # Wächter der Höhle weg: hier geht es nur um den Weg zum Steinhaufen
		if g.get_meta("mine", -1) == 0:
			g.free()
	var reached := false
	for i in 240:
		await get_tree().create_timer(0.5).timeout
		if w.target and w.global_position.distance_to(w.target.global_position) < 2.0 and w.target.is_in_group("mine_veins"):
			reached = true
			break
	print("TEST miner in_mine=", not main.in_mine(w.global_position).is_empty(), " reached_vein=", reached, " activity=", w.activity())
	# 3) In der Halle: Kamera hinter den Steinhauer
	await get_tree().create_timer(1.6).timeout
	var tgt: Vector3 = w.target.global_position if w.target else w.global_position
	var back: Vector3 = w.global_position - tgt
	back.y = 0
	back = back.normalized()
	p.global_position = w.global_position + back * 3.0 + back.cross(Vector3.UP) * 1.5
	p.look_at(Vector3(w.global_position.x, p.global_position.y, w.global_position.z))
	p.cam.rotation.x = -0.15
	await _shot("mine_worker")
	for i in 4:
		await get_tree().create_timer(0.12).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/mine_swing%d.png" % i)
	# 4) Warten, bis er voll ist und abliefert
	for i in 180:
		await get_tree().create_timer(0.5).timeout
		if store.inv.count("stone") > 0:
			break
	print("TEST delivered stone_in_storage=", store.inv.count("stone"), " fill=", store.inv.fill(), " activity=", w.activity())
	# 5) Holzfäller aus der Nähe
	var tree_t: Node3D = w2._find_target()
	if tree_t:
		w2.global_position = tree_t.global_position + Vector3(1.3, 0.5, 0)
		await get_tree().create_timer(2.0).timeout
		p.global_position = w2.global_position + Vector3(1.5, 1.0, 3.0)
		p.look_at(Vector3(w2.global_position.x, p.global_position.y, w2.global_position.z))
		p.cam.rotation.x = -0.2
		await _shot("worker_wood")
	# 6) Arbeiterübersicht
	for i in 9:   # viele Arbeiter: die Übersicht bleibt kompakt
		main.spawn_worker("Extra%d" % i, {"accuracy": i + 1, "speed": 9 - i, "wood": 5, "stone": 3, "farm": 7})
	p.hud.toggle_workers()
	await _shot("workers_panel")
	p.hud.open_worker(w)
	await _shot("worker_detail")
	p.hud.close_menus()
	# 6b) Karte: Kreis für den Holzfäller, Steinhauer in eine andere Höhle
	main.reveal(-60, -40, 50)   # ein Stück der Karte erkunden
	for mm in main.mines:
		mm.discovered = true
	w2.set_area({"circle": Vector2(w2.global_position.x, w2.global_position.z), "r": 20.0})
	w.set_area({"mine": 2})
	print("TEST mines=", main.mines.size(), " w2_area=", w2.area, " w_target_mine=", w._find_target().get_meta("mine") if w._find_target() else -1)
	p.hud.toggle_map()
	p.hud.map_sel = w
	p.hud._map_worker_buttons()
	await _shot("map")
	p.hud.close_menus()
	# Steinquelle aus der Nähe
	var vein: Node3D = get_tree().get_nodes_in_group("mine_veins")[0]
	var vm: Dictionary = main.mines[vein.get_meta("mine")]
	var hall: Vector2i = vm.path[-1]
	p.global_position = Vector3(hall.x + 0.5, vm.h0 + vm.cells[hall].x + 0.2, hall.y + 0.5)
	p.look_at(Vector3(vein.global_position.x, p.global_position.y, vein.global_position.z))
	p.cam.rotation.x = 0.0
	await _shot("mine_source")
	# 7) Kanone: dreht sich als Ganzes
	var cc := Vector3i(12, main.h_at(12, -3), -3)
	main.place_structure("cannon", cc, 0)
	await get_tree().process_frame
	var cannon = main.structures[cc]
	cannon._aim(Vector3(1, 0.15, 0.4).normalized())
	p.global_position = Vector3(cc) + Vector3(0.5, 1.5, 4.5)
	p.look_at(Vector3(cc) + Vector3(0.5, 0.6, 0.5))
	p.cam.rotation.x = -0.2
	print("TEST cannon rot_y=", cannon.rotation.y, " head_x=", cannon.head.rotation.x, " fire_no_ammo=", cannon.fire(Vector3.FORWARD))
	# Munition liegt in der angedockten Munitionskiste, nicht im Rucksack
	var bc := cc + Vector3i(1, 0, 0)   # direkt daneben, gleiche Höhe
	main.place_structure("ammo_box", bc, 0)
	await get_tree().process_frame
	if cannon.ammo_box != null:
		cannon.ammo_box.inv.add("stone_ball", 2)
	cannon.cd = 0
	print("TEST cannon box=", cannon.ammo_box != null, " fire_with_ammo=", cannon.fire(Vector3(1, 0.1, 0.4).normalized()), " balls_left=", cannon.ammo_count())
	await _shot("cannon_turned")
	print("SHOT done")
	get_tree().quit()
