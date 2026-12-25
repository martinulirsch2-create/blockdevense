extends Area3D
## Feuerball des Ork-Häuptlings (Aussehen: shot_look.gd). Explodiert beim Aufprall mit Flächenschaden.

const FxLib := preload("res://scripts/fx.gd")
const Look := preload("res://scripts/shot_look.gd")
const RADIUS := 2.6

var velocity := Vector3.ZERO
var damage := 20.0
var life := 5.0
var source: Node = null
var done := false
var visual := false   # Mehrspieler: nur zum Ansehen, Schaden rechnet der Host
var look: Node3D


const FX_LAYER := 1 << 9   # eigene Ebene: Brandflecken (Decals) färben Rauch und Flammen nicht


static func _blob() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.5))   # fällt schnell ab: ein Schein, keine Scheibe
	g.add_point(0.55, Color(1, 1, 1, 0.12))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


static var _puffs: Array = []

## Vier zerfranste Rauchballen auf einem Bild (single: nur einer, für Flecken am Boden).
static func puff_tex(single := false) -> ImageTexture:
	if _puffs.is_empty():
		var nz := FastNoiseLite.new()
		nz.frequency = 0.045
		nz.fractal_octaves = 4
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var o := Vector2(x % 64 - 31.5, y % 64 - 31.5) / 31.5
				var n := nz.get_noise_2d(x + x / 64 * 200, y + y / 64 * 200)
				var a := smoothstep(0.0, 0.55, 1.0 - o.length() - 0.12 + n * 0.75) * smoothstep(1.0, 0.8, o.length())
				var l := clampf(0.86 + n * 0.5 - o.y * 0.14, 0.0, 1.0)   # Wölbung: oben heller
				img.set_pixel(x, y, Color(l, l, l, a))
		var one := img.get_region(Rect2i(0, 0, 64, 64))
		img.generate_mipmaps()
		one.generate_mipmaps()
		_puffs = [ImageTexture.create_from_image(img), ImageTexture.create_from_image(one)]
	return _puffs[1 if single else 0]


static func _glow_mat(col: Color, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true   # sonst blass
	m.billboard_keep_scale = true   # sonst gelten Teilchengrößen nicht und ungeborene Teilchen sind ein schwarzer Fleck
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _blob()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static var _blaze: ShaderMaterial

## Partikel-Schweif: Farbverlauf von hell nach dunkel/durchsichtig, Größe schrumpft.
static func _particles(amount: int, lifetime: float, size: float, cols: Array, additive := true, swell := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.layers = FX_LAYER
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var gm := _glow_mat(Color.WHITE, additive)
	if size > 0.12:   # Flammen und Rauch: zerfranste Ballen, jeder anders und gedreht
		gm.albedo_texture = puff_tex()
		gm.proximity_fade_enabled = true   # keine harte Schnittkante am Boden
		gm.proximity_fade_distance = 0.35
		gm.particles_anim_h_frames = 2
		gm.particles_anim_v_frames = 2
		gm.particles_anim_loop = false
		p.anim_offset_max = 1.0
		var vary := Gradient.new()   # Ballen verschieden hell: sonst eine flache Farbfläche
		vary.set_color(0, Color(0.62, 0.5, 0.45) if cols[0].r > cols[0].b * 1.6 else Color(0.75, 0.75, 0.75))
		vary.set_color(1, Color(1, 1, 1))
		p.color_initial_ramp = vary
		p.angle_max = 360.0
		p.angular_velocity_min = -60.0
		p.angular_velocity_max = 60.0
	qm.material = gm
	if size > 0.12 and not swell and not additive and cols[0].r > cols[0].b * 1.6 and cols[0].r > 0.9:   # Feuer
		if _blaze == null:
			_blaze = ShaderMaterial.new()
			_blaze.shader = preload("res://shaders/blaze.gdshader")
			_blaze.set_shader_parameter("noise", preload("res://scripts/torch_flame.gd").flame_mat(Color(1.0, 0.55, 0.18)).get_shader_parameter("noise"))
		qm.material = _blaze
	p.mesh = qm
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.4
	var g := Gradient.new()
	g.set_color(0, cols[0])
	g.set_color(1, cols[cols.size() - 1])
	for i in range(1, cols.size() - 1):
		g.add_point(float(i) / (cols.size() - 1), cols[i])
	p.color_ramp = g
	var c := Curve.new()
	c.add_point(Vector2(0, 0.45 if swell else 1.0))   # Rauch quillt auf, Funken und Flammen schrumpfen
	c.add_point(Vector2(1, 1.0 if swell else 0.25))
	p.scale_amount_curve = c
	return p


func setup(from: Vector3, to: Vector3, speed: float, dmg: float) -> void:
	if not visual and Net.active:
		Net.send("fb", [from, to, speed])
	position = from
	velocity = (to - from).normalized() * speed
	damage = dmg
	collision_layer = 0
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	cs.shape = sh
	add_child(cs)
	look_at_from_position(from, to, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)
	look = Look.add(self, "fire", 0.34)
	body_entered.connect(_on_body)
	Sfx.play("fire_whoosh", from, 0.0)
	Sfx.loop(self, "fire_loop", -2.0, 5.0)


func _physics_process(delta: float) -> void:
	if done:
		return
	position += velocity * delta
	life -= delta
	if life <= 0:
		_explode()


func _on_body(b: Node) -> void:
	if b == source or b.is_in_group("enemies"):
		return
	_explode()


func _explode() -> void:
	if done:
		return
	done = true
	set_deferred("monitoring", false)
	var at := global_position
	var hit := Look.surface(self, velocity)
	Sfx.play("explosion", at, 4.0, 0.06, 0.0)
	for c in get_children():
		if c is AudioStreamPlayer3D:
			c.stop()
	# Schaden im Umkreis: Spieler, Bewohner, Arbeiter, Bauwerke (halb)
	for g in ([] if visual else ["player", "inhabitants", "workers", "structures"]):
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node3D) or not n.has_method("take_damage"):
				continue
			var d: float = (n.global_position + Vector3.UP * 0.8).distance_to(at)
			if d > RADIUS + 0.5:
				continue
			var dmg := damage * clampf(1.2 - d / (RADIUS + 0.5), 0.35, 1.0)
			if g == "player":   # Talentbaum: Schutz vor Magie und Elementen
				n.take_damage(dmg * maxf(0.1, 1.0 - Game.ts("magic_prot") - Game.ts("elem_prot")), at)
				n.shake = maxf(n.shake, 0.4)
			elif g == "structures":
				n.take_damage(dmg * 0.5)
			elif n.has_method("is_alive") and n.is_alive():
				n.take_damage(dmg)
	look.stop()
	Look.impact(self, "fire", hit[0], hit[1], RADIUS * 0.75)
	FxLib.burst(get_parent(), at, Color(0.2, 0.18, 0.16), 18, 2.5, 0.12)   # Rußbrocken
	get_tree().create_timer(1.6, false).timeout.connect(queue_free)
