extends Node
## Großer Fluss: Lauf, Brücken, Straßen und Karawanen (keine im Meer), dazu Bilder s_fl_*.jpg und die Karte. BD_KURZ=1: nur Zahlen und Karte.
var m: Node3D


func _snap(f: String) -> void:
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_fl_%s.jpg" % f, 0.92)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.hour = float(OS.get_environment("BD_HOUR")) if OS.has_environment("BD_HOUR") else 11.0
	var sd := OS.get_environment("BD_SEED")
	if not m.river:
		print("TEST kein Fluss")
	else:
		# Lauf: durchgehend tief, Nordufer Wiese, Südufer Wüste, nichts Gebautes im Wasser
		var shallow := 0
		var wrong := 0
		for x in range(-270, 270, 3):
			var i: int = x + m.HALF
			var z: float = m.river_z[i]
			if m.h_at(x, floori(z)) > -2:
				shallow += 1
			var off: float = (m.river_hw[i] + 14.0) / m.river_cos[i]
			wrong += int(m.biome(x, z - off) != m.BIOME_MEADOW) + int(m.biome(x, z + off) != m.BIOME_DESERT)
		print("TEST lauf z %.0f..%.0f flach=%d ufer_falsch=%d/360 %s" % [Array(m.river_z).min(), Array(m.river_z).max(), shallow, wrong, "OK" if shallow == 0 else "FEHLER"])
		for s in m.River._sites(m):
			var o: float = m.river_out(s[0].x, s[0].y) - s[1]
			if o < 12.0:
				print("TEST eng: ", s, " luft ", snappedf(o, 0.1), " FEHLER" if o < 0.0 else "")
		for l in m.landmarks + m.lakes:
			if m.river_out(l.center.x, l.center.y) < l.get("r", 6.0):
				print("TEST FEHLER im Fluss: ", l)
		print("TEST grosse bruecken ", m.road_bridges.filter(func(b): return b.has("w")).size())
	# Straßen: nirgends im tiefen Wasser außer auf einer Brücke, Enden am Strand
	for rt in m.caravan_routes:
		var wet := 0
		for pl in [rt.p1, rt.p2]:
			for q in pl:
				if m.water_level(q.x, q.y) > m.ground_y(q.x, q.y) + 0.3 and m.bridge_y(q.x, q.y) == -INF:
					wet += 1
		var e := [rt.p1[0], rt.p2[-1]]
		print("TEST strasse biom %d nass=%d enden %s hoehe %.1f %.1f %s" % [rt.biome, wet, e, m.ground_y(e[0].x, e[0].y), m.ground_y(e[1].x, e[1].y), "OK" if wet == 0 else "FEHLER"])
	for pl in m.link_roads:
		print("TEST querstrasse ", pl.size(), " ", pl[0].round(), " -> ", pl[-1].round())
	# Karawane: jeden Plan der nächsten Tage abfahren
	var bad := 0
	var days := 0
	for d in range(2, 60):
		var p: Dictionary = m.caravan_plan(d)
		if p.is_empty():
			continue
		days += 1
		for pl in [p.p1, p.p2]:
			for k in pl.size() - 1:
				for f in 4:
					var q: Vector2 = pl[k].lerp(pl[k + 1], f / 4.0)
					if m.coast_d(q.x, q.y) > m.HALF - 19.0 and m.bridge_y(q.x, q.y) == -INF:
						bad += 1
	print("TEST karawanen %d im_wasser=%d %s" % [days, bad, "OK" if bad == 0 else "FEHLER"])
	m.player.hud._map_image(m).save_png(OS.get_environment("SHOT_DIR") + "/s_fl_map%s.png" % sd)
	if OS.has_environment("BD_KURZ"):
		get_tree().quit()
		return
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hud.visible = false
	m.player.cam.visible = false
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	var big: Array = m.road_bridges.filter(func(b): return b.has("w"))
	for i in mini(2, big.size()):
		var br: Dictionary = big[i]
		var c: Vector2 = (br.a + br.b) * 0.5
		var n: Vector2 = (br.b - br.a).normalized()
		var s := n.orthogonal()
		m.player.global_position = Vector3(br.a.x, m.ground_y(br.a.x, br.a.y) + 1, br.a.y)
		var at := br.a as Vector2 - n * 14.0 + s * 2.0
		cam.global_position = Vector3(at.x, m.ground_y(at.x, at.y) + 1.8, at.y)
		cam.look_at(Vector3(c.x, 3.5, c.y))
		if i == 0:
			await get_tree().create_timer(10.0).timeout
		await _snap("%d_kopf" % i)
		at = br.a + n * 3.0 + s * 19.0
		cam.global_position = Vector3(at.x, 2.6, at.y)
		cam.look_at(Vector3(c.x, 2.2, c.y))
		await _snap("%d_seite" % i)
		cam.global_position = Vector3(c.x, m.bridge_y(c.x, c.y) + 1.75, c.y)
		cam.look_at(cam.global_position + Vector3(s.x, -0.15, s.y))
		await _snap("%d_deck" % i)
		at = c - n * 60.0 + s * 55.0
		cam.global_position = Vector3(at.x, 42, at.y)
		cam.look_at(Vector3(c.x, 0, c.y))
		await _snap("%d_luft" % i)
		print("TEST fps ", Engine.get_frames_per_second())
	var x: float = 262.0
	cam.global_position = Vector3(x - 40, 26, m.river_z[int(x) - 40 + m.HALF] - 45)
	m.player.global_position = cam.global_position
	cam.look_at(Vector3(x + 35, 0, m.river_z[int(x) + m.HALF]))
	await _snap("muendung")
	var rt: Dictionary = m.caravan_routes[1]
	var e: Vector2 = rt.p1[0]
	cam.global_position = Vector3(e.x + 26, m.ground_y(e.x + 26, e.y - 6) + 5, e.y - 6)
	m.player.global_position = cam.global_position
	cam.look_at(Vector3(e.x, 1, e.y))
	await _snap("strassenende")
	get_tree().quit()
