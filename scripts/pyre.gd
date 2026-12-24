extends Node3D
## Brennender Holzstoß im Korb des Signalfeuers (beacon_look.gd hebt ihn mit dem Turm an): schräg angelehnte und kreuz und quer liegende Scheite, darüber Flammen (shaders/pyre_*).

const Logs := preload("res://scripts/log_look.gd")
const R := 1.45   # Halbmesser des Stoßes
var flame_mat := ShaderMaterial.new()
var log_mat: ShaderMaterial
var power := 0.0    # 0 = aus (nur kaltes Holz), 1 = lodert (world.gd totem_fire)
var spirit := 0.0   # Brennstoff eben nachgelegt: weißglühend, lodert auch am Tag
var fire := 1.0     # Größe der Flammen
var _fl: Array = []
var holder := Node3D.new()   # Scheite und Flammen; der Knoten selbst bleibt am Boden (Wärme, Heilung)
var logs := MeshInstance3D.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 5
	add_child(holder)
	holder.scale = Vector3.ONE * 0.56
	log_mat = Logs.mat()
	flame_mat.shader = preload("res://shaders/pyre_flame.gdshader")
	flame_mat.set_shader_parameter("noise", log_mat.get_shader_parameter("noise"))
	set_spirit(0.0)
	logs.set_meta("far_view", true)
	holder.add_child(logs)
	stack(true)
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


## Holzstoß aufschichten: klein = wenige dicke Scheite wie bei einem Lagerfeuer, sonst der volle Stoß im Korb.
func stack(small: bool) -> void:
	_rng.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if small:
		var burn := func(p: Vector3) -> float:   # verkohlt, wo die Flammen sitzen: innen, in halber Höhe; Füße und Enden bleiben Holz
			return clampf(1.25 - Vector2(p.x, p.z).length() * 1.15, 0.0, 1.0) * exp(-pow((p.y - 0.5) / 0.5, 2.0))
		for i in 4:   # Unterlage: je zwei über Kreuz
			var o := -0.42 if i % 2 == 0 else 0.42
			var y := 0.17 if i < 2 else 0.44
			var l := _rng.randf_range(1.0, 1.15)
			var from := Vector3(-l, y, o) if i < 2 else Vector3(o, y, -l)
			var to := Vector3(l * 0.95, y, o + 0.1) if i < 2 else Vector3(o - 0.12, y, l)
			Logs.add(st, _rng, from, to, 0.17, 1.0 if i != 1 else 0.5, PI * 0.5, burn)
		for i in 9:   # angelehnt: die Spitzen treffen sich über der Mitte
			var a := TAU * i / 9.0 + _rng.randf_range(-0.16, 0.16)
			var foot := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.12, 1.32) + Vector3.UP * 0.08
			var top := Vector3(cos(a + 2.6), 0, sin(a + 2.6)) * 0.2 + Vector3.UP * _rng.randf_range(1.35, 1.75)
			Logs.add(st, _rng, foot, foot.lerp(top, _rng.randf_range(0.9, 1.06)), _rng.randf_range(0.13, 0.18), [1.0, 0.5, 0.3][i % 3], a + _rng.randf_range(-0.5, 0.5), burn)
	else:
		var burn := func(p: Vector3) -> float:
			return clampf((1.0 - Vector2(p.x, p.z).length() / R) * 1.1 + p.y * 0.3, 0.0, 1.0)
		for i in 15:   # liegen am Boden, quer durcheinander
			var a := TAU * i / 15.0 + _rng.randf_range(-0.2, 0.2)
			var turn := a + PI / 2 + _rng.randf_range(-0.6, 0.6)
			var mid := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.95, 1.3) + Vector3.UP * (0.1 + 0.17 * (i % 2))
			var half := Vector3(cos(turn), _rng.randf_range(-0.05, 0.05), sin(turn)) * _rng.randf_range(0.4, 0.62)
			Logs.add(st, _rng, mid - half, mid + half, _rng.randf_range(0.1, 0.14), 1.0 if i % 3 else 0.5, i, burn)
		for ring in 2:   # an den Stamm gelehnt: innen steil und hoch, außen flacher
			var n: int = [10, 12][ring]
			for i in n:
				var a := TAU * (i + 0.5 * ring) / n + _rng.randf_range(-0.12, 0.12)
				var b := a + _rng.randf_range(-0.22, 0.22)
				var foot: Vector3 = Vector3(cos(a), 0, sin(a)) * ([1.15, R][ring] + _rng.randf_range(-0.08, 0.08)) + Vector3.UP * 0.04
				var top: Vector3 = Vector3(cos(b), 0, sin(b)) * [0.6, 0.9][ring] + Vector3.UP * (float([1.25, 0.85][ring]) + _rng.randf_range(-0.2, 0.2))
				Logs.add(st, _rng, foot, top, _rng.randf_range(0.1, 0.15), 1.0 if i % 2 else 0.4, a, burn)
	st.generate_normals()
	logs.mesh = st.commit()
	logs.material_override = log_mat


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
