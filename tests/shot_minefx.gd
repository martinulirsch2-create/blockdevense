extends Node
## Abbau-Effekte je Material nebeneinander in der Luft: Holz, Stein (Eisen), Eisenerz, Erde.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 11.0
	main.player.set_physics_process(false)
	main.player.hud.visible = false
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var fx := preload("res://scripts/fx.gd")
	var base: Vector3 = main.player.global_position + Vector3(0, 6.0, 0)
	cam.global_position = base + Vector3(0, 0.2, 2.2)
	cam.look_at(base)
	fx.mine_hit(main, base + Vector3(0, 30, 0), "iron")   # Shader vorwärmen
	fx.burst(main, base + Vector3(0, 30, 0), Color(0.45, 0.03, 0.02))
	await get_tree().create_timer(2.0).timeout
	var mats := ["wood", "stone", "iron", "dirt"]
	for i in mats.size():
		fx.mine_hit(main, base + Vector3((i - 1.5) * 1.1, 0, 0), mats[i], true, mats[i] == "stone")
	fx.burst(main, base + Vector3(0, -0.9, 0), Color(0.45, 0.03, 0.02), 16, 3.5)
	var t0 := Time.get_ticks_msec()
	for k in 40:
		await RenderingServer.frame_post_draw
		if k in [3, 8, 15, 35]:
			print("TEST bild ", k, " ", Time.get_ticks_msec() - t0, " ms")
			get_viewport().get_texture().get_image().save_jpg(dir + "/s_mine_%d.jpg" % k)
	print("TEST DONE")
	get_tree().quit()
