extends Node
## Prüft: langsameres Leveln, Höhlenarten (Stein/Kupfer/Eisen), Wellennamen,
## Reh am Wasser, großer Hase, Schattengeist wird unsichtbar. Nicht headless. SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	print("TEST skill_need lv1=", Game.skill_need(1), " lv10=", Game.skill_need(10))
	for i in main.mines.size():
		var m: Dictionary = main.mines[i]
		var items := {}
		for v in get_tree().get_nodes_in_group("mine_veins"):
			if v.get_meta("mine") == i:
				items[v.item] = items.get(v.item, 0) + 1
		print("TEST mine ", i, " name=", m.name, " ore=", m.ore, " dist=", snappedf(Vector2(m.path[0]).length(), 1.0), " veins=", items)
	var names := []
	for n in range(1, 16):
		names.append(main.wave_name(n))
	print("TEST wave_names=", names)
	for e in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("animals"):
		e.free()
	var p = main.player
	var y: float = main.CAMP_H
	# Größe: Hase neben Reh
	var deer = CharacterBody3D.new()
	deer.set_script(main.AnimalScript)
	deer.setup("deer")
	deer.position = Vector3(1.5, main.h_at(1, 14) + 0.3, 14.0)
	deer.rotation.y = PI / 2
	main.add_child(deer)
	var hare = CharacterBody3D.new()
	hare.set_script(main.AnimalScript)
	hare.setup("rabbit")
	hare.position = Vector3(-0.5, main.h_at(0, 14) + 0.3, 14.0)
	hare.rotation.y = PI / 2
	main.add_child(hare)
	for a in [deer, hare]:
		a.set_physics_process(false)
	p.global_position = Vector3(0.5, main.h_at(0, 10) + 0.2, 10.0)
	p.rotation.y = PI
	await _shot("hare_size", 1.0)
	print("TEST hare scale=", hare.body.scale.x)
	deer.queue_free()
	hare.queue_free()
	# Reh am See: Spieler scheucht es aufs Wasser zu
	var l: Dictionary = main.lakes[0]
	var c := Vector3(l.center.x, 0, l.center.y)
	var away := Vector3(1, 0, 0)
	var shore: Vector3 = c + away * (l.r + 1.5)
	var d2 = CharacterBody3D.new()
	d2.set_script(main.AnimalScript)
	d2.setup("deer")
	d2.position = Vector3(shore.x, main.h_at(floori(shore.x), floori(shore.z)) + 0.5, shore.z)
	main.add_child(d2)
	await get_tree().process_frame
	var start: Vector3 = d2.global_position
	var max_wet := 0
	for t in 40:   # 4 s lang den Spieler vom Land her nahe halten
		var pp: Vector3 = d2.global_position + away * 4.0
		p.global_position = Vector3(pp.x, main.h_at(floori(pp.x), floori(pp.z)) + 0.2, pp.z)
		await get_tree().create_timer(0.1).timeout
		if main.water_level(d2.global_position.x, d2.global_position.z) > -INF:
			max_wet += 1
	print("TEST deer_water moved=", snappedf(start.distance_to(d2.global_position), 0.1), " frames_in_water=", max_wet)
	d2.queue_free()
	# Schattengeist
	p.global_position = Vector3(0.5, main.h_at(0, 10) + 0.2, 10.0)
	p.rotation.y = PI
	var w = main._spawn_enemy("wraith", Vector3(0.5, main.h_at(0, 15) + 0.3, 15.0))
	w.cloak_cd = 1.0
	w.speed = 0.01
	await _shot("wraith_visible", 0.5)
	await get_tree().create_timer(1.2).timeout
	await _shot("wraith_cloaked", 0.4)
	print("TEST wraith cloak_t=", snappedf(w.cloak_t, 0.1), " alpha=", snappedf(w.cloak_alpha, 0.01), " label=", w.label.visible)
	await get_tree().create_timer(4.0).timeout
	print("TEST wraith after alpha=", snappedf(w.cloak_alpha, 0.01))
	print("TEST DONE")
	get_tree().quit()
