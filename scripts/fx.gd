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


## Staubwölkchen am Boden (Schritte, Landen): breitet sich flach aus, steigt leicht und schrumpft weg.
static func puff(at: Node, pos: Vector3, color: Color, amount := 6, speed := 0.9, size := 0.09) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.7
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 80.0
	p.flatness = 0.6
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -1.5, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	mesh.material = m
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	at.get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)
