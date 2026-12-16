extends Node
## Lagergrundrisse von oben, Karte (Texte nur beim Hovern), Inventar.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	var hud = main.player.hud
	print("TEST shapes=", main.camps.map(func(c): return c.get("shape", -1)))
	hud.toggle_inventory()
	await get_tree().create_timer(0.4).timeout
	print("TEST inv=", hud.inv_panel.get_global_rect(), " scale=", hud.inv_panel.scale, " vp=", get_viewport().get_visible_rect().size)
	_shot("inv")
	hud.toggle_inventory()
	for c in main.fog.size() / 2:
		main.fog[c * 2 + 1] = 0
	hud.fog_tex = null
	hud.toggle_map()
	await get_tree().create_timer(0.4).timeout
	_shot("map")
	hud.map_mouse = hud._world_to_map(Vector2(main.camps[0].center)) if hud.has_method("_world_to_map") else Vector2.ZERO
	hud.map_view.queue_redraw()
	await get_tree().create_timer(0.3).timeout
	_shot("map_hover")
	hud.toggle_map()
	var cam: Camera3D = get_viewport().get_camera_3d()
	main.player.set_physics_process(false)
	for i in mini(4, main.camps.size()):
		var cc: Vector2 = Vector2(main.camps[i].center)
		cam.global_position = Vector3(cc.x + 0.5, main.camps[i].h + 28.0, cc.y + 6.0)
		cam.look_at(Vector3(cc.x + 0.5, main.camps[i].h, cc.y + 0.5))
		await get_tree().create_timer(1.2).timeout
		_shot("camp%d" % i)
	print("TEST DONE")
	get_tree().quit()
