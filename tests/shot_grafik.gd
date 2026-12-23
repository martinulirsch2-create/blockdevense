extends Node
## Grafik-Fotostrecke: feste Orte zu mehreren Uhrzeiten und Wetterlagen auf einem Bogen.
## BD_VIEWS="wiese:12,wald:7:rain,..." BD_OUT=name -> SHOT_DIR/name.png, dazu die Grafikzeit je Bild.
const W := 800
const H := 450
var main: Node3D


func _ready() -> void:
	get_tree().create_timer(270.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var q := OS.get_environment("BD_Q")
	if q != "":
		var l: Array = preload("res://scripts/options.gd").LEVELS[int(q)]
		Game.settings.quality = float(q)
		Game.settings.view = l[1]
		Game.settings.res3d = l[2]
		Game.settings_changed.emit()
	if "dorf" in OS.get_environment("BD_VIEWS") or "schaden" in OS.get_environment("BD_VIEWS"):   # ein paar Gebäude, eins beschädigt
		for b in [["hut", 4, 4], ["torch", 1, 6], ["torch", -3, 4], ["stone_wall", -4, 0], ["stone_wall", -3, 0], ["archer_tower", 5, -2], ["palisade", -5, 2]]:
			main.place_structure(b[0], Vector3i(b[1], main.h_at(b[1], b[2]), b[2]))
		for s in get_tree().get_nodes_in_group("structures"):
			if s.id == "archer_tower":
				s.take_damage(s.max_hp * 0.8)
	var cam := Camera3D.new()
	cam.fov = 75.0
	main.add_child(cam)
	cam.current = true
	Engine.max_fps = 0 if OS.get_environment("BD_MS") != "" else 20   # nur Fotos: Grafikkarte schonen
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var r: Vector2 = main.caravan_routes[1].rest
	var g := func(x: float, z: float, up: float) -> Vector3: return Vector3(x, main.ground_y(x, z) + up, z)
	var m := _meadow()
	var rock: Vector3 = Vector3.ZERO
	for f in get_tree().get_nodes_in_group("field_rocks"):
		if rock == Vector3.ZERO or f.position.length() < rock.length():
			rock = f.position
	var st: Array = []
	for s in main.streams:
		var c0: Vector2i = s.cells.keys()[s.cells.size() / 2]
		if st.is_empty() and s.cells.size() > 20 and main.biome_amount(c0.x, c0.y, main.BIOME_SNOW) < 0.05 and main.biome_amount(c0.x, c0.y, main.BIOME_DESERT) < 0.05:
			st = s.cells.keys()
	var s0: Vector2i = st[st.size() / 2]
	var s1: Vector2i = st[mini(st.size() / 2 + 7, st.size() - 1)]
	var side := Vector2(s1 - s0).normalized().orthogonal() * 3.0
	var lk: Dictionary = main.lakes[0]
	for l in main.lakes:
		if not l.get("frozen", false) and l.center.length() < lk.center.length():
			lk = l
	var ld := Vector2.from_angle(0.6)
	var lr := 1.0
	while main.lake_d(lk, lk.center.x + ld.x * lr, lk.center.y + ld.y * lr) < lk.r:
		lr += 0.25
	var shore := Vector2(lk.center.x, lk.center.y) + ld * lr
	var qr: Node3D = main.get_node("Quarry1")
	var sn := Vector2i.ZERO   # ebene Stelle im Schneegebiet mit ein paar Gebäuden
	if "schnee" in OS.get_environment("BD_VIEWS"):
		for z in range(-240, 240, 6):
			for x in range(-240, 240, 6):
				if main.biome_amount(x, z, main.BIOME_SNOW) > 0.95 and (sn == Vector2i.ZERO or Vector2(x, z).length() < Vector2(sn).length()) and not main._near_site(x, z) and not main._near_water(x, z, 8):
					var hs := range(-4, 5, 2).map(func(k): return main.h_at(x + k, z + k)) + range(-4, 5, 2).map(func(k): return main.h_at(x + k, z - k))
					if hs.max() == hs.min():
						sn = Vector2i(x, z)
		for b in [["hut", 0, 0], ["stone_wall", -4, 0], ["stone_wall", -4, 1], ["palisade", -3, -3], ["archer_tower", 4, 1]]:
			main.place_structure(b[0], Vector3i(sn.x + b[1], main.h_at(sn.x + b[1], sn.y + b[2]), sn.y + b[2]))
	var fd := Vector2(r)   # Waldboden mit Farn
	for u in main.get_children():
		if u is MultiMeshInstance3D and u.multimesh.mesh == main._undergrowth()[0] and u.multimesh.instance_count > 60:
			var o: Vector3 = u.multimesh.get_instance_transform(30).origin
			if main.tree_cells.any(func(c): return Vector2(c).distance_to(Vector2(o.x, o.z)) < 5.0):
				continue
			if fd == Vector2(r) or o.length() < fd.length():
				fd = Vector2(o.x, o.z)
	var views := {
		"farn": [g.call(fd.x - 3.5, fd.y - 2.5, 1.5), g.call(fd.x + 1.0, fd.y + 1.0, 0.3)],
		"schnee": [g.call(sn.x - 8.0, sn.y + 6.0, 3.2), g.call(float(sn.x), float(sn.y), 1.0)],
		"schaden": [Vector3(1.0, main.CAMP_H + 1.7, 2.5), Vector3(5.5, main.CAMP_H + 1.8, -1.5)],
		"dorf": [Vector3(-9, main.CAMP_H + 3.0, 10), Vector3(0, main.CAMP_H + 1.0, 2)],
		"wiese": [g.call(m.x, m.y, 1.7), g.call(m.x + 9, m.y + 5, 0.6)],
		"weit": [g.call(m.x, m.y, 5.0), g.call(m.x - 40, m.y + 30, 3.0)],
		"wald": [g.call(r.x - 2, r.y - 2, 2.0), g.call(r.x + 6, r.y + 6, 1.5)],
		"lager": [Vector3(7, main.CAMP_H + 2.4, 9), Vector3(0, main.CAMP_H + 0.8, 0)],
		"fels": [rock + Vector3(2.2, 1.5, 1.6), rock + Vector3(0, 0.3, 0)],
		"bruch": [qr.to_global(Vector3(0, 2.6, 0)), qr.to_global(Vector3(9, 1.2, 9))],
		"bruchnah": [qr.to_global(Vector3(8.5, 2.6, 0)), qr.to_global(Vector3(14, 0.2, 0))],
		"bruchrand": [qr.to_global(Vector3(-18, 6.0, 12)), qr.to_global(Vector3(0, 1.0, 0))],
		"bach": [g.call(s0.x + side.x, s0.y + side.y, 1.8), Vector3(s1.x, main.ground_y(s1.x, s1.y) + 0.3, s1.y)],
		"see": [g.call(shore.x + ld.x * 2.5, shore.y + ld.y * 2.5, 1.7), Vector3(shore.x - ld.x * 5.0, lk.h, shore.y - ld.y * 5.0)],
		"himmel": [g.call(m.x, m.y, 2.0), g.call(m.x, m.y, 2.0) + Vector3(-0.8, 0.45, -0.5)]}
	var list := OS.get_environment("BD_VIEWS").split(",", false)
	var cols := 2 if list.size() <= 4 else 3
	var out := Image.create(W * cols, H * ceili(float(list.size()) / cols), false, Image.FORMAT_RGB8)
	var last := ""
	for i in list.size():
		var p := list[i].split(":")
		var v: Array = views[p[0]]
		cam.global_position = v[0]
		cam.look_at(v[1])
		main.player.global_position = v[0] - Vector3(0, 1.6, 0)
		main.hour = float(p[1])
		var wx := p[2] if p.size() > 2 else ""
		main.weather = wx if wx in ["rain", "storm"] else "clear"
		main.weather_t = 999.0
		main.weather_k = 1.0 if wx in ["rain", "storm"] else (0.4 if wx == "auf" else 0.0)
		main.weather_storm_k = 1.0 if wx == "storm" else 0.0
		main.ground_wet = main.weather_k
		main.day_count = 1
		if wx == "nebel":   # Morgen mit Bodennebel
			while main.morning_mist() <= 0.0 and main.day_count < 30:
				main.day_count += 1
		elif wx in ["blood", "fog", "thunder", "calm"]:
			main.day_count = 3
			while main.nights.tonight() != wx and main.day_count < 80:
				main.day_count += 1
		elif wx == "winter":
			main.day_count = 1
			while main.winter_k < 0.95 and main.day_count < 60:
				main.day_count += 1
				main._season_tick()
		if wx.begins_with("fs"):   # Feuerschatten zum Vergleich
			main.fire_light.shadow_enabled = wx != "fs0"
			main.fire_light.shadow_caster_mask = 0 if wx == "fs2" else 1
		await get_tree().create_timer((6.0 if wx in ["rain", "schaden"] or p[0] == "lager" else 2.5) if last != p[0] + wx else 1.0).timeout
		last = p[0] + wx
		var ms := 0.0
		for k in 8:
			await RenderingServer.frame_post_draw
			ms += RenderingServer.viewport_get_measured_render_time_gpu(rid) / 8.0
		var im := get_viewport().get_texture().get_image()
		im.resize(W, H, Image.INTERPOLATE_LANCZOS)
		im.convert(Image.FORMAT_RGB8)
		out.blit_rect(im, Rect2i(0, 0, W, H), Vector2i(i % cols * W, i / cols * H))
		print("TEST ", list[i], " gpu=%.2f ms" % ms)
	out.save_png(OS.get_environment("SHOT_DIR") + "/%s.png" % OS.get_environment("BD_OUT"))
	print("TEST DONE")
	get_tree().quit()


## Offene Wiese in Lagernähe: rundum Gras, wenig Bäume.
func _meadow() -> Vector2:
	var best := Vector2(40, 40)
	var bv := 9.0
	for z in range(-90, 91, 6):
		for x in range(-90, 91, 6):
			var d := Vector2(x, z).length()
			if d < 35.0 or main._near_site(x, z) or main._near_water(x, z, 6) or not main.is_grass(x, z):
				continue
			var v: float = main.veg_noise.get_noise_2d(x, z) + d * 0.001
			if v < bv:
				bv = v
				best = Vector2(x, z)
	return best
