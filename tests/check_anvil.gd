extends Node
## Köhlerei-Rauch nur im Betrieb, Amboss als Werkstatt (Rezepte), neue Modelle (Köhlerei, Gießerei, Amboss, Truhe) im Bild.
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
	print("TEST anvil blueprint=", "anvil" in Game.blueprints)
	# Rezepte: nur am Amboss
	Game.add_item("iron", 30)
	Game.add_item("wood", 10)
	print("TEST craft ohne Amboss: '", Game.craft("iron_sword", true, false, true), "'")
	print("TEST craft am Amboss: '", Game.craft("iron_sword", false, false, false, false, true), "' sword=", Game.count("iron_sword"))
	print("TEST bucket am Amboss: '", Game.craft("bucket", false, false, false, false, true), "' bucket=", Game.count("bucket"))
	main.place_structure("forge", main.plot_cell("forge"), 0)
	main.place_structure("anvil", main.plot_cell("anvil"), 0)
	var c := Vector3i(-14, 0, 14)
	c.y = main.anchor_height("charcoal_kiln", c)
	main.place_structure("charcoal_kiln", c, 0)
	var kiln = main.structures.get(c)
	var c2 := Vector3i(4, 0, 22)
	c2.y = main.anchor_height("foundry", c2)
	main.place_structure("foundry", c2, 0)
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var st = main.structures[main.plot_cell("storage")]
	st.inv.add("wood", 40)
	var smoke: CPUParticles3D = kiln.find_child("KilnSmoke", true, false)
	print("TEST smoke node=", smoke != null, " on at start=", smoke.get_meta("on") if smoke else null)
	var w = main.spawn_worker("coal", {"accuracy": 5, "speed": 9, "wood": 5, "stone": 5, "farm": 2, "craft": 10})
	w.set_job("coal", true)
	Engine.time_scale = 6.0
	var seen := false
	for i in 40:
		await get_tree().create_timer(3.0).timeout
		if smoke.get_meta("on"):
			seen = true
			break
	Engine.time_scale = 1.0
	print("TEST smoke while working=", seen, " activity=", w.activity())
	var p = main.player
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var kc: Vector3 = main.structure_center("charcoal_kiln", c)
	cam.global_position = kc + Vector3(2.6, 3.4, 3.6)
	cam.look_at(kc + Vector3.UP * 1.5)
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/an_kiln_smoke.png")
	w.set_job("", true)
	w.global_position = kc + Vector3(30, 0, 0)
	await get_tree().create_timer(4.5).timeout
	print("TEST smoke after worker left=", smoke.get_meta("on"), " visible=", smoke.visible)
	var fc: Vector3 = main.structure_center("foundry", c2)
	cam.global_position = fc + Vector3(2.8, 3.6, 3.6)
	cam.look_at(fc + Vector3.UP * 1.0)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/an_foundry.png")
	var ac: Vector3 = main.structure_center("anvil", main.plot_cell("anvil"))
	cam.global_position = ac + Vector3(-4.5, 3.0, 1.0)
	cam.look_at(ac + Vector3(0, 0.4, -1.0))
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/an_anvil_forge.png")
	var best: Node3D = null
	for ch in get_tree().get_nodes_in_group("chests"):
		if best == null or ch.global_position.length() < best.global_position.length():
			best = ch
	if best:
		print("TEST chest y=", best.global_position.y, " ground=", main.ground_y(best.global_position.x, best.global_position.z))
		cam.global_position = best.global_position + Vector3(0.8, 1.0, -1.6)
		cam.look_at(best.global_position + Vector3.UP * 0.3)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/an_chest.png")
	print("TEST DONE")
	get_tree().quit()
