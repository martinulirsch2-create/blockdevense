extends RefCounted
## Efeu an alten Mauern: sucht sich steile Flächen des Modells, wächst in Büscheln vom Boden hoch und franst nach oben aus. Nur Schmuck.
const Deco := preload("res://scripts/cave_deco.gd")
const FAR := 85.0

static var _tuft: Mesh


## mi = Modell, host = Knoten in Metern (y 0 = Boden). clumps = Zahl der Büschel, high = Höhe des höchsten.
static func grow(host: Node3D, mi: MeshInstance3D, seed_: int, clumps: int, high: float) -> int:
	Deco._materials()
	var t := Transform3D()
	var up: Node = mi
	while up != host:
		t = (up as Node3D).transform * t
		up = up.get_parent()
	var f := mi.mesh.get_faces()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var pts := []   # [Ort, Normale], nach Fläche verteilt
	var tris := f.size() / 3
	var mean := 0.0
	for k in 14000:
		var q := (rng.randi() % tris) * 3
		var a := t * f[q]
		var b := t * f[q + 1]
		var c := t * f[q + 2]
		var x := (c - a).cross(b - a)
		var area := x.length()
		if area < 0.000001:
			continue
		if k < 300:   # erst die mittlere Dreiecksgröße kennenlernen
			mean += area / 300.0
			continue
		var n := x / area
		if absf(n.y) > 0.62 or a.y > high + 0.5:
			continue
		for r in mini(1 + int(area / mean * 0.7 + rng.randf()), 24):
			var u := rng.randf()
			var v := rng.randf()
			if u + v > 1.0:
				u = 1.0 - u
				v = 1.0 - v
			pts.append([a + (b - a) * u + (c - a) * v, n])
	var foot := pts.filter(func(p): return p[0].y > 0.05 and p[0].y < 0.7)
	if foot.is_empty():
		return 0
	var out: Array[Transform3D] = []
	var tone: Array[Color] = []
	var cells := {}   # nicht zwei Büschel auf dieselbe Handbreit
	for i in clumps:
		var root: Array = foot[rng.randi() % foot.size()]
		var h := high * rng.randf_range(0.35, 1.0)
		var w := rng.randf_range(0.7, 1.7)
		var ph := rng.randf() * TAU
		var hue := rng.randf()
		for p in pts:
			var d: Vector3 = p[0] - root[0]
			var k := d.y / h
			if k > 1.0 or p[1].dot(root[1]) < 0.2:
				continue
			var lean := sin(d.y * 1.3 + ph) * 0.35 * w   # schlängelt sich hinauf
			var side := Vector2(d.x, d.z).length() * signf(d.x * root[1].z - d.z * root[1].x + 0.0001) - lean
			var wide := w * sqrt(maxf(1.0 - k, 0.0)) * (0.65 + 0.35 * sin(d.y * 3.1 + ph * 2.0))
			if absf(side) > wide or rng.randf() < pow(absf(side) / wide, 3.0) * 0.8 or d.length() > high * 1.3:
				continue
			var z: Vector3 = p[1]
			var xx := Vector3.UP.cross(z).normalized()
			for more in 4:   # daneben weiter ausfüllen, damit das Blattwerk schließt
				var at: Vector3 = p[0] + z * 0.02
				if more > 0:
					at += xx * rng.randf_range(-0.24, 0.24) + z.cross(xx) * rng.randf_range(-0.24, 0.24)
				var cell := Vector3i((at * 6.0).floor())
				if cells.has(cell):
					continue
				cells[cell] = true
				_put(out, tone, at, xx, z, k, hue, rng)
	if out.is_empty():
		return 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tuft()
	mm.instance_count = out.size()
	for i in out.size():
		mm.set_instance_transform(i, out[i])
		mm.set_instance_color(i, tone[i])
	var m := MultiMeshInstance3D.new()
	m.name = "Ivy"
	m.multimesh = mm
	m.material_override = Deco._mat.liane
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = FAR
	m.visibility_range_end_margin = 6.0
	m.set_meta("far_view", true)
	host.add_child(m)
	return out.size()


static func _put(out: Array[Transform3D], tone: Array[Color], at: Vector3, xx: Vector3, z: Vector3, k: float, hue: float, rng: RandomNumberGenerator) -> void:
	var b := Basis(xx, z.cross(xx), z).rotated(z, rng.randf_range(-0.6, 0.6)).scaled(Vector3.ONE * rng.randf_range(0.9, 1.45) * (1.0 - 0.35 * maxf(k, 0.0)))
	out.append(Transform3D(b, at))
	tone.append(Color(0.75, 0.9, 0.75).lerp(Color(1.1, 1.0, 0.8), hue * 0.6 + rng.randf() * 0.4) * rng.randf_range(0.75, 1.15))


## Handgroßes Büschel, flach an der Wand (Wand = XY, +Z schaut heraus): Blätter überlappen wie Schindeln.
static func tuft() -> Mesh:
	if _tuft:
		return _tuft
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for i in 6:
		var at := Vector3(rng.randf_range(-0.13, 0.13), rng.randf_range(-0.09, 0.15), rng.randf_range(0.015, 0.06))
		var a := rng.randf_range(-1.1, 1.1)
		var d := Vector3(sin(a), -cos(a), rng.randf_range(0.15, 0.5)).normalized()   # Spitze hängt und steht etwas ab
		var w := d.cross(Vector3.BACK).normalized()
		var n := w.cross(d).normalized()
		if n.z < 0.0:
			n = -n
		var s := rng.randf_range(0.11, 0.18)
		var col := Color(0.14, 0.3, 0.09).lerp(Color(0.3, 0.47, 0.15), rng.randf())
		for sx in [-1.0, 1.0]:
			for q in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var u := Vector2(sx * q[0] * 0.5, q[1])
				st.set_uv(Vector2(u.x + 0.5, u.y))
				st.set_color(Color(col, 1.0))
				st.set_normal((n - w * sx * 0.3).normalized())
				var o := (w * u.x * 1.15 + d * u.y + n * absf(u.x) * 0.25) * s
				st.set_custom(0, Color(o.x, o.y, o.z, 0))
				st.add_vertex(at + o)
	st.index()
	_tuft = st.commit()
	return _tuft
