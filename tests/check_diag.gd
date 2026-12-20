extends Node
## Schräge Mauern: Lücken zählen (Magenta hinter der Mauer), Leitern daran, Spieler und Gegner klettern (SHOT_DIR, PART=gap|ladder|enemy|all).
var main
const KEY := Color(1, 0, 1)


func _cam_shot(n: String, at: Vector3, from: Vector3, key := 0.0, up := Vector3.UP) -> Image:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = from
	cam.look_at(at, up)
	if key > 0.0:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = key
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = KEY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		cam.environment = env
	cam.make_current()
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
	cam.queue_free()
	return img


func _put(id: String, x: int, z: int, rot: int, k := 0) -> Node:
	var c := Vector3i(x, main.h_at(x, z) + k * 2, z)
	main.place_structure(id, c, rot)
	return main.structures.get(c)


## Magenta innerhalb der Mauer: in jeder Bildspalte zwischen oberstem und unterstem Stein.
func _holes(img: Image, vertical := true) -> int:
	img.convert(Image.FORMAT_RGB8)
	var n := 0
	var w := img.get_width() if vertical else img.get_height()
	var h := img.get_height() if vertical else img.get_width()
	var solid := func(a: int, b: int) -> bool:
		var c := img.get_pixel(a, b) if vertical else img.get_pixel(b, a)
		return not (c.r > 0.55 and c.b > 0.55 and c.g < 0.35)
	for a in range(16, w - 16, 2):
		var run := 0
		var seen := false
		for b in range(0, h, 2):
			var c := img.get_pixel(a, b) if vertical else img.get_pixel(b, a)
			if c.r > 0.55 and c.b > 0.55 and c.g < 0.35:
				run += 1 if solid.call(a - 14, b) and solid.call(a + 14, b) else 0   # nur Schlitze, nicht der Umriss
			else:
				if seen:
					n += run
				seen = true
				run = 0
	return n


func _ready() -> void:
	var part := OS.get_environment("PART")
	if part == "":
		part = "all"
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.hour = 10.0
	main.pause_menu._unlock_all()
	main.player.set_physics_process(false)
	main.player.visible = false
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for g in ["harvest_wood", "harvest_stone", "animals", "enemies"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x, t.global_position.z).distance_to(Vector2(4, 24)) < 26.0:
				t.free()
	var sets := {}
	var row := []
	for i in 6:   # freie Reihe, hinten zwei Stockwerke
		row.append(_put("stone_wall", 2 + i, 18 + i, 4))
		if i >= 3:
			row.append(_put("stone_wall", 2 + i, 18 + i, 4, 1))
	sets["row"] = [row, Vector3(5, 0, 21), Vector3(1, 0, -1)]
	var other := []
	for i in 5:   # andere Schräge
		other.append(_put("stone_wall", -4 - i, 18 + i, 5))
	sets["other"] = [other, Vector3(-5.5, 0, 20.5), Vector3(-1, 0, -1)]
	var vee := []
	for i in 4:   # Knick schräg auf schräg
		vee.append(_put("stone_wall", -3 + i, 30 - i, 5))
	for i in range(1, 4):
		vee.append(_put("stone_wall", i, 27 + i, 4))
	sets["vee"] = [vee, Vector3(0.5, 0, 28.7), Vector3(0, 0, 1)]
	var join := []
	for i in 3:   # gerade - schräg - gerade, Wehrmauer daneben
		join.append(_put("stone_wall", 8 + i, 28, 0))
	for i in range(1, 4):
		join.append(_put("stone_wall", 10 + i, 28 + i, 4))
	for i in range(1, 4):
		join.append(_put("stone_wall", 13 + i, 31, 0))
	sets["join"] = [join, Vector3(12.5, 0, 30), Vector3(0.5, 0, 1)]
	var ramp := []
	for i in 5:
		ramp.append(_put("rampart", 14 + i, 18 + i, 4))
	sets["ramp"] = [ramp, Vector3(16.5, 0, 20.5), Vector3(1, 0, -1)]
	for k in sets:
		print("TEST placed ", k, " ", sets[k][0].size(), " null=", sets[k][0].count(null))
	await get_tree().create_timer(0.5).timeout
	if part in ["gap", "all"]:
		var shown := []
		for n in main.get_children():
			if n is Node3D and not n is Light3D and n.visible:
				shown.append(n)
				n.visible = false
		for k in sets:
			var at: Vector3 = sets[k][1]
			at.y = main.ground_y(at.x, at.z) + 1.9
			var n: Vector3 = sets[k][2].normalized()
			for s in sets[k][0]:
				s.visible = true
			for a in [0, 35, -35, 180, 145, 215]:
				var img := await _cam_shot("dg_%s_%d" % [k, a], at, at + n.rotated(Vector3.UP, deg_to_rad(a)) * 15.0, 6.5)
				print("TEST holes ", k, " ", a, " = ", _holes(img))
			for s in sets[k][0]:
				s.visible = false
		for n in shown:
			n.visible = true
		for k in sets:
			var at: Vector3 = sets[k][1]
			at.y = main.ground_y(at.x, at.z) + 2.2
			var n: Vector3 = sets[k][2].normalized()
			await _cam_shot("dt_" + k, at, at + n.rotated(Vector3.UP, 0.4) * 4.5 + Vector3.UP * 2.5)
	# Leitern: Feld neben der Mauer, auf beiden Seiten
	var foots := [[Vector2i(4, 19), Vector3(-1, 0, 1)], [Vector2i(7, 22), Vector3(-1, 0, 1)], [Vector2i(3, 20), Vector3(1, 0, -1)], [], [Vector2i(17, 20), Vector3(-1, 0, 1)], [Vector2i(16, 21), Vector3(1, 0, -1)]]
	foots[3] = [Vector2i(-6, 21), Vector3(-1, 0, -1)]
	if part in ["ladder", "all"]:
		for i in foots.size():
			var f: Vector2i = foots[i][0]
			var nr: Vector3 = (foots[i][1] as Vector3).normalized()
			var lad := _put("ladder", f.x, f.y, 0)
			await get_tree().create_timer(0.3).timeout
			var lp := Vector3(f.x + 0.5, main.ground_y(f.x + 0.5, f.y + 0.5), f.y + 0.5)
			print("TEST ladder ", f, " yaw=", lad.rotation_degrees.y if lad else 999.0)
			await _cam_shot("dl_%d" % i, lp + Vector3.UP * 1.5, lp - nr.rotated(Vector3.UP, 0.7) * 3.6 + Vector3.UP * 2.6)
			if lad == null:
				continue
			var p = main.player
			p.set_physics_process(true)
			p.global_position = lp - nr * 0.9 + Vector3.UP * 0.1
			p.rotation = Vector3(0, atan2(-nr.x, -nr.z), 0)
			p.velocity = Vector3.ZERO
			await get_tree().create_timer(0.3).timeout
			Input.action_press("move_forward")
			var t := 0.0
			var wn: Vector3 = lp + nr * 0.707
			while t < 7.0 and Vector2(p.global_position.x - wn.x, p.global_position.z - wn.z).dot(Vector2(nr.x, nr.z)) < 0.0:
				await get_tree().create_timer(0.05).timeout
				t += 0.05
			Input.action_release("move_forward")
			await get_tree().create_timer(0.5).timeout
			var w = main.stack_top(main._wall_near(lad.cells[0] + main.ladder_info(lad.cells[0]).dir))
			print("TEST climb ", f, " t=", snappedf(t, 0.1), " y=", snappedf(p.global_position.y, 0.01), " crown=", snappedf(w.position.y + main.WALL_TOP, 0.01), " ok=", absf(p.global_position.y - w.position.y - main.WALL_TOP) < 0.15)
			var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.5, p.global_position + Vector3.DOWN * 1.0, 1, [p.get_rid()])
			var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				var sh = hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape)) if hit.collider is CollisionObject3D else null
				print("TEST stand ", f, " lad=", main.ladder_at(p.global_position), " vel=", p.velocity, " floor=", p.is_on_floor(), " on=", hit.collider.get("id"), " y=", snappedf(hit.position.y, 0.01), " shape=", sh.shape.size if sh and sh.shape is BoxShape3D else null, " merlon=", sh.has_meta("merlon") if sh else null, " at=", sh.global_position if sh else null)
			lad.take_damage(9999.0)
			p.set_physics_process(false)
			p.global_position = Vector3(0, main.ground_y(0, 8) + 0.1, 8)
	if part in ["enemy", "all"]:
		main.player.set_physics_process(false)
		var jobs := [["stein", Vector2i(3, 19), Vector3(1, 0, -1), 4, "stone_wall"], ["doppelt", Vector2i(6, 22), Vector3(1, 0, -1), 4, "stone_wall"], ["wehr", Vector2i(16, 20), Vector3(1, 0, -1), 4, "rampart"], ["palisade", Vector2i(-20, 26), Vector3(1, 0, -1), 4, "palisade"], ["gerade", Vector2i(-20, 14), Vector3(0, 0, -1), 0, "stone_wall"]]
		for i in range(-3, 4):
			_put("palisade", -20 + i, 26 + i, 4)
			_put("stone_wall", -20 + i, 14, 0)
		for j in jobs:
			for e in get_tree().get_nodes_in_group("enemies"):
				e.free()
			var nr: Vector3 = (j[2] as Vector3).normalized()
			var wc: Vector2i = j[1]
			var mid := Vector3(wc.x + 0.5, 0, wc.y + 0.5)
			var wall = main._wall_near(Vector3i(wc.x, main.h_at(wc.x, wc.y), wc.y)) if j[4] != "palisade" else main.structures.get(Vector3i(wc.x, main.h_at(wc.x, wc.y), wc.y))
			var from := mid - nr * 1.6
			from.y = main.ground_y(from.x, from.z)
			var lad = main.place_enemy_ladder(from, wall)
			print("TEST eladder ", j[0], " ", lad != null)
			if lad == null:
				continue
			await get_tree().create_timer(0.3).timeout
			await _cam_shot("de_%s" % j[0], mid + Vector3.UP * (from.y + 1.6), from - nr.rotated(Vector3.UP, 0.8) * 3.4 + Vector3.UP * 2.6)
			var e = main._spawn_enemy("orc", from - nr * 1.0 + Vector3.UP * 0.2)
			e.hp = 1.0e6
			await get_tree().create_timer(0.3).timeout
			e._start_climb(lad)
			var t := 0.0
			var shot := false
			while t < 14.0 and is_instance_valid(e) and e.climb != null:
				await get_tree().create_timer(0.1).timeout
				t += 0.1
				if not shot and e.global_position.y > lad.position.y + 1.2:
					shot = true
					await _cam_shot("dc_%s" % j[0], mid + Vector3.UP * (from.y + 1.6), from - nr.rotated(Vector3.UP, 0.8) * 3.4 + Vector3.UP * 2.6)
			e.set_physics_process(true)
			var ld := Vector2(e.global_position.x - mid.x, e.global_position.z - mid.z).dot(Vector2(nr.x, nr.z))
			await get_tree().create_timer(1.6).timeout
			var gy: float = main.ground_y(e.global_position.x, e.global_position.z)
			print("TEST over ", j[0], " t=", snappedf(t, 0.1), " behind=", snappedf(ld, 0.01), " above_ground=", snappedf(e.global_position.y - gy, 0.01), " end=", e.global_position)
			e.free()
			lad.hp = 0
			lad._break()
	if part in ["siege", "all"]:   # echter Angriff: Leiterträger und Orks gegen einen Ring nur aus schrägen Mauern
		for e in get_tree().get_nodes_in_group("enemies"):
			e.free()
		for n in get_tree().get_nodes_in_group("inhabitants"):
			n.hp = 1.0e6
		var r := 10
		for i in r:
			for q in [[i, r - i, 5], [r - i, -i, 4], [-i, i - r, 5], [i - r, i, 4]]:
				var c := Vector3i(q[0], main.h_at(q[0], q[1]), q[1])
				if not main.structures.has(c):
					main.place_structure("stone_wall", c, q[2])
		main.player.global_position = Vector3(0.5, main.ground_y(0.5, 3) + 0.1, 3)
		main.player.hp = 1.0e6
		var carrier = main._spawn_enemy("ladder", Vector3(-13.5, main.ground_y(-13.5, 12.5) + 0.3, 12.5))
		carrier.hp = 1.0e6
		var t := 0.0
		while main.enemy_ladders.is_empty() and t < 40.0:
			await get_tree().create_timer(0.25).timeout
			t += 0.25
		print("TEST siege placed=", main.enemy_ladders.size(), " t=", t)
		if not main.enemy_ladders.is_empty():
			var lad = main.enemy_ladders.values()[0]
			var ll := Vector3(lad.lean.x, 0, lad.lean.y)
			print("TEST siege lean=", ll, " cell=", lad.cell)
			var es := [carrier]
			for i in 3:
				es.append(main._spawn_enemy(["orc", "skeleton", "rat"][i], Vector3(-13.5 + i, main.ground_y(-13.5 + i, 12.5) + 0.3, 12.5 + i)))
				es[-1].hp = 1.0e6
			var shots := 0
			t = 0.0
			var inside := 0
			while t < 45.0 and inside < 4:
				await get_tree().create_timer(0.25).timeout
				t += 0.25
				inside = 0
				for e in es:
					if is_instance_valid(e):
						if absf(e.global_position.x) + absf(e.global_position.z) < 8.5:
							inside += 1
						if e.climb != null and shots < 2:
							shots += 1
							await _cam_shot("ds_%d" % shots, lad.position + Vector3.UP * 1.6, lad.position - ll.rotated(Vector3.UP, 0.8) * 4.0 + Vector3.UP * 2.6)
			print("TEST siege inside=", inside, "/4 t=", t, " pos=", es.map(func(e): return e.global_position.round() if is_instance_valid(e) else null))
	print("TEST DONE")
	get_tree().quit()
