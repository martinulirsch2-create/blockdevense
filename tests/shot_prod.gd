extends Node
## Sägewerk und Steinmetz: bauen, herstellen, Bilder; Forschungstisch. SHOT_DIR = Zielordner.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(1.0).timeout
	main.pause_menu._unlock_all()
	var p = main.player
	var sc := Vector3i(12, 0, 10)
	sc.y = main.anchor_height("sawmill", sc)
	print("TEST saw can_place ", main.can_place("sawmill", sc, Vector3.ZERO))
	main.place_structure("sawmill", sc, 0)
	var mc := Vector3i(12, 0, 16)
	mc.y = main.anchor_height("stonemason", mc)
	print("TEST mason can_place ", main.can_place("stonemason", mc, Vector3.ZERO))
	main.place_structure("stonemason", mc, 1)
	var saw = main.structures.get(sc)
	print("TEST cells ", saw.cells.size(), " rot ", main.structures.get(mc).rotation.y)
	print("TEST spieler: ", Game.craft("planks", true, false, false, true))
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var st = main.structures[main.plot_cell("storage")]
	st.inv.add("wood", 20)
	st.inv.add("stone", 20)
	var ws := []
	for jb in [["Säg", "saw"], ["Mez", "mason"]]:
		var w = main.spawn_worker(jb[0], {"accuracy": 5, "speed": 8, "wood": 8, "stone": 8, "farm": 2})
		w.set_job(jb[1], true)
		ws.append(w)
	Engine.time_scale = 4.0
	for i in 60:
		await get_tree().create_timer(1.0).timeout
		if st.inv.count("plank") > 0 and st.inv.count("stone_brick") > 0:
			break
	Engine.time_scale = 1.0
	print("TEST lager bretter ", st.inv.count("plank"), " steinbloecke ", st.inv.count("stone_brick"), " holz ", st.inv.count("wood"), " stein ", st.inv.count("stone"))
	for w in ws:
		print("TEST ", w.worker_name, ": ", w.activity())
	await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/station_menu.png")
	p.hud.close_menus()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if Vector2(t.global_position.x - 14, t.global_position.z - 14).length() < 16.0:
			t.free()
	for pair in [["sawmill", sc], ["stonemason", mc]]:
		var c: Vector3 = main.structure_center(pair[0], pair[1])
		cam.global_position = c + Vector3(3.0, 2.6, 4.0)
		cam.look_at(c + Vector3.UP * 0.7)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/" + pair[0] + ".png")
	for w in ws:
		w.set_physics_process(false)
		cam.global_position = w.global_position + Vector3(1.5, 1.6, 2.5)
		cam.look_at(w.global_position + Vector3.UP * 0.8)
		await get_tree().create_timer(0.4).timeout
		print("TEST carry ", w.worker_name, " ", w.carry, " bag ", w.bag.items if w.bag.get("items") != null else "")
		get_viewport().get_texture().get_image().save_png(dir + "/w_" + w.job + ".png")
	var stc: Vector3 = main.structure_center("storage", main.plot_cell("storage"))
	cam.global_position = stc + Vector3(1.5, 2.2, 3.5)
	cam.look_at(stc + Vector3.UP * 0.5)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/store.png")
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = true
	p.hud.open_research(null)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/research.png")
	print("TEST DONE")
	get_tree().quit()
