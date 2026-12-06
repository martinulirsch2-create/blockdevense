extends Node
## Burgen auf ihren Bergen von außen fotografieren (zwei Blickwinkel je Burg). BD_SEED = feste Welt.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 12.0
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.far = 900
	main.add_child(cam)
	cam.current = true
	for i in main.caves.size():
		var c: Dictionary = main.caves[i]
		var cc := Vector3(c.center.x, c.h, c.center.y)
		print("TEST castle ", i, " h=", c.h, " ring_h=", [main.h_at(c.center.x + 24, c.center.y), main.h_at(c.center.x - 24, c.center.y), main.h_at(c.center.x, c.center.y + 24), main.h_at(c.center.x, c.center.y - 24)])
		for a in 2:
			var ang := a * PI * 0.75 + 0.4
			cam.global_position = cc + Vector3(cos(ang) * 75.0, 28.0, sin(ang) * 75.0)
			cam.look_at(cc + Vector3.UP * 4.0)
			await get_tree().create_timer(1.0).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/castle_%d_%d.png" % [i, a])
	get_tree().quit()
