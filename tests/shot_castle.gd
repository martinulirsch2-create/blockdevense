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
	# vom Lager aus: so sieht man die Berge im Spiel
	for k in 4:
		var a := k * TAU / 4.0
		cam.global_position = Vector3(0, main.CAMP_H + 1.7, 0)
		cam.look_at(cam.global_position + Vector3(cos(a), 0.12, sin(a)))
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/camp_view_%d.png" % k)
	var tallest := 0
	for z in range(-main.HALF, main.HALF, 4):
		for x in range(-main.HALF, main.HALF, 4):
			tallest = maxi(tallest, main.h_at(x, z))
	print("TEST tallest=", tallest)
	for i in main.caves.size():
		var c: Dictionary = main.caves[i]
		var cc := Vector3(c.center.x, c.h, c.center.y)
		print("TEST castle ", i, " ", c.get("style", ""), " at ", c.center, " h=", c.h, " ring_h=", [main.h_at(c.center.x + 24, c.center.y), main.h_at(c.center.x - 24, c.center.y), main.h_at(c.center.x, c.center.y + 24), main.h_at(c.center.x, c.center.y - 24)])
		for a in 2:
			var ang := a * PI * 0.75 + 0.4
			cam.global_position = cc + Vector3(cos(ang) * (45.0 + main.castle_style(c).r * 1.6), 16.0, sin(ang) * (45.0 + main.castle_style(c).r * 1.6))
			cam.look_at(cc + Vector3.UP * 4.0)
			await get_tree().create_timer(1.0).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/castle_%d_%d.png" % [i, a])
	# Nahbild: Geschütze auf den Türmen der Königsburg
	var shown := 0
	for g in main.castle_guns:
		if is_instance_valid(g) and g.castle >= 0 and main.caves[g.castle].get("style", "") == "royal" and g.kind in ["cannon", "catapult"] and shown < 2:
			var c: Dictionary = main.caves[g.castle]
			var out: Vector3 = (g.global_position - Vector3(c.center.x, g.global_position.y, c.center.y)).normalized()
			cam.global_position = g.global_position + out * 7.0 + Vector3.UP * 3.0 + out.cross(Vector3.UP) * 3.0
			cam.look_at(g.global_position + Vector3.UP * 0.5)
			await get_tree().create_timer(1.0).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/castle_gun_%d.png" % shown)
			shown += 1
	for i in main.camps.size():
		var c: Dictionary = main.camps[i]
		var cc := Vector3(c.center.x, c.h, c.center.y)
		cam.global_position = cc + Vector3(14.0, 11.0, 14.0)
		cam.look_at(cc)
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/enemycamp_%d.png" % i)
	get_tree().quit()
