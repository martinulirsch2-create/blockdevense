extends Node
## Alle Wirtschaftsgebäude der Tabelle: bauen, Produktionsart setzen, Arbeiter produzieren lassen (Zeitraffer), Bilder.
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
	print("TEST blueprints kiln=", "charcoal_kiln" in Game.blueprints, " foundry=", "foundry" in Game.blueprints)
	var plan := [["sawmill", Vector3i(14, 0, 4), "stick", "saw"], ["stonemason", Vector3i(14, 0, 14), "stone_tip", "mason"],
		["arrow_workshop", Vector3i(-14, 0, 4), "feather_arrow", "fletch"], ["charcoal_kiln", Vector3i(-14, 0, 14), "coal", "coal"],
		["foundry", Vector3i(4, 0, 22), "copper_bar", "smelt"]]
	var sites := {}
	for pl in plan:
		var c: Vector3i = pl[1]
		c.y = main.anchor_height(pl[0], c)
		print("TEST ", pl[0], " can_place ", main.can_place(pl[0], c, Vector3.ZERO))
		main.place_structure(pl[0], c, 0)
		var s = main.structures.get(c)
		s.set_mode(pl[2])
		sites[pl[0]] = s
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var st = main.structures[main.plot_cell("storage")]
	for k in {"wood": 40, "stone": 30, "stick": 20, "feather": 20, "copper_ore": 10, "coal": 4}:
		st.inv.add(k, {"wood": 40, "stone": 30, "stick": 20, "feather": 20, "copper_ore": 10, "coal": 4}[k])
	if get_tree().get_nodes_in_group("ammo_depots").is_empty():
		main.place_structure("ammo_depot", Vector3i(-6, main.anchor_height("ammo_depot", Vector3i(-6, 0, 4)), 4), 0)
	var ws := []
	for pl in plan:
		var w = main.spawn_worker(pl[3], {"accuracy": 5, "speed": 9, "wood": 5, "stone": 5, "farm": 2, "craft": 10})
		w.set_job(pl[3], true)
		ws.append(w)
	Engine.time_scale = 8.0
	for i in 60:
		await get_tree().create_timer(8.0).timeout
		if st.inv.count("coal") > 4 and st.inv.count("copper_bar") > 0 and st.inv.count("stone_tip") > 0:
			break
	Engine.time_scale = 1.0
	print("TEST lager ", st.inv.contents())
	for d in get_tree().get_nodes_in_group("ammo_depots"):
		print("TEST munition ", d.inv.contents())
	for w in ws:
		print("TEST ", w.worker_name, " ", w.job, ": ", w.activity(), " carry=", w.carry, " bag=", w.bag.contents())
	var p = main.player
	p.hud.open_building(sites.foundry)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/p2_foundry_ui.png")
	p.hud.close_menus()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	for id in ["charcoal_kiln", "foundry"]:
		var c: Vector3 = main.structure_center(id, sites[id].cells[0])
		cam.global_position = c + Vector3(4.0, 3.0, 5.0)
		cam.look_at(c + Vector3.UP * 1.0)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/p2_" + id + ".png")
	print("TEST DONE")
	get_tree().quit()
