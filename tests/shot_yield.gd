extends Node3D
## Lianen weichen dem Spieler aus: links ohne, rechts mit ihm darunter (s_yield.jpg)
func _ready() -> void:
	var Deco := preload("res://scripts/cave_deco.gd")
	Deco._materials()
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	add_child(sun)
	for s in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Deco.mesh("liane")
		mm.instance_count = 5
		for i in 5:
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.3).scaled(Vector3(0.8, 1.1, 0.8)), Vector3(i * 0.45 - 0.9, 2.4, 0)))
			mm.set_instance_color(i, Color(0.85, 0.95, 0.8))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position.x = s * 4.0 - 2.0
		mi.material_override = Deco._mat.liane.duplicate()
		if s == 1:
			mi.material_override.set_shader_parameter("who", Vector3(2.0, 1.1, 0))
		add_child(mi)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 5.5)
	add_child(cam)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_yield.jpg")
	print("TEST fertig")
	get_tree().quit()
