extends RefCounted
## Wohnhäuser: alle auf demselben Grundstück von 4x4 Feldern. Je Ausbaustufe mehr Haus, weniger Garten.
## Vorn ist +Z: dort sind Tür und Gartentor. Häuser aus älteren Ständen und in fremden Lagern ("klein",
## world.gd small_plot) behalten ihre 2x2 bzw. 3x3 Felder: kleineres Modell mittig, kein Garten.

const SMALL_SIDE := {"hut": 2, "house": 2, "big_house": 3}
## Lage des Hausmodells auf dem großen Grundstück und Streckung auf dem kleinen.
const PLACE := {"hut": Vector3(-0.8, 0, -0.75), "house": Vector3(0, 0, -0.6), "big_house": Vector3(0, 0, -0.05)}
const SMALL := {"hut": Vector3.ONE, "house": Vector3(0.57, 0.78, 0.7), "big_house": Vector3(0.77, 0.77, 0.75)}
## Hitbox des Hauses allein (durch den Garten kann man gehen).
const BOX := {"hut": Vector3(1.6, 3.0, 1.6), "house": Vector3(2.7, 3.7, 2.2), "big_house": Vector3(2.7, 6.6, 2.7)}
const OLD_HP := {"hut": 400.0, "house": 600.0, "big_house": 900.0}   # bis 23. Dez 2026; gilt in fremden Lagern weiter
const DOOR := {"hut": 0.0, "house": -0.375, "big_house": 0.0}   # x der Tür am Modell
const SMOKE := {"hut": Vector3(0.37, 3.0, -0.54), "house": Vector3(1.18, 4.55, 0.0), "big_house": Vector3(0.97, 7.4, -0.98)}
## Fensterscheiben am Modell gemessen: Mitte, Drehung, Größe, mit eigenem Licht?
const WINDOWS := {
	"hut": [[Vector3(-0.738, 1.17, 0), -PI / 2, Vector2(0.44, 0.5), true], [Vector3(0.738, 1.17, 0), PI / 2, Vector2(0.44, 0.5), true]],
	"house": [[Vector3(1.18, 1.41, 0.655), 0.0, Vector2(0.38, 0.6), true], [Vector3(-1.31, 1.41, 0.02), -PI / 2, Vector2(0.54, 0.6), true],
		[Vector3(-0.315, 3.08, 1.075), 0.0, Vector2(0.3, 0.3), false], [Vector3(-0.315, 3.08, -1.08), PI, Vector2(0.3, 0.3), false]],
	"big_house": [[Vector3(-1.2, 1.67, 0), -PI / 2, Vector2(0.7, 0.75), true], [Vector3(1.2, 1.67, 0), PI / 2, Vector2(0.7, 0.75), true],
		[Vector3(0, 3.4, 1.37), 0.0, Vector2(0.68, 0.5), true], [Vector3(0, 4.72, 1.422), 0.0, Vector2(0.74, 0.52), false], [Vector3(0, 5.81, 1.37), 0.0, Vector2(0.42, 0.4), false],
		[Vector3(0, 3.4, -1.37), PI, Vector2(0.68, 0.5), false], [Vector3(0, 4.72, -1.422), PI, Vector2(0.74, 0.52), false], [Vector3(0, 5.81, -1.37), PI, Vector2(0.42, 0.4), false],
		[Vector3(-1.303, 3.42, 0), -PI / 2, Vector2(0.72, 0.52), false], [Vector3(-1.347, 4.72, 0), -PI / 2, Vector2(0.72, 0.52), false],
		[Vector3(1.303, 3.42, 0), PI / 2, Vector2(0.72, 0.52), false], [Vector3(1.347, 4.72, 0), PI / 2, Vector2(0.72, 0.52), false]],
}
## Beete: Pflanze, Mitte x, z, Breite, Tiefe
const BEDS := {
	"hut": [["wheat", 1.45, -0.1, 0.55, 3.1], ["carrot", 0.6, -0.55, 0.5, 2.2], ["potato", 0.35, 1.3, 0.9, 0.6], ["carrot", -1.55, 1.05, 0.4, 1.2]],
	"house": [["potato", 1.0, 1.3, 1.4, 0.55], ["carrot", -1.4, 1.3, 0.7, 0.55]],
	"big_house": [["carrot", 1.2, 1.66, 1.0, 0.26], ["potato", -1.2, 1.66, 1.0, 0.26]],
}
const Crop := preload("res://scripts/crop.gd")
static var _made := {}   # Haus -> [Netz, Material, MultiMesh, Pflanze?], von allen Gärten geteilt


static func xf(id: String, small: bool) -> Transform3D:
	return Transform3D(Basis.from_scale(SMALL[id]), Vector3.ZERO) if small else Transform3D(Basis(), PLACE[id])


static func add_to(root: Node3D, id: String) -> void:
	if not _made.has(id):
		_made[id] = _build(id)
	var plants := Node3D.new()
	plants.name = "YardPlants"   # season_deco.gd blendet sie im Winter aus
	root.add_child(plants)
	for p in _made[id]:
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = p[0]
		mi.material_override = p[1]
		mi.visibility_range_end = 70.0
		(plants if p[2] else root).add_child(mi)


static func _mm(mesh: Mesh, at: Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	return mm


static func _build(id: String) -> Array:
	var out := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	# Erde: flache, unebene Hügel statt eines glatten Kastens
	var clod := SphereMesh.new()
	clod.radius = 0.5
	clod.height = 1.0
	clod.radial_segments = 10
	clod.rings = 5
	var soil := []
	for b in BEDS[id]:
		var nx := maxi(1, roundi(b[3] / 0.2))
		var nz := maxi(1, roundi(b[4] / 0.2))
		for i in nx:
			for j in nz:
				var c := Vector3(b[1] - b[3] / 2 + (i + 0.5) * b[3] / nx + rng.randf_range(-0.03, 0.03), 0.0, b[2] - b[4] / 2 + (j + 0.5) * b[4] / nz + rng.randf_range(-0.03, 0.03))
				soil.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(0.36, rng.randf_range(0.12, 0.2), 0.36)), c))
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.12, 0.075, 0.042)
	sm.roughness = 1.0
	out.append([_mm(clod, soil), sm, false])
	# Zaun: gespaltene Pflöcke mit zwei Latten, vorn eine Lücke vor der Tür
	var stick := CylinderMesh.new()
	stick.top_radius = 0.4
	stick.bottom_radius = 0.5
	stick.height = 1.0
	stick.radial_segments = 6
	stick.rings = 1
	var wood := []
	var high := 0.6
	var door: float = PLACE[id].x + DOOR[id]
	var back := -1.92 if id != "big_house" else 1.4   # das große Haus hat nur noch einen Vorgarten
	var runs := [[Vector2(-1.92, 1.92), Vector2(door - 0.45, 1.92)], [Vector2(door + 0.45, 1.92), Vector2(1.92, 1.92)], [Vector2(1.92, 1.92), Vector2(1.92, back)], [Vector2(-1.92, 1.92), Vector2(-1.92, back)]]
	if id == "hut":
		runs.append([Vector2(-1.92, -1.92), Vector2(1.92, -1.92)])
	for r in runs:
		var ln: float = r[0].distance_to(r[1])
		var n := maxi(1, roundi(ln / 0.24))
		for i in n + 1:
			var q: Vector2 = r[0].lerp(r[1], float(i) / n)
			var h := high * rng.randf_range(0.88, 1.12) * (1.15 if i == 0 or i == n else 1.0)
			var th := 0.085 if i == 0 or i == n else 0.055
			wood.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.06, 0.06), rng.randf() * TAU, rng.randf_range(-0.06, 0.06))) * Basis.from_scale(Vector3(th, h + 0.1, th)), Vector3(q.x, h / 2 - 0.05, q.y)))
		var along := Vector3(r[1].x - r[0].x, 0, r[1].y - r[0].y).normalized()
		for y in [0.36, 0.76]:
			var mid: Vector2 = (r[0] + r[1]) / 2
			var up := Basis(along.cross(Vector3.UP), along, Vector3.UP)   # Stab liegt entlang der Reihe
			wood.append(Transform3D(up * Basis.from_scale(Vector3(0.05, ln, 0.04)), Vector3(mid.x, high * y, mid.y)))
	var wm := StandardMaterial3D.new()
	wm.albedo_texture = load("res://assets/textures/bark_oak.png")
	wm.albedo_color = Color(0.6, 0.53, 0.45)
	wm.uv1_triplanar = true
	wm.uv1_scale = Vector3.ONE * 2.5
	out.append([_mm(stick, wood), wm, false])
	# Trittsteine von der Tür zum Gartentor
	var steps := []
	var z: float = PLACE[id].z + BOX[id].z * 0.5 + 0.2
	while z < 1.95:
		steps.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(1.9, 0.45, 1.9) * rng.randf_range(0.85, 1.15)), Vector3(door + rng.randf_range(-0.12, 0.12), 0.0, z)))
		z += 0.3
	var pebble: Node = load("res://assets/models/pebble.glb").instantiate()
	var pm: Mesh = pebble.find_children("*", "MeshInstance3D", true, false)[0].mesh
	pebble.free()
	var grey := StandardMaterial3D.new()
	grey.albedo_texture = (pm.surface_get_material(0) as BaseMaterial3D).albedo_texture
	grey.albedo_color = Color(0.5, 0.48, 0.44)
	grey.roughness = 0.95
	out.append([_mm(pm, steps), grey, false])
	# Gemüse: dieselben Modelle wie auf dem Acker
	for kind in ["wheat", "carrot", "potato"]:
		var at := []
		for b in BEDS[id]:
			if b[0] != kind:
				continue
			var n := maxi(1, roundi(maxf(b[3], b[4]) / 0.45))
			for i in n:
				var o := (i + 0.5) / n - 0.5
				var c := Vector3(b[1] + (o * b[3] if b[3] > b[4] else rng.randf_range(-0.06, 0.06)), 0.07, b[2] + (o * b[4] if b[4] >= b[3] else rng.randf_range(-0.04, 0.04)))
				at.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * Crop.VEG_MODELS[kind][1] * rng.randf_range(0.75, 0.95)), c))
		if at.size():
			var m: MeshInstance3D = Crop._shared(kind)
			out.append([_mm(m.mesh, at), null, true])
			m.free()
	return out
