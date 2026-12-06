extends Node
## Luftbilder vom Gelände.


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var dir := OS.get_environment("SHOT_DIR")
	var p = main.player
	p.set_physics_process(false)
	var views := [[Vector3(0, 90, 120), Vector3(0, 0, 0)], [Vector3(-140, 110, -140), Vector3(0, 0, 0)], [Vector3(10, 14, 22), Vector3(0, 4, 0)]]
	for i in views.size():
		p.cam.global_position = views[i][0]
		p.cam.look_at(views[i][1])
		p.cam.far = 900.0
		await get_tree().create_timer(0.8).timeout
		if dir != "":
			get_viewport().get_texture().get_image().save_png(dir + "/terrain_%d.png" % i)
	var hmin := 99
	var hmax := -99
	for z in range(-200, 200, 4):
		for x in range(-200, 200, 4):
			var h: int = main.h_at(x, z)
			hmin = mini(hmin, h)
			hmax = maxi(hmax, h)
	print("TEST heights ", hmin, "..", hmax, " lakes ", main.lakes.map(func(l): return int(l.r)))
	print("TEST DONE")
	get_tree().quit()
