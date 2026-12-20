extends Node
## Reihen reparieren, Lager sortieren und suchen, Mindestvorrat (Handwerker), Bauer legt zuerst Felder an (SHOT_DIR).
var main


func _shot(n: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.hour = 8.0
	main.pause_menu._unlock_all()
	var p = main.player
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for id in ["storage", "food_storage", "ammo_depot"]:
		main.place_structure(id, main.plot_cell(id), 0)
	await get_tree().process_frame
	# Reihe reparieren
	p.set_physics_process(false)
	var o := Vector3i(14, 0, 14)
	var walls := []
	for i in 6:
		var c := o + Vector3i(i, 0, 0)
		c.y = main.h_at(c.x, c.z)
		if main.place_structure("stone_wall", c, 0) != null or main.structures.has(c):
			var s = main.structures[c]
			s.hp = s.max_hp * 0.5
			walls.append(s)
	p.global_position = Vector3(o) + Vector3(3, main.h_at(17, 17) + 0.2, 3)
	Game.add_item("stone", 200)
	Game.add_item("stone_brick", 100)
	Game.add_item("wood", 100)
	walls[0].interact(p)
	Input.action_press("interact")
	for i in 30:
		p._repair_row(0.1)
	Input.action_release("interact")
	print("TEST repaired ", walls.filter(func(w): return w.hp >= w.max_hp).size(), " of ", walls.size())
	# Lager
	var st = get_tree().get_nodes_in_group("storages")[0]
	for x in [["wood", 30], ["stone", 90], ["wood", 20], ["iron", 12], ["stick", 100], ["plank", 7], ["axe", 1]]:
		st.inv.add(x[0], x[1])
	st.inv.slots.reverse()
	var sum0: Dictionary = st.inv.contents()
	st.inv.sort_slots()
	print("TEST sort same=", sum0 == st.inv.contents(), " order=", st.inv.slots.filter(func(e): return not e.is_empty()).map(func(e): return "%s %d" % [e.id, e.n]))
	p.hud.open_store(st)
	p.hud.store_edit.text = "st"
	p.hud.store_edit.text_changed.emit("st")
	await _shot("d26_store")
	p.hud.close_menus()
	var depot = get_tree().get_nodes_in_group("ammo_depots")[0]
	depot.set_meta("want", {"hoe": 2, "iron_axe": 1, "axe": 1})
	p.hud.open_store(depot)
	p.hud.store_want = true
	p.hud._build_store()
	await _shot("d26_want")
	p.hud.close_menus()
	# Handwerker stellt her
	for x in [["wood", 60], ["stone", 60], ["iron", 30], ["pebble", 30], ["stick", 60]]:
		st.inv.add(x[0], x[1])
	for id in ["workbench", "anvil"]:
		if get_tree().get_nodes_in_group("structures").all(func(s): return s.id != id):
			var c := Vector3i(8 if id == "anvil" else 10, 0, 9)
			c.y = main.h_at(c.x, c.z)
			main.place_structure(id, c, 0)
	var w = main.spawn_worker("Smith", {"speed": 9, "craft": 9}, true)
	w.set_job("craft", true)
	# Bauer
	var fc := Vector3i(22, 0, -24)
	fc.y = main.anchor_height("farmhouse", fc)
	main.place_structure("farmhouse", fc, 0)
	get_tree().get_nodes_in_group("food_storages")[0].inv.add("seed_wheat", 40)
	var f = main.spawn_worker("Farmer", {"speed": 9, "farm": 9}, true)
	f.gear.tool = "hoe"
	f.set_job("farm", true)
	var last := ""
	for i in 180:
		await get_tree().create_timer(0.5).timeout
		var a := "%s | stuck=%.1f err=%s seeds=%s plots=%d empty=%d full=%s" % [f.activity(), f.stuck_t, str(f.errand.get("kind", "")), f._best_seed(), main.farmland.size(), main.empty_plots().size(), main.farm_full()]
		if a.get_slice("stuck", 0) != last:
			last = a.get_slice("stuck", 0)
			print("TEST %5.1f %s" % [i * 0.5, a])
		if i % 20 == 0:
			print("TEST      craft: ", w.activity(), " depot=", depot.inv.contents())
	print("TEST depot ", depot.inv.contents(), " fields=", main.farmland.size())
	var d: Dictionary = main.save_data()
	print("TEST saved want=", d.structures.filter(func(e): return e.has("want")).map(func(e): return e.want))
	print("TEST DONE")
	get_tree().quit()
