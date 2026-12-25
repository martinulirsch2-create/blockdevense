extends Node3D
## Regen und Gewitter: Rauschen von Regen und Wind, verästelte Blitze (nah und am Horizont), Donner nach Entfernung,
## Tropfen, die auf Boden und Dächern aufspritzen. Rein örtlich, nichts davon geht übers Netz.

const DROPS := 110
var world: Node
var _rain: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _mm: MultiMesh
var _splash: MultiMeshInstance3D
var _next := 0
var _due := 0.0
var _now := 0.0


func _ready() -> void:
	world = get_parent()
	_rain = _noise("rain_loop")
	_wind = _noise("wind_loop")
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(0.24, 0.16)
	q.center_offset = Vector3(0, 0.08, 0)
	_mm.mesh = q
	_mm.instance_count = DROPS
	for i in DROPS:
		_mm.set_instance_custom_data(i, Color(-9, 0, 0))
	_splash = MultiMeshInstance3D.new()
	_splash.multimesh = _mm
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/rain_splash.gdshader")
	_splash.material_override = m
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	_splash.top_level = true
	add_child(_splash)


func _noise(n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_stream(n)
	p.bus = "Ambience"
	p.volume_db = -80.0
	add_child(p)
	return p


func _hear(p: AudioStreamPlayer, k: float, db: float) -> void:
	p.volume_db = linear_to_db(maxf(k, 0.0001)) + db
	if (k > 0.01) != p.playing and p.stream:
		p.playing = k > 0.01


func _process(delta: float) -> void:
	var out: float = 1.0 - world.cave_dim
	var wet: float = world.weather_k if world.rain and world.rain.emitting else 0.0
	if world._snowing:
		wet *= 0.08   # Schnee fällt leise
	_hear(_rain, wet * (0.55 + 0.45 * world.weather_storm_k) * out, 2.0)
	_hear(_wind, clampf(world.weather_storm_k + world.weather_k * 0.25, 0.0, 1.0) * out, 0.0)
	if world.rain:
		world.rain.visible = world.cave_dim < 0.5   # kein Regen durch Höhlendecken und Hausdächer
	_now += delta
	var cam := get_viewport().get_camera_3d()
	_splash.visible = wet > 0.2 and out > 0.5 and cam != null
	if not _splash.visible:
		return
	_splash.material_override.set_shader_parameter("now", _now)
	_splash.material_override.set_shader_parameter("lit", clampf(world.env.ambient_light_energy, 0.12, 0.9))
	_due = minf(_due + delta * DROPS / 0.36 * world.rain.amount_ratio, 12.0)
	var space := get_world_3d().direct_space_state
	while _due >= 1.0:
		_due -= 1.0
		var a := randf() * TAU
		var r := sqrt(randf()) * 9.0
		var p := cam.global_position - cam.global_basis.z * 5.0 + Vector3(cos(a) * r, 0, sin(a) * r)
		var top := maxf(world.ground_y(p.x, p.z), cam.global_position.y) + 9.0
		var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, top - 24.0, p.z), 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.4:
			continue
		var y: float = maxf(hit.position.y, world.water_level(p.x, p.z))
		_mm.set_instance_transform(_next, Transform3D(Basis.from_scale(Vector3.ONE * randf_range(0.7, 1.25)), Vector3(p.x, y + 0.01, p.z)))
		_mm.set_instance_custom_data(_next, Color(_now, randf(), 0))
		_next = (_next + 1) % DROPS


## Wetterleuchten: Blitz weit draußen, der Donner braucht seine Zeit.
func far_bolt() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or world.cave_dim > 0.5:
		return
	var a := randf() * TAU
	var d := randf_range(230.0, 520.0)
	var at := cam.global_position + Vector3(cos(a) * d, 0, sin(a) * d)
	at.y = world.ground_y(at.x, at.z) - 4.0 if absf(at.x) < world.HALF and absf(at.z) < world.HALF else -6.0
	_draw(at, d * 0.42, d / 260.0, d * 0.16)
	thunder(at)


## Einschlag in der Nähe.
func near_bolt(at: Vector3) -> void:
	_draw(at, 60.0, 0.34, 9.0)
	thunder(at)


func thunder(at: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(at) if cam else 100.0
	if d < 90.0:
		_crash("thunder", 2.0 - d * 0.09)
	get_tree().create_timer(maxf(d / 340.0, 0.05), false).timeout.connect(func() -> void: _crash("thunder_far", -1.0 - d * 0.018))


## Eigener Spieler je Donner: der gemeinsame Menü-Spieler würde beim nächsten Klick abbrechen.
func _crash(n: String, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.get_stream(n)
	p.bus = "SFX"
	p.volume_db = db + linear_to_db(maxf(1.0 - world.cave_dim, 0.03))
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()


## Gezackter Hauptstrahl mit Ästen als ein Netz; der Shader dreht die Bänder zur Kamera.
func _draw(at: Vector3, high: float, wide: float, sway: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var top := Vector3(randf_range(-1, 1) * sway, high, randf_range(-1, 1) * sway)
	var main := _path(top, Vector3.ZERO, sway * 0.55, 6)
	_ribbon(st, main, wide, wide * 0.75)
	for k in 7:
		var i := randi_range(4, main.size() - 8)
		var from: Vector3 = main[i]
		var ln := from.y * randf_range(0.25, 0.6)
		var turn := randf() * TAU
		var twig := _path(from, from + Vector3(cos(turn) * ln * 0.7, -ln, sin(turn) * ln * 0.7), ln * 0.18, 4)
		_ribbon(st, twig, wide * 0.5, 0.0)
		if k < 4:
			var f2: Vector3 = twig[8]
			_ribbon(st, _path(f2, f2 + Vector3(cos(turn + 1.2) * ln * 0.3, -ln * 0.3, sin(turn + 1.2) * ln * 0.3), ln * 0.07, 3), wide * 0.28, 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/bolt.gdshader")
	m.render_priority = 20   # nach den Wolken, sonst decken die ihn zu
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 20.0
	add_child(mi)
	mi.global_position = at
	var tw := mi.create_tween()   # zuckt zweimal nach
	for v in [[1.0, 0.05], [0.25, 0.05], [1.0, 0.04], [0.45, 0.07], [0.8, 0.04], [0.0, 0.3]]:
		tw.tween_method(func(x: float) -> void: m.set_shader_parameter("power", x), v[0], v[0] * 0.75, v[1])
	tw.tween_callback(mi.queue_free)


## Mittelpunktverschiebung: jedes Mal halbieren und seitlich versetzen.
static func _path(a: Vector3, b: Vector3, off: float, times: int) -> PackedVector3Array:
	var pts := PackedVector3Array([a, b])
	for t in times:
		var out := PackedVector3Array()
		for i in pts.size() - 1:
			out.append(pts[i])
			out.append((pts[i] + pts[i + 1]) * 0.5 + Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)) * off)
		out.append(pts[-1])
		pts = out
		off *= 0.52
	return pts


static func _ribbon(st: SurfaceTool, pts: PackedVector3Array, w0: float, w1: float) -> void:
	for i in pts.size() - 1:
		for v in [[0, -1.0], [1, -1.0], [1, 1.0], [0, -1.0], [1, 1.0], [0, 1.0]]:
			var j: int = i + v[0]
			var dir := (pts[mini(j + 1, pts.size() - 1)] - pts[maxi(j - 1, 0)]).normalized()
			st.set_custom(0, Color(dir.x, dir.y, dir.z, lerpf(w0, w1, float(j) / (pts.size() - 1))))
			st.set_uv(Vector2(v[1], 0))
			st.add_vertex(pts[j])
