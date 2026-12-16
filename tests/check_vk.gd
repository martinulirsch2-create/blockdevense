extends Node
## Renderer-Vergleich: gleiche Stellen als Bild (TAG im Dateinamen), mit und ohne Schatten.
var main: Node3D
func _shot(n: String) -> void:
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png("%s/vk_%s_%s.png" % [OS.get_environment("SHOT_DIR"), OS.get_environment("TAG"), n])
func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	main.trickle_timer = 99999.0
	if OS.get_environment("NOLOD") != "":
		get_viewport().mesh_lod_threshold = 0.0
	main.hour = 11.0
	var p = main.player
	p.global_position = Vector3(3, main.CAMP_H + 1.0, 8)
	await _shot("lager")
	main.sun.shadow_enabled = false
	await _shot("lager_noshadow")
	main.sun.shadow_enabled = true
	var cam := get_viewport().get_camera_3d()
	# nahe an eine Fichte und eine Birke
	for want in ["fichte", "birke"]:
		var best = null
		var bd := 1e9
		for t in main.find_children("*", "StaticBody3D", true, false):
			if t.get_script() and str(t.get_script().resource_path).ends_with("tree.gd") and t.get("item") == "wood":
				var ms = t.get_children().filter(func(c): return c is MeshInstance3D)
				if ms.is_empty():
					continue
				if (want == "fichte" and ms[0].mesh == main._new_tree_model(2)) or (want == "birke" and ms[0].mesh == main._new_tree_model(1)):
					var d: float = t.global_position.distance_to(p.global_position)
					if d < bd and d > 15.0:
						bd = d
						best = t
		if best:
			var tp: Vector3 = best.global_position + Vector3(4.5, 0, 0)
			p.global_position = Vector3(tp.x, main.h_at(tp.x, tp.z) + 0.5, tp.z)
			p.rotation.y = PI / 2   # nach -x schauen
			cam.rotation.x = 0.25
			if want == "fichte":
				for gi in main.find_children("*", "GeometryInstance3D", true, false):
					if gi.is_visible_in_tree() and (gi.global_transform * gi.get_aabb()).grow(0.1).has_point(best.global_position + Vector3(0, 2, 0)):
						print("TEST overlap ", gi.get_path(), " ", gi.get_class(), " mat=", gi.material_override, " ", (gi.mesh.resource_path if gi.get("mesh") else ""), " cast=", gi.cast_shadow)
			if OS.get_environment("DBG_MAT") != "":
				var sm = StandardMaterial3D.new()
				sm.albedo_color = Color(1, 0, 0)
				if OS.get_environment("DBG_MAT") != "1":
					sm = ShaderMaterial.new()
					var sh := Shader.new()
					sh.code = FileAccess.get_file_as_string(OS.get_environment("DBG_MAT"))
					sm.shader = sh
				for c in best.get_children():
					if c is MeshInstance3D:
						c.material_override = sm
			await _shot(want)
			main.sun.shadow_enabled = false
			await _shot(want + "_noshadow")
			main.sun.shadow_enabled = true
			cam.rotation.x = 0.0
	print("TEST DONE")
	get_tree().quit()
