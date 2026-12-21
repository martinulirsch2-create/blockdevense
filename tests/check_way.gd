extends Node
## Arbeiter finden aus dem Mauerring: Tor weit weg, neues Tor daneben, gar kein Tor; Weg über die Hängebrücke am Wassergraben. BD_PART=ring|moat
var main
const R := 22


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 9.0
	main.player.set_physics_process(false)
	main.player.global_position = Vector3(0, 40, 0)
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x, t.global_position.z).length() < 50.0:
				t.queue_free()
	for x in range(-34, 35):   # ebener Platz
		for z in range(-34, 35):
			if maxi(absi(x), absi(z)) > 8:
				main.heights[(x + main.HALF) + (z + main.HALF) * main.SIZE] = 4
	for x in range(-36, 37, 3):
		for z in range(-36, 37, 3):
			main.refresh_terrain_at(x, z)
	main.nav_cache.clear()
	main.enemy_nav.clear()
	await _s(1.0)
	if OS.get_environment("BD_PART") == "moat":
		await _moat()
	else:
		await _ring()
	print("TEST DONE")
	get_tree().quit()


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _put(id: String, c: Vector2i) -> void:
	main.place_structure(id, Vector3i(c.x, main.h_at(c.x, c.y), c.y), 0 if absi(c.y) == R else 1)


func _worker(at: Vector3, to: Vector3) -> Node:
	var k = main.spawn_worker("Test", {})
	k.global_position = at
	k.idle_spot = to
	k.job = ""
	return k


func _time(n: String, a: Vector3, b: Vector3) -> void:
	main.nav_obst_t = -99.0
	var t0 := Time.get_ticks_msec()
	var p: Array = main.find_path(a, b, 1.0)
	print("TEST ", n, ": ms=", Time.get_ticks_msec() - t0, " punkte=", p.size(), " rest=", snappedf(p[-1].distance_to(b), 0.1) if not p.is_empty() else "-")


func _ring() -> void:
	for k in range(-R, R + 1):
		for c in [Vector2i(k, R), Vector2i(k, -R), Vector2i(R, k), Vector2i(-R, k)]:
			if c != Vector2i(R, 0) and not main.structures.has(Vector3i(c.x, 4, c.y)):
				_put("palisade", c)
	_put("gate", Vector2i(R, 0))
	await _s(0.5)
	var ins := Vector3(-R + 4.5, 4.2, 0.5)
	var outs := Vector3(-R - 7.5, 4.0, 0.5)
	_time("hinaus, Tor gegenueber", ins, outs)
	_time("hinein, Tor gegenueber", outs, ins)
	main.structures[Vector3i(R, 4, 0)].hp = 0.0
	main._on_structure_destroyed(main.structures[Vector3i(R, 4, 0)])
	main.get_node_or_null("x")
	await _s(0.2)
	_put("palisade", Vector2i(R, 0))
	_time("hinaus, kein Tor", ins, outs)
	_time("hinein, kein Tor", outs, ins)
	# Arbeiter ohne Weg, dann kommt ein Tor daneben
	var k := _worker(ins, outs)
	var wall := 0.0
	for i in 8 * 60:
		await get_tree().physics_frame
		if k.is_on_wall() and k.moving:
			wall += 1.0 / 60.0
	print("TEST kein Weg: laeuft gegen die Wand s=", snappedf(wall, 0.1), " von 8; ort=", k.global_position.snappedf(0.1))
	var pal = main.structures[Vector3i(-R, 4, 4)]
	main._on_structure_destroyed(pal)
	pal.queue_free()
	await get_tree().process_frame
	_put("gate", Vector2i(-R, 4))
	for i in 30 * 60:
		await get_tree().physics_frame
		if k.global_position.x < -R - 1.0:
			print("TEST durch das neue Tor nach s=", snappedf(i / 60.0, 0.1))
			break
	if k.global_position.x > -R - 1.0:
		print("TEST FAIL kommt nicht durch, ort=", k.global_position)


## Wassergraben (2 tief, 3 breit) ringsum: Hängebrücke setzen, Arbeiter hinüber, Gegner durchs Wasser und durch die Böschung.
func _moat() -> void:
	for k in range(-R - 2, R + 3):
		for b in 3:
			for c in [Vector2i(k, R + b), Vector2i(k, -R - b), Vector2i(R + b, k), Vector2i(-R - b, k)]:
				if main.h_at(c.x, c.y) > 2:
					main._dig_apply(c.x, c.y, 2)
				main.stream_cells[c] = 4   # stehendes Wasser
	main.nav_wet.clear()
	await _s(0.3)
	var ins := Vector3(-R + 6.5, 4.2, 0.5)
	var outs := Vector3(-R - 7.5, 4.0, 0.5)
	_time("hinaus ohne Bruecke", ins, outs)
	print("TEST gefunden=", main.nav_found)
	var a := Vector3i(-R + 1, 3, 6)
	var b := Vector3i(-R - 3, 3, 6)
	var pl: Dictionary = main.high.rope_plan(a, b, Vector3(0, 40, 0))
	print("TEST bruecke why='", pl.why, "' n=", pl.n, " kosten=", main.high.rope_cost(pl.n), " bekannt=", (func(): Game.unlock_blueprint("workbench"); return "rope_bridge" in Game.blueprints).call(), " forschung offen=", not Game.research_known("rope_bridges"))
	main.place_structure("rope_bridge", pl.cell, pl.rot)
	await _s(0.2)
	print("TEST am boden=", main.structures[pl.cell].has_meta("low"), " tragt=", main.high.stands(main.structures[pl.cell]))
	_time("hinaus ueber die Bruecke", ins, outs)
	print("TEST gefunden=", main.nav_found)
	var k := _worker(ins, outs)
	for i in 30 * 60:
		await get_tree().physics_frame
		if k.global_position.x < -R - 4.0:
			print("TEST Arbeiter drueben nach s=", snappedf(i / 60.0, 0.1))
			break
	if k.global_position.x > -R - 4.0:
		print("TEST FAIL Arbeiter kommt nicht hinueber ", k.global_position)
	await _pic("way_bruecke", Vector3(-R - 9, 9, 14), Vector3(-R, 3, 5))
	main.hour = 23.0
	main.is_night = true
	# Gegner auf der anderen Seite: weit weg von der Brücke
	k.queue_free()
	var bait := _worker(Vector3(R - 8.5, 4.2, 0.5), Vector3(R - 8.5, 4.2, 0.5))
	var e = main._spawn_enemy("orc", Vector3(R + 11.5, 4.5, 0.5))
	var t := 0.0
	var wet := 0.0
	var way := 0.0
	var last: Vector3 = e.global_position
	var seen := false
	while t < 38.0 and is_instance_valid(e) and e.global_position.x > R - 3.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if not is_instance_valid(e):
			print("TEST FAIL Ork weg nach s=", snappedf(t, 0.1), " zuletzt ", last)
			return
		if e._wade < 1.0 and e.velocity.length() > 0.3:
			wet += 1.0 / 60.0
			way += Vector2(e.global_position.x - last.x, e.global_position.z - last.z).length()
			if not seen and wet > 0.5:
				seen = true
				await _pic("way_orc", e.global_position + Vector3(-5, 5, 5), e.global_position)
		last = e.global_position
	print("TEST Ork im Dorf nach s=", snappedf(t, 0.1), " im Wasser s=", snappedf(wet, 0.1), " Tempo dort=", snappedf(way / maxf(wet, 0.01), 0.01), " sonst ", snappedf(e.speed, 0.01), " ort=", e.global_position.snappedf(0.1), " Boeschung=", range(-3, 4).map(func(z): return main.h_at(R - 1, z)))
	await _pic("way_boeschung", Vector3(R + 6, 9, 7), Vector3(R - 1, 3, 0))


func _pic(n: String, from: Vector3, to: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(from, to)
	cam.make_current()
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
	cam.queue_free()
