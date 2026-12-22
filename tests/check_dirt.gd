extends Node
## Graben und Erde legen: trifft es das angeschaute Feld, wie sieht die Kante aus? (SHOT_DIR)
var main


func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - 20, t.global_position.z).length() < 18.0:
				t.queue_free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	Game.add_item("shovel", 1)
	Game.add_item("dirt", 200)
	Game.hotbar[0] = "shovel"
	Game.hotbar[1] = "dirt"
	p.global_position = Vector3(20.5, main.ground_y(20.5, 4.5) + 0.1, 4.5)
	# Zielprobe: viele Blickrichtungen, geändertes Feld gegen angeschautes Feld
	var bad := 0
	var n := 0
	var log := []
	for what in ["dig", "raise"]:
		Game.selected = 0 if what == "dig" else 1
		for k in 24:
			p.rotation.y = -0.6 + 0.05 * k
			p.cam.rotation.x = [-0.5, -0.75, -1.0][k % 3]
			await get_tree().physics_frame
			await get_tree().physics_frame
			p.ray.force_raycast_update()
			var before: PackedInt32Array = _snap()
			var hit: Vector3 = p.ray.get_collision_point()
			var nr: Vector3 = p.ray.get_collision_normal()
			p.stamina = 100.0
			if what == "dig":
				p._dig_now(p._soil_point(true))
			else:
				p._try_raise()
			var ch := _diff(before)
			if ch.is_empty():
				continue
			n += 1
			var c := Vector2(ch[0]) + Vector2(0.5, 0.5)
			var off := Vector2(hit.x, hit.z) - c
			if maxf(absf(off.x), absf(off.y)) > 0.62:
				bad += 1
				log.append([what, off.snappedf(0.1), nr.snappedf(0.1)])
	print("TEST zielen: ", n, " Eingriffe, daneben=", bad, " ", log)
	Game.selected = 1
	p._mark_soil()
	await _pic("dirt_after", Vector3(20.5, 0, 9.5), Vector3(20.5, 0, 2.5), 3.5)
	# Einzelne Grube, Graben, Hügel, Wall
	for z in range(-12, 0):
		main._dig_apply(14, z, main.h_at(14, z) - 2)
		main._dig_apply(15, z, main.h_at(15, z) - 2)
	main._dig_apply(18, -4, main.h_at(18, -4) - 1)
	main._dig_apply(20, -4, main.h_at(20, -4) + 1)
	main._dig_apply(23, -4, main.h_at(23, -4) + 1)
	main._dig_apply(23, -5, main.h_at(23, -5) + 2)
	for z in range(-12, 0):
		main._dig_apply(26, z, main.h_at(26, z) + 2)
	await _s(0.5)
	await _pic("dirt_shapes", Vector3(20.5, 0, 3.5), Vector3(20.5, 0, -6), 5.0)
	await _pic("dirt_near", Vector3(17.5, 0, 0.5), Vector3(15.5, 0, -6), 2.6)
	print("TEST DONE")
	get_tree().quit()


func _snap() -> PackedInt32Array:
	return main.heights.duplicate()


func _diff(b: PackedInt32Array) -> Array:
	var out := []
	for z in range(-6, 12):
		for x in range(10, 32):
			if b[(x + main.HALF) + (z + main.HALF) * main.SIZE] != main.h_at(x, z):
				out.append(Vector2i(x, z))
	return out


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _pic(n: String, from: Vector3, to: Vector3, up: float) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	var g: float = main.ground_y(20.5, 4.5)
	cam.look_at_from_position(from + Vector3.UP * (g + up), to + Vector3.UP * g)
	cam.make_current()
	for i in 4:
		await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(1280, 720)
	im.save_png(OS.get_environment("SHOT_DIR") + "/" + n + OS.get_environment("BD_N") + ".png")
	cam.queue_free()
