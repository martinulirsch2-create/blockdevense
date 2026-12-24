extends Node
## Tempeleingang mit Runen, Tag und Nacht: s_po_<n>.jpg


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	var cam := Camera3D.new()
	cam.far = 900
	cam.fov = 60
	m.add_child(cam)
	cam.current = true
	var d: Dictionary = m.dungeons.filter(func(q): return q.kind != "dwarf")[0]
	m.player.global_position = m._dg_pos(d, -m.DG_RAMP - 6, 0, d.h + 1)
	if not d.has("dressed"):
		m.DungeonDeco.dress(m, d)
	var n := 0
	for h in [14.0, 22.5]:
		m.hour = h
		for v in [[Vector3(-13, 3.5, 2.6), Vector3(0, 0, 2.6)], [Vector3(-3.5, 2.5, 1.8), Vector3(4, 6, 2.0)]]:
			var a: Vector3 = v[0]
			var b: Vector3 = v[1]
			cam.global_position = m._dg_pos(d, -m.DG_RAMP + a.x, a.y, d.h + a.z)
			cam.look_at(m._dg_pos(d, -m.DG_RAMP + b.x, b.y, d.h + b.z))
			await get_tree().create_timer(3.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_po_%d.jpg" % n, 0.92)
			n += 1
	print("TEST OK ", Engine.get_frames_per_second())
	get_tree().quit()
