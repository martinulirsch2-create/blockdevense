extends Node
## Sichtbarer Test: Burg (Luftbild + Tor + Hof), Feindlager, Spiralhöhle (oben + innen).
## SHOT_DIR = Zielordner.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	var p = main.player
	p.set_physics_process(false)
	print("TEST castles ", main.caves.map(func(c): return [c.center, int(Vector2(c.center).length())]))
	print("TEST camps ", main.camps.map(func(c): return [c.center, int(Vector2(c.center).length()), c.guards.size()]))
	print("TEST mines ", main.mines.map(func(m): return [m.start, m.path.size(), m.cells.size()]))
	print("TEST enemies total ", get_tree().get_nodes_in_group("enemies").size())
	var cv: Dictionary = main.caves[0]
	var c := Vector3(cv.center.x + 0.5, cv.h, cv.center.y + 0.5)
	var to_camp := -Vector3(c.x, 0, c.z).normalized()
	var side := Vector3(-to_camp.z, 0, to_camp.x)
	p.global_position = c + to_camp * 30.0 + Vector3.UP * 3.0
	await get_tree().create_timer(0.5).timeout
	p.cam.global_position = c + to_camp * 34.0 + side * 20.0 + Vector3.UP * 24.0
	p.cam.look_at(c + Vector3.UP * 4.0)
	await get_tree().create_timer(1.5).timeout
	_shot("castle_air")
	p.cam.global_position = c + to_camp * 22.0 + side * 3.0 + Vector3.UP * 2.5
	p.cam.look_at(c + Vector3.UP * 5.0)
	await get_tree().create_timer(0.4).timeout
	_shot("castle_gate")
	p.cam.global_position = c + to_camp * 9.0 + side * 8.0 + Vector3.UP * 6.5
	p.cam.look_at(c - to_camp * 4.0 + Vector3.UP * 3.0)
	await get_tree().create_timer(0.4).timeout
	_shot("castle_yard")
	# Feindlager
	var cp: Dictionary = main.camps[1]
	var cc := Vector3(cp.center.x + 0.5, cp.h, cp.center.y + 0.5)
	var o := -Vector3(cc.x, 0, cc.z).normalized()
	p.global_position = cc + o * 20.0 + Vector3.UP * 3.0
	await get_tree().create_timer(0.5).timeout
	p.cam.global_position = cc + o * 16.0 + Vector3(-o.z, 0, o.x) * 6.0 + Vector3.UP * 9.0
	p.cam.look_at(cc)
	await get_tree().create_timer(1.0).timeout
	_shot("enemy_camp")
	# Spiralhöhle: von oben und innen
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var m: Dictionary = main.mines[0]
	var mc := Vector3(m.center.x, m.h0, m.center.y)
	p.global_position = mc + Vector3.UP * 3.0
	p.cam.global_position = mc + Vector3(14, 30, 14)
	p.cam.look_at(mc)
	await get_tree().create_timer(1.0).timeout
	_shot("mine_top")
	var q: Vector2i = m.path[int(m.path.size() * 0.4)]
	var q2: Vector2i = m.path[int(m.path.size() * 0.4) + 6]
	var a: Vector3 = main._cell_point(m, q)
	var b: Vector3 = main._cell_point(m, q2)
	p.cam.global_position = a + Vector3.UP * 1.6
	p.cam.look_at(b + Vector3.UP * 1.0)
	await get_tree().create_timer(0.4).timeout
	_shot("mine_tube")
	var hc: Vector2i = m.path[-1]
	var e2: Vector3 = main._cell_point(m, m.path[-12])
	p.cam.global_position = e2 + Vector3.UP * 1.7
	p.cam.look_at(main._cell_point(m, hc) + Vector3.UP * 0.5)
	await get_tree().create_timer(0.4).timeout
	_shot("mine_hall")
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
