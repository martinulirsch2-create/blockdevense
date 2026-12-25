extends Node
## Alle acht Wiesenblumen nebeneinander und die Wiese um sie herum. s_blumen_nah.jpg, s_blumen_wiese.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	m.hour = 11.0
	m.player.set_physics_process(false)
	m.player.visible = false
	var at := Vector2.ZERO
	var best := -1.0
	for i in 4000:   # blütenreichste Stelle in der Nähe
		var p := Vector2.from_angle(i * 2.4) * (20.0 + i * 0.015)
		if m.bloom_at(p.x, p.y) > best and m.water_level(p.x, p.y) == -INF and m.biome(p.x, p.y) == m.BIOME_MEADOW:
			best = m.bloom_at(p.x, p.y)
			at = p
	var o := Vector3(at.x, m.ground_y(at.x, at.y), at.y)
	m.player.global_position = o + Vector3(0, 0, 3)
	for i in 8:
		var f := MeshInstance3D.new()
		f.mesh = m._blossom_mesh(i)
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = load(m.BLOSSOM_TEX)
		sm.vertex_color_use_as_albedo = true
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		f.material_override = sm
		m.add_child(f)
		f.global_position = o + Vector3((i - 3.5) * 0.17, 0.55, 0)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	for s in [["nah", Vector3(0, 1.6, 0.8), Vector3(0, 1.0, 0)], ["wiese", Vector3(0, 1.6, 3.5), Vector3(0, 0.4, 0)]]:
		cam.global_position = o + s[1]
		cam.look_at(o + s[2])
		await get_tree().create_timer(2.0).timeout
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_blumen_%s.jpg" % s[0])
	print("TEST DONE Blüte ", best)
	get_tree().quit()
