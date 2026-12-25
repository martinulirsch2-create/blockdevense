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
	at.get_tree().create_timer(1.5, false).timeout.connect(p.queue_free)


## Spur am Boden: Blutfleck, aufgewühlte Erde, Ruß. pos irgendwo darüber; bleibt eine Weile und verblasst.
static func stain(at: Node, pos: Vector3, r: float, col: Color, secs := 25.0) -> void:
	var w := at.get_tree().current_scene
	var cam := at.get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(pos) > 45.0:
		return
	var main := at.get_tree().get_first_node_in_group("player")
	var land: Node = main.get_parent() if main else null
	if land == null or not land.has_method("ground_y"):
		return
	var gy: float = land.ground_y(pos.x, pos.z)
	if absf(gy - pos.y) < 2.5:
		preload("res://scripts/shot_look.gd").mark(w, Vector3(pos.x, gy + 0.05, pos.z), Vector3.UP, r, col, secs)


## Rauch und Glut an einem beschädigten Bauwerk. k = 0 (heil) ... 1 (fast zerstört).
static func damage_smoke(s: Node3D, k: float, h: float, wood: bool) -> void:
	var old := s.get_node_or_null("DamageSmoke")
	if k <= 0.0:
		if old:
			old.queue_free()
		return
	if old:
		if old.has_node("Embers"):
			old.get_node("Embers").emitting = k > 0.55
		return
	var root := Node3D.new()
	root.name = "DamageSmoke"
	root.position.y = h * 0.55
	s.add_child(root)
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.amount = 20
	p.lifetime = 3.6
	p.preprocess = 1.5
	p.direction = Vector3(0.3, 1, 0.1)
	p.spread = 14.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0.15, 0.12, 0.05)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.4
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1))
	p.scale_amount_curve = c
	p.color_ramp = _ramp([Color(0.1, 0.09, 0.08, 0.0), Color(0.1, 0.09, 0.085, 0.7), Color(0.2, 0.19, 0.18, 0.4), Color(0.35, 0.34, 0.33, 0.0)])
	p.mesh = _soft_quad(1.9)
	smoky(p)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = 70.0
	root.add_child(p)
	if wood:
		var e := CPUParticles3D.new()
		e.name = "Embers"
		e.amount = 14
		e.lifetime = 1.6
		e.direction = Vector3.UP
		e.spread = 35.0
		e.initial_velocity_min = 0.6
		e.initial_velocity_max = 1.6
		e.gravity = Vector3(0.2, 0.5, 0)
		e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		e.emission_sphere_radius = 0.45
		e.color_ramp = _ramp([Color(1, 0.75, 0.3, 1), Color(1, 0.4, 0.08, 0.9), Color(0.6, 0.1, 0.02, 0.0)])
		e.mesh = _soft_quad(0.055, true)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.visibility_range_end = 45.0
		e.emitting = k > 0.55
		root.add_child(e)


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
	p.particle_flag_rotate_y = true
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	p.scale_amount_min = 0.5 * size * 1.25
	p.scale_amount_max = 1.2 * size * 1.25
	_shrink(p)
	p.color_initial_ramp = _ramp([color.darkened(0.18), color, color.lightened(0.12)])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	p.mesh = _bit("lump")
	if color.s > 0.8 and color.get_luminance() < 0.2:   # Blut: Tropfen in Flugrichtung und ein feiner Nebel
		p.particle_flag_rotate_y = false
		p.particle_flag_align_y = true
		p.mesh = _bit("splinter")
		p.amount = amount * 2
		p.scale_amount_min *= 0.2
		p.scale_amount_max *= 0.4
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		m.roughness = 0.25
		_dust(at, pos, Color(color.darkened(0.25), 0.5), 4, 0.24)
	p.material_override = m
	at.get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	at.get_tree().create_timer(p.lifetime + 0.3, false).timeout.connect(p.queue_free)


## Lässt alle Meshes eines Modells kurz in einer Farbe aufleuchten.
## Wasser oder Pech läuft im Strahl aus einem gekippten Eimer.
static func pour(at: Node, pos: Vector3, dir: Vector3, col: Color, secs := 0.45) -> void:
	var p := CPUParticles3D.new()
	p.amount = 140
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 1.0 - clampf(secs / 0.55, 0.0, 1.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.05
	p.direction = dir
	p.spread = 7.0
	p.initial_velocity_min = 1.7 * dir.length()
	p.initial_velocity_max = 2.3 * dir.length()
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	var m := SphereMesh.new()
	m.radius = 0.017
	m.height = 0.08
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.1
	if col.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static var _rim: ShaderMaterial


## Mondlichtsaum für Gegner (night_rim.gdshader), ein Material für alle; world.gd stellt die Stärke.
static func rim_mat() -> ShaderMaterial:
	if _rim == null:
		_rim = ShaderMaterial.new()
		_rim.shader = preload("res://shaders/night_rim.gdshader")
	return _rim


static func add_rim(model: Node) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = rim_mat()
		mi.set_meta("rim", true)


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
	model.get_tree().create_timer(time, false).timeout.connect(func():
		for mi in meshes:
			if is_instance_valid(mi) and mi.material_overlay == m:
				mi.material_overlay = _rim if mi.has_meta("rim") else null)


## Staubwölkchen am Boden (Schritte, Landen): weiche Ballen, die flach auseinandertreiben, aufquellen und verblassen.
static func puff(at: Node, pos: Vector3, color: Color, amount := 6, speed := 0.9, size := 0.09) -> void:
	color = color.lerp(Color(0.55, 0.53, 0.5), 0.3)   # Staub ist blasser als der Boden
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 80.0
	p.flatness = 0.6
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, 0.15, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.45))
	curve.add_point(Vector2(1, 1))
	p.scale_amount_curve = curve
	p.color_ramp = _ramp([Color(color, 0.26), Color(color, 0.16), Color(color, 0.0)])
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE   # nicht alle aus einem Punkt: lockere Wolke
	p.emission_sphere_radius = size * 1.2
	p.mesh = _soft_quad(size * 2.8)
	smoky(p)
	_emit(at, p, pos)


static var _smoke_img: ImageTexture
static var smoke_light := Color.WHITE   # Rauch und Staub sind unbeleuchtet gemalt: nachts dunkler (world.gd _update_daylight)

## Vier weiche, unregelmäßige Schwaden auf einem Bild; Rand läuft lang aus.
static func _smoke_tex() -> ImageTexture:
	if _smoke_img == null:
		var nz := FastNoiseLite.new()
		nz.frequency = 0.022
		nz.fractal_octaves = 4
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				var o := Vector2(x % 128 - 63.5, y % 128 - 63.5) / 63.5
				var sx := x + x / 128 * 400
				var sy := y + y / 128 * 400
				var n := nz.get_noise_2d(sx, sy)
				var body := clampf(1.0 - o.length() + n * 0.7, 0.0, 1.0)
				var a := body * body * (3.0 - 2.0 * body) * smoothstep(1.0, 0.55, o.length())
				var l := clampf(0.88 + nz.get_noise_2d(sx + 900, sy + 300) * 0.45 - o.y * 0.1, 0.0, 1.0)
				img.set_pixel(x, y, Color(l, l, l, a))
		img.generate_mipmaps()
		_smoke_img = ImageTexture.create_from_image(img)
	return _smoke_img


## Macht aus runden Rauchscheiben echte Schwaden: vier zerfranste Ballen, jeder gedreht und anders hell, die aufquellen.
static func smoky(p: CPUParticles3D) -> void:
	var m: StandardMaterial3D = p.mesh.material
	m.albedo_texture = _smoke_tex()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.billboard_keep_scale = true   # sonst gelten Teilchengrößen nicht, und ungeborene sind schwarze Scheiben
	m.particles_anim_h_frames = 2
	m.particles_anim_v_frames = 2
	m.particles_anim_loop = false
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA   # man läuft hindurch, ohne dass ein Ballen das Bild füllt
	m.distance_fade_min_distance = 0.4
	m.distance_fade_max_distance = 2.2
	p.anim_offset_max = 1.0
	p.angle_max = 360.0
	p.angular_velocity_min = -14.0
	p.angular_velocity_max = 14.0
	if p.scale_amount_curve == null:
		var c := Curve.new()
		c.add_point(Vector2(0, 0.3))
		c.add_point(Vector2(1, 1))
		p.scale_amount_curve = c
	var vary := Gradient.new()
	vary.set_color(0, Color(0.72, 0.72, 0.74))
	vary.set_color(1, Color.WHITE)
	p.color_initial_ramp = vary
	p.color = smoke_light
	p.add_to_group("smoke_lit")


## Weicher, runder Fleck, der zur Kamera schaut (Staub, Funken).
static func _soft_quad(size: float, add := false) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true   # sonst wirken Staub und Splitter viel zu blass
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true   # sonst gilt die Teilchengröße nicht, und noch nicht geborene erscheinen als schwarzer Fleck
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q


## Form eines Bröckchens (statt eines Würfels), Größe etwa 1:
## "lump" = unregelmäßiger, abgerundeter Brocken (Stein, Erde), "splinter" = langer, spitzer Holzspan, "leaf" = Blatt.
static var _bits := {}

static func _bit(kind: String) -> Mesh:
	if _bits.has(kind):
		return _bits[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == "leaf":
		var rim := [Vector3(-0.5, 0, 0), Vector3(-0.2, 0.06, 0.26), Vector3(0.18, 0.06, 0.2), Vector3(0.5, 0, 0), Vector3(0.18, 0.06, -0.2), Vector3(-0.2, 0.06, -0.26)]
		for i in range(1, 5):
			for v in [rim[0], rim[i], rim[i + 1]]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		_bits[kind] = st.commit()
		return _bits[kind]
	const RINGS := 4
	const SEG := 7
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var pts := []
	for r in RINGS + 1:
		var row := []
		var th := PI * r / RINGS
		for s in SEG:
			var ph := TAU * (s + 0.5 * (r % 2)) / SEG
			var v := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)) * 0.5
			if kind == "splinter":
				v = Vector3(v.x * 0.32, v.y * 2.0 * rng.randf_range(0.8, 1.15), v.z * 0.2)
			elif r > 0 and r < RINGS:
				v *= Vector3(1.0, 0.75, 1.15) * rng.randf_range(0.6, 1.2)
			if kind == "lump":   # schräg, sonst drehen sich alle wie Kreisel
				v = v.rotated(Vector3(0.6, 0.0, 0.8), 0.9)
			row.append(v)
		pts.append(row)
	for r in RINGS:
		for s in SEG:
			var a: Vector3 = pts[r][s]
			var b: Vector3 = pts[r][(s + 1) % SEG]
			var c: Vector3 = pts[r + 1][s]
			var d: Vector3 = pts[r + 1][(s + 1) % SEG]
			for v in ([a, b, c, b, d, c] if r % 2 == 1 else [a, b, d, a, d, c]):
				st.set_smooth_group(-1 if kind == "lump" else 0)   # Bruchstein hat Kanten
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	_bits[kind] = st.commit()
	return _bits[kind]


## Bröckchen werden am Ende kleiner, statt plötzlich zu verschwinden.
static func _shrink(p: CPUParticles3D) -> void:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(0.65, 1))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c


## Abbau-Effekt je Material: "wood" (Späne, Blätter), "stone" (Splitter, Staub, Funken),
## "iron"/"copper_ore" (Erzbrocken, viele Funken), "dirt" (Erdklumpen, Staubwolke).
## big: Treffer, der wirklich etwas abgebaut hat (mehr Teilchen); sparks: Eisenwerkzeug schlägt Funken.
static func mine_hit(at: Node, pos: Vector3, mat: String, big := true, sparks := false) -> void:
	var n := 1.0 if big else 0.45
	match mat:
		"wood":
			_chips(at, pos, [Color(0.62, 0.43, 0.22), Color(0.48, 0.32, 0.16), Color(0.78, 0.6, 0.38)], int(12 * n), 2.6, 0.06, "splinter")
			_dust(at, pos, Color(0.62, 0.5, 0.36, 0.45), int(5 * n), 0.35)
			if big:
				_leaves(at, pos + Vector3.UP * 1.2, 6)
		"dirt":
			_chips(at, pos, [Color(0.42, 0.3, 0.18), Color(0.33, 0.24, 0.14), Color(0.35, 0.5, 0.2)], int(12 * n), 2.2, 0.07)
			_dust(at, pos, Color(0.5, 0.4, 0.28, 0.55), int(8 * n), 0.5)
		"iron", "iron_ore", "copper_ore", "silver_ore", "crystal":
			var ore := Color(0.62, 0.4, 0.3) if mat in ["iron", "iron_ore"] else (Color(0.6, 0.85, 1.0) if mat == "crystal" else Color(0.88, 0.92, 0.98) if mat == "silver_ore" else Color(0.85, 0.5, 0.25))
			_chips(at, pos, [Color(0.45, 0.44, 0.45), ore, Color(0.32, 0.31, 0.33)], int(12 * n), 2.8, 0.055)
			_dust(at, pos, Color(0.6, 0.58, 0.56, 0.4), int(5 * n), 0.4)
			_sparks(at, pos, int(10 * n) + (8 if sparks else 0))
		_:   # Stein
			_chips(at, pos, [Color(0.55, 0.55, 0.56), Color(0.42, 0.42, 0.44), Color(0.68, 0.67, 0.65)], int(20 * n), 2.8, 0.055)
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
	at.get_tree().create_timer(p.lifetime + 0.4, false).timeout.connect(p.queue_free)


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


## Splitter/Späne: unregelmäßige Bröckchen (kind, siehe _bit) in zufälligen Farbtönen, fallen mit Schwerkraft und drehen sich.
static func _chips(at: Node, pos: Vector3, cols: Array, amount: int, speed: float, size: float, kind := "lump") -> void:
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
	p.particle_flag_rotate_y = kind != "splinter"
	p.particle_flag_align_y = kind == "splinter"   # Späne fliegen mit der Spitze voran
	p.scale_amount_min = 0.2 * size * 1.2   # viel Grus, wenige große Stücke
	p.scale_amount_max = 1.4 * size * 1.2
	_shrink(p)
	p.color_initial_ramp = _ramp(cols)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	p.mesh = _bit(kind)
	p.material_override = m
	_emit(at, p, pos)


## Staubwölkchen: weiche, durchsichtige Flecken, die langsam aufsteigen und verblassen.
static func _dust(at: Node, pos: Vector3, col: Color, amount: int, size: float) -> void:
	if amount <= 0:
		return
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.1
	col = Color(col.lerp(Color(0.6, 0.58, 0.55), 0.3), col.a)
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
	p.color_ramp = _ramp([Color(col, minf(1.0, col.a * 1.4)), Color(col, col.a * 0.6), Color(col, 0.0)])
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.35
	p.mesh = _soft_quad(size * 1.5)
	smoky(p)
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
	smoky(cloud)
	_emit(at, cloud, pos)
	# danach kräuselt noch ein paar Mal ein dünnes Wölkchen aus der Mündung
	for i in 3:
		at.get_tree().create_timer(0.35 + i * 0.4, false).timeout.connect(func():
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
			smoky(w)
			_emit(at, w, pos))


static var _spark_mat: StandardMaterial3D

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
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0, -9, 0)
	p.damping_min = 1.0
	p.damping_max = 4.0
	p.particle_flag_align_y = true   # Strich in Flugrichtung
	p.scale_amount_min = 0.018
	p.scale_amount_max = 0.05
	_shrink(p)
	p.color_ramp = _ramp([Color(1, 0.95, 0.7), Color(1, 0.6, 0.18), Color(0.85, 0.2, 0.03)])
	p.mesh = _bit("splinter")
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.vertex_color_use_as_albedo = true
		_spark_mat.vertex_color_is_srgb = true
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.albedo_color = Color(2.2, 1.7, 1.1)
	p.material_override = _spark_mat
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
	p.particle_flag_rotate_y = true
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	p.tangential_accel_min = -1.0
	p.tangential_accel_max = 1.0
	p.color_initial_ramp = _ramp([Color(0.25, 0.5, 0.18), Color(0.4, 0.62, 0.22), Color(0.55, 0.6, 0.2)])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # Unterseite sonst schwarz
	p.scale_amount_min = 0.07
	p.scale_amount_max = 0.12
	_shrink(p)
	p.mesh = _bit("leaf")
	p.material_override = m
	_emit(at, p, pos)
