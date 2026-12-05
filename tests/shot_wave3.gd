extends Node
## Sichtbarer Test (nicht headless): neue Gegner-Modelle, Feuerball des Ork-Häuptlings,
## Rammbock zerbricht an der Palisade, Wegsuche (drumherum oder durch die Mauer).
## SHOT_DIR = Zielordner der Bilder.

var dir := ""
var main: Node3D
var p: Node3D
var ram_spot := Vector2i(9999, 9999)


func _shot(name: String, wait := 0.0) -> void:
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ground(x: int, z: int) -> float:
	return main.h_at(x, z)


## Flache, freie Stelle (w x d Blöcke) suchen, Mitte zurückgeben.
func _flat(w: int, d: int, avoid := Vector2i(9999, 9999)) -> Vector2i:
	main._nav_obstacles()
	for r in range(12, 90, 3):
		for k in 24:
			var a := k * TAU / 24.0
			var c := Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
			if c.distance_to(avoid) < 30:
				continue
			var h: int = main.h_at(c.x, c.y)
			var ok := true
			for x in range(c.x - w / 2, c.x + w / 2 + 1):
				for z in range(c.y - d / 2, c.y + d / 2 + 1):
					if main.h_at(x, z) != h or main.nav_obst.has(Vector2i(x, z)) or main.structures.has(Vector3i(x, h, z)):
						ok = false
						break
				if not ok:
					break
			if ok:
				return c
	return Vector2i(0, 20)


func _clear() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	_clear()
	p = main.player
	p.set_physics_process(false)
	await _lineup()
	await _fireball()
	await _ram()
	await _paths()
	print("TEST DONE")
	get_tree().quit()


func _place_player(at: Vector3, look: Vector3) -> void:
	p.global_position = at
	p.rotation.y = 0.0
	p.cam.look_at(look)


func _lineup() -> void:
	var kinds := ["orc", "ram", "chief", "cultist", "troll", "wraith", "wolf", "rat", "spider"]
	var base := Vector3(0, 0, 14)
	for i in kinds.size():
		var x := (i - 4) * 2.6
		var pos := Vector3(x, _ground(floori(x), floori(base.z)) + 0.1, base.z)
		var e = main._spawn_enemy(kinds[i], pos)
		e.set_physics_process(false)
		e.global_position = pos
		e.rotation.y = PI   # zur Kamera
	_place_player(Vector3(0, _ground(0, 3) + 0.2, 3), Vector3(0, main.CAMP_H + 1.6, 14))
	await _shot("lineup", 1.2)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.kind in ["orc", "chief", "ram"]:
			e.global_position.x = {"orc": -2.6, "chief": 0.0, "ram": 3.0}[e.kind]
		else:
			e.queue_free()
	_place_player(Vector3(0, _ground(0, 9) + 0.2, 9), Vector3(0, main.CAMP_H + 1.5, 14))
	await _shot("lineup_close", 0.8)
	_clear()


func _fireball() -> void:
	var c := _flat(10, 22)
	var gy: float = _ground(c.x, c.y)
	var pos := Vector3(c.x + 0.5, _ground(c.x, c.y + 8) + 0.1, c.y + 8.5)
	var ch = main._spawn_enemy("chief", pos)
	ch.set_physics_process(false)
	ch.global_position = pos
	ch.rotation.y = PI
	p.global_position = Vector3(c.x + 0.5, _ground(c.x, c.y - 6) + 0.2, c.y - 5.5)
	p.cam.global_position = Vector3(c.x + 11, gy + 3.5, c.y + 1)
	p.cam.look_at(Vector3(c.x, gy + 2.2, c.y + 1))
	var hp0: float = p.hp
	ch._fire(p)
	await _shot("chief_cast", 0.45)
	await _shot("fireball_fly", 0.3)
	await _shot("fireball_fly2", 0.25)
	await _shot("fireball_hit", 0.35)
	await _shot("fireball_hit2", 0.25)
	print("TEST fireball player_hp ", hp0, " -> ", p.hp)
	_clear()
	await get_tree().create_timer(1.5).timeout


## Palisadenreihe quer, Rammbock läuft dagegen und zerbricht.
func _ram() -> void:
	var c := _flat(16, 22)
	ram_spot = c
	print("TEST ram spot ", c)
	var z0 := c.y - 5
	var walls: Array = []
	for x in range(c.x - 6, c.x + 7):
		main.place_structure("palisade", Vector3i(x, main.h_at(x, z0), z0), 0)
		walls.append(main.structures.get(Vector3i(x, main.h_at(x, z0), z0)))
	var pos := Vector3(c.x + 0.5, _ground(c.x, z0 + 9) + 0.2, z0 + 9.5)
	var r = main._spawn_enemy("ram", pos)
	r.global_position = pos
	var gy: float = _ground(c.x, z0)
	p.global_position = Vector3(c.x + 30, gy + 0.2, z0)
	r.set_physics_process(false)
	r._loop("walk", 1.0)
	p.cam.global_position = r.global_position + Vector3(-4.5, 2.0, 1.5)   # rechte Seite (Stamm)
	p.cam.look_at(r.global_position + Vector3(0, 1.1, 0.3))
	await _shot("ram_side", 0.6)
	p.cam.global_position = r.global_position + Vector3(-3.0, 2.2, -4.5)
	p.cam.look_at(r.global_position + Vector3(0, 1.1, 0.3))
	await _shot("ram_back", 0.3)
	r.set_physics_process(true)
	p.cam.global_position = Vector3(c.x + 7, gy + 2.5, z0 + 6)
	p.cam.look_at(Vector3(c.x, gy + 1.2, z0 + 5))
	await _shot("ram_walk", 1.0)
	var t := 0.0
	while t < 15.0 and is_instance_valid(r) and not r.ram_broken:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	await _shot("ram_broken", 0.25)
	var orcs := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == "orc")
	var broken := 0
	for w in walls:
		if not is_instance_valid(w):
			broken += 1
	print("TEST ram broken=", is_instance_valid(r) and r.ram_broken, " after=", snappedf(t, 0.1), "s orcs=", orcs.size(), " walls_destroyed=", broken)
	for o in orcs:
		print("TEST club on orc=", o.model.find_children("*", "BoneAttachment3D", true, false).size())
	await _shot("ram_orcs", 1.2)
	_clear()
	for w in walls:
		if is_instance_valid(w):
			w.take_damage(99999.0)


## Mauer mit Lücke: Ork geht drumherum. Geschlossener Ring: Ork schlägt sich durch.
func _paths() -> void:
	var c := _flat(14, 22, ram_spot)
	print("TEST path spot ", c)
	var cx := c.x
	var cz := c.y + 4
	var ph: int = main.h_at(cx, cz)
	# Steinmauer quer (11 breit), Spieler dahinter
	var walls: Array = []
	for x in range(cx - 5, cx + 6):
		main.place_structure("stone_wall", Vector3i(x, main.h_at(x, cz - 3), cz - 3), 0)
		walls.append(main.structures.get(Vector3i(x, main.h_at(x, cz - 3), cz - 3)))
	p.global_position = Vector3(cx + 0.5, ph + 0.2, cz + 0.5)
	var o = main._spawn_enemy("orc", Vector3(cx + 0.5, main.h_at(cx, cz - 10) + 0.3, cz - 9.5))
	o.provoked = 999.0
	var r: Dictionary = main.enemy_path(o.global_position, p.global_position, 1.3, o.speed * 1.2 / o.damage)
	print("TEST path around: points=", r.pts.size(), " walls_on_path=", r.walls.filter(func(w): return w != null).size())
	p.cam.global_position = Vector3(cx + 9, ph + 9, cz - 4)
	p.cam.look_at(Vector3(cx, ph, cz - 3))
	await _shot("path_around_a", 2.5)
	await _shot("path_around_b", 2.5)
	var hurt := 0
	for w in walls:
		if is_instance_valid(w) and w.hp < w.max_hp:
			hurt += 1
	var d: float = Vector2(o.global_position.x - p.global_position.x, o.global_position.z - p.global_position.z).length()
	print("TEST around: dist_to_player=", snappedf(d, 0.1), " walls_hit=", hurt)
	_clear()
	for w in walls:
		if is_instance_valid(w):
			w.take_damage(99999.0)
	# geschlossener Palisadenring um den Spieler
	var ring: Array = []
	for x in range(-3, 4):
		for z in range(-3, 4):
			if absi(x) == 3 or absi(z) == 3:
				main.place_structure("palisade", Vector3i(cx + x, main.h_at(cx + x, cz + z), cz + z), 0)
				ring.append(main.structures.get(Vector3i(cx + x, main.h_at(cx + x, cz + z), cz + z)))
	o = main._spawn_enemy("orc", Vector3(cx + 0.5, main.h_at(cx, cz - 10) + 0.3, cz - 9.5))
	o.provoked = 999.0
	r = main.enemy_path(o.global_position, p.global_position, 1.3, o.speed * 1.2 / o.damage)
	print("TEST path ring: points=", r.pts.size(), " walls_on_path=", r.walls.filter(func(w): return w != null).size())
	await _shot("path_ring", 6.0)
	hurt = 0
	for w in ring:
		if not is_instance_valid(w) or w.hp < w.max_hp:
			hurt += 1
	print("TEST ring: walls_hit=", hurt)
