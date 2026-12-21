extends Node
## Geländer, Treppe, Hängebrücke, Hurde, Wandfackel, Wurfsteine, Rundturm: von Hand setzen, begehen, werfen, speichern (SHOT_DIR).
var main
var p


func _shot(n: String) -> void:
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _cam(from: Vector3, to: Vector3) -> void:
	p.velocity = Vector3.ZERO
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	p.cam.rotation = Vector3.ZERO
	p.cam.look_at(to)


func _clear(c: Vector2, r: float) -> void:
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - c.x, t.global_position.z - c.y).length() < r:
				t.free()


## Bauwerk in die Hand, zielen, klicken. Gibt das Bauwerk zurück.
func _hand(id: String, eye: Vector3, at: Vector3, shot := "") -> Node:
	Game.unlock_blueprint(id)
	Game.held_bp = ""
	Game.hotbar[0] = id
	Game.selected = 0
	Game.hotbar_changed.emit()
	p.set_physics_process(true)
	_cam(eye - Vector3(0, p.cam.position.y, 0), at)
	for k in 3:
		await get_tree().physics_frame
	p.set_physics_process(false)
	if shot != "":
		await _shot(shot)
	var ok: bool = p.ghost_ok
	var c: Vector3i = p.ghost_cell
	p._place()
	var s = main.structures.get(c)
	print("TEST hand ", id, " ok=", ok, " cell=", c, " placed=", s != null and s.id == id)
	return s


func _walk(from: Vector3, to: Vector3, n := 200) -> float:
	p.hp = 100.0
	p.set_physics_process(true)
	p.velocity = Vector3.ZERO
	p.global_position = from
	p.look_at(Vector3(to.x, from.y, to.z))
	Input.action_press("move_forward")
	var best := INF
	for i in n:
		await get_tree().physics_frame
		best = minf(best, p.global_position.distance_to(to))
		if i % 60 == 0:
			print("TEST   walk ", i, " ", p.global_position.snappedf(0.01), " floor=", p.is_on_floor(), " wall=", p.is_on_wall())
		if best < 0.5:
			break
	Input.action_release("move_forward")
	p.set_physics_process(false)
	return snappedf(best, 0.1)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	p = main.player
	p.hud.hide()
	p.set_physics_process(false)
	for it in ["stick", "nail", "plank", "wood", "stone", "stone_brick", "beam", "iron", "hide"]:
		Game.add_item(it, 400)
	var x := 22
	var z := 4
	_clear(Vector2(x + 10, z), 24)
	var g := 0
	for i in 24:
		g = maxi(g, main.h_at(x + i, z))
	# zwei Mauern, dazwischen Balkengang; daneben zwei Pfeiler für die Hängebrücke
	for i in [0, 6]:
		for y in range(main.h_at(x + i, z), g + 3):
			main.place_structure("stone_block", Vector3i(x + i, y, z), 0)
	for i in [9, 20]:
		for y in range(main.h_at(x + i, z), g + (4 if i == 9 else 6)):
			main.place_structure("stone_block", Vector3i(x + i, y, z), 0)
	var top := g + 3
	var pl: Dictionary = main.beam_plan(Vector3i(x, top - 1, z), Vector3i(x + 6, top - 1, z), Vector3.ZERO)
	main.place_structure("beam", pl.cell, pl.rot)
	preload("res://tests/high_set.gd").floor_on(main, pl.cell)
	await get_tree().physics_frame
	var o := Vector3(x, top, z)
	await _hand("railing", o + Vector3(1.5, 2.2, 3.4), o + Vector3(1.5, 0.0, 0.8), "h_rail_ghost")
	await _hand("railing", o + Vector3(1.5, 2.2, -2.4), o + Vector3(1.5, 0.0, 0.2))
	await _hand("railing", o + Vector3(2.5, 2.2, 3.4), o + Vector3(2.5, 0.0, 0.8))
	print("TEST rail mask=", main.structures[Vector3i(x + 1, top, z)].get_meta("hb"))
	for i in [3, 4]:
		await _hand("hoarding", o + Vector3(i + 0.5, 2.0, -2.6), o + Vector3(i + 0.5, 0.0, 0.3), "h_hoard_ghost" if i == 3 else "")
	var st = await _hand("stairs", o + Vector3(-3.0, 0.2, 2.5), o + Vector3(0, -1.0, 0.5), "h_stairs_ghost")
	var tc = await _hand("torch", o + Vector3(-1.4, -0.6, 2.8), o + Vector3(0.5, -1.0, 1.0), "h_torch_ghost")
	await _hand("stone_pile", o + Vector3(5.5, 2.0, -2.4), o + Vector3(5.5, 0.0, 0.4))
	_cam(o + Vector3(1.0, 1.2, 6.5), o + Vector3(2.5, -0.5, 0.5))
	await _shot("h_gang")
	_cam(o + Vector3(4.5, 1.8, -5.0), o + Vector3(3.5, 0.6, 0.5))
	await _shot("h_gang_back")
	_cam(o + Vector3(-1.8, -1.6, 2.6), o + Vector3(0.5, -0.9, 0.9))
	await _shot("h_torch")
	main.hour = 23.0
	await get_tree().create_timer(0.5).timeout
	await _shot("h_torch_night")
	main.hour = 11.0
	# Hängebrücke: zwei Klicks
	var a := Vector3i(x + 9, g + 3, z)
	var b := Vector3i(x + 20, g + 5, z)
	Game.unlock_blueprint("rope_bridge")
	Game.research["rope_bridges"] = true
	Game.hotbar[0] = "rope_bridge"
	Game.hotbar_changed.emit()
	p.set_physics_process(true)
	_cam(Vector3(a) + Vector3(0.5, 1.1, 0.5) + Vector3(-2.0, 0.6, 0.6), Vector3(a) + Vector3(0.5, 1.0, 0.5))
	for k in 3:
		await get_tree().physics_frame
	p._place()
	_cam(Vector3(a) + Vector3(0.5, 1.05, 0.5), Vector3(b) + Vector3(0.1, 0.5, 0.5))
	for k in 3:
		await get_tree().physics_frame
	var rp: Dictionary = main.high.rope_plan(p.line_start, p.beam_end, p.global_position)
	print("TEST rope start=", p.line_start == a, " end=", p.beam_end == b, " why='", rp.why, "' n=", rp.n, " cost=", main.high.rope_cost(rp.n))
	p.set_physics_process(false)
	await _shot("h_rope_ghost")
	p.global_position = Vector3(a) + Vector3(-3, 2, 4)
	p._place()
	var rope = main.structures.get(rp.cell)
	print("TEST rope placed=", rope != null and rope.id == "rope_bridge")
	_cam(Vector3(a) + Vector3(4.0, 1.5, 8.5), Vector3(a) + Vector3(5.5, 0.6, 0.5))
	await _shot("h_rope")
	print("TEST rope walk rest=", await _walk(Vector3(a) + Vector3(0.5, 1.1, 0.5), Vector3(b) + Vector3(0.5, 1.0, 0.5), 900))
	_cam(Vector3(a) + Vector3(0.2, 1.1, 0.5), Vector3(b) + Vector3(0.5, 1.5, 0.5))
	await _shot("h_rope_on")
	# Treppe hoch
	if st != null:
		var si: Dictionary = main.high._stairs_info(st.cells[0], st.get_meta("hb"))
		var d: Vector3 = Basis(Vector3.UP, si.yaw).x
		print("TEST stairs n=", si.n, " walk rest=", await _walk(si.pos - d * (si.n + 0.8) + Vector3(0, si.bot + 0.3, 0), si.pos + d * 0.5 + Vector3(0, si.top, 0), 700))
	# Rundturm
	var tx := x + 8
	var tz := z + 12
	_clear(Vector2(tx, tz), 14)
	Game.unlock_blueprint("round_tower")
	var tcell := Vector3i(tx, main.anchor_height("round_tower", Vector3i(tx, 0, tz)), tz)
	print("TEST tower can=", main.can_place("round_tower", tcell, Vector3.ZERO))
	main.place_structure("round_tower", tcell, 0)
	var tw = main.structures[tcell]
	var tp: Vector3 = tw.position
	_cam(tp + Vector3(6.0, 1.5, 9.0), tp + Vector3(0, 3.4, 0))
	await _shot("h_tower")
	_cam(tp + Vector3(0, 8.6, 4.5), tp + Vector3(0, 6.0, 0))
	await _shot("h_tower_top")
	p.set_physics_process(true)
	p.global_position = tp + Vector3(0, 0.3, 2.1)
	p.look_at(p.global_position + Vector3(0, 0, -1))
	Input.action_press("move_forward")
	for i in 240:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	print("TEST tower climbed y=", snappedf(p.global_position.y - tp.y, 0.01), " z=", snappedf(p.global_position.z - tp.z, 0.1))
	p.set_physics_process(false)
	print("TEST tower ballista can=", main.can_place("ballista", tcell + Vector3i(1, 6, 0), Vector3.ZERO), " corner=", main.can_place("ballista", tcell + Vector3i(0, 6, 0), Vector3.ZERO))
	# Steine nehmen und aus der Hurde werfen
	var pile = main.structures[Vector3i(x + 5, top, z)]
	print("TEST pile ", pile.get_prompt())
	pile.interact(p)
	print("TEST cobble=", Game.count("cobble"), " pile=", pile.get_meta("stones"), " hand=", Game.selected_item())
	var oz: float = z + 0.9 + (o.y + 0.75 - main.ground_y(x + 3.5, z + 5.0)) / 0.8   # flach genug für den Schlitz der Hurde
	var orc = main._spawn_enemy("orc", Vector3(x + 3.5, main.ground_y(x + 3.5, oz), oz))
	orc.set_physics_process(false)
	var hp0: float = orc.hp
	await get_tree().physics_frame
	_cam(o + Vector3(3.5, 0.05, 0.35), orc.global_position + Vector3(0, 0.9, 0))
	await _shot("h_throw")
	p._attack()
	for i in 60:
		await get_tree().physics_frame
	print("TEST stone hit orc ", hp0, " -> ", orc.hp if is_instance_valid(orc) else 0.0, " left=", Game.count("cobble"))
	# neu setzen wie beim Laden
	var same := true
	for s in [st, tc, rope, main.structures[Vector3i(x + 1, top, z)], main.structures[Vector3i(x + 3, top, z)]]:
		if s == null:
			same = false
			continue
		var was := [s.id, s.cells[0], s.get_meta("hb"), s.position, s.rotation.y, s.cells.size()]
		main.structures.erase(was[1])
		for c in s.cells:
			main.structures.erase(c)
		s.free()
		main.place_structure(was[0], was[1], was[2])
		var t = main.structures[was[1]]
		if not t.position.is_equal_approx(was[3]) or not is_equal_approx(t.rotation.y, was[4]) or t.cells.size() != was[5]:
			same = false
			print("TEST differs ", was, " ", t.position, t.cells.size())
	print("TEST reload same=", same)
	# Balken weg: alles darauf fällt; Pfeiler weg: Hängebrücke fällt; Fackel fällt mit der Säule
	main.remove_structure(main.structures[pl.cell])
	main.remove_structure(main.structures[b])
	main.remove_structure(main.structures[tc.cells[0] + Vector3i(0, 0, -1)] if is_instance_valid(tc) else main.structures[Vector3i(x, top - 2, z)])
	await get_tree().create_timer(0.6).timeout
	_cam(o + Vector3(1.0, 1.2, 6.5), o + Vector3(2.5, -0.5, 0.5))
	await _shot("h_fall")
	await get_tree().create_timer(1.2).timeout
	var left := {}
	for s in get_tree().get_nodes_in_group("structures"):
		left[s.id] = int(left.get(s.id, 0)) + 1
	print("TEST left=", left, " walltorch gone=", not is_instance_valid(tc))
	p.hud.show()
	p.hud.open_research(null)
	await _shot("h_research")
	print("TEST DONE")
	get_tree().quit()
