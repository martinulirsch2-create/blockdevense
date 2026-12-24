extends Node3D
## Flamme für Fackeln, Wandfackeln und Feuerschalen: gerechnete Flammenzungen (shaders/flame.gdshader), Funken
## und ein Licht, das unruhig flackert. Farbe: normal orange, Kultisten violett.

@export var color := Color(1.0, 0.55, 0.18)
@export var size := 1.0
@export var light_range := 7.0
@export var light_energy := 1.4
@export var with_light := true
@export var tongues := false   # Lagerfeuer: ein Kranz von Zungen statt einer Flamme

var light: OmniLight3D
var _seed := 0.0
var _check := 0.0
var _awake := true
const SLEEP_DIST := 70.0   # weiter weg: Teilchen und Flackern ruhen (Teilchen rechnet sonst jede Fackel auf der CPU)


func _ready() -> void:
	_seed = randf() * 100.0
	add_child(_flames())
	add_child(_sparks())
	if with_light:
		light = OmniLight3D.new()
		light.light_color = color.lerp(Color(1, 0.8, 0.5), 0.3)
		light.light_energy = light_energy
		light.omni_range = light_range
		light.position.y = 0.25 * size
		light.distance_fade_enabled = true   # weit weg: Licht aus (spart Grafikleistung)
		light.distance_fade_begin = 55.0
		light.distance_fade_length = 15.0
		add_child(light)


func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = 0.4 + randf() * 0.2
		_pick_shadow()
		var cam := get_viewport().get_camera_3d()
		var near := cam == null or cam.global_position.distance_to(global_position) < SLEEP_DIST
		if near != _awake:
			_awake = near
			for c in get_children():
				if c is CPUParticles3D:
					c.emitting = near
					c.visible = near
					c.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	if not _awake:
		return
	_wind(delta)
	if light == null:
		return
	var t := Time.get_ticks_msec() / 1000.0 + _seed
	# Flackern aus drei Schwingungen: ruhig mit gelegentlichem Zucken
	var f := 0.82 + 0.1 * sin(t * 7.3) + 0.06 * sin(t * 13.1 + 1.7) + 0.05 * sin(t * 23.7 + 0.4)
	light.light_energy = light_energy * f
	light.position = Vector3(0.03 * sin(t * 5.1), 0.25 * size + 0.03 * sin(t * 6.7), 0.03 * cos(t * 4.3))


## Hoch: die drei nächsten Fackeln werfen flackernde Schatten (je Fackel zeichnet die Karte die Umgebung noch einmal).
static var _casters: Array = []

func _pick_shadow() -> void:
	if light == null:
		return
	var cam := get_viewport().get_camera_3d()
	_casters = _casters.filter(func(c): return is_instance_valid(c) and c != self)
	var near := func(c: Node3D) -> float: return c.global_position.distance_to(cam.global_position)
	var on := false
	if cam and Game.gfx_quality() == 2 and is_visible_in_tree() and near.call(self) < 14.0:
		if _casters.size() < 3:
			on = true
		else:
			var worst: Node3D = _casters.reduce(func(a, b): return a if near.call(a) > near.call(b) else b)
			if near.call(self) < near.call(worst) - 1.0:
				worst.light.shadow_enabled = false
				_casters.erase(worst)
				on = true
	if on:
		_casters.append(self)
	if light.shadow_enabled != on:
		light.shadow_enabled = on
		light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
		light.shadow_blur = 1.6


static var _soft: GradientTexture2D
## Weicher, runder Fleck (Mitte voll, Rand durchsichtig) für Flammen und Funken.
static func soft_dot() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.75))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(0.5, 0.0)
		_soft.width = 32
		_soft.height = 32
	return _soft


func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = soft_dot()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # weich, nicht pixelig vergrößert
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static var _mats := {}   # Farbe -> Material (alle Flammen einer Farbe teilen es)


static func flame_mat(col: Color) -> ShaderMaterial:
	if not _mats.has(col):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/flame.gdshader")
		if not _mats.has("noise"):
			var fn := FastNoiseLite.new()
			fn.frequency = 0.02
			fn.fractal_octaves = 3
			var nt := NoiseTexture2D.new()
			nt.noise = fn
			nt.seamless = true
			nt.width = 128
			nt.height = 128
			_mats.noise = nt
		m.set_shader_parameter("noise", _mats.noise)
		m.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
		_mats[col] = m
	return _mats[col]


## Zungen: [Abstand von der Mitte, Breite, Höhe], Fackel zwei dicht beieinander, Lagerfeuer eine hohe und ein Kranz kleiner.
const ONE := [[0.0, 0.5, 0.66], [0.025, 0.34, 0.5]]
const MANY := [[0.0, 0.42, 0.74], [0.05, 0.36, 0.6], [0.12, 0.3, 0.46], [0.13, 0.28, 0.4], [0.12, 0.3, 0.5], [0.13, 0.26, 0.38], [0.12, 0.28, 0.43]]
var _mm: MultiMesh
var _lean := Vector2.ZERO
var _last := Vector3.INF


func _flames() -> MultiMeshInstance3D:
	var l: Array = MANY if tongues else ONE
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.center_offset.y = 0.5
	_mm.mesh = q
	_mm.instance_count = l.size()
	for i in l.size():
		var a := TAU * i / l.size() * 1.35 + _seed
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(l[i][1], l[i][2], 1.0) * size), Vector3(cos(a) * l[i][0], -0.1, sin(a) * l[i][0]) * size))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = flame_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-0.8, -0.3, -0.8) * size, Vector3(1.6, 1.5, 1.6) * size)
	_blow()
	return mi


func _blow() -> void:
	for i in _mm.instance_count:
		_mm.set_instance_custom_data(i, Color(fposmod(_seed * 0.13 + i * 0.37, 1.0), _lean.x, _lean.y, 1.0 / sqrt(maxf(size, 0.3))))


## Wird die Flamme getragen oder geschossen, weht sie nach hinten.
func _wind(delta: float) -> void:
	var p := global_position
	if _last == Vector3.INF:
		_last = p
	var v := Vector2(p.x - _last.x, p.z - _last.z) / maxf(delta, 0.001)
	_last = p
	var to := -v * 0.14
	if to.length() > 1.1:
		to = to.normalized() * 1.1
	var was := _lean
	_lean = _lean.lerp(to, minf(1.0, delta * 7.0))
	if was.distance_to(_lean) > 0.002:
		_blow()


func _sparks() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 5
	p.lifetime = 1.2
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 30.0
	p.gravity = Vector3(0, 0.4, 0)
	p.initial_velocity_min = 0.6 * size
	p.initial_velocity_max = 1.3 * size
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.85, 0.4, 1))
	g.set_color(1, Color(1, 0.3, 0.1, 0))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.028, 0.028) * sqrt(size)
	q.material = _glow(color.lerp(Color(1, 0.8, 0.4), 0.5), 2.0)
	p.mesh = q
	return p
