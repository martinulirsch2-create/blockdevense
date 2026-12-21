extends Node
## Neues im Norden/Süden: Silberhöhle, Pyramiden/Gräber, Eissee, Steinkreis-Blitz, Karawane. SHOT_DIR = Bilder.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	var p = main.player
	# Silberhöhle
	var sil: Array = main.mines.filter(func(m): return m.ore == "silver")
	var sm: Dictionary = sil[0] if sil else {}
	print("TEST silver mine=", not sm.is_empty(), " biome=", main.biome(sm.start.x, sm.start.y) if sm else -1,
		" veins=", get_tree().get_nodes_in_group("mine_veins").filter(func(v): return v.item == "silver_ore").size())
	Game.add_item("silver_ore", 2)
	print("TEST silver_bar bp=", "silver_bar" in Game.blueprints, " name=", Game.item_name("silver_bar"))
	# Wüste
	var kinds := {}
	for lm in main.landmarks:
		kinds[lm.kind] = kinds.get(lm.kind, 0) + 1
	print("TEST landmarks=", kinds)
	var pyr: Array = main.landmarks.filter(func(l): return l.kind == "pyramid")
	for lm in main.landmarks:
		if lm.kind in ["pyramid", "tomb"]:
			print("TEST desert ", lm.kind, " at ", lm.center, " biome=", main.biome(lm.center.x, lm.center.y))
	# Eissee
	var ice: Array = main.lakes.filter(func(l): return l.get("frozen", false))
	var ic: Vector2 = ice[0].center
	print("TEST on_ice=", main.on_ice(Vector3(ic.x, 0, ic.y)), " off=", main.on_ice(Vector3(0, 0, 0)))
	# Steinkreis
	var ci := -1
	for i in main.landmarks.size():
		if main.landmarks[i].kind == "circle":
			ci = i
			break
	print("TEST circle lazy pending=", main._circle_pending.get(ci, []).size(), " spawned=", get_tree().get_nodes_in_group("circle_foes").filter(func(e): return e.get_meta("circle") == ci).size(), " left=", main.circle_foes_left(ci))
	p.global_position = main._circle_pos(ci) + Vector3(30, 0.5, 0)   # in die Nähe: Wächter erscheinen
	main._circle_wake_t = 0.0
	main._circle_wake(0.1)
	var n0: int = get_tree().get_nodes_in_group("circle_foes").filter(func(e): return e.get_meta("circle") == ci).size()
	var first_ids := get_tree().get_nodes_in_group("circle_foes").filter(func(e): return e.get_meta("circle") == ci).map(func(e): return e.get_instance_id())
	main.day_count = 9
	main._circle_midnight()
	main._circle_wake_t = 0.0
	main._circle_wake(0.1)
	await get_tree().process_frame
	await get_tree().process_frame
	var eyes: bool = get_tree().get_nodes_in_group("circle_foes").any(func(e): return is_instance_valid(e) and e.has_meta("circle_eyes"))
	print("TEST circle eyes=", eyes, " snap_circle=", get_tree().get_nodes_in_group("circle_foes")[0].snap()[13] if eyes else -9)
	var now: Array = get_tree().get_nodes_in_group("circle_foes").filter(func(e): return e.get_meta("circle") == ci and is_instance_valid(e) and not e.is_queued_for_deletion())
	var old_alive := now.filter(func(e): return e.get_instance_id() in first_ids).size()
	print("TEST circle foes before=", n0, " after=", now.size(), " old_alive=", old_alive, " left=", main.circle_foes_left(ci))
	var alt: Node = main.get_node("Steinkreis%d" % ci)
	print("TEST altar prompt guarded: ", alt.get_prompt())
	for e in now:
		e.free()
	p.global_position = main._circle_pos(ci) + Vector3(2, 0.5, 0)
	var g0: int = Game.money
	alt.interact(p)
	print("TEST altar prompt after: ", alt.get_prompt(), " claim=", main.landmarks[ci].claim_day, " money ", g0, "->", Game.money, " hp=", p.hp)
	var d: Dictionary = main.save_data()
	print("TEST circle_days saved=", d.circle_days[ci])
	# Karawane
	var days := []
	var twice := 0
	for dd in range(1, 301):
		if main.caravan_comes(dd):
			days.append(dd)
			if main.caravan_comes(dd - 1):
				twice += 1
	print("TEST caravan day1=", main.caravan_comes(1), " days_in_300=", days.size(), " consecutive=", twice, " first=", days.slice(0, 8))
	main.day_count = days[0]
	main.hour = 8.0
	main._caravan_t = 0.0
	main._caravan_tick(0.1)
	var car = main.get_node_or_null("Karawane")
	print("TEST caravan spawned=", car != null, " plan=", main.caravan_plan(days[0]).get("kind", ""), " route=", main.caravan_plan(days[0]).get("route", -1), " next_day_none=", main.caravan_plan(days[0] + 1).is_empty())
	for rt in main.caravan_routes:
		var gap := 999.0
		var hmax := -99
		for pl in [rt.p1, rt.p2]:
			for q in pl:
				gap = minf(gap, q.length())
				hmax = maxi(hmax, main.h_at(floori(q.x), floori(q.y)))
		print("TEST route n=", rt.n, " rest=", rt.rest, " s=", rt.s, " pts=", rt.p1.size() + rt.p2.size(), " min_dist_camp=%.0f" % gap, " max_h=", hmax, " biome=", main.biome(rt.rest.x, rt.rest.y), " ", main.dir_text(rt.rest), " tree_on_road=", get_tree().get_nodes_in_group("harvest_wood").filter(func(t): return main.road_cells.has(Vector2i(floori(t.global_position.x), floori(t.global_position.z)))).size())
	print("TEST bridge_count=", main.road_bridges.size())
	for lm in main.landmarks:   # Pyramide: Weg Tor -> Halle -> Seitenkammern frei? (Strahlen in Brusthöhe, nur Gelände/Bauten)
		if lm.kind != "pyramid":
			continue
		var pc := Vector3(lm.center.x + 0.5, lm.h + 1.0, lm.center.y + 0.5)
		var pf: Vector2i = main._desert_frame(lm)[0]
		var ps: Vector2i = main._desert_frame(lm)[1]
		var fv := Vector3(pf.x, 0, pf.y)
		var sv := Vector3(ps.x, 0, ps.y)
		var space := main.get_world_3d().direct_space_state
		for seg in [[pc + fv * 26.0, pc], [pc, pc + sv * 11.0], [pc, pc - sv * 11.0], [pc + Vector3.UP * 0.6 + fv * 26.0, pc + Vector3.UP * 0.6]]:
			var q := PhysicsRayQueryParameters3D.create(seg[0], seg[1], 1)
			var hit: Dictionary = space.intersect_ray(q)
			print("TEST pyramid path ", seg[0], " -> ", seg[1], " blocked_at=", hit.position if hit else "frei", " by=", hit.collider.name if hit else "")
		break
	main.hour = 13.0
	await get_tree().create_timer(0.3).timeout
	Game.money = 100
	Game.add_item("wood", 10)
	var got: int = car.sell("wood", 10)
	var bought: bool = car.buy(car.wares().keys()[0], 1)
	print("TEST caravan rest at ", car.global_position, " sold wood gold=", got, " bought=", bought, " money=", Game.money, " prompt=", car.get_prompt())
	if dir != "":
		var cam: Camera3D = get_viewport().get_camera_3d()
		p.set_physics_process(false)
		var shots := {"caravan": [car.global_position + Vector3(7, 5.5, 7), car.global_position + Vector3(0, 0.8, 0)],
			"road_top": [car.global_position + Vector3(0, 60, 20), car.global_position],
			"road": [car.global_position + Vector3(0, 3, 12), car.global_position + Vector3(0, 0, 40)]}
		for lm in main.landmarks:
			if lm.kind in ["pyramid", "tomb"] and not shots.has(lm.kind):
				var c := Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
				var fw: Vector2i = main._desert_frame(lm)[0]
				var f := Vector3(fw.x, 0, fw.y)
				shots[lm.kind] = [c + f * (60.0 if lm.kind == "pyramid" else 13.0) + Vector3(14, 12, 14), c + Vector3.UP * 8.0]
				shots[lm.kind + "_in"] = [c + f * (6.0 if lm.kind == "pyramid" else 0.5) + Vector3.UP * 1.5, c - f * 5.0 + Vector3.UP * 0.5]
				if lm.kind == "pyramid":
					shots["pyramid_gang"] = [c + f * 16.0 + Vector3.UP * 1.4, c + Vector3.UP * 1.0]
					shots["pyramid_tuer"] = [c + f * 27.0 + Vector3.UP * 1.6, c + Vector3.UP * 1.0]
		if not sm.is_empty():
			var s: Vector2i = sm.start
			shots["silver"] = [Vector3(s.x - sm.dir.x * 10, sm.h0 + 4, s.y - sm.dir.y * 10), Vector3(s.x, sm.h0, s.y)]
		var rt: Dictionary = main.caravan_routes[0]
		var rp := Vector3(rt.rest.x, main.ground_y(rt.rest.x, rt.rest.y), rt.rest.y)
		shots["rest"] = [rp + Vector3(8, 3, 8), rp]
		var rq: Vector2 = rt.p1[maxi(rt.p1.size() - 60, 0)]
		var rq2: Vector2 = rt.p1[maxi(rt.p1.size() - 50, 0)]
		shots["ruts"] = [Vector3(rq.x, main.ground_y(rq.x, rq.y) + 2.2, rq.y), Vector3(rq2.x, main.ground_y(rq2.x, rq2.y), rq2.y)]
		var nr := 0
		for c in main.get_children():
			if c is MultiMeshInstance3D and c.multimesh.mesh is PlaneMesh:
				nr += c.multimesh.instance_count
		print("TEST bridges=", main.road_bridges.size(), " nodes=", main.find_children("Bruecke*", "", false, false).size(), " route_biomes=", main.caravan_routes.map(func(q): return q.biome))
		if main.road_bridges.size() > 0:
			var br: Dictionary = main.road_bridges[0]
			var bmid: Vector2 = (br.a + br.b) * 0.5
			var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(bmid.x, br.y + 6.0, bmid.y), Vector3(bmid.x, br.y - 6.0, bmid.y)))
			print("TEST bridge deck_y=", main.bridge_y(bmid.x, bmid.y), " ray_hit_y=", hit.position.y if hit else -999.0, " plan_y=", br.y)
			var bm: Vector2 = (br.a + br.b) * 0.5
			var bd: Vector2 = (br.b - br.a).normalized()
			var side := Vector2(-bd.y, bd.x)
			shots["bridge"] = [Vector3(bm.x + side.x * 7 - bd.x * 4, br.y + 3.5, bm.y + side.y * 7 - bd.y * 4), Vector3(bm.x, br.y, bm.y)]
			print("TEST bridge_y mid=", main.bridge_y(bm.x, bm.y), " deck=", br.y, " len=", br.a.distance_to(br.b))
		print("TEST ruts=", nr, " rest_places=", main.find_children("Rastplatz*", "", false, false).size())
		for lm in main.landmarks:
			if lm.kind == "pyramid":
				var c2 := Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
				shots["pyramid_far"] = [c2 + Vector3(0, 25, -200), c2]
				shots["desert"] = [c2 + Vector3(30, 2.5, -40), c2 + Vector3(60, 0, 60)]
				break
		var icl: Vector2 = ice[0].center
		var iy: float = main.ground_y(icl.x, icl.y) + 0.2
		var ir: float = ice[0].r
		shots["ice"] = [Vector3(icl.x - ir * 0.5, iy + 2.5, icl.y - ir * 0.5), Vector3(icl.x + 1, iy - 0.5, icl.y + 1)]
		print("TEST ice center=", icl, " r=", ir, " ground=", iy)
		main.circle_summon(ci, 3)
		var cp: Vector3 = main._circle_pos(ci)
		shots["circle_eyes"] = [cp + Vector3(5, 1.6, 0), cp + Vector3(0, 1.2, 0)]
		for k in shots:
			main.hour = 12.0 if k != "circle_eyes" else 22.5
			p.global_position = shots[k][0] - Vector3.UP * 1.6
			await get_tree().create_timer(0.9).timeout
			cam.global_position = shots[k][0]
			cam.look_at(shots[k][1])
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(dir + "/b_" + k + ".png")
	print("TEST DONE")
	get_tree().quit()
