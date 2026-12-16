class_name Fx
extends RefCounted
## Kleine Kampfeffekte: Partikelspritzer und kurzes Aufblitzen von Modellen.


## Einmaliger Partikelspritzer an einer Weltposition.
## Weiche Funken/Staubwolke (runde, weiche Teilchen statt Pixelwürfel), einmalig.
static func soft_burst(at: Node, pos: Vector3, cols: Array, amount := 18, speed := 3.0, size := 0.16, add := true) -> void:
	var p := preload("res://scripts/fireball.gd")._particles(amount, 0.7, size, cols, add)
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -3.0 if add else 1.0, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	at.get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	at.get_tree().create_timer(1.5).timeout.connect(p.queue_free)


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


## Abbau-Effekt je Material: "wood" (Späne, Blätter), "stone" (Splitter, Staub, Funken),
## "iron"/"copper_ore" (Erzbrocken, viele Funken), "dirt" (Erdklumpen, Staubwolke).
## big: Treffer, der wirklich etwas abgebaut hat (mehr Teilchen); sparks: Eisenwerkzeug schlägt Funken.
static func mine_hit(at: Node, pos: Vector3, mat: String, big := true, sparks := false) -> void:
	var n := 1.0 if big else 0.45
	match mat:
		"wood":
			_chips(at, pos, [Color(0.62, 0.43, 0.22), Color(0.48, 0.32, 0.16), Color(0.78, 0.6, 0.38)], int(12 * n), 2.6, 0.05)
			_dust(at, pos, Color(0.62, 0.5, 0.36, 0.45), int(5 * n), 0.35)
			if big:
				_leaves(at, pos + Vector3.UP * 1.2, 6)
		"dirt":
			_chips(at, pos, [Color(0.42, 0.3, 0.18), Color(0.33, 0.24, 0.14), Color(0.35, 0.5, 0.2)], int(12 * n), 2.2, 0.07)
			_dust(at, pos, Color(0.5, 0.4, 0.28, 0.55), int(8 * n), 0.5)
		"iron", "iron_ore", "copper_ore", "silver_ore":
			var ore := Color(0.62, 0.4, 0.3) if mat in ["iron", "iron_ore"] else (Color(0.88, 0.92, 0.98) if mat == "silver_ore" else Color(0.85, 0.5, 0.25))
			_chips(at, pos, [Color(0.45, 0.44, 0.45), ore, Color(0.32, 0.31, 0.33)], int(12 * n), 2.8, 0.055)
			_dust(at, pos, Color(0.6, 0.58, 0.56, 0.4), int(5 * n), 0.4)
			_sparks(at, pos, int(10 * n) + (8 if sparks else 0))
		_:   # Stein
			_chips(at, pos, [Color(0.55, 0.55, 0.56), Color(0.42, 0.42, 0.44), Color(0.68, 0.67, 0.65)], int(12 * n), 2.8, 0.055)
			_dust(at, pos, Color(0.72, 0.7, 0.67, 0.45), int(6 * n), 0.45)
			if sparks or big:
				_sparks(at, pos, 4 + (8 if sparks else 0))


## Ein paar Teilchen, die einmal aufspritzen und dann wegräumen.
static func _emit(at: Node, p: CPUParticles3D, pos: Vector3) -> void:
	p.one_shot = true
	p.explosiveness = 0.9
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	at.get_tree().create_timer(p.lifetime + 0.4).timeout.connect(p.queue_free)


static func _ramp(cols: Array) -> Gradient:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cs := PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / maxf(1.0, cols.size() - 1.0))
		cs.append(cols[i])
	g.offsets = offs
	g.colors = cs
	return g


## Splitter/Späne: kleine Würfel in zufälligen Farbtönen, fallen mit Schwerkraft und drehen sich.
static func _chips(at: Node, pos: Vector3, cols: Array, amount: int, speed: float, size: float) -> void:
	if amount <= 0:
		return
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -13, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.color_initial_ramp = _ramp(cols)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, size * 0.6, size * 1.3)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	mesh.material = m
	p.mesh = mesh
	_emit(at, p, pos)


## Staubwölkchen: weiche, durchsichtige Flecken, die langsam aufsteigen und verblassen.
static func _dust(at: Node, pos: Vector3, col: Color, amount: int, size: float) -> void:
	if amount <= 0:
		return
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.1
	p.explosiveness = 0.8
	p.direction = Vector3.UP
	p.spread = 90.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0, 0.25, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	p.color_ramp = _ramp([Color(col.r, col.g, col.b, col.a), Color(col.r, col.g, col.b, 0.0)])
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	p.mesh = q
	_emit(at, p, pos)


## Mündungsrauch (Kanone): eine dicke graue Wolke schießt aus dem Rohr, bremst ab, wird größer und
## steigt auf; danach kräuselt noch kurz ein dünner Faden aus der Mündung.
static func muzzle_smoke(at: Node, pos: Vector3, fwd: Vector3) -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.55
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # weicher Rauch, nicht pixelig
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	# (keine Größenkurve: die ließ beim Lagerfeuerrauch dunkle Flecken entstehen)
	var cloud := CPUParticles3D.new()
	cloud.amount = 22
	cloud.lifetime = 2.6
	cloud.direction = (fwd.normalized() + Vector3.UP * 0.15).normalized()
	cloud.spread = 18.0
	cloud.initial_velocity_min = 2.0
	cloud.initial_velocity_max = 4.5
	cloud.damping_min = 2.5
	cloud.damping_max = 3.5
	cloud.gravity = Vector3(0.15, 0.7, 0)
	cloud.scale_amount_min = 1.2
	cloud.scale_amount_max = 2.4
	cloud.color_ramp = _ramp([Color(0.62, 0.6, 0.57, 0.75), Color(0.55, 0.54, 0.52, 0.45), Color(0.5, 0.5, 0.5, 0.0)])
	cloud.mesh = q
	_emit(at, cloud, pos)
	# danach kräuselt noch ein paar Mal ein dünnes Wölkchen aus der Mündung
	for i in 3:
		at.get_tree().create_timer(0.35 + i * 0.4).timeout.connect(func():
			if not is_instance_valid(at):
				return
			var w := CPUParticles3D.new()
			w.amount = 4
			w.lifetime = 2.0
			w.direction = Vector3.UP
			w.spread = 12.0
			w.initial_velocity_min = 0.35
			w.initial_velocity_max = 0.6
			w.gravity = Vector3(0.12, 0.3, 0.05)
			w.scale_amount_min = 0.4
			w.scale_amount_max = 0.8
			w.color_ramp = _ramp([Color(0.6, 0.6, 0.6, 0.45), Color(0.56, 0.56, 0.56, 0.0)])
			w.mesh = q
			_emit(at, w, pos))


## Funken: winzige, helle Striche, die schnell wegspritzen und verglühen.
static func _sparks(at: Node, pos: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 110.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -9, 0)
	p.color_ramp = _ramp([Color(1, 0.95, 0.6, 1), Color(1, 0.55, 0.15, 1), Color(0.9, 0.3, 0.05, 0)])
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	p.mesh = q
	_emit(at, p, pos)


## Ein paar Blätter, die aus der Krone rieseln (beim Baumfällen).
static func _leaves(at: Node, pos: Vector3, amount: int) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 2.2
	p.explosiveness = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.8
	p.direction = Vector3.DOWN
	p.spread = 40.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0, -1.2, 0)
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	p.tangential_accel_min = -1.0
	p.tangential_accel_max = 1.0
	p.color_initial_ramp = _ramp([Color(0.25, 0.5, 0.18), Color(0.4, 0.62, 0.22), Color(0.55, 0.6, 0.2)])
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.07)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.mesh = q
	_emit(at, p, pos)
