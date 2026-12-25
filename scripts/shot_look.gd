extends Node3D
## Aussehen aller Geschosse: Zauber (Energieball mit Adern, kreisende Kristalle, Schweifbänder), Feuer, Eis, Gift,
## Blitz, Bolzen; dazu Einschläge mit Splittern, Druckwelle und Brandfleck. Nur Optik, keine Treffer.

const FB := preload("res://scripts/fireball.gd")
const Ribbon := preload("res://scripts/shot_ribbon.gd")
const ORB := preload("res://shaders/shot_orb.gdshader")
const LOOK := {
	"curse": {"core": Color(1.0, 0.75, 1.0), "glow": Color(0.55, 0.1, 1.0), "dark": Color(0.05, 0.0, 0.1)},
	"volley": {"core": Color(1.0, 0.85, 0.95), "glow": Color(1.0, 0.18, 0.75), "dark": Color(0.14, 0.0, 0.1)},
	"witch": {"core": Color(0.95, 1.0, 0.5), "glow": Color(0.25, 0.8, 0.08), "dark": Color(0.02, 0.12, 0.02)},
	"arcane": {"core": Color(0.95, 0.85, 1.0), "glow": Color(0.45, 0.2, 1.0), "dark": Color(0.12, 0.03, 0.4)},
	"fire": {"core": Color(1.0, 0.86, 0.4), "glow": Color(1.0, 0.33, 0.03), "dark": Color(0.35, 0.03, 0.0)},
	"frost": {"core": Color(0.92, 0.98, 1.0), "glow": Color(0.35, 0.75, 1.0), "dark": Color(0.1, 0.3, 0.6)},
	"poison": {"core": Color(0.9, 1.0, 0.45), "glow": Color(0.35, 0.75, 0.06), "dark": Color(0.05, 0.18, 0.02)},
	"primitive": {"core": Color(1.0, 0.95, 0.8), "glow": Color(0.8, 0.6, 0.32), "dark": Color(0.3, 0.2, 0.1)},
	"lightning": {"core": Color(1.0, 1.0, 1.0), "glow": Color(0.35, 0.6, 1.0), "dark": Color(0.1, 0.15, 0.6)},
}
static var _cache := {}
static var _stuck: Array = []
static var _marks: Array = []

var kind := "curse"
var size := 0.2
var t := 0.0
var orbit: Array[Node3D] = []   # kreisende Splitter; an den ersten beiden hängen die Bänder
var orbit_r := 0.3
var arcs: MeshInstance3D
var light: OmniLight3D
var trails: Array[CPUParticles3D] = []
var _arc_t := 0.0


## Hängt das Aussehen an ein Geschoss, das nach -Z fliegt. r = Halbmesser der Kugel.
static func add(to: Node3D, k: String, r: float) -> Node3D:
	var s := (load("res://scripts/shot_look.gd") as GDScript).new() as Node3D
	s.kind = k
	s.size = r
	to.add_child(s)
	return s


static func orb_mat(k: String, tail: float, wobble: float) -> ShaderMaterial:
	var key := "orb_%s_%.1f" % [k, tail]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = ORB
		for c in ["core", "glow", "dark"]:
			m.set_shader_parameter(c, LOOK[k][c])
		m.set_shader_parameter("tail", tail)
		m.set_shader_parameter("wobble", wobble)
		m.set_shader_parameter("heat", 1.0 if k == "fire" else 0.0)
		m.set_shader_parameter("speed", 0.45 if k in ["poison", "witch"] else 1.0)
		_cache[key] = m
	return _cache[key]


static func _mesh(mesh: Mesh, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = FB.FX_LAYER
	return mi


static func _ball() -> SphereMesh:
	if not _cache.has("ball"):
		var b := SphereMesh.new()
		b.radius = 1.0
		b.height = 2.0
		b.radial_segments = 24
		b.rings = 14
		_cache.ball = b
	return _cache.ball


## Sechseckiger Kristall, 1 m lang nach -Z, mit harten Kanten.
static func crystal() -> Mesh:
	if not _cache.has("crystal"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		var ring := func(i: int, z: float, r: float) -> Vector3:
			var a := TAU * i / 6.0
			return Vector3(cos(a) * r * (1.0 + 0.25 * (i % 2)), sin(a) * r, z)
		for i in 6:
			var a: Vector3 = ring.call(i, -0.12, 0.13)
			var b: Vector3 = ring.call(i + 1, -0.12, 0.13)
			var c: Vector3 = ring.call(i, 0.3, 0.1)
			var d: Vector3 = ring.call(i + 1, 0.3, 0.1)
			for v in [Vector3(0.02, 0, -0.5), b, a, a, b, d, a, d, c, c, d, Vector3(-0.02, 0.01, 0.5)]:
				st.add_vertex(v)
		st.generate_normals()
		_cache.crystal = st.commit()
	return _cache.crystal


static func crystal_mat(k: String) -> StandardMaterial3D:
	var key := "cm_" + k
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		var g: Color = LOOK[k].glow
		m.albedo_color = g.lerp(Color.WHITE, 0.45) if k == "frost" else g.darkened(0.35)
		m.roughness = 0.08
		m.metallic_specular = 0.9
		m.emission_enabled = true
		m.emission = g
		m.emission_energy_multiplier = 0.3 if k == "frost" else 0.65
		m.rim_enabled = true
		m.rim = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cache[key] = m
	return _cache[key]


func _ready() -> void:
	var look: Dictionary = LOOK[kind]
	var glow: Color = look.glow
	var root := get_parent() as Node3D
	match kind:
		"frost":
			for i in 7:   # Bündel Eiskristalle, der größte vorn
				var c := _mesh(crystal(), crystal_mat(kind))
				var l := size * (3.4 if i == 0 else 1.5 + 0.35 * (i % 3))
				var a := TAU * i / 6.0
				c.basis = Basis(Vector3.FORWARD, a) * Basis(Vector3.RIGHT, 0.0 if i == 0 else 0.42) * Basis.from_scale(Vector3(l * (0.75 if i == 0 else 1.0), l * (0.75 if i == 0 else 1.0), l))
				c.position = Vector3.ZERO if i == 0 else Vector3(cos(a), sin(a), 1.2) * size * 0.45
				add_child(c)
		"primitive":
			pass
		_:
			var tail := 1.2 if kind in ["poison", "witch"] else (0.8 if kind == "lightning" else 2.4)
			var o := _mesh(_ball(), orb_mat(kind, tail, 0.3 if kind in ["fire", "poison", "witch"] else 0.2))
			o.scale = Vector3.ONE * size
			o.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 7))
			o.set_instance_shader_parameter("seed", randf() * 50.0)
			add_child(o)
	# weicher Schein ringsum, zurückhaltend: die Form soll man sehen
	var halo := _mesh(QuadMesh.new())
	(halo.mesh as QuadMesh).size = Vector2.ONE * size * 6.0
	var hm := FB._glow_mat(Color(glow, 0.12 if kind == "primitive" else 0.3))
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = FB._blob()
	halo.material_override = hm
	add_child(halo)
	# kreisende Splitter
	var n: int = {"curse": 4, "volley": 3, "arcane": 3, "primitive": 6}.get(kind, 0)
	orbit_r = size * (1.5 if kind == "primitive" else 1.75)
	for i in n:
		var c := _mesh(Fx._bit("lump") if kind == "primitive" else crystal(), _rock_mat() if kind == "primitive" else crystal_mat(kind))
		c.scale = Vector3.ONE * size * (0.55 + 0.25 * (i % 3) if kind == "primitive" else 1.1 + 0.3 * (i % 2))
		add_child(c)
		orbit.append(c)
	# Bänder: Doppelwendel an zwei Splittern oder ein Band in der Mitte
	if n > 0:
		for i in 2:
			Ribbon.add(orbit[i], Color(glow, 0.6 if kind != "primitive" else 0.4), size * 0.34, 0.32, kind != "primitive")
	else:
		var goo := kind in ["poison", "witch"]
		Ribbon.add(root, Color(glow, 0.45), size * (0.9 if kind == "fire" else 0.55), 0.22, not goo, 1.3 if goo or kind == "fire" else 0.4)
	if kind == "lightning":
		arcs = _mesh(ImmediateMesh.new(), arc_mat(glow))
		arcs.top_level = true
		add_child(arcs)
	_particles_for(kind, glow, look)
	light = OmniLight3D.new()
	light.light_color = glow.lerp(Color.WHITE, 0.15)
	light.omni_range = 6.0 if kind == "fire" and size > 0.2 else 4.2
	light.light_energy = 2.0
	light.light_volumetric_fog_energy = 2.0
	add_child(light)


func _particles_for(k: String, glow: Color, look: Dictionary) -> void:
	var dark: Color = look.dark
	match k:
		"fire":
			var fl := FB._particles(46, 0.42, size * 2.4, [Color(1, 0.72, 0.22, 0.95), Color(1, 0.36, 0.04, 0.85), Color(0.6, 0.08, 0.01, 0.5), Color(0.1, 0.03, 0.01, 0.0)], false)
			fl.gravity = Vector3(0, 2.0, 0)
			_drift(fl, 0.2, 0.9)
			var em := FB._particles(26, 0.8, 0.05, [Color(1, 0.85, 0.4), Color(1, 0.4, 0.05), Color(0.6, 0.1, 0.0, 0.0)])
			em.gravity = Vector3(0, -4.5, 0)
			_drift(em, 1.0, 2.8)
			_smoke(Color(0.13, 0.11, 0.1, 0.42), 24, 1.1, size * 3.4)
		"frost":
			_smoke(Color(0.8, 0.92, 1.0, 0.3), 26, 0.6, size * 2.2)
			var sn := FB._particles(34, 0.75, 0.045, [Color(1, 1, 1), Color(0.6, 0.9, 1.0, 0.9), Color(glow, 0.0)])
			sn.gravity = Vector3(0, -2.2, 0)
			_drift(sn, 0.3, 1.0)
		"poison", "witch":
			_smoke(Color(glow.darkened(0.45), 0.4), 26, 0.8, size * 2.6)
			var dr := FB._particles(22, 0.6, 0.07, [Color(look.core, 0.95), Color(glow, 0.95), Color(dark, 0.0)], false)   # Tropfen
			dr.gravity = Vector3(0, -7.0, 0)
			_drift(dr, 0.3, 1.2)
		"primitive":
			_smoke(Color(0.55, 0.45, 0.32, 0.35), 24, 0.5, size * 2.4)
		"lightning":
			var sp := FB._particles(30, 0.35, 0.05, [Color(1, 1, 1), Color(glow, 1.0), Color(glow, 0.0)])
			sp.gravity = Vector3(0, -3, 0)
			_drift(sp, 1.0, 3.0)
		_:   # Fluch und Arkan: dunkle Schwaden und feine Glut
			_smoke(Color(dark.lerp(glow, 0.2).lerp(Color(0.1, 0.1, 0.1), 0.35), 0.5), 26, 0.65, size * 2.3)
			var g := FB._particles(26, 0.6, 0.05, [Color(look.core, 1.0), Color(glow, 1.0), Color(glow, 0.0)])
			g.gravity = Vector3(0, 0.6, 0)
			_drift(g, 0.3, 1.1)


func _drift(p: CPUParticles3D, lo: float, hi: float) -> void:
	p.spread = 180.0
	p.initial_velocity_min = lo
	p.initial_velocity_max = hi
	add_child(p)
	trails.append(p)


func _smoke(c: Color, n: int, life: float, s: float) -> void:
	var p := FB._particles(n, life, s, [Color(c, 0.0), c, Color(c, 0.0)], false, true)
	p.gravity = Vector3(0, 0.5, 0)
	_drift(p, 0.05, 0.3)


func _physics_process(delta: float) -> void:   # im Takt des Flugs, sonst werden die Bänder treppig
	t += delta
	light.light_energy = (1.9 + 0.35 * sin(t * 23.0) + 0.25 * sin(t * 37.0)) * (1.4 if kind == "fire" else 1.0)
	for i in orbit.size():
		var a := t * (15.0 if kind != "primitive" else 11.0) + TAU * i / 2.0 + (0.9 if i > 1 else 0.0) * (i - 1)
		var r := orbit_r * (1.0 if i < 2 else 0.8)
		orbit[i].position = Vector3(cos(a), sin(a), sin(t * 5.0 + i * 2.1) * 0.5 + (0.0 if i < 2 else 0.6)) * r
		orbit[i].basis = Basis.from_euler(Vector3(t * 6.0 + i, t * 4.0 + i * 2.0, i)).scaled(orbit[i].scale)
	if kind == "frost":
		rotation.z += delta * 5.0
	if arcs:
		_arc_t -= delta
		if _arc_t <= 0.0:
			_arc_t = 0.035
			var im: ImmediateMesh = arcs.mesh
			im.clear_surfaces()
			var c := global_position
			for i in 5:
				var d := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
				arc(im, c, c + d * size * randf_range(2.2, 4.5) + global_basis.z * size * randf_range(0.0, 7.0), 0.013, get_viewport())


func stop() -> void:
	for p in trails:
		p.emitting = false
	for c in get_children():
		if c is MeshInstance3D:
			c.hide()
	set_physics_process(false)
	create_tween().tween_property(light, "light_energy", 0.0, 0.25)


static func _rock_mat() -> StandardMaterial3D:
	if not _cache.has("rock"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/ground/rock_c.webp")
		m.albedo_color = Color(1.35, 1.3, 1.22)
		m.normal_enabled = true
		m.normal_texture = load("res://assets/ground/rock_n.webp")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.9
		m.roughness = 0.95
		_cache.rock = m
	return _cache.rock


## Kantiger Feldstein (Wurfstein).
static func rock(r: float) -> Node3D:
	var mi := _mesh(Fx._bit("lump"), _rock_mat())
	mi.scale = Vector3.ONE * r * 2.3
	return mi


## Armbrustbolzen: kurzer dicker Schaft, geschmiedete Vierkantspitze, drei Holzfedern, Bindung. Spitze nach -Z.
static func bolt(l: float) -> MeshInstance3D:
	if not _cache.has("bolt"):
		var am := ArrayMesh.new()
		var parts := [[Color(0.36, 0.22, 0.11), 0.85, 0.0], [Color(0.42, 0.43, 0.46), 0.32, 0.9], [Color(0.62, 0.5, 0.36), 0.9, 0.0]]
		for k in 3:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var fwd := Basis(Vector3.RIGHT, -PI / 2)
			if k == 0:
				_cyl(st, 0.026, 0.021, 0.74, 9, Transform3D(fwd, Vector3(0, 0, 0.1)))
			elif k == 1:   # Tülle und Spitze
				_cyl(st, 0.03, 0.034, 0.1, 8, Transform3D(fwd, Vector3(0, 0, -0.27)))
				_cyl(st, 0.0, 0.048, 0.17, 4, Transform3D(fwd, Vector3(0, 0, -0.405)))
				_cyl(st, 0.048, 0.03, 0.05, 4, Transform3D(fwd, Vector3(0, 0, -0.3)))
			else:
				for i in 3:
					var bm := BoxMesh.new()
					bm.size = Vector3(0.007, 0.075, 0.2)
					var b := Basis(Vector3.BACK, TAU * i / 3.0)
					st.append_from(bm, 0, Transform3D(b * Basis(Vector3.RIGHT, 0.12), b * Vector3(0, 0.048, 0.34)))
				for z in [0.22, 0.45]:   # Wicklung
					_cyl(st, 0.026, 0.026, 0.02, 9, Transform3D(fwd, Vector3(0, 0, z)))
			var m := StandardMaterial3D.new()
			m.albedo_color = parts[k][0]
			m.roughness = parts[k][1]
			m.metallic = parts[k][2]
			st.set_material(m)
			st.commit(am)
		_cache.bolt = am
	var mi := _mesh(_cache.bolt)
	mi.scale = Vector3.ONE * l
	return mi


static func _cyl(st: SurfaceTool, top: float, bottom: float, h: float, seg: int, at: Transform3D) -> void:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	st.append_from(c, 0, at)


static func arc_mat(col: Color) -> StandardMaterial3D:
	if not _cache.has(col):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = col.lerp(Color.WHITE, 0.6)
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 2.5
		_cache[col] = m
	return _cache[col]


## Gezackter Blitz von a nach b als flaches Band zur Kamera, vorn dick, hinten dünn.
static func arc(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, vp: Viewport) -> void:
	var cam := vp.get_camera_3d()
	if cam == null or a.is_equal_approx(b):
		return
	var side := (b - a).cross(cam.global_position - a).normalized()
	var n := 8
	var j := a.distance_to(b) * 0.09
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in n + 1:
		var f := float(k) / n
		var p := a.lerp(b, f)
		if k > 0 and k < n:
			p += Vector3(randf_range(-j, j), randf_range(-j, j), randf_range(-j, j))
		var ww := side * w * (1.0 - 0.8 * f)
		im.surface_add_vertex(p - ww)
		im.surface_add_vertex(p + ww)
	im.surface_end()


## Wo trifft die Flugbahn die Oberfläche? Schnelle Geschosse stecken beim Melden schon tief im Boden. -> [Punkt, Normale]
static func surface(p: Area3D, v: Vector3) -> Array:
	var at := p.global_position
	var q := PhysicsRayQueryParameters3D.create(at - v * 0.06, at + v * 0.035, 1)
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	return [at, -v.normalized()] if hit.is_empty() else [hit.position, hit.normal]


## Einschlag eines Zaubers: aufreißender Energieball, Splitter, Schwaden, Lichtblitz und ein Fleck am Boden.
static func impact(on: Node, k: String, at: Vector3, nrm: Vector3, r: float) -> void:
	var look: Dictionary = LOOK[k]
	var scene := on.get_tree().current_scene
	var root := Node3D.new()
	scene.add_child(root)
	root.global_position = at + nrm * 0.12
	var fire := k == "fire"
	var burst := _mesh(_ball(), orb_mat(k if k != "primitive" else "fire", 0.0, 0.42))
	burst.set_instance_shader_parameter("seed", randf() * 50.0)
	burst.scale = Vector3.ONE * r * 0.35
	root.add_child(burst)
	burst.visible = k != "primitive"
	var tw := root.create_tween().set_parallel()
	tw.tween_property(burst, "scale", Vector3.ONE * r, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(f: float): burst.set_instance_shader_parameter("fade", f), 0.0, 1.0, 0.45)
	var l := OmniLight3D.new()
	l.light_color = look.glow
	l.omni_range = 3.5 + r * 2.5
	l.light_energy = 5.0 if fire else 3.0
	root.add_child(l)
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	# Splitter fliegen von der Fläche weg
	if k in ["curse", "volley", "arcane", "frost", "primitive"]:
		var sh := _burst(root, 18 if k == "frost" else 11, 0.75, nrm, 2.0, 5.0, -11.0)
		sh.mesh = Fx._bit("lump") if k == "primitive" else crystal()
		sh.material_override = _rock_mat() if k == "primitive" else crystal_mat(k)
		sh.scale_amount_min = 0.07
		sh.scale_amount_max = 0.2
		sh.particle_flag_rotate_y = true
		sh.angular_velocity_max = 500.0
		Fx._shrink(sh)
	var g: Color = look.glow
	# Glut oder Tropfen
	_soft(root, 22 if fire else 14, 0.8, 0.06, [Color(look.core, 1.0), Color(g, 1.0), Color(g, 0.0)], nrm, 2.5, 6.0 if fire else 4.0, -8.0, true)
	if fire:
		_soft(root, 34, 0.6, r * 0.75, [Color(1, 0.78, 0.3, 1), Color(1, 0.36, 0.04, 0.9), Color(0.5, 0.06, 0.01, 0.5), Color(0.08, 0.04, 0.03, 0.0)], nrm, 1.5, 4.5 * sqrt(r), 2.0, false)
	var sc: Color = {"fire": Color(0.1, 0.09, 0.085, 0.6), "frost": Color(0.85, 0.94, 1.0, 0.4), "primitive": Color(0.5, 0.42, 0.32, 0.45)}.get(k, Color(look.dark.lerp(g, 0.25).lerp(Color(0.12, 0.12, 0.12), 0.4), 0.45))
	_soft(root, 14, 1.2, 0.35 + r * 0.45, [Color(sc, 0.0), sc, Color(sc, 0.0)], nrm, 0.4, 1.4, 0.7, false, true)
	if k != "primitive" and k != "lightning":
		mark(scene, at, nrm, r * (1.15 if fire else 0.75), Color(0.7, 0.88, 1.0, 0.5) if k == "frost" else Color(look.dark.darkened(0.6), 0.7))
	root.get_tree().create_timer(1.6, false).timeout.connect(root.queue_free)


static func _burst(root: Node3D, n: int, life: float, nrm: Vector3, lo: float, hi: float, grav: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	_shoot(root, p, n, life, nrm, lo, hi, grav)
	return p


static func _soft(root: Node3D, n: int, life: float, s: float, cols: Array, nrm: Vector3, lo: float, hi: float, grav: float, add_: bool, swell := false) -> void:
	_shoot(root, FB._particles(n, life, s, cols, add_, swell), n, life, nrm, lo, hi, grav)


static func _shoot(root: Node3D, p: CPUParticles3D, n: int, life: float, nrm: Vector3, lo: float, hi: float, grav: float) -> void:
	p.one_shot = true
	p.explosiveness = 0.96
	p.amount = n
	p.lifetime = life
	p.direction = nrm
	p.spread = 75.0
	p.initial_velocity_min = lo
	p.initial_velocity_max = hi
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.gravity = Vector3(0, grav, 0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.emitting = true


## Brand-, Frost- oder Säurefleck, verblasst nach einigen Sekunden (höchstens 24 zugleich).
static func mark(scene: Node, at: Vector3, nrm: Vector3, r: float, col: Color, secs := 6.0) -> void:
	_marks = _marks.filter(func(m): return is_instance_valid(m))
	if _marks.size() >= 24:
		_marks.pop_front().queue_free()
	var d := Decal.new()
	d.texture_albedo = FB.puff_tex(true)
	d.size = Vector3(r * 2.0, 0.7, r * 2.0)
	d.modulate = col
	d.normal_fade = 0.3
	d.cull_mask = 1   # nicht auf Teilchen (FB.FX_LAYER)
	scene.add_child(d)
	var y := nrm.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(x, y, x.cross(y)).rotated(y, randf() * TAU), at)
	_marks.append(d)
	var tw := d.create_tween()
	tw.tween_interval(secs)
	tw.tween_property(d, "modulate:a", 0.0, 4.0)
	tw.tween_callback(d.queue_free)


## Pfeil oder Bolzen bleibt stecken: in Boden und Bauwerken länger, in Kreaturen kurz (höchstens 40 zugleich).
static func stick(model: Node3D, b: Node, at: Vector3, v: Vector3, secs: float) -> void:
	if not (b is Node3D) or not is_instance_valid(b) or b.is_queued_for_deletion():
		return
	_stuck = _stuck.filter(func(m): return is_instance_valid(m))
	if _stuck.size() >= 40:
		_stuck.pop_front().queue_free()
	if b is StaticBody3D or b is AnimatableBody3D:   # nicht ins Bauwerk hängen (manche gehen ihre Kinder durch), aber mit ihm verschwinden
		b.get_tree().current_scene.add_child(model)
		b.tree_exiting.connect(model.queue_free)
	else:
		b.add_child(model)
	var dir := v.normalized()
	model.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT), at - dir * 0.16)
	_stuck.append(model)
	var tw := model.create_tween()
	var rest := model.rotation   # zittert kurz nach
	tw.tween_method(func(f: float): model.rotation.x = rest.x + sin(f * 60.0) * 0.07 * (1.0 - f), 0.0, 1.0, 0.45)
	tw.tween_interval(secs)
	tw.tween_callback(model.queue_free)
