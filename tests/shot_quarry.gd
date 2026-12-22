extends Node
## Steinbruch: von oben, vom Rand und unten in der Grube (Steine, Übergang zum Boden).
func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var S := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.hour = 11.0
	print("TEST quarries=", main.quarries)
	if main.quarries.is_empty():
		print("TEST DONE")
		get_tree().quit()
		return
	main.player.hud.visible = false
	var q: Dictionary = main.quarries[0]
	var c := Vector3(q.center.x, q.h, q.center.y)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.global_position = c + Vector3(-28, 22, -28)
	cam.look_at(c, Vector3.UP)
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(S + "/quarry_top.png")
	cam.global_position = c + Vector3(-19, 2.0, 0)
	cam.look_at(c + Vector3(0, -1.5, 0), Vector3.UP)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(S + "/quarry_rim.png")
	cam.global_position = c + Vector3(0, 30, 0.1)
	cam.look_at(c, Vector3.UP)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(S + "/quarry_edge.png")
	# frühere Löcher aus der Nähe (Modellmaß, Blender x/y): [Ziel, Kamera, Höhe]
	var body: Node3D = main.get_node("Quarry1")
	var views := {"stair_low": [Vector2(0.47, -0.36), Vector2(0.15, -0.15), 0.06], "stair_up": [Vector2(0.48, 0.17), Vector2(0.6, -0.12), 0.16],
		"rim_s": [Vector2(-0.13, -0.75), Vector2(-0.1, -0.45), 0.22], "rim_e": [Vector2(0.85, 0.06), Vector2(0.6, 0.0), 0.25],
		"corner": [Vector2(0.75, -0.75), Vector2(0.45, -0.6), 0.3], "corner2": [Vector2(-0.95, 0.5), Vector2(-1.25, 0.35), 0.13]}
	for k in views:
		var vw: Array = views[k]
		cam.global_position = body.to_global(Vector3(vw[1].x, vw[2], -vw[1].y) * main.QUARRY_S)
		cam.look_at(body.to_global(Vector3(vw[0].x, 0.0, -vw[0].y) * main.QUARRY_S), Vector3.UP)
		await get_tree().create_timer(1.0).timeout
		var im := get_viewport().get_texture().get_image()
		im.resize(960, 540)
		im.save_png(S + "/q_" + k + ".png")
	cam.current = false
	var p = main.player
	p.global_position = c + Vector3(3.5, 0.5, 0)   # fällt in die Grube
	await get_tree().create_timer(3.0).timeout
	p.look_at(c + Vector3(0, p.global_position.y - c.y, 0), Vector3.UP)
	p.cam.rotation.x = -0.3
	await get_tree().create_timer(1.0).timeout
	print("TEST player y=", snappedf(p.global_position.y, 0.1), " rim=", q.h, " floor~", snappedf(q.h - (main.QUARRY_RIM - main.QUARRY_PIT) * main.QUARRY_S, 0.1))
	get_viewport().get_texture().get_image().save_png(S + "/quarry_pit.png")
	print("TEST DONE")
	get_tree().quit()
