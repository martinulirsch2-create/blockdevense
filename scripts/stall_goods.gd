extends RefCounted
## Auslage der drei Marktstände (world.gd): Waffen am Tresen, Barren und Säcke, Verträge und Münzen.
## Der Stand selbst bleibt für alle gleich; frei auf dem Tresen ist x -0.45 bis 0.08, seine Vorderwand liegt bei z = 0.6.

const Small := preload("res://scripts/small_look.gd")
const Camp := preload("res://scripts/camp_look.gd")
const TOP := 0.875


static var _paints := {}


static func dress(stall: Node3D, id: String) -> void:
	var root := Node3D.new()
	stall.add_child(root)
	preload("res://scripts/cave_deco.gd")._materials()   # Holz- und Metallfarben, die Camp benutzt
	Camp._add(root, _edge(), _paint(Color(0.17, 0.095, 0.055)), Vector3(0, 0.841, -0.026))   # die Schnittkante des Tresens war ein grauer Streifen
	match id:
		"arms_stall":
			_arms(root)
		"resource_stall":
			_raw(root)
		"worker_stall":
			_deeds(root)
	_merge(root)


## Alle Kleinteile gleicher Farbe zu einem Netz: sonst kostet jeder Stand gut 50 Zeichenaufrufe.
static func _merge(root: Node3D) -> void:
	var by := {}
	for mi in root.get_children():
		if mi is MeshInstance3D:
			by.get_or_add(mi.material_override, []).append(mi)
	for m: Material in by:
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var cs := PackedColorArray()
		var ix := PackedInt32Array()
		for mi: MeshInstance3D in by[m]:
			var a := mi.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var off := vs.size()
			vs.append_array(mi.transform * v)
			var nb := mi.basis.inverse().transposed()
			for n: Vector3 in a[Mesh.ARRAY_NORMAL]:
				ns.append((nb * n).normalized())
			if a[Mesh.ARRAY_COLOR] != null:
				cs.append_array(a[Mesh.ARRAY_COLOR])
			while cs.size() < vs.size():
				cs.append(Color.WHITE)
			for i: int in (a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else range(v.size())):
				ix.append(off + i)
			mi.free()
		var o := []
		o.resize(Mesh.ARRAY_MAX)
		o[Mesh.ARRAY_VERTEX] = vs
		o[Mesh.ARRAY_NORMAL] = ns
		o[Mesh.ARRAY_COLOR] = cs
		o[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o)
		Camp._add(root, am, m, Vector3.ZERO).visibility_range_end = 60.0


static func _model(root: Node3D, path: String, at: Vector3, b: Basis) -> void:
	var n: Node3D = load(path).instantiate()
	n.transform = Transform3D(b, at)
	root.add_child(n)


static func _paint(c: Color, metal := 0.0, rough := 0.9) -> StandardMaterial3D:
	if _paints.has(c):
		return _paints[c]
	var m := StandardMaterial3D.new()
	_paints[c] = m
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func _arms(root: Node3D) -> void:
	for s in [-1.0, 1.0]:   # gekreuzte Schwerter hinter dem Schild an der Vorderwand
		_model(root, "res://assets/models/items/sword_iron.glb", Vector3(s * 0.24, 0.66, 0.624), Basis(Vector3.BACK, PI - s * 0.62) * Basis(Vector3.UP, PI / 2))
	_model(root, "res://assets/models/items/arm_schild.glb", Vector3(0, 0.42, 0.63), Basis.IDENTITY.scaled(Vector3.ONE * 0.72))
	# Eisenhut auf dem Tresen: breite Krempe, genieteter Reif
	var iron := _paint(Color(0.36, 0.35, 0.33), 0.45, 0.42)
	var at := Vector3(-0.2, TOP, 0.3)
	Camp._add(root, Small.lathe([[0.105, 0.05], [0.168, 0.0], [0.176, 0.004], [0.116, 0.062], [0.113, 0.1], [0.1, 0.15], [0.07, 0.188], [0.03, 0.206], [0.0, 0.21]], 24), iron, at)
	Camp._add(root, Small.ring(0.116, 0.012), _paint(Color(0.45, 0.32, 0.15), 0.5, 0.45), at + Vector3(0, 0.07, 0))
	for k in 8:
		Camp._add(root, Small.lathe([[0.007, 0.0], [0.0, 0.006]], 6), iron, at + Vector3(0.121, 0.07, 0).rotated(Vector3.UP, k * TAU / 8), Vector3(0, k * TAU / 8, 0) + Vector3(0, 0, -PI / 2))
	# Fass mit Speeren neben dem Stand
	var f := Vector3(1.36, 0, 0.35)
	Camp._add(root, Small.tub(0.13, 0.155, 0.5), Camp.Dg.timber(1), f)
	for y in [0.1, 0.4]:
		Camp._add(root, Small.ring(0.15 + y * 0.03, 0.016), Camp._iron(), f + Vector3(0, y, 0))
	for k in 4:
		var a := k * 1.7 + 0.4
		var turn := Vector3(sin(a) * 0.1, a, -cos(a) * 0.1)
		var foot := f + Vector3(cos(a), 0, sin(a)) * 0.05 + Vector3(0, 0.05, 0)
		var up := Basis.from_euler(turn) * Vector3.UP
		Camp._add(root, Small.lathe([[0.016, 0.0], [0.015, 1.45]], 6), Camp.Dg.timber(1), foot, turn)
		Camp._add(root, Camp._blade(), iron, foot + up * 1.42, turn, Vector3.ONE * 0.7)


static func _raw(root: Node3D) -> void:
	# Barren auf dem Tresen: Eisen und Kupfer, gestapelt
	var bar := _bar()
	for k in 6:
		var m := _paint([Color(0.4, 0.39, 0.38), Color(0.44, 0.25, 0.14)][k / 3], 0.45, 0.45)
		Camp._add(root, bar, m, Vector3(-0.36 + (k / 3) * 0.24 + [0.0, 0.085, 0.043][k % 3], TOP + (0.05 if k % 3 == 2 else 0.0), 0.3 + 0.01 * (k % 2)), Vector3(0, 0.06 * (k % 3 - 1), 0))
	# Säcke rechts, Stämme links neben dem Stand
	var linen := Camp._soft()
	for k in 3:
		var at: Vector3 = [Vector3(1.4, 0, 0.45), Vector3(1.42, 0, 0.02), Vector3(1.41, 0.24, 0.26)][k]
		Camp._add(root, _sack(k), linen, at, Vector3([0.0, 0.0, 0.25][k], k * 1.9, 0))
	for k in 5:
		var at: Vector3 = [Vector3(-1.42, 0.08, 0), Vector3(-1.58, 0.08, 0.04), Vector3(-1.74, 0.08, -0.02), Vector3(-1.5, 0.215, 0.02), Vector3(-1.66, 0.215, -0.03)][k]
		Camp._add(root, Small.lathe([[0.0, -0.5], [0.075, -0.5], [0.08, 0.0], [0.072, 0.5], [0.0, 0.5]], 9, 0.0, 0.06, k * 2.0), Camp.Dg.timber(1), at, Vector3(PI / 2, 0, 0))


static func _deeds(root: Node3D) -> void:
	var paper := _paint(Color(0.8, 0.72, 0.54))
	var ink := _paint(Color(0.16, 0.11, 0.08))
	# Vertrag mit Schrift und Siegel, Tintenfass mit Feder, Münzstapel
	for k in 2:
		var at := Vector3(-0.3 + k * 0.05, TOP + 0.003 + k * 0.004, 0.33 - k * 0.03)
		var b := Vector3(0, 0.15 + k * 0.4, 0)
		_sheet(root, at, b, Vector2(0.2, 0.27), paper, ink, Color(0.5, 0.06, 0.05))
	Camp._add(root, Small.lathe([[0.03, 0.0], [0.036, 0.02], [0.03, 0.045], [0.014, 0.05], [0.017, 0.062], [0.0, 0.062]], 12), _paint(Color(0.08, 0.08, 0.1), 0.0, 0.25), Vector3(-0.1, TOP, 0.42))
	Camp._add(root, Small.lathe([[0.002, 0.0], [0.003, 0.06], [0.016, 0.1], [0.014, 0.19], [0.0, 0.24]], 5), _paint(Color(0.85, 0.83, 0.78)), Vector3(-0.1, TOP + 0.04, 0.42), Vector3(0.3, 0, -0.35), Vector3(1, 1, 0.15))
	var gold := _paint(Color(0.83, 0.6, 0.2), 0.85, 0.32)
	for k in 4:
		var n: int = [5, 3, 7, 1][k]
		var prof := []
		for i in n:
			prof.append_array([[0.022, i * 0.006], [0.024, i * 0.006 + 0.003], [0.022, i * 0.006 + 0.0055]])
		prof.append([0.0, n * 0.006])
		Camp._add(root, Small.lathe(prof, 14), gold, Vector3(-0.02 + (k % 2) * 0.055, TOP, 0.2 + (k / 2) * 0.06))
	# zwei Aushänge an der Vorderwand, mit Nagel
	for k in 2:
		var at := Vector3(-0.42 + k * 0.78, 0.47 - k * 0.05, 0.624)
		_sheet(root, at, Vector3(PI / 2, 0, 0.07 - k * 0.12), Vector2(0.27, 0.36), paper, ink, Color(0.5, 0.06, 0.05))
		Camp._add(root, Small.lathe([[0.012, 0.0], [0.008, 0.008], [0.0, 0.01]], 8), Camp._iron(), at + Vector3(0, 0.155, 0.002), Vector3(PI / 2, 0, 0))


## Werkbank: der Wetzstein im Modell ist reinweiß, er bekommt eine Hülle aus grauem Stein; davor liegt ein Bauplan auf Pergament.
static func plan(root: Node3D) -> void:
	preload("res://scripts/cave_deco.gd")._materials()
	var own := Node3D.new()
	root.add_child(own)
	var stone := BoxMesh.new()
	stone.size = Vector3(0.302, 0.053, 0.133)
	Camp._add(own, stone, _paint(Color(0.33, 0.32, 0.3), 0.0, 0.8), Vector3(-0.1635, 0.934, -0.106))
	_sheet(own, Vector3(-0.17, 0.914, 0.13), Vector3(0, 0.22, 0), Vector2(0.22, 0.28), _paint(Color(0.8, 0.72, 0.54)), _paint(Color(0.16, 0.11, 0.08)), Color(0.5, 0.06, 0.05))
	_merge(own)


## Beschriebenes Blatt, liegt in der x/z-Ebene (Kopf bei -z).
static func _sheet(root: Node3D, at: Vector3, turn: Vector3, size: Vector2, paper: Material, ink: Material, seal: Color) -> void:
	var b := Basis.from_euler(turn)
	var box := BoxMesh.new()
	box.size = Vector3(size.x, 0.003, size.y)
	Camp._add(root, box, paper, at, turn)
	for i in 7:
		var line := BoxMesh.new()
		var w := size.x * [0.45, 0.8, 0.74, 0.8, 0.68, 0.78, 0.4][i] as float
		line.size = Vector3(w, 0.001, size.y * (0.035 if i == 0 else 0.016))
		var x := 0.0 if i == 0 else w * 0.5 - size.x * 0.4
		Camp._add(root, line, ink, at + b * Vector3(x, 0.002, size.y * (-0.36 + i * 0.09)), turn)
	Camp._add(root, Small.lathe([[0.0, 0.0], [0.02, 0.0], [0.019, 0.004], [0.0, 0.006]], 9, 0.0, 0.1), _paint(seal, 0.0, 0.4), at + b * Vector3(size.x * 0.27, 0.0015, size.y * 0.37), turn)


static func _edge() -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(2.17, 0.086, 0.016)
	return b


## Gegossener Barren: oben schmaler, 8 x 5 x 20 cm.
static func _bar() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var p := []
	for y in 2:
		var k := [Vector2(0.04, 0.1), Vector2(0.029, 0.087)][y] as Vector2
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(Vector3(c.x * k.x, y * 0.048, c.y * k.y))
	for q in [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(p[q[i]])
	st.generate_normals()
	return st.commit()


## Voller Sack, oben zugebunden; bauchig und leicht verbeult.
static func _sack(k: int) -> ArrayMesh:
	var m := Small.lathe([[0.0, 0.0], [0.12, 0.0], [0.155, 0.05], [0.15, 0.14], [0.125, 0.23], [0.075, 0.29], [0.032, 0.315], [0.045, 0.345], [0.06, 0.37], [0.03, 0.36], [0.0, 0.33]], 14, 0.0, 0.07, k * 2.3)
	var a := m.surface_get_arrays(0)
	var col := PackedColorArray()
	for v: Vector3 in a[Mesh.ARRAY_VERTEX]:   # Falten zum Bund hin, unten schmutzig, Schnur dunkel
		var fold := 0.86 + 0.14 * sin(atan2(v.z, v.x) * 11.0) * smoothstep(0.12, 0.3, v.y)
		var c := Color(0.62, 0.5, 0.33) * fold
		c = c.lerp(Color(0.32, 0.25, 0.16), clampf(1.0 - v.y * 12.0, 0.0, 0.7))
		if absf(v.y - 0.315) < 0.012:
			c = Color(0.25, 0.17, 0.1)
		c.a = 1.0
		col.append(c)
	a[Mesh.ARRAY_COLOR] = col
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out
