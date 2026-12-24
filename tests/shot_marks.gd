extends Node
## Steinkreis (Tag/Nacht), Wüstengrab, Eiskristalle, Lagerschädel: s_mk_<n>.jpg
var m
var cam: Camera3D
var n := 0


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	m.hour = 10.0
	var had := {}
	for lm in m.landmarks if OS.get_environment("BD_PART") != "1" else []:   # 1 = nur Lager und Schnee
		if lm.kind in ["circle", "tomb"] and not had.has(lm.kind):
			had[lm.kind] = true
			var c := Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
			if lm.kind == "circle":
				await _look(c + Vector3(7.5, 2.4, 5.5), c + Vector3(0, 1.0, 0))
				m.hour = 23.0
				await get_tree().create_timer(3.0).timeout
				await _look(c + Vector3(3.2, 2.0, 2.2), c + Vector3(-1.5, 1.2, -1.0))
				m.hour = 10.0
			else:
				await _look(c + Vector3(9, 3.0, 11), c + Vector3(0, 2.0, 0))
	var at: Vector2 = m.camps[0].center
	var h: float = m.camps[0].h
	var p := at - at.normalized() * 9.0
	await _look(Vector3(p.x, h + 1.7, p.y), Vector3(at.x, h + 1.8, at.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for t in 4000:
		var s := Vector2i(rng.randi_range(-330, 330), rng.randi_range(-330, 330))
		if m.biome(s.x, s.y) == 1 and m.h_at(s.x, s.y) > 2:
			await _look(Vector3(s.x, m.ground_y(s.x, s.y) + 1.7, s.y), Vector3(s.x + 8, m.ground_y(s.x + 8, s.y) + 1.5, s.y + 3))
			await _look(Vector3(s.x + 24, m.ground_y(s.x + 24, s.y + 9) + 1.7, s.y + 9), Vector3(s.x + 14, m.ground_y(s.x + 14, s.y + 5) + 2.0, s.y + 5))
			break
	print("TEST DONE")
	get_tree().quit()


func _look(from: Vector3, to: Vector3) -> void:
	from.y = maxf(from.y, m.ground_y(from.x, from.z) + 1.2)
	cam.look_at_from_position(from, to)
	m.player.global_position = from
	await get_tree().create_timer(1.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_mk_%d.jpg" % n, 0.92)
	n += 1
