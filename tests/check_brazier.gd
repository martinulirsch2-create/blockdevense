extends Node
## Feuerschale: bauen, mit Pech füllen, Pfeil am gespannten Bogen anzünden, schießen, Ork brennt; Altstände ohne Feuerpfeile.
var dir := OS.get_environment("SHOT_DIR")


func _shot(n: String) -> void:
	if dir != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 19.5
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	var c := Vector3i(14, 0, 10)
	c.y = main.h_at(c.x, c.z)
	print("TEST can_place=", main.can_place("brazier", c, p.global_position))
	main.place_structure("brazier", c, 0)
	var b = main.structures[c]
	Game.add_item("bow", 1)
	Game.add_item("arrow", 10)
	Game.hotbar[0] = "bow"
	Game.selected = 0
	p._on_hotbar_changed()
	var look := func(at: Vector3) -> void:
		var d: Vector3 = at - p.cam.global_position
		p.rotation.y = atan2(-d.x, -d.z)
		p.cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	p.global_position = b.global_position + Vector3(0, 0.1, 1.15)
	p.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	look.call(b.flame_pos())
	print("TEST empty lit=", b.is_lit(), " prompt=", b.get_prompt())
	await _shot("bz_empty")
	b.interact(p)
	print("TEST Fenster offen ", Game.ui_open)
	main.player.hud.close_menus()
	b.inv.add("pitch", 3)
	b.set_out(false)
	await get_tree().create_timer(0.8).timeout
	print("TEST filled lit=", b.is_lit(), " pitch=", b.inv.count("pitch"), " left=", Game.count("pitch"), " prompt=", b.get_prompt())
	await _shot("bz_lit")
	# neben der Flamme gespannt: brennt nicht
	Input.action_press("attack")
	p._start_draw()
	look.call(b.flame_pos() + Vector3(1.5, 0.3, 0))
	for i in 60:
		await get_tree().process_frame
	print("TEST beside lit_arrow=", p.arrow_fire != null and p.arrow_fire.visible, " draw=", snappedf(p.draw_frac(), 0.01))
	look.call(b.flame_pos())
	await _shot("bz_dip")
	for i in 120:
		await get_tree().process_frame
		look.call(b.flame_pos())
	print("TEST dipped lit_arrow=", p.arrow_fire != null and p.arrow_fire.visible, " stamina=", snappedf(p.stamina, 0.1))
	var orc = main._spawn_enemy("orc", b.global_position + Vector3(4, 0.5, 1.15))
	orc.set_physics_process(false)
	orc.global_position.y = main.ground_y(orc.global_position.x, orc.global_position.z)
	for i in 10:
		look.call(orc.global_position + Vector3.UP * 1.25)
		await get_tree().process_frame
	await _shot("bz_aim")
	look.call(orc.global_position + Vector3.UP * 1.25)
	Input.action_release("attack")
	p._release_bow()
	var pr = get_tree().current_scene.get_children().filter(func(n): return n is Area3D and n.get("burn") != null)
	print("TEST arrow burn=", pr.map(func(n): return n.burn))
	await get_tree().create_timer(0.5).timeout
	print("TEST orc burning=", orc.get_node_or_null("Burning") != null, " hp=", orc.hp, " arrow_flame_off=", not p.arrow_fire.visible)
	await _shot("bz_hit")
	orc.free()
	# Verbrauch, Auspusten, leer
	b.burn_t = b.BRAZIER_BURN - 0.01
	await get_tree().create_timer(0.2).timeout
	print("TEST burned pitch=", b.inv.count("pitch"))
	b.set_out(true)
	await get_tree().create_timer(0.1).timeout
	print("TEST put out lit=", b.is_lit(), " flame=", b.find_child("Flame", true, false).visible, " prompt=", b.get_prompt())
	var e: Dictionary = main.save_data().structures.filter(func(x): return x.id == "brazier")[0]
	print("TEST saved ", e)
	b.set_out(false)
	b.inv.take("pitch", 99)
	await get_tree().create_timer(0.1).timeout
	print("TEST empty again lit=", b.is_lit())
	# Altstand
	var old := {"inventory": {"arrow": 4, "fire_arrow": 6}, "hotbar": ["arrow", "fire_arrow"], "blueprints": ["fire_arrows"], "slots": [{"id": "fire_arrow", "n": 5}]}
	Game.no_fire_arrows(old)
	Game.load_state(old)
	print("TEST old inv=", Game.inventory, " hotbar=", Game.hotbar.slice(0, 2), " bp=", Game.blueprints, " slots=", old.slots)
	print("TEST DONE")
	get_tree().quit()
