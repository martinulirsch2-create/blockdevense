extends Node
## Gegner bei Nacht in 8 bis 55 m, von der Mauer (4 m hoch) gesehen: hebt der Mondsaum sie vom Gras ab? s_saum.jpg


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 0.0
	m.player.set_physics_process(false)
	m.player.hud.visible = false
	var from := Vector3(-14, 0, 22)
	from.y = m.ground_y(from.x, from.z) + 4.5
	var dir := Vector3(-0.75, 0, 0.65).normalized()
	var side := Vector3(dir.z, 0, -dir.x)
	for g in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g):
			if Vector2(t.global_position.x + 14.0, t.global_position.z - 22.0).length() < 75.0:
				t.free()
	var kinds := ["orc", "skeleton", "wolf", "orc_archer", "rat"]
	var n := 0
	for r in [9.0, 16.0, 25.0, 36.0, 50.0]:
		for i in 5:
			var at: Vector3 = from + dir * r + side * (i - 2.0) * r * 0.22
			at.y = m.ground_y(at.x, at.z) + 0.2
			var e: Node3D = m._spawn_enemy(kinds[(i + n) % 5], at)
			e.set_physics_process(false)
			e.rotation.y = atan2(-dir.x, -dir.z)
		n += 1
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 900
	m.add_child(cam)
	cam.global_position = from
	cam.look_at(from + dir * 25.0 - Vector3.UP * 4.0)
	cam.current = true
	await get_tree().create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_saum.jpg", 0.93)
	print("TEST DONE")
	get_tree().quit()
