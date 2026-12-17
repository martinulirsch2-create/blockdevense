extends Node
## Sonnenauf- und -untergang: Fotos Richtung Sonne zu mehreren Uhrzeiten.
func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var S := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	var p = main.player
	p.global_position += Vector3(0, 0.0, 0)
	for h in [12.0, 17.5, 18.8, 19.4, 20.0, 20.6, 6.3]:
		main.hour = h
		main._update_daylight()
		var to_sun: Vector3 = main.sun.global_transform.basis.z
		var d := Vector3(to_sun.x, 0, to_sun.z).normalized()
		p.look_at(p.global_position + d, Vector3.UP)
		p.cam.rotation.x = 0.12
		await get_tree().create_timer(0.6).timeout
		main.hour = h
		print("TEST h=", h, " sun_e=", snappedf(main.sun.light_energy, 0.01), " rays=", snappedf(main.sun.light_volumetric_fog_energy, 0.01), " fps=", Engine.get_frames_per_second())
		get_viewport().get_texture().get_image().save_png(S + "/sun_%s.png" % str(h))
	print("TEST DONE")
	get_tree().quit()
