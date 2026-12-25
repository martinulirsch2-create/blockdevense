extends Node
## Laubbäume jeder Art aus 9 und 18 m: ist die Krone dicht? s_kr_<n>.jpg
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.hour = 11.0
	m.player.hud.visible = false
	m.player.set_physics_process(false)
	m.player.visible = false
	var kinds := {}   # je Netz der freistehendste Baum
	var all := get_tree().get_nodes_in_group("harvest_wood").filter(func(t): return Vector2(t.global_position.x, t.global_position.z).length() < 140.0)
	var room := {}
	for t in all:
		if t.has_meta("evergreen"):
			continue
		var r := INF
		for q in all:
			if q != t:
				r = minf(r, q.global_position.distance_to(t.global_position))
		var mi = t.find_children("*", "MeshInstance3D", true, false)
		var k: String = mi[0].mesh.resource_path + str(mi[0].mesh.get_aabb()) if not mi.is_empty() else "?"
		if r > room.get(k, 0.0):
			room[k] = r
			kinds[k] = t
	print("TEST Arten ", kinds.size())
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 900
	m.add_child(cam)
	cam.current = true
	var n := 0
	for k in kinds.keys().slice(0, 5):
		var at: Vector3 = kinds[k].global_position
		m.player.global_position = at + Vector3(6, 1, 0)
		for d in [11.0, 24.0]:
			cam.global_position = at + Vector3(d * 0.8, 1.8, d * 0.6)
			cam.look_at(at + Vector3.UP * 4.0)
			await get_tree().create_timer(2.5).timeout
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.get_region(Rect2i(280, 0, 720, 720)).save_jpg(OS.get_environment("SHOT_DIR") + "/s_kr_%d.jpg" % n, 0.92)
			n += 1
		print("TEST ", k, " ", kinds[k].scale)
	print("TEST DONE")
	get_tree().quit()
