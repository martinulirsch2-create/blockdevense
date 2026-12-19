extends RefCounted
## Für mp_jobs_*: schaut jedem Beruf bei der echten Arbeit zu (Host: Arbeiter selbst, Gast: ihr Abbild).
## Misst, ob die Bewegung gleichmäßig läuft, und macht vier Bilder je Bewegung.
const LIST := [["saw", "saw"], ["mason", "hammer"], ["fletch", "carve"], ["coal", "shovel"], ["smelt", "hammer"], ["cook", "stir"], ["fish", "angle"],
	["wood", "chop"], ["stone", "mine"], ["farm", "pick"], ["farm2", "sow"], ["farm2", "hoe"], ["hunt", "aim"], ["hunt", "pick"]]


static func state(w) -> String:
	if w.pose.act != "":
		return w.pose.act
	return "aim" if w.bow_node.visible and w.pose.aim > 0.9 else ""


## Faust relativ zum Arbeiter (am Werkzeughalter gemessen: der hängt an der fertigen Haltung).
static func hand(w) -> Vector3:
	return w.tool_holder.global_position - w.global_position


static func watch(main, cam: Camera3D, who: String, act: String, pre: String) -> void:
	var tree: SceneTree = main.get_tree()
	var w = null
	for x in tree.get_nodes_in_group("workers"):
		if x.worker_name == who:
			w = x
	if w == null:
		print("TEST ", pre, " ", who, " MISSING")
		return
	var t0 := Time.get_ticks_msec()
	var seen := {}
	while is_instance_valid(w) and state(w) != act and Time.get_ticks_msec() - t0 < 70000:
		seen[state(w)] = true
		await tree.process_frame
	if not is_instance_valid(w) or state(w) != act:
		print("TEST ", pre, " all=", tree.get_nodes_in_group("workers").map(func(x): return [x.worker_name, x.job, x.puppet, x.net_id, x.pose.act]))
		print("TEST ", pre, " ", who, " ", act, " NOT SEEN, seen=", seen.keys(), " ", w.activity() if is_instance_valid(w) else "dead")
		return
	var d := "-"
	if not w.puppet and is_instance_valid(w.target):
		d = str(snappedf(Vector2(w.target.global_position.x - w.global_position.x, w.target.global_position.z - w.global_position.z).length(), 0.01))
	var b: Basis = w.global_transform.basis.orthonormalized()
	var best := -1.0   # freie Sicht: die beste von mehreren Richtungen
	var mid: Vector3 = w.global_position + Vector3.UP * 1.0
	for a in [-1.2, 1.2, -0.6, 0.6, -2.0, 2.0]:
		var at: Vector3 = mid + b * Vector3(sin(a), 0.22, cos(a)) * 3.2
		var q := PhysicsRayQueryParameters3D.create(mid, at)
		q.exclude = [w.get_rid()]
		var h: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
		var free: float = 3.2 if h.is_empty() else mid.distance_to(h.position)
		if free > best + 0.1:
			best = free
			cam.global_position = mid.lerp(at, clampf((free - 0.2) / 3.2, 0.3, 1.0))
	cam.look_at(mid)
	if act == "aim":
		cam.fov = 30.0
		print("TEST ", pre, " bow scale=", w.bow_node.global_transform.basis.get_scale(), " at=", w.bow_node.global_position - w.global_position, " string_z=", w.bow_string.position.z, " parts=", w.bow_node.get_child_count())
	else:
		cam.fov = 50.0
	for t in tree.get_nodes_in_group("harvest_wood"):   # Laub hat keine Kollision: Äste vor der Kamera ausblenden
		t.visible = t == w.target or Vector2(t.global_position.x - mid.x, t.global_position.z - mid.z).length() > 9.0
	# Gleichmäßigkeit: Weg der rechten Hand, schnellste Bewegung, Rückwärtsschritte der Phase
	var last := hand(w)
	var lp: float = w.pose.phase
	var top := 0.0
	var back := 0
	var n := 0
	var sum := 0.0
	var tt := Time.get_ticks_msec()
	var shots := 0
	while is_instance_valid(w) and state(w) == act and Time.get_ticks_msec() - tt < 5000:
		await RenderingServer.frame_post_draw
		if not is_instance_valid(w):
			break
		var dt := maxf(main.get_process_delta_time(), 0.001)
		var now := hand(w)
		if n > 0:
			top = maxf(top, now.distance_to(last) / dt)
			if wrapf(w.pose.phase - lp, -0.5, 0.5) < -0.004:
				back += 1
		sum += now.distance_to(last)
		n += 1
		if shots < 4 and Time.get_ticks_msec() - tt > 150 + shots * 320:
			tree.root.get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/%s_%s_%s_%d.png" % [pre, who, act, shots])
			shots += 1
			await tree.process_frame
			if not is_instance_valid(w):
				break
			now = hand(w)
		last = now
		lp = w.pose.phase
	print("TEST ", pre, " ", who, " ", act, " ok dist=", d, " frames=", n, " hand_path=", snappedf(sum, 0.01), " max_speed=", snappedf(top, 0.1), " back=", back, " shots=", shots)
