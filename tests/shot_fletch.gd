extends Node
## Pfeilmacher: holt Stöcke, Kiesel (und Federn) aus dem Werkstofflager, liefert ins Munitionslager.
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
	print("TEST rezept federpfeile ", "feather_arrows" in Game.blueprints, " manufaktur ", "arrow_workshop" in Game.blueprints)
	var sc := Vector3i(12, 0, 10)
	sc.y = main.anchor_height("arrow_workshop", sc)
	print("TEST shop can_place ", main.can_place("arrow_workshop", sc, Vector3.ZERO))
	main.place_structure("arrow_workshop", sc, 0)
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var st = main.structures[main.plot_cell("storage")]
	st.inv.add("stick", 20)
	st.inv.add("pebble", 20)
	st.inv.add("feather", 10)
	var dc := Vector3i(6, 0, 16)
	dc.y = main.anchor_height("ammo_depot", dc)
	main.place_structure("ammo_depot", dc, 0)
	var dep = main.structures.get(dc)
	print("TEST depot ", dep != null)
	var w = main.spawn_worker("Pfeil", {"accuracy": 6, "speed": 8, "wood": 5, "stone": 5, "farm": 2})
	w.set_job("fletch", true)
	Engine.time_scale = 4.0
	for i in 90:
		await get_tree().create_timer(1.0).timeout
		if st.inv.count("stick") < 5 and w.carry.is_empty() and dep.inv.count("arrow") > 0:
			break
	Engine.time_scale = 1.0
	print("TEST lager stock ", st.inv.count("stick"), " kiesel ", st.inv.count("pebble"), " federn ", st.inv.count("feather"))
	print("TEST munition kiesel ", dep.inv.count("arrow"), " feder ", dep.inv.count("feather_arrow"))
	print("TEST ", w.activity(), " | fehlt: ", w._missing(), " | modell ", w.JOB_MODELS.fletch)
	var p = main.player
	p.hud.close_menus()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.set_physics_process(false)
	p.visible = false
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if Vector2(t.global_position.x - 14, t.global_position.z - 14).length() < 16.0:
			t.free()
	var cam: Camera3D = get_viewport().get_camera_3d()
	var c: Vector3 = main.structure_center("arrow_workshop", sc)
	w.set_physics_process(false)
	w.global_position = c + Vector3(1.5, 0, 3.2)
	cam.global_position = c + Vector3(4.0, 3.0, 6.0)
	cam.look_at(c + Vector3.UP * 0.8)
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/arrow_shop.png")
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = true
	Game.add_item("feather", 3)
	Game.add_item("feather_arrow", 5)
	p.hud.toggle_inventory() if p.hud.has_method("toggle_inventory") else null
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/arrow_inv.png")
	print("TEST DONE")
	get_tree().quit()
