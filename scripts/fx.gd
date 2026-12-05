class_name Fx
extends RefCounted
## Kleine Kampfeffekte: Partikelspritzer und kurzes Aufblitzen von Modellen.


## Einmaliger Partikelspritzer an einer Weltposition.
static func burst(at: Node, pos: Vector3, color: Color, amount := 14, speed := 3.0, size := 0.07) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.6
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = m
	p.mesh = mesh
	at.get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	at.get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)


## Lässt alle Meshes eines Modells kurz in einer Farbe aufleuchten.
static func flash(model: Node, color := Color(1, 0.15, 0.1, 0.6), time := 0.12) -> void:
	if model == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	for mi in meshes:
		mi.material_overlay = m
	model.get_tree().create_timer(time).timeout.connect(func():
		for mi in meshes:
			if is_instance_valid(mi) and mi.material_overlay == m:
				mi.material_overlay = null)
