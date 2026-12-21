extends "res://tests/mp_join.gd"
const X := 24


func _check() -> void:
	get_tree().create_timer(100.0).timeout.connect(get_tree().quit)
	var w = null
	while w == null or not w.has_method("save_data") or w.player == null:
		await get_tree().create_timer(0.5).timeout
		w = get_tree().current_scene
	w.player.set_physics_process(false)
	w.player.global_position = Vector3(X - 8, w.ground_y(X - 8, 3) + 0.2, 3)
	var h0 := {}
	var t := 0.0
	var bridge := false
	while t < 42.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if not bridge and get_tree().get_nodes_in_group("structures").any(func(s): return s.id == "rope_bridge" and s.has_meta("low")):
			bridge = true
			for z in range(-14, 15):
				h0[z] = w.h_at(X - 1, z)
			print("TEST join sieht Bruecke am Boden, Graben=", w.h_at(X + 1, 0) - w.h_at(X - 1, 0))
		var down := []
		for z in h0:
			if w.h_at(X - 1, z) != h0[z]:
				down.append([z, w.h_at(X - 1, z)])
		if not down.is_empty():
			print("TEST join sieht abgetragen=", down, " nach s=", t)
			break
	var c: Vector2i = w.rivals.camps[0].at
	w.player.hp = 100.0
	w.player.global_position = Vector3(c.x + 7, w.ground_y(c.x + 7, c.y) + 0.3, c.y)
	var arrows := {}
	var seen := false
	var low := 100.0
	for i in 20 * 60:
		await get_tree().physics_frame
		w.player.global_position = Vector3(c.x + 7, w.ground_y(c.x + 7, c.y) + 0.3, c.y)
		for n in w.get_children():
			if n is Area3D and "visual" in n and n.visual:
				arrows[n] = true
		seen = seen or get_tree().get_nodes_in_group("enemies").any(func(e): return e.base_kind == "rival_king")
		low = minf(low, w.player.hp)
		if low < 100.0 and i > 600:
			break
	print("TEST join koenig sichtbar=", seen, " pfeile=", arrows.size(), " leben min=", snappedf(low, 0.1))
	print("TEST DONE")
