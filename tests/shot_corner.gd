extends Node
## Weltecke und Rand von oben: steht das Gelände eckig über?
func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var S := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.hour = 12.0
	var w = main
	var H: float = w.HALF
	var cam := Camera3D.new()
	cam.far = 3000.0
	add_child(cam)
	cam.current = true
	for v in [[Vector3(H - 150, 70, H - 150), Vector3(H, 0, H), "corner"], [Vector3(0, 60, H - 120), Vector3(0, 0, H + 40), "edge"]]:
		cam.global_position = v[0]
		cam.look_at(v[1], Vector3.UP)
		main.player.global_position = Vector3(v[0].x, w.h_at(int(v[0].x), int(v[0].z)) + 2.0, v[0].z)
		await get_tree().create_timer(3.0).timeout
		get_viewport().get_texture().get_image().save_png(S + "/corner_%s.png" % v[2])
	var hud = main.player.hud
	if hud:
		hud._map_image(main).save_png(S + "/corner_map.png")
	print("TEST lakes=", main.lakes.map(func(l): return snappedf(l.r, 0.1)), " stream_cells=", main.stream_cells.size())
	print("TEST DONE hud=", hud != null)
	get_tree().quit()
