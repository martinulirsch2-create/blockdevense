extends Node
## Rand des Steinbruchs rundherum aus der Grube heraus (Löcher, Spalten): SHOT_DIR/rim_*.png
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.hour = 11.0
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var q: Dictionary = main.quarries[0]
	var body: Node3D = main.get_node("Quarry1")
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	main.player.global_position = Vector3(q.center.x, q.h, q.center.y)
	for i in 12:
		var a := i * TAU / 12.0
		var d := Vector3(cos(a), 0, sin(a))
		cam.global_position = body.to_global(d * 9.0 + Vector3(0, 2.6, 0))
		cam.look_at(body.to_global(d * 14.5 + Vector3(0, -0.3, 0)))
		await get_tree().create_timer(1.2 if i == 0 else 0.35).timeout
		var im := get_viewport().get_texture().get_image()
		im.resize(640, 360)
		im.save_png(OS.get_environment("SHOT_DIR") + "/rim_%02d.png" % i)
	for i in 2:   # Enden der Einfahrt aus der Nähe
		var m := Vector3([-7.6, 7.2][i], 0.0, 12.5)
		cam.global_position = body.to_global(m + Vector3([4.0, -4.0][i], 2.0, -3.0))
		cam.look_at(body.to_global(m))
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/rimend%d.png" % i)
	print("TEST DONE")
	get_tree().quit()
