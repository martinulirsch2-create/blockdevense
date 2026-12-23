extends Node
## Wassermühle am Bach (dreht nur mit Strömung, mahlt), Bewässerung aus dem Graben, Spieße und brennendes Pech im Wasser. Bilder s_mill_*.jpg
var m
var cam: Camera3D


func shot(n: String, at: Vector3, off: Vector3) -> void:
	cam.global_position = at + off
	cam.global_position.y = maxf(cam.global_position.y, m.ground_y(cam.global_position.x, cam.global_position.z) + 0.6)
	cam.look_at(at)
	cam.current = true
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_mill_%s.jpg" % n)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	add_child(cam)
	await get_tree().create_timer(2.5).timeout
	m.hour = 11.0
	# Bauplatz am nächsten Bach suchen
	var best := []
	var far := 1e9
	for c in m.stream_cells:
		var d := Vector2(c).length()
		if d > far or d < 45.0:
			continue
		for rot in 4:
			var ax := Vector3(Basis(Vector3.UP, rot * PI / 2) * Vector3(3.5, 0, 0))
			var cell := Vector3i(floori(c.x + 0.5 - ax.x) - 3, 0, floori(c.y + 0.5 - ax.z) - 3)
			cell.y = m.anchor_height("watermill", cell)
			if m.can_place("watermill", cell, Vector3(0, 500, 0), false, rot):
				far = d
				best = [cell, rot]
	print("TEST Bauplatz ", best)
	if best.is_empty():
		get_tree().quit()
		return
	var cell: Vector3i = best[0]
	var at: Vector3 = m.mill_at(cell, best[1]).origin
	m.player.global_position = at + Vector3(0, 3, 9)
	print("TEST falsch herum ", m.can_place("watermill", cell, Vector3(0, 500, 0), false, best[1] + 2))
	m.place_structure("watermill", cell, best[1])
	var s = m.structures[cell]
	var wk = s.get_node("Works")
	s.set_meta("work", s.get_meta("work", {}).merged({"in": {"wheat": 5}}))
	print("TEST Rad bei x ", wk.wheel.position.x, " Wasser ", Vector2(m.water_level((s.global_transform * Vector3(wk.wheel.position.x, 0, 0)).x, (s.global_transform * Vector3(wk.wheel.position.x, 0, 0)).z), s.global_position.y))
	await get_tree().create_timer(6.0).timeout
	var r0: float = wk.wheel.rotation.x
	await get_tree().create_timer(1.0).timeout
	print("TEST Strömung ", wk.work().get("flow"), " Drehung/s ", wk.wheel.rotation.x - r0, " läuft Wasser ", m.live_water.running)
	var b: Basis = s.global_transform.basis
	await shot("rad", s.global_position + Vector3.UP * 1.5, b * Vector3(8, 2.5, 5))
	await shot("vorn", s.global_position + Vector3.UP * 2, b * Vector3(4, 3, 12))
	await get_tree().create_timer(8.0).timeout
	print("TEST Arbeit ", wk.work(), " ", wk.prompt().replace("\n", " | "))
	var fl: float = wk.work().get("flow", 0.0)
	print("TEST Mehl ", wk._stock("flour"))
	# Feld am Wasser und weit weg
	var wp: Vector3 = s.global_transform * Vector3(wk.wheel.position.x, 0, 0)
	var crops := []
	var dry := Vector3(at.x, 0, at.z) - b.x * 9.0
	for p in [Vector3(wp.x, 0, wp.z) - b.x * 1.6 + b.z * 4.0, dry]:
		var c = Area3D.new() if false else StaticBody3D.new()
		c.set_script(load("res://scripts/crop.gd"))
		c.item = "wheat"
		c.planted = true
		m.add_child(c)
		c.global_position = Vector3(p.x, m.ground_y(p.x, p.z), p.z)
		crops.append(c)
	await get_tree().create_timer(4.5).timeout
	print("TEST bewässert ", crops[0].ditch, " (Soll true) trocken ", crops[1].ditch, " (Soll false)")
	# Spieße und Pech im Wasser
	var wc := Vector2i(-99999, 0)
	for c in m.stream_cells:
		if Vector2(c.x - wp.x, c.y - wp.z).length() > 6.0 and Vector2(c.x - wp.x, c.y - wp.z).length() < 16.0 and m.water_level(c.x + 0.5, c.y + 0.5) > -INF:
			wc = c
			break
	var sc := Vector3i(wc.x, m.h_at(wc.x, wc.y), wc.y)
	print("TEST Spieß im Wasser erlaubt ", m.can_place("spikes", sc, Vector3(0, 500, 0)))
	m.place_structure("spikes", sc, 0)
	var sp = m.structures[sc]
	print("TEST Wassertiefe ", m.water_level(wc.x + 0.5, wc.y + 0.5) - sp.global_position.y)
	var pp := Vector3(wc.x + 1.5, m.water_level(wc.x + 0.5, wc.y + 0.5), wc.y + 0.5)
	if m.water_level(pp.x, pp.z) == -INF:
		pp.x -= 1.0
	print("TEST Pech ", m.film.pour(pp), " Felder ", m.film.cells.size())
	await shot("pech", pp, Vector3(4, 3.5, 4))
	print("TEST gespeichert ", m.film.save().size())
	print("TEST Feuer ", m.film.light(pp))
	await get_tree().create_timer(2.5).timeout
	print("TEST brennt ", m.film.cells.keys().filter(func(c): return m.film.burning(c)).size(), " von ", m.film.cells.size())
	var orc = m._spawn_enemy("orc", pp + Vector3.UP * 0.3)
	var hp0: float = orc.hp
	await get_tree().create_timer(0.7).timeout
	print("TEST Ork im Feuer verliert ", hp0 - orc.hp)
	await shot("feuer", pp, Vector3(4, 3.5, 4))
	# Wasser aufwecken: jetzt zählt die gerechnete Strömung, und das Rad steht, wenn der Bach versiegt
	m.live_water.wake(wc)
	for i in 40:
		await get_tree().create_timer(0.5).timeout
		if m.live_water.running:
			break
	await get_tree().create_timer(3.0).timeout
	print("TEST lebendig ", m.live_water.running, " Strömung ", wk.work().get("flow"), " Tiefe am Rad ", m.live_water.depth(Vector2i(floori(wp.x), floori(wp.z))))
	get_tree().quit()
