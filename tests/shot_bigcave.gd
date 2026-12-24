extends Node
## Räume der großen Höhle (BD_PART=0a|0b|1a|1b = welche Höhle, welche Hälfte): je Raum ein Bild s_cv_*.jpg, dazu Bildrate, Gegner und Wege.
var m
var part := OS.get_environment("BD_PART")
var cam: Camera3D


func secs(t: float) -> void:
	await get_tree().create_timer(t).timeout


func shot(n: String, from: Vector3, at: Vector3) -> void:
	if (n in ["halle", "gang", "nest", "kristall", "mitte", "grotte", "hain", "hain2", "gruft"]) != part.ends_with("a"):
		return
	m.player.global_position = from - Vector3.UP * 1.4
	cam.global_position = from
	cam.look_at(at)
	cam.current = true
	await secs(0.9)
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	await secs(0.5)
	var fps := (Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_cv_%s%s.jpg" % [part[0], n])
	print("TEST %s fps %d zeichnen %d dreiecke %d gegner %d" % [n, fps, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), m.bigcave.sites[int(part[0])].foes.size()])


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	cam.fov = 80
	add_child(cam)
	await secs(2.0)
	m.hour = 11.0
	if OS.get_environment("FELS") != "":   # nur der Fels: ohne Gegner und Anzeigen
		m.bigcave.set_process(false)
		for x in m.find_children("*", "CanvasLayer", true, false):
			x.visible = false
	var bc = m.bigcave
	bc._settle()
	var i := int(part[0])
	var t0 := Time.get_ticks_msec()
	bc._build(i)
	print("TEST Bau ms ", Time.get_ticks_msec() - t0)
	bc.enter(i)
	await secs(1.5)
	m.player.hp = 1e7
	m.player.set_physics_process(false)
	var P: Dictionary = bc.sites[i].pts
	var up := Vector3.UP * 1.7
	await shot("halle", P.P_start + up, P.P_hall + up)
	await shot("gang", P.P_n0 + up, P.P_n2 + up)
	await shot("nest", P.P_n3 + up, P.P_nest + Vector3.UP * 1.2)
	await shot("kristall", P.P_r2 + up, P.P_mid + up)
	await shot("mitte", P.P_mid + up, P.P_m0 + up)
	await shot("grotte", P.P_grot0 + up, P.X_chest + Vector3.UP)
	await shot("hain", P.P_f2 + up, P.P_wood + Vector3.UP)
	await shot("hain2", P.P_wood + up, P.X_wood + Vector3.UP)
	await shot("gruft", P.P_u2 + up, P.P_crypt + Vector3.UP * 0.6)
	await shot("gruft2", P.P_crypt + up, P.X_crypt + Vector3.UP * 0.6)
	await shot("stollen", P.P_m1 + up, P.P_m3 + up)
	await shot("mine", P.P_m3 + up, P.P_mine + Vector3.UP)
	await shot("mine2", P.P_mine + up, P.P_d0 + Vector3.UP)
	await shot("schatz", P.P_w2 + up, P.X_vault + Vector3.UP * 0.6)
	await shot("see", P.P_lake + up, P.X_water + Vector3.UP * 0.6)
	await shot("boss", P.P_b1 + up, P.X_boss + up)
	await shot("glut", P.P_v2 + up, P.X_lava + Vector3.UP * 0.4)
	await shot("glut2", P.P_lava + up, P.X_lava + Vector3.UP * 0.4)
	var bad := []
	for a in bc.WAYS:
		var w: PackedStringArray = a.split(" ")
		for k in w.size() - 1:   # freie Sicht auf jedem Wegstück?
			var q := PhysicsRayQueryParameters3D.create(P["P_" + w[k]] + Vector3.UP * 0.9, P["P_" + w[k + 1]] + Vector3.UP * 0.9, 1)
			var h: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(q)
			if h and not h.collider is CharacterBody3D:
				bad.append([w[k] + "-" + w[k + 1], h.collider.get_class(), h.collider.get("item"), snappedf(h.position.distance_to(q.from), 0.1)])
	print("TEST versperrte Wege ", bad)
	get_tree().quit()
