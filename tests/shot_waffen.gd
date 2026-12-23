extends Node
## Waffen in der Ich-Ansicht und bei anderen: Ruhe, Bogen einlegen/spannen/loslassen, Schwerthieb, Armbrust laden. TEIL=schwert,bogen,armbrust
var main: Node3D
var p

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(960, 540)
	im.save_jpg(OS.get_environment("SHOT_DIR") + "/f_%s.jpg" % n, 0.9)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	p = main.player
	Game.ui_open = false
	p.hud.visible = false
	for id in ["sword", "iron_sword", "silver_sword", "bow", "crossbow"]:
		Game.add_item(id, 1)
	Game.add_item("arrow", 30)
	p.global_position = Vector3(3, main.h_at(3, 7) + 0.2, 7)
	p.rotation.y = 0.75
	p.cam.rotation.x = 0.0
	p.set_physics_process(false)
	var teil := OS.get_environment("TEIL").split(",", false)
	if teil.is_empty() or "schwert" in teil:
		for id in ["sword", "silver_sword", "iron_sword"]:
			Game.put_in_hotbar(id)
			Game.select_slot(Game.hotbar.find(id))
			await get_tree().create_timer(0.35).timeout
			await snap("s_" + id)
		var n: Node3D = p.tools["iron_sword"]
		var from: Array = p.SWORD_REST
		for i in 4:
			var to: Array = p.SWORD_CUT[i][1]
			for k in [0.5, 1.0]:
				p._sword_mix(k, from, to, n)
				await get_tree().process_frame
				await snap("hieb_%d%s" % [i, "b" if k == 1.0 else "a"])
			from = to
		p._sword_mix(1.0, from, p.SWORD_BLOCK, n)
		await get_tree().process_frame
		await snap("hieb_block")
	if teil.is_empty() or "bogen" in teil:
		Game.put_in_hotbar("bow")
		Game.select_slot(Game.hotbar.find("bow"))
		await get_tree().create_timer(0.4).timeout
		await snap("b_0")
		p._start_draw()
		for i in 7:
			p.draw_t = [0.02, 0.1, 0.2, 0.35, 0.6, 0.85, 1.05][i]
			Input.action_press("attack")
			for j in 3:
				p._update_bow(0.05 if i < 3 else 0.0)
				await get_tree().process_frame
			await snap("b_%d" % (i + 1))
		Input.action_release("attack")
		p._update_bow(0.016)
		await get_tree().process_frame
		await snap("b_8")
	if teil.is_empty() or "armbrust" in teil:
		Game.put_in_hotbar("crossbow")
		Game.select_slot(Game.hotbar.find("crossbow"))
		await get_tree().create_timer(0.4).timeout
		p.xbow_loaded = false
		for i in 7:
			p.xbow_load = [0.0, 0.2, 0.35, 0.55, 0.72, 0.8, 0.99][i] * p.XBOW_LOAD
			p._update_xbow(0.0)
			await get_tree().process_frame
			await get_tree().process_frame
			await snap("a_%d" % i)
	if "griff" in teil:
		Game.put_in_hotbar("crossbow")
		Game.select_slot(Game.hotbar.find("crossbow"))
		await get_tree().create_timer(0.4).timeout
		p.xbow_loaded = true
		var g: Node3D = p.xbow.get_node("GripL")
		var u: Basis = p.UNDER
		var v := [[u, Vector3(0.02, 0.03, -0.2)], [u, Vector3(0.05, 0.0, -0.2)], [u, Vector3(0.04, 0.05, -0.24)],
			[Basis(Vector3.BACK, 0.7) * u, Vector3(0.0, 0.0, -0.2)], [Basis(Vector3.BACK, -0.7) * u, Vector3(0.0, 0.0, -0.2)], [Basis(Vector3.BACK, -0.7) * u, Vector3(0.03, 0.03, -0.22)],
			[Basis(Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3.RIGHT), Vector3.ZERO], [Basis(Vector3.BACK, 1.4) * u, Vector3(0, 0, -0.2)]]
		v[6] = [Basis(Vector3.BACK, PI) * u, Vector3(0, 0, -0.2)]
		for i in v.size():
			g.transform = Transform3D(v[i][0], v[i][1])
			for j in 3:
				await get_tree().process_frame
			await snap("g_%d" % i)
	print("TEST DONE")
	get_tree().quit()
