extends Node3D
## Brennender Holzstoß im Korb des Signalfeuers (beacon_look.gd hebt ihn mit dem Turm an): schräg angelehnte und kreuz und quer liegende Scheite, darüber Flammen (shaders/pyre_*).

const R := 1.45   # Halbmesser des Stoßes
var flame_mat := ShaderMaterial.new()
var log_mat := ShaderMaterial.new()
var power := 0.0    # 0 = aus (nur kaltes Holz), 1 = lodert (world.gd totem_fire)
var spirit := 0.0   # Brennstoff eben nachgelegt: weißglühend, lodert auch am Tag
var fire := 1.0     # Größe der Flammen
var _fl: Array = []
var holder := Node3D.new()   # Scheite und Flammen; der Knoten selbst bleibt am Boden (Wärme, Heilung)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 5
	add_child(holder)
	holder.scale = Vector3.ONE * 0.56
	var fn := FastNoiseLite.new()
	fn.frequency = 0.018
	fn.fractal_octaves = 4
	var nt := NoiseTexture2D.new()
	nt.noise = fn
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	log_mat.shader = preload("res://shaders/pyre_log.gdshader")
	log_mat.set_shader_parameter("bark", load("res://assets/textures/bark_oak.png"))
	log_mat.set_shader_parameter("noise", nt)
	flame_mat.shader = preload("res://shaders/pyre_flame.gdshader")
	flame_mat.set_shader_parameter("noise", nt)
	set_spirit(0.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 15:   # liegen am Boden, quer durcheinander
		var a := TAU * i / 15.0 + _rng.randf_range(-0.2, 0.2)
		var turn := a + PI / 2 + _rng.randf_range(-0.6, 0.6)
		var mid := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.95, 1.3) + Vector3.UP * (0.1 + 0.17 * (i % 2))
		var half := Vector3(cos(turn), _rng.randf_range(-0.05, 0.05), sin(turn)) * _rng.randf_range(0.4, 0.62)
		_log(st, mid - half, mid + half, _rng.randf_range(0.085, 0.13))
	for ring in 2:   # an den Stamm gelehnt: innen steil und hoch, außen flacher
		var n: int = [13, 16][ring]
		for i in n:
			var a := TAU * (i + 0.5 * ring) / n + _rng.randf_range(-0.12, 0.12)
			var b := a + _rng.randf_range(-0.22, 0.22)
			var foot: Vector3 = Vector3(cos(a), 0, sin(a)) * ([1.15, R][ring] + _rng.randf_range(-0.08, 0.08)) + Vector3.UP * 0.04
			var top: Vector3 = Vector3(cos(b), 0, sin(b)) * [0.72, 0.98][ring] + Vector3.UP * (float([1.25, 0.85][ring]) + _rng.randf_range(-0.2, 0.2))
			_log(st, foot, top, _rng.randf_range(0.07, 0.12))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = log_mat
	mi.set_meta("far_view", true)
	holder.add_child(mi)
	_fl.append(_flames(46, 1.15, R * 0.95, 0.7, 0.35, Vector2(1.05, 1.75), 1.5))
	_fl.append(_flames(16, 1.3, 0.8, 0.5, 0.95, Vector2(1.3, 2.3), 1.9))
	for f in _fl:
		holder.add_child(f)
	_show()   # die großen Zungen am Stamm hoch


func lift(y: float) -> void:
	holder.position.y = y


func _process(_delta: float) -> void:
	for f in _fl:
		var k := lerpf(1.0, 2.2, fire)
		f.scale = Vector3.ONE * k
		f.emission_ring_inner_radius = 0.0
		f.emission_ring_radius = 1.25 / k   # die Flammen bleiben im Korb


func level() -> float:
	return maxf(power, spirit)


func set_power(k: float) -> void:
	power = k
	_show()


func _show() -> void:
	flame_mat.set_shader_parameter("power", level())
	log_mat.set_shader_parameter("power", level())
	for f in _fl:
		f.visible = level() > 0.02


## Weißglut 0..1.
func set_spirit(k: float) -> void:
	spirit = k
	_show()
	flame_mat.set_shader_parameter("spirit", k)
	log_mat.set_shader_parameter("spirit", k)


func _log(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	const SIDES := 10
	const RINGS := 5
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	var bow := u * _rng.randf_range(-0.05, 0.05)
	var tint := _rng.randf()
	var bump := []
	for s in SIDES:
		bump.append(_rng.randf_range(0.86, 1.12))
	var len := a.distance_to(b)
	var ps := []
	for i in RINGS + 1:
		var k := i / float(RINGS)
		var c := a.lerp(b, k) + bow * sin(k * PI)
		var ring := []
		for s in SIDES + 1:
			var t := TAU * s / SIDES
			ring.append(c + (u * cos(t) + v * sin(t)) * r * bump[s % SIDES] * (1.0 - 0.12 * k) * _rng.randf_range(0.97, 1.03 if s < SIDES else 0.97))
		ring[SIDES] = ring[0]
		ps.append(ring)
	var put := func(p: Vector3, uv: Vector2, cap: float) -> void:
		var inner := 1.0 - clampf(Vector2(p.x, p.z).length() / R, 0.0, 1.0)
		st.set_color(Color(clampf(inner * 0.9 + p.y * 0.35 + 0.08, 0.0, 1.0), cap, tint))
		st.set_uv(uv)
		st.add_vertex(p)
	st.set_smooth_group(0)
	for i in RINGS:
		for s in SIDES:
			var q := [[i, s], [i + 1, s], [i + 1, s + 1], [i, s], [i + 1, s + 1], [i, s + 1]]
			for e in q:
				put.call(ps[e[0]][e[1]], Vector2(e[1] / float(SIDES), e[0] / float(RINGS) * len * 1.2 + tint), 0.0)
	st.set_smooth_group(-1)
	for e in [[0, a, false], [RINGS, b, true]]:
		for s in SIDES:
			var t0 := TAU * s / SIDES
			var t1 := TAU * (s + 1) / SIDES
			var tri := [[e[1], Vector2(0.5, 0.5)], [ps[e[0]][s], Vector2(0.5 + cos(t0) * 0.5, 0.5 + sin(t0) * 0.5)], [ps[e[0]][s + 1], Vector2(0.5 + cos(t1) * 0.5, 0.5 + sin(t1) * 0.5)]]
			if not e[2]:
				tri.reverse()
			for q in tri:
				put.call(q[0], q[1], 1.0)


func _flames(n: int, life: float, r: float, r_in: float, y: float, size: Vector2, up: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.set_meta("far_view", true)
	p.amount = n
	p.lifetime = life
	p.lifetime_randomness = 0.35
	p.preprocess = life
	p.position.y = y + size.y * 0.35
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = r
	p.emission_ring_inner_radius = r_in
	p.emission_ring_height = 0.35
	p.direction = Vector3.UP
	p.spread = 6.0
	p.gravity = Vector3(0.1, 0.8, 0.05)
	p.initial_velocity_min = up * 0.45
	p.initial_velocity_max = up
	p.radial_accel_min = -1.2
	p.radial_accel_max = -0.4
	p.angle_max = 360.0   # nur Zufallszahl für den Shader
	p.scale_amount_min = 0.65
	p.scale_amount_max = 1.25
	var q := QuadMesh.new()
	q.size = size
	q.material = flame_mat
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
