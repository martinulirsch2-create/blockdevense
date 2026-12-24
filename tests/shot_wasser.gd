extends Node
## Rundgang an allen Gewässern (Bilder s_wa_*.jpg) und Prüfung: Eintauchen, Auftrieb, Strömung, treibende Beute.
var m: Node3D
var cam: Camera3D


func pic(n: String) -> void:
	await get_tree().create_timer(0.1).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_wa_%s.jpg" % n, 0.9)


func ok(b: bool, t: String) -> void:
	print("TEST ", "ok   " if b else "FEHLT ", t)


func look(from: Vector3, to: Vector3) -> void:
	from.y = maxf(from.y, m.ground_y(from.x, from.z) + 0.6)
	cam.look_at_from_position(from, to)
	m.player.global_position = from + Vector3.UP * 30.0
	await get_tree().create_timer(1.6).timeout


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	var hour := float(OS.get_environment("BD_HOUR")) if OS.has_environment("BD_HOUR") else 10.5
	m.hour = hour
	if OS.has_environment("BD_Q"):   # Grafikstufe 0..2, nur für diesen Lauf
		Game.settings.quality = int(OS.get_environment("BD_Q"))
		m.water_mat.set_shader_parameter("mirror", 1.0 if Game.gfx_quality() == 2 else 0.0)
	var p = m.player
	p.hp = 1e6
	cam = Camera3D.new()
	cam.fov = 65
	cam.far = 900
	m.add_child(cam)
	p.set_physics_process(false)
	p.hud.visible = false
	cam.current = true
	# See
	var l: Dictionary = {}
	for q in m.lakes:
		if not q.get("frozen", false) and (l.is_empty() or q.r > l.r):
			l = q
	var c := Vector3(l.center.x, l.h - 0.4, l.center.y)
	var side := Vector3(1, 0, 0.3).normalized()
	print("TEST See ", c, " r ", l.r, " Seen ", m.lakes.size(), " Bachfelder ", m.stream_cells.size())
	await look(c + side * (l.r + 5.0) + Vector3.UP * 2.0, c)
	await pic("see")
	await look(c + side * (l.r + 1.5) + Vector3.UP * 1.6, c + side * (l.r - 4.0))
	await pic("ufer")
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await get_tree().create_timer(0.5).timeout
	var ms := 0.0
	for i in 60:
		await get_tree().process_frame
		ms += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	print("TEST Grafikkarte am Ufer %.2f ms" % (ms / 60.0))
	# Bach: eine Mitte mit viel Bach ringsum
	var best := Vector2i.ZERO
	var most := -1.0
	for q: Vector2i in m.stream_cells:
		if m.stream_dir.has(q) and randf() < 0.3:
			var v: float = -Vector2(q).length() * 0.02
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
				v += 1.0 if m.stream_cells.has(q + d) else 0.0
			if v > most:
				most = v
				best = q
	var dir: Vector2 = m.stream_dir[best]
	var b := Vector3(best.x + 0.5, m.stream_cells[best] - 0.4, best.y + 0.5)
	var along := Vector3(dir.x, 0, dir.y)
	await look(b - along * 6.0 + along.cross(Vector3.UP) * 3.0 + Vector3.UP * 2.6, b + along * 2.0)
	await pic("bach")
	await look(b + along.cross(Vector3.UP) * 4.0 + Vector3.UP * 2.0, b)
	await pic("bach_nah")
	# Wasserfall
	var fall := Vector2i.ZERO
	var drop_h := 0.0
	for q: Vector2i in m.stream_cells:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if m.stream_cells.has(q + d) and m.stream_cells[q] - m.stream_cells[q + d] > drop_h:
				drop_h = m.stream_cells[q] - m.stream_cells[q + d]
				fall = q + d
	if drop_h > 1.0:
		var fd: Vector2 = m.stream_dir.get(fall, Vector2(1, 0))
		var f := Vector3(fall.x + 0.5, m.stream_cells[fall], fall.y + 0.5)
		print("TEST Fall ", f, " Höhe ", drop_h)
		await look(f + Vector3(fd.x, 0, fd.y) * 7.0 + Vector3.UP * 2.5, f + Vector3.UP * 1.0)
		await pic("fall")
	# Meer: vom Lager nach Osten bis ans Wasser
	var x := 100.0
	while x < m.HALF and m.water_level(x, 40.0) != m.SEA_Y:
		x += 1.0
	var s := Vector3(x, m.SEA_Y, 40.0)
	await look(s + Vector3(-6, 2.4, 0), s + Vector3(8, 0, 5))
	await pic("strand")
	await look(s + Vector3(-1, 1.7, -8), s + Vector3(1.5, 0, 4))
	await pic("brandung")
	m.hour = 19.4
	await look(c + side * (l.r + 5.0) + Vector3.UP * 2.0, c)
	await pic("abend")
	m.hour = hour
	m.weather = "rain"
	await get_tree().create_timer(5.0).timeout
	await pic("regen")
	m.weather = "clear"
	# unter Wasser
	cam.global_position = c + Vector3.UP * -0.7
	cam.look_at(c + side * 8.0 + Vector3.DOWN * 0.9)
	await get_tree().create_timer(1.0).timeout
	await pic("unten")
	# Hineinspringen, auftauchen
	look(c + side * 5.0 + Vector3.UP * 2.0, c)
	await get_tree().create_timer(1.7).timeout
	p.global_position = c + Vector3.UP * 5.0
	p.velocity = Vector3.ZERO
	p.set_physics_process(true)
	for i in 40:
		await get_tree().physics_frame
		if p.global_position.y < c.y - 0.2:
			break
	await get_tree().create_timer(0.22).timeout
	await pic("sprung")
	await get_tree().create_timer(4.0).timeout
	ok(absf(p.global_position.y - (c.y - 1.35)) < 0.25, "schwimmt oben, Kopf %.2f über Wasser" % (p.global_position.y + 1.6 - c.y))
	Input.action_press("move_forward")
	p.cam.rotation.x = 0.0
	await get_tree().create_timer(1.2).timeout
	await pic("schwimmen")
	var v0: float = Vector2(p.velocity.x, p.velocity.z).length()
	Input.action_release("move_forward")
	await get_tree().create_timer(0.2).timeout
	var v1: float = Vector2(p.velocity.x, p.velocity.z).length()
	ok(v0 > 1.5 and v1 > 0.3 and v1 < v0, "gleitet aus: %.1f -> %.1f m/s" % [v0, v1])
	# Strömung und Beute im Bach
	p.set_physics_process(false)
	var deep: float = b.y - m.ground_y(b.x, b.z)
	print("TEST Bachtiefe ", snappedf(deep, 0.01), " Strömung ", m.water_fx.flow(b), " Sog ", m.water_fx.drag(b - Vector3.UP * deep))
	look(b + along.cross(Vector3.UP) * 4.0 + Vector3.UP * 2.0, b)
	await get_tree().create_timer(1.7).timeout
	m._spawn_drop(77, b + Vector3.UP, "wood", 3, Vector3.ZERO)
	await get_tree().create_timer(1.5).timeout
	var drops := get_tree().get_nodes_in_group("drops").filter(func(d): return d.global_position.distance_to(b) < 6.0)
	if drops.is_empty():
		ok(false, "Beute im Bach")
	else:
		var a: Vector3 = drops[0].global_position
		await pic("beute")
		await get_tree().create_timer(3.0).timeout
		var z: Vector3 = drops[0].global_position
		ok((z - a).dot(along) > 0.8, "Beute treibt %.1f m bachab, Höhe über Grund %.2f" % [(z - a).dot(along), z.y - m.ground_y(z.x, z.z)])
	print("TEST DONE")
	get_tree().quit()
