extends Node
## Eigener Schatten (echte Figur statt Kästen) beim Gehen und Ausholen, Schritt- und Abbaupartikel.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.hour = 8.5
	main._update_daylight()
	var p = main.player
	Game.add_item("axe", 1)
	Game.set_hotbar_slot(0, "axe")
	Game.select_slot(0)
	p.set_physics_process(false)
	var sd: Vector3 = main.sun.global_transform.basis.z
	p.global_position = Vector3(0.5, main.top_y(0.5, 9.5) + 0.05, 9.5)
	p.rotation.y = atan2(sd.x, sd.z)   # Rücken zur Sonne: der Schatten liegt vor einem
	p.cam.rotation.x = -0.55
	p.cam.fov = 45.0
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_stand.png")
	p.velocity = -p.global_transform.basis.z * 4.0
	var fig = p.get_node("Schatten")
	fig.speed = 4.0
	p.swing_n += 1
	await get_tree().create_timer(0.14).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_swing.png")
	print("TEST shadow anim=", fig.anim.current_animation, " item=", fig.item)
	var at: Vector3 = p.global_position - p.global_transform.basis.z * 1.6
	for k in 3:
		Fx.puff(p, at + Vector3(0, 0.05, 0), Color(0.5, 0.38, 0.25), 9, 1.3, 0.13)
	await get_tree().create_timer(0.2).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_puff.png")
	for m in ["wood", "stone", "dirt"]:
		await get_tree().create_timer(0.8).timeout
		Fx.mine_hit(p, at + Vector3(0, 0.7, 0), m, true, false)
		await get_tree().create_timer(0.14).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/body_%s.png" % m)
	Fx.burst(p, at + Vector3(0, 0.7, 0), Color(0.45, 0.03, 0.02), 16, 3.5)
	await get_tree().create_timer(0.1).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_burst.png")
	print("TEST DONE")
	get_tree().quit()
