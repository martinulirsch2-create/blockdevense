extends Node
## Bildschirmfotos: Ork-Bogenschütze (Stehen, Gehen, Schießen) und ob seine Pfeile treffen
## (nicht headless). SHOT_DIR = Zielordner.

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
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for npc in get_tree().get_nodes_in_group("inhabitants"):
		npc.hp = 1.0e6
	var p = main.player
	# freie Fläche suchen: flach um (30, 0)
	var cx := 0
	var cz := 12
	var gy: int = main.h_at(cx, cz)
	for t in get_tree().get_nodes_in_group("harvest_wood") + get_tree().get_nodes_in_group("harvest_stone"):
		if Vector2(t.global_position.x - cx, t.global_position.z - cz).length() < 25:
			t.free()
	# 1) stehend, aus der Nähe (der Ork schaut zur Kamera)
	var e = main._spawn_enemy("orc_archer", Vector3(cx + 0.5, gy + 0.3, cz + 0.5))
	e.set_physics_process(false)
	e.rotation.y = 0.0   # Blick nach +Z
	var anims: Array = Array(e.anim.get_animation_list()) if e.anim else []
	print("TEST orc_archer anims=", anims, " hp=", e.hp, " name=", e.STATS[e.kind].name)
	p.global_position = Vector3(cx + 0.5, gy + 1.0, cz + 4.0)
	p.look_at(Vector3(cx + 0.5, gy + 1.0, cz + 0.5))
	p.set_physics_process(false)
	e.anim.play("idle")
	await _shot("archer_idle", 0.8)
	# 2) seitlich: gehen
	p.global_position = Vector3(cx + 4.0, gy + 1.0, cz + 0.8)
	p.look_at(Vector3(cx + 0.5, gy + 0.9, cz + 0.5))
	e.anim.play("walk")
	await _shot("archer_walk_a", 0.25)
	await _shot("archer_walk_b", 0.2)
	# 3) schießen
	e.anim.play("attack")
	await _shot("archer_attack_draw", 0.62)
	await _shot("archer_attack_release", 0.18)
	# 4) echtes Verhalten: Spieler steht 14 m weg, Ork kommt näher und schießt
	p.set_physics_process(true)
	e.set_physics_process(true)
	p.global_position = Vector3(cx + 0.5, gy + 1.0, cz + 13.0)
	p.hp = 100.0
	e.provoked = 999.0   # auf den Spieler schießen statt auf die Bewohner
	var arrows := [0]
	get_tree().node_added.connect(func(n): if n is Area3D and "source" in n and n.source == e: arrows[0] += 1)
	var seen := {}
	var start_pos: Vector3 = e.global_position
	var side_max := 0.0
	for i in 36:   # 9 s: welche Animationen, wie weit seitlich
		await get_tree().create_timer(0.25).timeout
		seen[e.anim.current_animation] = true
		side_max = maxf(side_max, absf((e.global_position - start_pos).dot(e.global_transform.basis.x)))
	print("TEST strafe anims=", seen.keys(), " side_max=", snappedf(side_max, 0.1))
	print("TEST shots=", arrows[0], " player_hp=", p.hp, " dist=", e.global_position.distance_to(p.global_position), " anim=", e.anim.current_animation)
	p.global_position = Vector3(cx + 6.0, gy + 2.0, cz + 10.0)
	p.look_at(e.global_position + Vector3.UP)
	await _shot("archer_in_game", 0.3)
	print("SHOT done")
	get_tree().quit()
