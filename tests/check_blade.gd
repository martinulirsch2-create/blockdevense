extends Node
## Zeigt die Schneide der Axt beim Schlag in Schlagrichtung? Arbeiter, Mitspieler, Zwerg.
func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	var w = main.spawn_worker("A", {}, true)
	w.set_job("wood", true)
	w.set_physics_process(false)
	w._show_craft_tool(true)
	w.pose.act = "chop"
	var i := [0]
	await _measure("Arbeiter", w.tools["wood"], 60, func(): i[0] += 1; w.pose.act = "chop"; w.pose.phase = fmod(i[0] / 60.0, 1.0))
	var last := Vector3.INF
	for k in 26:
		w.pose.phase = k / 26.0
		for n in 6:
			await get_tree().process_frame
			w.pose.phase = k / 26.0
		var ax: MeshInstance3D = w.tools["wood"].find_children("*", "MeshInstance3D", true, false)[0]
		var h := ax.global_transform * Vector3(0, 0.88, 0)
		if last != Vector3.INF:
			print("TEST Phase %.2f Weg %.2f Schneide·Richtung %.2f" % [k / 26.0, (h - last).length(), (h - last).normalized().dot(ax.global_basis.x.normalized())])
		last = h
	var r := Node3D.new()
	r.set_script(preload("res://scripts/remote_player.gd"))
	main.add_child(r)
	r.setup(50)
	r.apply(Vector3(3, main.h_at(3, 8), 8), 0.0, "iron_axe", 0, 100.0, "", 0.45, ["", 0.0], 0.0)
	await get_tree().create_timer(0.5).timeout
	r._swing("", 1.0)
	await _measure("Mitspieler", r.hand, 50, func(): pass)
	var e = main._spawn_enemy("dwarf", Vector3(8, main.h_at(8, 8) + 0.2, 8))
	await get_tree().process_frame
	e.set_physics_process(false)
	var ap: AnimationPlayer = e.find_children("*", "AnimationPlayer", true, false)[0]
	print("TEST Zwerg ", ap.get_animation_list())
	for a in ap.get_animation_list():
		if "ttack" in a:
			ap.play(a)
			await _measure("Zwerg " + a, e, 45, func(): pass)
	print("TEST DONE")
	get_tree().quit()


func _measure(what: String, root: Node, n: int, step: Callable) -> void:
	var mi: MeshInstance3D
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = m.mesh.get_aabb()
		if absf(bb.size.y - 1.0) < 0.02 and bb.end.x < 0.2 and bb.position.x > -0.12:
			mi = m
	if mi == null:
		print("TEST ", what, " Axt nicht gefunden")
		return
	var last := Vector3.INF
	var best := 0.0
	var dot := 0.0
	var sum := 0.0
	for k in n:
		step.call()
		await get_tree().process_frame
		await get_tree().process_frame
		var h := mi.global_transform * Vector3(0, 0.88, 0)
		if last != Vector3.INF:
			var v := h - last
			var d := v.normalized().dot(mi.global_basis.x.normalized())
			sum += v.dot(mi.global_basis.x.normalized())
			if v.length() > best:
				best = v.length()
				dot = d
		last = h
	print("TEST ", what, " schnellster Moment: Schneide·Richtung=%.2f Weg=%.3f" % [dot, best], " Figur vorn·Schneide=%.2f" % mi.global_basis.x.normalized().dot(Vector3.BACK))
