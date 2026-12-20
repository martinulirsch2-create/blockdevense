extends Node
## Viehstall am Bauernhof: kaufen, füttern, Eier und Wolle, Nachwuchs, Bauer versorgt (SHOT_DIR).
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
	p.set_physics_process(false)
	for id in ["storage", "food_storage"]:
		main.place_structure(id, main.plot_cell(id), 0)
	var c := Vector3i(14, 0, 14)
	c.y = main.h_at(c.x, c.z)
	print("TEST farm ", main.place_structure("farmhouse", c, 0))
	await get_tree().process_frame
	var farm = get_tree().get_nodes_in_group("farmhouses")[0]
	var st = farm.get_node("Stock")
	get_tree().get_nodes_in_group("food_storages")[0].inv.add("wheat", 20)
	p.global_position = farm.global_position + Vector3(0, 0.3, 6)
	Game.money = 500
	p.hud.open_building(farm)
	for k in ["sheep", "sheep", "chicken", "chicken", "chicken", "chicken"]:
		st.change(k, 1)
	print("TEST full sheep=", st.change("sheep", 1), " 4th=", st.change("sheep", 1), " prompt ", farm.get_prompt())
	var w = main.spawn_worker("Farmer", {"speed": 8, "farm": 9}, true)
	w.set_job("farm", true)
	w.gear.tool = "hoe"
	Engine.time_scale = 4.0
	var h0: Dictionary = st.herd().duplicate()
	h0.egg = 5
	h0.wool = 2
	st.store(h0)
	for i in 12:
		await get_tree().create_timer(5.0).timeout
		if i % 2 == 1:
			main.hour = minf(main.hour + 1.0, 19.0)
		print("TEST ", i, " ", w.activity(), " feed=%.1f" % st.feed(), " herd=", st.herd(), " store=", get_tree().get_nodes_in_group("food_storages")[0].inv.contents(), get_tree().get_nodes_in_group("storages")[0].inv.contents())
	Engine.time_scale = 1.0
	main.hour = 12.0
	await _shot("ls_window")
	p.hud.close_menus()
	var h: Dictionary = st.herd().duplicate()
	h.b_chicken = 0.999
	st.store(h)
	main.hour = 13.0
	await get_tree().create_timer(1.5).timeout
	print("TEST chickens after brood ", st.count("chicken"))
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.visible = false
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = farm.global_position + Vector3(4.5, 3.0, 5.0)
	cam.look_at(farm.global_position + Vector3(0.9, 0.4, 1.0))
	cam.make_current()
	await _shot("ls_yard")
	cam.global_position = farm.global_position + Vector3(0.5, 8.0, 3.0)
	cam.look_at(farm.global_position + Vector3(0.5, 0.0, 0.8))
	await _shot("ls_top")
	var d: Dictionary = bytes_to_var(var_to_bytes(main.save_data()))
	print("TEST saved ", d.structures.filter(func(e): return e.has("herd")).map(func(e): return e.herd))
	print("TEST DONE")
	get_tree().quit()
