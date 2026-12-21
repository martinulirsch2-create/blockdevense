extends "res://tests/mp_join.gd"


func _check() -> void:
	get_tree().create_timer(125.0).timeout.connect(get_tree().quit)
	while true:
		await get_tree().create_timer(1.0).timeout
		var w := get_tree().current_scene
		if not (w and w.has_method("save_data") and w.player):
			continue
		var c := Vector3i(-14, w.h_at(-14, 16), 16)
		for k in 40:
			await get_tree().create_timer(1.0).timeout
			if w.structures.has(c) and w.structures.has(Vector3i(-6, w.h_at(-6, 16) + 1, 20)):
				break
		var rv = w.rivals
		var to0: Vector3 = rv._roots[0].position + rv._local(0, 62, 2)
		w.player.global_position = Vector3(to0.x, w.ground_y(to0.x, to0.z) + 0.3, to0.z)
		var to := Vector3(to0.x, w.ground_y(to0.x, to0.z) + 0.3, to0.z)
		for k in 70:
			await get_tree().create_timer(1.0).timeout
			print("TEST join t=", k, " loot=", rv.camps[0].get("loot"), " age=", snappedf(rv.camps[0].age, 0.01), " made=", rv._made[0].size(), " peers=", multiplayer.get_peers(), " net=", Net.active)
			if w.player.global_position.distance_to(to) > 6.0:
				w.player.global_position = to
				w.player.velocity = Vector3.ZERO
			if get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind.begins_with("r0_")).size() >= 8 and rv.camps[0].has("loot"):
				break
		await get_tree().create_timer(2.0).timeout
		var g = w.structures.get(c)
		var side = w.structures.get(c + Vector3i(0, 0, 1))
		var x0 := -6
		var g0: int = w.h_at(x0, 16)
		var post = w.structures.get(Vector3i(x0, g0, 20))
		var beam = w.structures.get(Vector3i(x0, g0 + 1, 18))
		var st := ""
		var jobs := {}
		for k in rv._made[0]:
			var s = rv._made[0][k]
			if is_instance_valid(s) and rv.plans[0][k].id == "storage":
				st = s.get_prompt() + " k=%d loot=%s now=%.1f fell=%s" % [k, rv.camps[0].get("loot"), rv._now(), rv.camps[0].get("fell")]
		for e in get_tree().get_nodes_in_group("enemies"):
			if true:
				var bow = {"bow": e.get("_pose").get("bow")} if e.get("_pose") != null else {}
				jobs[e.kind + ("+waffe" if bow is Dictionary and bow.get("bow") != null else "")] = jobs.get(e.kind + ("+waffe" if bow is Dictionary and bow.get("bow") != null else ""), 0) + 1
		print("TEST join: tor=", g.id if g else "-", " quer=", side == g, " fluegel=", g.get_node_or_null("Door2") != null if g else false,
			" saeule=", post.id if post else "-", " balken=", beam.id if beam else "-", " lager '", st, "' leute ", jobs)
		var rk := 0
		for n in w.net_nodes.values():
			if is_instance_valid(n) and str(n.get("kind")).begins_with("r0_"):
				rk += 1
		print("TEST join debug: pos=", w.player.global_position, " root=", rv._roots[0].position if rv._roots.size() > 0 else null, " r0 in net_nodes=", rk, " netnodes=", w.net_nodes.size())
		print("TEST DONE")
		get_tree().quit()
		return
