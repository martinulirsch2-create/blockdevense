extends Node3D
## Die Stunden vor dem Angriff: Nebel kriecht aus dem Wald, am Waldrand geht eine Fackel nach der anderen an, bis sich der Ring
## kurz vor Mitternacht schließt; dann das Horn, und die Augen des Totems flammen auf (totem.gd flare). Die Fackeln stehen
## rundum und verraten die Richtung nicht: das bleibt der Glocke am Wachturm. Dazu nachts die Augen der Endburg am Horizont.
## Hängt nur an Weltsaat, Tag und Stunde: bei allen Spielern gleich, ohne Netz.

const TorchFlame := preload("res://scripts/torch_flame.gd")
const COUNT := 28
const RING := false     # Fackelkranz ums Lager: abgeschaltet, es bleibt der Nachtnebel
const FIRST := 22.05     # Stunde der ersten Fackel, eine Stunde dauert nachts 37 Sekunden
const SPAN := 1.8
const OUT := 5.0         # ab hier gehen sie wieder aus
const MISTS := 130
const EYE_COL := Color(1.0, 0.16, 0.05)

var world: Node
var _day := -1
var torches: Array = []   # [Knoten, Stunde des Anzündens, Flamme]
var glow: MultiMeshInstance3D
var mist: MultiMeshInstance3D
var _mist_r: Array[float] = []
var _tick := 0.0
var far: Array[MeshInstance3D] = []


func _quad(size: Vector2, shader: String, params: Dictionary) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	for p in params:
		m.set_shader_parameter(p, params[p])
	q.material = m
	return q


func _many(mesh: Mesh, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.custom_aabb = AABB(Vector3(-130, -40, -130), Vector3(260, 120, 260))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## Kommt heute überhaupt jemand?
func attack_night() -> bool:
	return Game.has_axe and not world.game_over and world.story.ending != "burn" and world.nights.tonight() != "calm"


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.1
	var h: float = world.hour
	_far(h)
	var on := attack_night() and (h >= 19.0 or h < 6.0)
	if on and _day != world.day_count:
		_plan()
	if mist:
		mist.visible = on
		glow.visible = on and RING
	if not on:
		if not torches.is_empty():
			_clear()
		return
	_mist(h)
	for i in torches.size():
		var t: Array = torches[i]
		var lit: bool = h < OUT + i * 0.9 / torches.size() if h < 12.0 else h >= t[1]
		var f: Node3D = t[2]
		if f.visible != lit:
			f.visible = lit
			f.process_mode = Node.PROCESS_MODE_INHERIT if lit else Node.PROCESS_MODE_DISABLED
			glow.multimesh.set_instance_custom_data(i, Color(i / float(COUNT), 1.0 if lit else 0.0, 0))


func _clear() -> void:
	for t in torches:
		t[0].queue_free()
	torches.clear()
	_day = -1


## Fackeln und Schwaden für diese Nacht aufstellen: auf festem Boden, nicht im Wasser, nicht an Bauwerken.
func _plan() -> void:
	_clear()
	_day = world.day_count
	if mist == null:
		mist = _many(_quad(Vector2(24, 7), "res://shaders/night_mist.gdshader", {}), MISTS)
		glow = _many(_quad(Vector2(1.5, 1.5), "res://shaders/far_glow.gdshader", {"min_angle": 0.017, "shift": 0.4}), COUNT)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.world_seed, "dusk", _day])
	_mist_r.clear()
	for i in MISTS:
		var a := TAU * i / MISTS + rng.randf_range(-0.05, 0.05)
		var r := rng.randf_range(44.0, 100.0)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		p.y = world.ground_y(p.x, p.z) + rng.randf_range(1.2, 2.2)
		mist.multimesh.set_instance_transform(i, Transform3D(Basis(), p))
		_mist_r.append(r)
	var start := rng.randf() * TAU
	for i in COUNT if RING else 0:
		glow.multimesh.set_instance_custom_data(i, Color(0, 0, 0))
		var a := TAU * i / COUNT + rng.randf_range(-0.07, 0.07)
		for attempt in 6:
			var r := rng.randf_range(58.0, 72.0)
			var p := Vector3(cos(a) * r, 0, sin(a) * r)
			p.y = world.ground_y(p.x, p.z)
			if world._water_near(Vector2(p.x, p.z), 1.5) or world.water_level(p.x, p.z) > p.y - 0.1 or get_tree().get_nodes_in_group("structures").any(func(s): return s.global_position.distance_squared_to(p) < 9.0):
				continue
			var late := absf(angle_difference(start, a)) / PI   # läuft von einer Stelle aus nach beiden Seiten um das Lager
			_torch(p, FIRST + SPAN * late, rng)
			break


func _torch(p: Vector3, at: float, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation = Vector3(rng.randf_range(-0.1, 0.1), rng.randf() * TAU, rng.randf_range(-0.1, 0.1))
	add_child(n)
	var stick := CylinderMesh.new()
	stick.top_radius = 0.035
	stick.bottom_radius = 0.045
	stick.height = 2.3
	stick.radial_segments = 7
	stick.material = _mat(Color(0.2, 0.13, 0.07))
	var rag := SphereMesh.new()
	rag.radius = 0.09
	rag.height = 0.26
	rag.radial_segments = 8
	rag.rings = 4
	rag.material = _mat(Color(0.09, 0.07, 0.05))
	for part in [[stick, 0.95], [rag, 2.1]]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.position.y = part[1]
		mi.visibility_range_end = 120.0
		n.add_child(mi)
	var f := TorchFlame.new()
	f.size = 1.4
	f.with_light = Game.gfx_quality() > 0
	f.light_range = 12.0
	f.light_energy = 3.5
	f.position.y = 2.2
	f.visible = false
	f.process_mode = Node.PROCESS_MODE_DISABLED
	n.add_child(f)
	if f.light:   # der Waldrand soll vom Lager aus aufleuchten
		f.light.distance_fade_begin = 95.0
	glow.multimesh.set_instance_transform(torches.size(), Transform3D(Basis(), n.transform * Vector3(0, 2.3, 0)))
	torches.append([n, at, f])


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m


## Die Schwaden erscheinen von außen nach innen: so kriecht der Nebel aus dem Wald auf das Lager zu.
func _mist(h: float) -> void:
	var front := lerpf(112.0, 40.0, clampf((h - 19.3) / 3.4, 0.0, 1.0)) if h >= 12.0 else 40.0
	var k := 0.95 if h >= 12.0 else 0.95 * (1.0 - smoothstep(4.8, 5.9, h))
	for i in MISTS:
		mist.multimesh.set_instance_custom_data(i, Color(fposmod(i * 0.618, 1.0), k * smoothstep(front - 4.0, front + 14.0, _mist_r[i]), 0))
	var c: Color = world.env.fog_light_color
	(mist.multimesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("col", c.lerp(Color(0.42, 0.5, 0.68), 0.7))


## Endburg: glühende Augen am höchsten Turm und roter Schein dahinter, bis sie gefallen ist.
func _far(h: float) -> void:
	if world.citadel_eyes == Vector3.INF:
		return
	if far.is_empty():
		var s: float = world.citadel_scale
		for q in [[Vector2(6.5, 3.25) * s, {"kind": 1, "col": EYE_COL, "shift": 4.0 * s, "near_a": 50.0, "near_b": 90.0}],
				[Vector2(75, 46) * s, {"kind": 2, "col": Color(0.55, 0.07, 0.03), "shift": -30.0 * s, "near_a": 70.0, "near_b": 150.0}]]:
			var mi := MeshInstance3D.new()
			mi.mesh = _quad(q[0], "res://shaders/far_glow.gdshader", q[1])
			mi.extra_cull_margin = 120.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			mi.global_position = world.citadel_eyes - Vector3(0, 0.0 if q[1].kind == 1 else 9.0 * s, 0)
			far.append(mi)
	var k := smoothstep(19.4, 21.0, h) if h >= 12.0 else 1.0 - smoothstep(4.6, 5.8, h)
	k *= (1.0 - 0.75 * world.weather_k) * (1.0 - world.cave_dim)
	if world.citadel_done:
		k = 0.0
	if world.nights.on("fog"):
		k *= 0.35
	for i in 2:
		far[i].mesh.material.set_shader_parameter("k", k * (1.3 if i == 0 else 0.55))
		far[i].visible = k > 0.01
