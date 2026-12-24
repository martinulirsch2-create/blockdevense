extends Node
## Misst, was Reiter an Rechenzeit kosten, und wo Becken und Sattel liegen.
var m: Node3D


func fps(n: String) -> void:
	await get_tree().create_timer(3.0).timeout
	var a := 0.0
	var b := 0.0
	var c := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
		a += Performance.get_monitor(Performance.TIME_PROCESS)
		b += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		c += 1
	print("TEST %s: %.0f Bilder/s, Skripte %.1f ms, Physik %.1f ms, Zeichenaufrufe %d, Dreiecke %.1f Mio" % [n, c / 3.0, a / c * 1000, b / c * 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	var p = m.player
	p.set_physics_process(false)
	var home: Vector3 = m.herds.homes[0][0]
	p.global_position = home + Vector3(0, 0, 40)
	p.global_position.y = m.ground_y(home.x, home.z + 40) + 0.2
	var cam := Camera3D.new()
	cam.fov = 50
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	cam.look_at_from_position(home + Vector3(1.5, 2.2, 9.0), home + Vector3(0, 1.4, 0))
	await fps("ohne")
	var row := []
	for i in 5:
		var at := home + Vector3(i * 2.6 - 5.2, 0, 0)
		at.y = m.ground_y(at.x, at.z) + 0.1
		var e = m._spawn_enemy("orc", at)
		e.set_physics_process(false)
		row.append(e)
	await fps("5 Orks")
	for e in row:
		e.set_mount(3)
		e._loop("idle")
	await fps("5 Reiter")
	var e = row[0]
	var mt = e.mount
	var sk: Skeleton3D = mt._sk
	print("TEST Becken ", mt._hip, " ", sk.get_bone_name(mt._hip), " Pose ", e.to_local(sk.global_transform * sk.get_bone_global_pose(mt._hip).origin), " Ruhe ", sk.get_bone_global_rest(mt._hip).origin, " Schenkel ", e.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone("thigh.L")).origin), " Modell ", e.model.position, " ", e.model.transform.basis.get_scale(), " Pferd ", mt.position, " Sattel ", e.to_local(mt._parts.Sattel.global_transform * mt._parts.Sattel.get_aabb().get_center()), " spielt ", e.anim.current_animation)
	for e2 in row:
		e2.mount.set_process(false)
	await fps("Reiter still")
	print("TEST DONE")
	get_tree().quit()
