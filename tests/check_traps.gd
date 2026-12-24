extends Node
## Fallgrube, Fangnetz, Stammfalle: auslösen, festhalten, Schaden, neu stellen. Bilder s_trap_*.jpg
var m
var cam: Camera3D


func shot(n: String, at: Vector3, off: Vector3) -> void:
	cam.global_position = at + off
	cam.global_position.y = maxf(cam.global_position.y, m.ground_y(cam.global_position.x, cam.global_position.z) + 0.6)
	cam.look_at(at)
	cam.current = true
	await get_tree().create_timer(0.12).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_trap_%s.jpg" % n)


func put(id: String, x: int, z: int, rot := 0) -> Node3D:
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x - x - 1, t.global_position.z - z - 1).length() < 7.0:
				t.queue_free()
	var c := Vector3i(x, 0, z)
	c.y = m.anchor_height(id, c)
	print("TEST Platz ", id, " ", m.can_place(id, c, Vector3(0, 500, 0), false, rot))
	m.place_structure(id, c, rot)
	return m.structures[c]


func dig_pit(x: int, z: int, deep: int) -> Node3D:
	var h: int = m.h_at(x, z)
	for dx in range(-1, 3):
		for dz in range(-1, 3):
			m._dig_apply(x + dx, z + dz, h)
	var c := Vector3i(x, h - 1, z)
	print("TEST ohne Loch ", m.pit_why(c))
	for dx in 2:
		for dz in 2:
			m._dig_apply(x + dx, z + dz, h - deep)
	print("TEST Grube ", m.pit_why(c), " gefunden ", m.pit_spot(Vector3(x + 0.3, h - 2, z + 1.4)) == c, " Platz ", m.can_place("pit_trap", c, Vector3(0, 500, 0)))
	m.place_structure("pit_trap", c, 0)
	return m.structures[c]


func orc(kind: String, p: Vector3) -> Node3D:
	var e = m._spawn_enemy(kind, Vector3(p.x, m.ground_y(p.x, p.z) + 0.2, p.z))
	return e


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	add_child(cam)
	await get_tree().create_timer(2.5).timeout
	m.hour = 11.0
	m.player.global_position = Vector3(0, m.ground_y(0, 30) + 1, 30)
	var pit = dig_pit(-14, 24, 3)
	var net = put("net_trap", -8, 24)
	var logs = put("log_trap", 12, 22)
	await get_tree().create_timer(0.5).timeout
	await shot("grube_zu", pit.global_position, Vector3(1.6, 1.8, 2.2))
	await shot("netz_zu", net.global_position, Vector3(1.6, 1.8, 2.2))
	await shot("staemme", logs.global_position + Vector3.UP * 0.7, Vector3(2.2, 1.4, 3.4))
	var a = orc("orc", pit.global_position)
	a.global_position = pit.global_position + Vector3.UP * 0.4
	var a0: float = a.hp
	var b = orc("orc", net.global_position)
	var b2 = orc("orc", net.global_position + Vector3(1.8, 0, 0))
	await get_tree().create_timer(0.7).timeout
	print("TEST Grube ausgelöst ", pit.get_meta("sprung", false), " Schaden ", a0 - a.hp, " tief ", a.global_position.y - pit.global_position.y)
	print("TEST Netz ausgelöst ", net.get_meta("sprung", false), " fest ", b.has_node("Held"), " ", b2.has_node("Held"))
	var p0: Vector3 = b.global_position
	await shot("grube_ork", pit.global_position + Vector3.UP * 0.4, Vector3(1.8, 1.9, 2.4))
	await shot("netz_ork", net.global_position + Vector3.UP * 0.8, Vector3(1.8, 1.6, 2.8))
	await get_tree().create_timer(2.0).timeout
	print("TEST Netz hält ", p0.distance_to(b.global_position) < 0.3)
	a.queue_free()
	await get_tree().create_timer(0.1).timeout
	await shot("grube_leer", pit.global_position, Vector3(0.9, 1.9, 1.3))
	var foes := []
	var z: Vector3 = logs.global_transform.basis.z
	for i in 3:
		foes.append(orc("orc", logs.global_position + z * (7.0 + i * 1.5)))
	var h0: Array = foes.map(func(e): return e.hp)
	await get_tree().create_timer(0.55).timeout
	await shot("rollt", logs.global_position + z * 3.0 + Vector3.UP * 0.4, logs.global_transform.basis.x * 6.0 + Vector3.UP * 2.4 + z * 3)
	await get_tree().create_timer(3.0).timeout
	print("TEST Stämme Schaden ", range(3).map(func(i): return h0[i] - foes[i].hp if is_instance_valid(foes[i]) else h0[i]), " vorn ", logs.get_node("Trap")._logs.map(func(l): return snappedf(l.n.global_position.distance_to(logs.global_position), 0.1)))
	print("TEST ", net.get_prompt(), " | ", logs.get_prompt())
	Game.add_item("stick", 10)
	net.interact(m.player)
	print("TEST neu gestellt ", not net.get_meta("sprung", true), " Stöcke ", Game.count("stick"))
	print("TEST Netz weg nach Ablauf warten")
	await get_tree().create_timer(5.0).timeout
	print("TEST frei ", not b.has_node("Held") if is_instance_valid(b) else "tot")
	# Gegner läuft über eine frische Decke, der Spieler bricht ein
	var p2 = dig_pit(-20, 30, 2)
	await get_tree().create_timer(0.3).timeout
	print("TEST Weg über die Decke ", m._enemy_col(Vector2i(-20, 30))[0] == p2.cells[0].y + 1)
	m.player.global_position = p2.global_position + Vector3(0, 0.6, 0)
	await get_tree().create_timer(1.2).timeout
	print("TEST Spieler eingebrochen ", p2.get_meta("sprung", false), " tief ", m.player.global_position.y - p2.global_position.y)
	await shot("grube_bruch", p2.global_position, Vector3(1.6, 2.0, 2.2))
	Game.add_item("wood", 20)
	logs.get_node("Trap")._logs.clear()
	logs.interact(m.player)
	await get_tree().create_timer(9.0).timeout
	print("TEST Nachfüllen ", logs.get_prompt(), " noch offen ", logs.get_meta("sprung", false))
	await shot("nachfuellen", logs.global_position + Vector3.UP * 0.7, Vector3(2.2, 1.4, 3.4))
	await get_tree().create_timer(6.0).timeout
	print("TEST scharf ", not logs.get_meta("sprung", true))
	get_tree().quit()
