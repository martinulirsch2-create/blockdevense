extends Area3D
## Feuerball des Ork-Häuptlings: weiß-gelber Kern, flackernde Flammenhülle, Flammen- und
## Funkenschweif, Rauch und ein Licht. Explodiert beim Aufprall mit Flächenschaden.

const FxLib := preload("res://scripts/fx.gd")
const RADIUS := 2.6

var velocity := Vector3.ZERO
var damage := 20.0
var life := 5.0
var source: Node = null
var done := false
var visual := false   # Mehrspieler: nur zum Ansehen, Schaden rechnet der Host
var shells: Array[MeshInstance3D] = []
var light: OmniLight3D
var trails: Array[CPUParticles3D] = []
var t := 0.0


static func _blob() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


static func _glow_mat(col: Color, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _blob()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Partikel-Schweif: Farbverlauf von hell nach dunkel/durchsichtig, Größe schrumpft.
static func _particles(amount: int, lifetime: float, size: float, cols: Array, additive := true) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = _glow_mat(Color.WHITE, additive)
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
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.2))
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
	# Kern und zwei Flammenhüllen (flackern gegeneinander)
	for spec in [[0.13, Color(1, 0.92, 0.55, 1)], [0.24, Color(1, 0.45, 0.05, 0.8)], [0.36, Color(0.85, 0.12, 0.02, 0.45)]]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = spec[0]
		sm.height = spec[0] * 2.0
		sm.radial_segments = 16
		sm.rings = 8
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = spec[1]
		if spec[1].a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # gemischt: bleibt auch vor hellem Himmel orange
		sm.material = m
		mi.mesh = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		shells.append(mi)
	# Flammenschweif
	var flames := _particles(90, 0.5, 0.6, [Color(1, 0.8, 0.3, 0.95), Color(1, 0.4, 0.05, 0.85), Color(0.75, 0.1, 0.02, 0.6), Color(0.2, 0.05, 0.02, 0.0)], false)
	flames.gravity = Vector3(0, 1.8, 0)
	flames.initial_velocity_min = 0.2
	flames.initial_velocity_max = 0.8
	flames.spread = 180.0
	add_child(flames)
	# Funken, die abfallen
	var sparks := _particles(40, 0.9, 0.09, [Color(1, 0.85, 0.4, 1), Color(1, 0.4, 0.05, 1), Color(0.6, 0.1, 0.0, 0)])
	sparks.gravity = Vector3(0, -5.0, 0)
	sparks.initial_velocity_min = 1.2
	sparks.initial_velocity_max = 3.0
	sparks.spread = 180.0
	add_child(sparks)
	# Rauch hinterher
	var smoke := _particles(30, 1.2, 0.8, [Color(0.3, 0.22, 0.18, 0.0), Color(0.22, 0.19, 0.17, 0.5), Color(0.12, 0.11, 0.1, 0.0)], false)
	smoke.gravity = Vector3(0, 1.2, 0)
	smoke.initial_velocity_max = 0.3
	add_child(smoke)
	trails = [flames, sparks, smoke]
	light = OmniLight3D.new()
	light.light_color = Color(1, 0.55, 0.15)
	light.omni_range = 6.0
	light.light_energy = 2.5
	add_child(light)
	body_entered.connect(_on_body)
	Sfx.play("fire_whoosh", from, 0.0)
	Sfx.loop(self, "fire_loop", -2.0, 5.0)


func _physics_process(delta: float) -> void:
	if done:
		return
	t += delta
	position += velocity * delta
	# Flackern: Hüllen pulsieren und drehen sich
	for i in shells.size():
		var k := 1.0 + sin(t * (17.0 + i * 6.0) + i) * 0.12 * i
		shells[i].scale = Vector3(k, k * (1.0 + 0.08 * sin(t * 23.0)), k)
		shells[i].rotation.y += delta * (3.0 + i * 2.0)
	light.light_energy = 2.3 + sin(t * 19.0) * 0.4 + sin(t * 31.0) * 0.25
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
	for s in shells:
		s.hide()
	for p in trails:
		p.emitting = false
	# Feuerblitz, der sich ausdehnt und verblasst
	var flash := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 1.0
	fm.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 0.45, 0.08, 0.55)
	fm.material = mat
	flash.mesh = fm
	flash.scale = Vector3.ONE * 0.3
	add_child(flash)
	var tw := create_tween().set_parallel()
	tw.tween_property(flash, "scale", Vector3.ONE * RADIUS * 0.8, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.tween_property(light, "light_energy", 6.0, 0.08)
	tw.chain().tween_property(light, "light_energy", 0.0, 0.6)
	# Flammenwolke und Funkenregen
	var boom := _particles(80, 0.8, 1.0, [Color(1, 0.85, 0.4, 1), Color(1, 0.45, 0.05, 0.9), Color(0.6, 0.1, 0.02, 0.6), Color(0.15, 0.08, 0.05, 0.0)], false)
	boom.one_shot = true
	boom.explosiveness = 0.95
	boom.spread = 180.0
	boom.initial_velocity_min = 2.5
	boom.initial_velocity_max = 6.0
	boom.gravity = Vector3(0, 2.0, 0)
	boom.damping_min = 4.0
	boom.damping_max = 6.0
	add_child(boom)
	var embers := _particles(40, 1.3, 0.09, [Color(1, 0.9, 0.5, 1), Color(1, 0.4, 0.05, 1), Color(0.5, 0.1, 0.0, 0)])
	embers.one_shot = true
	embers.explosiveness = 1.0
	embers.spread = 180.0
	embers.initial_velocity_min = 4.0
	embers.initial_velocity_max = 8.0
	embers.gravity = Vector3(0, -9.0, 0)
	add_child(embers)
	FxLib.burst(get_parent(), at, Color(0.2, 0.18, 0.16), 18, 2.5, 0.12)   # Rußbrocken
	get_tree().create_timer(1.6).timeout.connect(queue_free)
