extends Node3D
## Flamme für Fackeln, Wandfackeln und Feuerschalen: züngelnde Flammenpartikel, Funken,
## ein Hauch Rauch und ein Licht, das unruhig flackert. Farbe: normal orange, Kultisten violett.

@export var color := Color(1.0, 0.55, 0.18)
@export var size := 1.0
@export var light_range := 7.0
@export var light_energy := 1.4
@export var with_light := true
@export var tongues := false   # Lagerfeuer: Flammenzungen statt runder Flecken, mehr und feinere Teilchen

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
	if light == null or not _awake:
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
	if cam and int(Game.settings.quality) == 2 and is_visible_in_tree() and near.call(self) < 14.0:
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
static var _tongue: ImageTexture


## Flammenzunge: unten breit und rund, oben spitz auslaufend, weicher Rand (64 x 128).
static func tongue_tex() -> ImageTexture:
	if _tongue == null:
		var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			var v := 1.0 - y / 127.0   # 0 unten, 1 oben
			var w := pow(clampf(1.0 - v, 0.0, 1.0), 0.75) * clampf(v * 5.0, 0.0, 1.0) * 0.95
			for x in 64:
				var u := absf(x - 31.5) / 31.5
				var a := 0.0
				if w > 0.001:
					a = 1.0 - smoothstep(0.45, 1.0, u / w)
				a *= smoothstep(0.0, 0.12, v) * (1.0 - smoothstep(0.75, 1.0, v))
				img.set_pixel(x, y, Color(1, 1, 1, a))
		img.generate_mipmaps()
		_tongue = ImageTexture.create_from_image(img)
	return _tongue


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
	if tongues:   # schmale, hohe Zungen, viele davon, die schnell aufsteigen und vergehen
		p.amount = 46
		p.lifetime = 0.7
		p.emission_sphere_radius = 0.11 * size
		p.initial_velocity_min = 0.25 * size
		p.initial_velocity_max = 0.55 * size
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.2
		p.angle_min = -12.0
		p.angle_max = 12.0
		q.size = Vector2(0.13, 0.32) * size
		q.center_offset = Vector3(0, 0.1 * size, 0)
		q.material.albedo_texture = tongue_tex()
		var g2 := Gradient.new()
		g2.offsets = PackedFloat32Array([0.0, 0.2, 0.55, 1.0])
		g2.colors = PackedColorArray([Color(1, 0.92, 0.6, 0.9), Color(1, 0.7, 0.25, 0.85), Color(0.95, 0.35, 0.08, 0.55), Color(0.5, 0.1, 0.02, 0.0)])
		p.color_ramp = g2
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
