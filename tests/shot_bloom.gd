extends Node
## Blumenwiese: nächste Stelle mit voller Blüte suchen und fotografieren.
func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var S := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.hour = 10.0
	var best := Vector2.INF
	for r in range(20, 300, 6):
		for k in 24:
			var a := k * TAU / 24.0
			var q := Vector2(cos(a), sin(a)) * r
			if main.bloom_at(q.x, q.y) > 0.95 and main.biome(q.x, q.y) == main.BIOME_MEADOW and main.veg_noise.get_noise_2d(q.x, q.y) < main.MEADOW:
				best = q
				break
		if best != Vector2.INF:
			break
	print("TEST bloom spot ", best)
	var p = main.player
	p.global_position = Vector3(best.x, main.h_at(int(best.x), int(best.y)) + 1.5, best.y)
	p.cam.rotation.x = -0.35
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(S + "/bloom.png")
	p.cam.rotation.x = -1.0
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(S + "/bloom_down.png")
	print("TEST DONE")
	get_tree().quit()
