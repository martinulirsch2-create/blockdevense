extends Node
## Karte: Bäche als Linien, See ohne Symbol, Name beim Darüberfahren (ganze Welt aufgedeckt).
func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var S := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	var hud = main.player.hud
	for i in range(1, main.fog.size(), 2):   # alles aufgedeckt
		main.fog[i] = 0
	main.fog_ver += 1
	hud.toggle_map()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(S + "/map_full.png")
	var l: Dictionary = main.lakes[0]
	var best := 1e9
	for cand in main.lakes:   # See mit Bach daneben
		for sc in main.stream_cells:
			var d := Vector2(sc).distance_to(Vector2(cand.center))
			if d < best:
				best = d
				l = cand
	hud.map_zoom = 4.0
	hud.map_center = Vector2(l.center)
	hud.map_mouse = hud._world_to_map(Vector2(l.center) + Vector2(l.r * 0.5, 0))
	hud.map_view.queue_redraw()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(S + "/map_zoom.png")
	print("TEST DONE lake=", l.name)
	get_tree().quit()
