extends RefCounted
## Höhleneingänge (Bärenbau und Zugang zur großen Höhle): bemooster Fels, Efeu, Lianen über dem Schlund, Farne und Geröll am Fuß.
## Der Bau hat Knochen vor der Tür, aus der großen Höhle ziehen Dunst und Lichtpunkte. Nur Schmuck, folgt aus dem Ort (bei allen gleich).

const Deco := preload("res://scripts/cave_deco.gd")
static var _mats := {}


## node = StaticBody aus wildlife.gd den_node, k = Größe, big = Zugang zur großen Höhle
static func dress(world: Node3D, node: Node3D, k: float, big: bool) -> void:
	Deco._materials()
	var at := node.position
	var land: int = world.biome(at.x, at.z)
	var mi: MeshInstance3D = node.find_children("*", "MeshInstance3D", true, false)[0]
	mi.material_override = rock(land)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(floori(at.x), floori(at.z)))
	var tm := mi.mesh.generate_triangle_mesh()
	var lots := {}
	if land == 0:
		preload("res://scripts/ivy.gd").grow(node, mi, rng.randi(), 7, 2.9 * k)
		_curtain(tm, lots, k, rng)
	_foot(world, node, tm, lots, k, land, big, rng)
	Deco._emit(node, lots, rock(land), 60.0)
	if big:
		var ext := Vector3(1.0, 0.9, 0.8) * k
		Deco._motes(node, Vector3(0, 1.0, 1.4) * k, ext, Color(0.4, 0.75, 0.8, 0.035), 14, 2.4, Vector3(0, 0.03, 0.32))
		Deco._motes(node, Vector3(0, 1.1, 1.8) * k, ext, Color(0.45, 1.0, 0.85), 16, 0.05, Vector3(0, 0.06, 0.16))
		var l := OmniLight3D.new()
		l.light_color = Color(0.35, 0.85, 0.8)
		l.omni_range = 4.5 * k
		l.light_energy = 0.55
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 45.0
		l.distance_fade_length = 10.0
		l.position = Vector3(0, 0.7, 0.9) * k
		node.add_child(l)


static func rock(land: int) -> ShaderMaterial:
	if not _mats.has(land):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/den_rock.gdshader")
		m.set_shader_parameter("rock_c", preload("res://assets/ground/rock_c.webp"))
		m.set_shader_parameter("rock_n", preload("res://assets/ground/rock_n.webp"))
		m.set_shader_parameter("moss_c", preload("res://assets/ground/moss_c.webp"))
		m.set_shader_parameter("land", land)
		_mats[land] = m
	return _mats[land]


## Lianen von der Kante über dem Eingang: in der Mitte kurz, an den Seiten bis fast zum Boden.
static func _curtain(tm: TriangleMesh, lots: Dictionary, k: float, rng: RandomNumberGenerator) -> void:
	var tall := Deco.mesh("liane_long").get_aabb().size.y
	for row in 2:
		var x := -1.35
		while x < 1.4:
			x += rng.randf_range(0.17, 0.3)
			var z := 4.0
			while z > 1.0:   # von vorn nach hinten: die erste Stelle mit Fels darüber ist die Kante
				var h := tm.intersect_ray(Vector3(x, 0.9, z), Vector3.UP)
				if not h.is_empty() and h.normal.y < -0.1 and h.position.y < 3.0:
					var top: float = h.position.y
					var low := lerpf(1.75, 0.45, clampf(absf(x) / 1.2, 0.0, 1.0)) + rng.randf_range(-0.2, 0.25)
					if top - low > 0.25:
						var len := (top - low) * k
						Deco._add(lots, "wood", "liane_long", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(0.6, len / tall, 0.6)), Vector3(x, top + 0.04, z - 0.1 - row * 0.25) * k))
					break
				z -= 0.08


static func _foot(world: Node3D, node: Node3D, tm: TriangleMesh, lots: Dictionary, k: float, land: int, big: bool, rng: RandomNumberGenerator) -> void:
	var n := 30
	for i in n:
		var a := (i + rng.randf_range(-0.35, 0.35)) * TAU / n
		var d := Vector3(sin(a), 0, cos(a))
		if absf(d.x) < 0.42 and d.z > 0.0:
			continue   # der Weg hinein bleibt frei
		var h := tm.intersect_ray(d * 8.0 + Vector3.UP * 0.35, -d)
		if h.is_empty():
			continue
		var kind: String = ["fern", "fern", "rock", "fern", "rock"][rng.randi() % 5] if land == 0 else "rock"
		var p: Vector3 = (h.position + d * rng.randf_range(0.05, 0.4)) * k
		_drop(world, node, lots, kind, p, rng.randf_range(0.55, 1.1) if kind == "fern" else rng.randf_range(0.35, 0.95), rng)
	for i in 4 if big else 7:   # vor dem Eingang
		var p := Vector3(rng.randf_range(1.1, 2.6) * (1 if i % 2 else -1), 0, rng.randf_range(3.6, 5.6)) * k
		_drop(world, node, lots, "rock" if big else ["bones", "bones", "skull"][i % 3], p, rng.randf_range(0.25, 0.5) if big else 0.9, rng)


static func _drop(world: Node3D, node: Node3D, lots: Dictionary, kind: String, p: Vector3, s: float, rng: RandomNumberGenerator) -> void:
	var g := node.transform * p
	g.y = world.ground_y(g.x, g.z) - (0.1 * s if kind == "rock" else 0.02)
	Deco._add(lots, "hall", kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), node.transform.affine_inverse() * g))
