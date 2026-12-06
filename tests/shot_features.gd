extends Node
## Prüft und fotografiert: Axt (nur sie fällt Bäume), Haltbarkeit, Fallschaden, Bogen spannen,
## Abklingkreis, Höhlen ohne Klippen, Hügel und Burgberge. SHOT_DIR = Zielordner.

var dir := ""
var main: Node3D


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	var p = main.player
	p.hp = 100.0
	# Welt: Burgen auf Bergen, Hügel, Höhlen
	for c in main.caves:
		print("TEST castle at ", c.center, " h=", c.h, " dist=", int(Vector2(c.center).length()))
	var peaks := []
	for z in range(-main.HALF, main.HALF, 8):
		for x in range(-main.HALF, main.HALF, 8):
			peaks.append(main.h_at(x, z))
	peaks.sort()
	print("TEST heights p50=", peaks[peaks.size() / 2], " p90=", peaks[int(peaks.size() * 0.9)], " p99=", peaks[int(peaks.size() * 0.99)], " max=", peaks[-1])
	for m in main.mines:
		var worst := 0
		var lowest := 999
		for q in m.cells:
			if q in m.hall:
				continue
			worst = maxi(worst, m.cells[q].y - m.cells[q].x)
		for q in m.cells:
			lowest = mini(lowest, m.h0 + m.cells[q].x)
		print("TEST mine h0=", m.h0, " tallest_tube_column=", worst, " lowest_floor=", lowest)
	# Axt ist ein Gegenstand, nur sie fällt Bäume
	Game.give_axe()
	var tree: Node = null
	var bd := INF
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var d: float = t.global_position.distance_to(p.global_position)
		if d < bd:
			bd = d
			tree = t
	print("TEST axe_items=", Game.count("axe"), " sword_chops=", tree.chop("sword", true), " fist_chops=", tree.chop("", true), " axe_chops=", tree.chop("axe", true),
		" axe_bp=", Game.BLUEPRINTS.has("axe"), " merchant_plans=", load("res://scripts/merchant.gd").PLANS.size())
	# Haltbarkeit
	Game.add_item("pickaxe", 2)
	Game.use_tool("pickaxe", 100)
	var mid: float = Game.durability("pickaxe")
	Game.use_tool("pickaxe", 60)
	print("TEST durability mid=", snappedf(mid, 0.01), " picks_after_break=", Game.count("pickaxe"), " fresh=", Game.durability("pickaxe"))
	Game.put_in_hotbar("pickaxe")
	Game.use_tool("pickaxe", 120)
	await _shot("feat_hotbar_wear", 0.3)
	# Fallschaden: 3 Blöcke harmlos, 12 Blöcke tut weh
	var gx := 6
	var gz := 6
	p.global_position = Vector3(gx + 0.5, main.h_at(gx, gz) + 3.2, gz + 0.5)
	await get_tree().create_timer(1.5).timeout
	var hp3: float = p.hp
	p.global_position = Vector3(gx + 0.5, main.h_at(gx, gz) + 12.2, gz + 0.5)
	await get_tree().create_timer(2.0).timeout
	print("TEST fall hp_after_3=", snappedf(hp3, 0.1), " hp_after_12=", snappedf(p.hp, 0.1))
	p.hp = 100.0
	# Bogen spannen und schießen (wie gedrückt halten)
	Game.add_item("bow", 1)
	Game.add_item("arrow", 10)
	Game.put_in_hotbar("bow")
	p.global_position = Vector3(0.5, main.h_at(0, 6) + 0.2, 6.5)
	p.rotation.y = 0.0
	p.cam.rotation.x = 0.05
	await get_tree().create_timer(0.5).timeout
	var st0: float = p.stamina
	Input.action_press("attack")
	p._attack()
	await get_tree().create_timer(0.5).timeout
	var half: float = p.draw_frac()
	await _shot("feat_bow_drawing", 0.6)
	var full: float = p.draw_frac()
	var st1: float = p.stamina
	Input.action_release("attack")
	await get_tree().create_timer(0.1).timeout
	print("TEST bow half=", snappedf(half, 0.01), " full=", snappedf(full, 0.01), " arrows_left=", Game.count("arrow"), " stamina ", int(st0), "->", int(st1), "->", int(p.stamina),
		" cooldown=", snappedf(p.cooldown_frac(), 0.01), " sway_skill0=", snappedf(p.sway.length(), 0.001))
	await _shot("feat_bow_cooldown", 0.05)
	# Burg auf dem Berg von oben
	var c0: Dictionary = main.caves[0]
	p.set_physics_process(false)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(c0.center.x + 70, c0.h + 45, c0.center.y + 70)
	cam.look_at(Vector3(c0.center.x, c0.h, c0.center.y))
	cam.far = 800
	cam.current = true
	await _shot("feat_castle_mountain", 1.5)
	cam.global_position = Vector3(0, 140, 0)
	cam.look_at(Vector3(60, 0, 60))
	await _shot("feat_hills", 1.5)
	print("TEST DONE")
	get_tree().quit()
