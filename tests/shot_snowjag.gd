extends Node
## Schneeboden bei flachem Licht, dazu Krüge am Hang. s_jag_*.jpg
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.trickle_timer = 9999.0
	m.autosave_t = -1e9
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hud.visible = false
	var cam := Camera3D.new()
	m.add_child(cam)
	cam.current = true
	cam.fov = 62
	for i in 4:
		m.hour = 17.5
		m.sun.shadow_enabled = i != 2
		m.sun.shadow_bias = 0.35 if i == 1 else 0.06
		if i == 3:   # Boden wirft keinen Schatten auf sich selbst
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				var mt = mi.material_override if mi.material_override else (mi.mesh.surface_get_material(0) if mi.mesh and mi.mesh.get_surface_count() > 0 else null)
				if mt is ShaderMaterial and mt.shader and mt.shader.resource_path.ends_with("terrain.gdshader"):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var c := Vector2(167, -171)
		var e: Vector2 = c - c.normalized().rotated(0.35) * 15.0
		m.player.global_position = Vector3(e.x, m.ground_y(e.x, e.y) + 1.0, e.y)
		cam.global_position = Vector3(e.x, m.ground_y(e.x, e.y) + 1.9, e.y)
		cam.look_at(Vector3(c.x, m.ground_y(c.x, c.y) + -1.5, c.y))
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_jag_%d.jpg" % i)
	get_tree().quit()
