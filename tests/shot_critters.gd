extends Node
## Schmetterlinge und Vogelschwarm.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 11.0
	main.player.set_physics_process(false)
	var amb = main.get_node("AmbientFx")
	var cam := Camera3D.new()
	cam.far = 400
	main.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(6, main.CAMP_H + 1.4, 6)
	cam.look_at(Vector3(14, main.CAMP_H + 0.5, 14))
	await get_tree().create_timer(2.0).timeout
	print("TEST butterflies=", amb.butterflies.size())
	# Schmetterlinge vor die Kamera holen und anhalten
	await get_tree().create_timer(0.3).timeout
	amb.set_process(false)
	var c0 := cam.global_position + Vector3(0.6, -0.15, 0.6)
	for k in 3:
		var b = amb.butterflies[k]
		b.n.global_position = c0 + Vector3(k * 0.35, k * 0.12, -k * 0.3)
		b.l.rotation.z = -0.5 * k
		b.r.rotation.z = 0.5 * k
	cam.look_at(c0 + Vector3(0.3, 0, -0.2))
	await get_tree().create_timer(0.1).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/critter_butterfly.png")
	amb.set_process(true)
	amb._spawn_flock(cam.global_position)
	var f = amb.birds[-1].n
	f.global_position = cam.global_position + Vector3(10, 14, 25)
	await get_tree().create_timer(0.3).timeout
	cam.look_at(f.global_position)
	await get_tree().create_timer(0.05).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/critter_birds.png")
	print("TEST birds=", amb.birds.size())
	print("TEST DONE")
	get_tree().quit()
