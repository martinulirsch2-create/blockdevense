extends Node3D
## Flamme für Fackeln, Wandfackeln und Feuerschalen: züngelnde Flammenpartikel, Funken,
## ein Hauch Rauch und ein Licht, das unruhig flackert. Farbe: normal orange, Kultisten violett.

@export var color := Color(1.0, 0.55, 0.18)
@export var size := 1.0
@export var light_range := 7.0
@export var light_energy := 1.4
@export var with_light := true

var light: OmniLight3D
var _seed := 0.0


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
		add_child(light)


func _process(_delta: float) -> void:
	if light == null:
		return
	var t := Time.get_ticks_msec() / 1000.0 + _seed
	# Flackern aus drei Schwingungen: ruhig mit gelegentlichem Zucken
	var f := 0.82 + 0.1 * sin(t * 7.3) + 0.06 * sin(t * 13.1 + 1.7) + 0.05 * sin(t * 23.7 + 0.4)
	light.light_energy = light_energy * f
	light.position = Vector3(0.03 * sin(t * 5.1), 0.25 * size + 0.03 * sin(t * 6.7), 0.03 * cos(t * 4.3))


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


func _flames() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 0.55
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.06 * size
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 1.2, 0)
	p.initial_velocity_min = 0.35 * size
	p.initial_velocity_max = 0.7 * size
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.3
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.7))
	sc.add_point(Vector2(0.25, 1.0))
	sc.add_point(Vector2(1, 0.1))
	p.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.95, 0.65, 0.95))
	g.set_color(1, Color(color.r * 0.8, color.g * 0.3, color.b * 0.3, 0.0))
	g.add_point(0.35, Color(color.r, color.g, color.b, 0.85))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.24, 0.3) * size
	q.material = _glow(color, 1.3)
	p.mesh = q
	return p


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
	q.size = Vector2(0.05, 0.05) * size
	q.material = _glow(color.lerp(Color(1, 0.8, 0.4), 0.5), 2.0)
	p.mesh = q
	return p
