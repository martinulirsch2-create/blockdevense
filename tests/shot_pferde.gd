extends Node
## Wildpferde: Herde, Scheu, Anlocken, Füttern, Bocken, Reiten (Anlauf, Bremsweg, Wendekreis), Stall, Speichern. Bilder s_pr_*.jpg
var m: Node3D
var p: Node3D


func pic(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_pr_%s.jpg" % n, 0.93)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func ok(c: bool, what: String) -> void:
	print("TEST ", "ok   " if c else "FEHLT ", what)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await wait(3.0)
	m.autosave_t = -1e9
	m.hour = 11.0
	p = m.player
	p.hp = 1.0e6
	var hs: Node = m.herds
	await wait(1.0)
	ok(hs.homes.size() >= 2 and hs.all.size() >= 6, "Herden %d, Pferde %d %s" % [hs.homes.size(), hs.all.size(), hs.homes.map(func(h): return Vector3i(h[0]))])
	if hs.homes.is_empty():
		get_tree().quit()
		return
	var home: Vector3 = hs.homes[0][0]
	var herd: Array = hs.all.values().filter(func(h): return h.herd == 0)
	p.set_physics_process(false)
	p.global_position = home + Vector3(0, 0.3, 17)
	p.global_position.y = m.ground_y(p.global_position.x, p.global_position.z) + 0.2
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	cam.look_at_from_position(p.global_position + Vector3.UP * 1.8, home + Vector3.UP * 0.8)
	p.visible = false
	await wait(6.0)
	await pic("herde")
	# Haltungen über die Zeit: nicht starr
	var moods := {}
	for i in 60:
		for h in herd:
			moods[h.mood] = true
		await wait(0.25)
	ok(moods.size() >= 2, "Stimmungen %s" % [moods.keys()])
	await pic("herde2")
	# Heranrennen: Flucht
	p.set_physics_process(true)
	p.cam.current = true
	p.visible = true
	Game.inventory["carrot"] = 20
	Game.hotbar[0] = ""
	Game.selected = 0
	p.look_at(Vector3(home.x, p.global_position.y, home.z))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var fled := false
	for i in 60:
		await wait(0.05)
		fled = fled or herd.any(func(h): return h.mood == "flee")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	ok(fled, "Herde flieht vor Rennendem")
	await wait(1.2)
	await pic("flucht")
	var vmax := 0.0
	var bad := 0
	for i in 60:
		for h in herd:
			vmax = maxf(vmax, h.v)
			if absf(h.global_position.y - m.ground_y(h.global_position.x, h.global_position.z)) > 0.6 or m.water_level(h.global_position.x, h.global_position.z) > h.global_position.y + 0.7:
				bad += 1
		await wait(0.1)
	ok(vmax > 5.0 and bad < 20, "Fluchttempo %.1f, schlechte Plätze %d" % [vmax, bad])
	# Anlocken: ruhig stehen, Karotte in der Hand
	await wait(8.0)
	Game.hotbar[0] = "carrot"
	p._select(0) if p.has_method("_select") else null
	var h: Node3D = herd[0]
	for x in herd:
		if x.global_position.distance_to(p.global_position) < h.global_position.distance_to(p.global_position):
			h = x
	var f := (h.global_position - p.global_position).normalized()
	p.global_position = h.global_position - f * 11.0
	p.global_position.y = m.ground_y(p.global_position.x, p.global_position.z) + 0.2
	await wait(1.0)
	for x in herd:
		x.fear = 0.0
	var near := 99.0
	var who: Node3D = null
	for i in 200:
		await wait(0.1)
		for x in herd:
			if x.global_position.distance_to(p.global_position) < near:
				near = x.global_position.distance_to(p.global_position)
				who = x
		if near < 2.2:
			break
	ok(near < 2.6, "kommt zum Futter bis %.1f m (%s)" % [near, who.mood if who else "-"])
	h = who
	p.look_at(Vector3(h.global_position.x, p.global_position.y, h.global_position.z))
	p.cam.rotation.x = -0.15
	await wait(0.5)
	await pic("futter")
	print("TEST      Hinweis: ", h.get_prompt(), " Ziel ", p._target() == h)
	for i in 3:
		h.interact(p)
		await wait(4.2)
	ok(h.trust == 3 and Game.count("carrot") == 17, "dreimal gefüttert, Karotten %d" % Game.count("carrot"))
	# Bocken ohne Gegenhalten: Abwurf
	h.interact(p)
	ok(p.horse == h, "sitzt auf")
	await wait(1.3)
	await pic("bocken")
	for i in 80:
		await wait(0.1)
		if p.horse == null:
			break
	ok(p.horse == null and h.trust == 2 and not h.tame, "abgeworfen ohne Gegenhalten")
	await wait(1.0)
	h.fed(3)
	h.mood = "graze"
	p.global_position = h.global_position + Vector3(1.4, 0.2, 0)
	h.interact(p)
	for i in 1200:
		await get_tree().physics_frame
		Input.action_release("move_left")
		Input.action_release("move_right")
		if p._buck <= 0.0 or p.horse == null:
			break
		if absf(p._sway) > 0.12:
			Input.action_press("move_left" if p._sway > 0.0 else "move_right")
	Input.action_release("move_left")
	Input.action_release("move_right")
	ok(h.tame and p.horse == h, "mit Gegenhalten gezähmt")
	# Reiten auf freier Fläche: Anlauf, Bremsweg, Wendekreis
	var plain: Vector3 = Vector3.INF
	for i in 3000:
		var c := home + Vector3(randf_range(-70, 70), 0, randf_range(-70, 70))
		var good := true
		for k in 9:
			var q := c + Vector3(0, 0, 6.0 * k)
			if absf(m.ground_y(q.x, q.z) - m.ground_y(c.x, c.z)) > 1.6 or m.water_level(q.x, q.z) > -INF:
				good = false
		if good:
			var q := PhysicsRayQueryParameters3D.create(Vector3(c.x, m.ground_y(c.x, c.z) + 1.2, c.z), Vector3(c.x, m.ground_y(c.x, c.z + 48) + 1.2, c.z + 48))
			var q2 := PhysicsRayQueryParameters3D.create(q.from + Vector3(1.3, 0, 0), q.to + Vector3(1.3, 0, 0))
			var q3 := PhysicsRayQueryParameters3D.create(q.from - Vector3(1.3, 0, 0), q.to - Vector3(1.3, 0, 0))
			if [q, q2, q3].all(func(x): return m.get_world_3d().direct_space_state.intersect_ray(x).is_empty()):
				plain = c
				break
	p.global_position = Vector3(plain.x, m.ground_y(plain.x, plain.z) + 0.2, plain.z)
	h.rotation.y = 0.0
	p.rotation.y = -PI
	h.v = 0.0
	await wait(0.4)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var tt := 0.0
	var log_ := []
	while tt < 4.6:
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
		if log_.size() < int(tt * 2.0):
			log_.append(snappedf(h.v, 0.1))
	print("TEST      Tempo alle 0,5 s: ", log_)
	ok(log_[1] < 4.0 and log_[-1] > 8.0, "Anlauf")
	await pic("galopp")
	Input.action_press("move_right")
	await wait(0.6)
	var a0: float = h.rotation.y
	var vv: float = h.v
	await wait(0.5)
	var om: float = absf(wrapf(h.rotation.y - a0, -PI, PI)) / 0.5
	print("TEST      Wendekreis im Galopp: Radius ", snappedf(vv / maxf(om, 0.01), 0.1), " m bei ", snappedf(vv, 0.1))
	await pic("kurve")
	Input.action_release("move_right")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	Input.action_press("move_back")
	var s0: Vector3 = p.global_position
	for i in 200:
		await get_tree().physics_frame
		if h.v <= 0.0:
			break
	print("TEST      Bremsweg ", snappedf(s0.distance_to(p.global_position), 0.1))
	await wait(1.0)
	ok(h.v < -0.5 and h.v > -2.0, "tritt langsam rückwärts %.1f" % h.v)
	Input.action_release("move_back")
	await wait(1.0)
	# von der Seite im Sattel
	cam.current = true
	var side: Vector3 = h.global_transform.basis.x
	cam.look_at_from_position(h.global_position + side * 4.5 + Vector3.UP * 1.6, h.global_position + Vector3.UP * 1.1)
	await wait(0.3)
	await pic("sattel")
	p.cam.current = true
	p.cam.rotation.x = -0.7
	await wait(0.4)
	await pic("blick")
	p.cam.rotation.x = 0.0
	p.dismount()
	await wait(1.0)
	var c := Vector3i(roundi(p.global_position.x) + 8, 0, roundi(p.global_position.z) + 8)
	c.y = m.h_at(c.x, c.z)
	m.place_structure("stable", c, 0)
	var st = m.structures.get(c)
	ok(st != null and m.herds.of(st) == h, "Stall gehört dem Pferd")
	if st:
		m.herds.call_home(st)
		ok(h.global_position.distance_to(st.global_position) < 6.0, "Ruf zum Stall")
	await wait(0.5)
	cam.current = true
	cam.look_at_from_position(h.global_position + Vector3(3.5, 1.7, 3.5), h.global_position + Vector3.UP * 0.9)
	await wait(9.0)
	await pic("stall")
	var d: Dictionary = bytes_to_var(var_to_bytes(m.save_data()))
	ok(d.herds.list.size() == hs.all.size() and d.herds.list.filter(func(r): return r[3]).size() == 1, "im Spielstand")
	print("TEST fps ", Engine.get_frames_per_second())
	print("TEST DONE")
	get_tree().quit()
