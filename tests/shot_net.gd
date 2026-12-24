extends Node
## Wurfnetz: werfen, fangen, auf den Arm, frei absetzen, auf die Weide setzen. s_net_*.jpg
var m


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_net_%s.jpg" % n)


func _ok(what: String, k: bool) -> void:
	print("TEST ", "OK " if k else "FEHLER ", what)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.hour = 11.0
	m.trickle_timer = 9999.0
	m.pause_menu._unlock_all()
	var p = m.player
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_ok("Bauplan frei", "throw_net" in Game.blueprints)
	for a in get_tree().get_nodes_in_group("animals"):
		a.queue_free()
	Game.inventory["throw_net"] = 1
	Game.set_hotbar_slot(0, "throw_net")
	Game.select_slot(0)
	p._on_hotbar_changed()
	for kind in ["sheep", "chicken"]:
		p.global_position = Vector3(20, m.ground_y(20, 24) + 0.2, 24)
		p.rotation.y = 0.0
		p.cam.rotation.x = -0.12
		p.attack_cd = 0.0
		await get_tree().create_timer(0.6).timeout
		if kind == "sheep":
			await _shot("hand")
		var a = m.release_animal(kind, Vector3(20, m.ground_y(20, 19.5), 19.5))
		await get_tree().physics_frame
		p.cam.look_at(a.global_position + Vector3.UP * 0.5)
		p._attack()
		await get_tree().create_timer(0.36).timeout
		await _shot(kind + "_flug")
		for i in 40:
			await get_tree().create_timer(0.05).timeout
			if not is_instance_valid(a) or a.caught:
				break
		_ok(kind + " gefangen", is_instance_valid(a) and a.caught)
		if not is_instance_valid(a) or not a.caught:
			continue
		p.global_position = a.global_position + Vector3(0, 0.1, 2.0)
		p.cam.look_at(a.global_position + Vector3.UP * 0.3)
		await get_tree().create_timer(0.5).timeout
		await _shot(kind + "_netz")
		var t = p._target()
		print("TEST Hinweis: ", t.get_prompt() if t else "kein Ziel")
		if t:
			t.interact(p)
		_ok(kind + " auf dem Arm", p.carried == kind)
		p.cam.rotation = Vector3(-0.15, 0, 0)
		await get_tree().create_timer(0.8).timeout
		_ok("Netz zurück", Game.selected_item() == "throw_net" and Game.count("throw_net") == 1 and Game.wear.get("throw_net", 0) >= 1)
		await _shot(kind + "_arm")
		var r := Node3D.new()
		r.set_script(preload("res://scripts/remote_player.gd"))
		m.add_child(r)
		r.setup(77)
		var at: Vector3 = p.global_position + Vector3(0.6, 0, -2.6)
		at.y = m.ground_y(at.x, at.z)
		r.apply(at, 0.5, "carry_" + kind, 0, 100.0, "", 0.4, ["carry", 0.0], 0.0)
		await get_tree().create_timer(0.9).timeout
		await _shot(kind + "_mitspieler")
		r.queue_free()
		var n0 := get_tree().get_nodes_in_group("animals").size()
		p.set_down_animal()
		_ok(kind + " frei", p.carried == "" and get_tree().get_nodes_in_group("animals").size() == n0 + 1)
		for q in get_tree().get_nodes_in_group("animals"):
			q.queue_free()
	var c := Vector3i(14, 0, 14)
	c.y = m.h_at(c.x, c.z)
	print("TEST Hof ", m.place_structure("farmhouse", c, 0))
	await get_tree().process_frame
	var st = get_tree().get_nodes_in_group("farmhouses")[0].get_node("Stock")
	for x in range(c.x + 5, c.x + 12):
		for z in [c.z - 1, c.z + 4]:
			m.place_structure("fence", Vector3i(x, m.h_at(x, z), z), 0)
	for z in range(c.z, c.z + 4):
		for x in [c.x + 5, c.x + 11]:
			m.place_structure("fence", Vector3i(x, m.h_at(x, z), z), 0)
	st.survey()
	p.carry_animal("sheep")
	p.global_position = Vector3(c.x + 8.5, c.y + 0.3, c.z + 2.5)
	await get_tree().create_timer(0.3).timeout
	p.set_down_animal()
	_ok("Schaf auf der Weide (Fläche %d)" % st.area, st.count("sheep") == 1 and p.carried == "")
	p.hud.open_building(st.farm)
	await get_tree().create_timer(0.4).timeout
	await _shot("hof")
	get_tree().quit()
