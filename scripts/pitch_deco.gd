extends RefCounted
## Schmuck rund um eine Pechquelle: tote Büsche, verkohlte Stümpfe, ausgebleichte
## Tierknochen, Pechflecken, dunkle Steine und ein verlassener Pechsammler-Platz
## (umgekipptes Fass mit Pechlache, Eimer mit Schöpfkelle, Holzgestell).
## Eigener Zufall, damit der Rest der Welt gleich bleibt.

const Parts := preload("res://scripts/parts.gd")
static var _mats := {}


## Gebogenes Rohr durch die Punkte pts, Halbmesser von r0 bis r1 (Äste, Rippen, Hörner, Wurzeln).
static func _tube(parent: Node3D, pts: Array, r0: float, r1: float, mat: Material, seg := 6) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in pts.size():
		var dir: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - pts[maxi(i - 1, 0)]).normalized()
		var x := dir.cross(Vector3(0.31, 0.12, 0.94)).normalized()
		var z := x.cross(dir)
		var rr := lerpf(r0, r1, i / float(pts.size() - 1))
		var ring := []
		for k in seg:
			var n := x * cos(k * TAU / seg) + z * sin(k * TAU / seg)
			ring.append([pts[i] + n * rr, n])
		rings.append(ring)
	for i in pts.size() - 1:
		for k in seg:
			var q := [rings[i][k], rings[i][(k + 1) % seg], rings[i + 1][(k + 1) % seg], rings[i + 1][k]]
			for j in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[j][1])
				st.add_vertex(q[j][0])
	var e: int = pts.size() - 1
	for k in seg:   # Ende schließen
		for v in [rings[e][k][0], rings[e][(k + 1) % seg][0], pts[e]]:
			st.set_normal((pts[e] - pts[e - 1]).normalized())
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _ball(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radial_segments = 12
	sm.rings = 7
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.basis = Basis.from_euler(rot).scaled_local(size)
	parent.add_child(mi)
	return mi


## Alle Teile mit demselben Material zu einem Netz (vorher Hunderte Zeichenaufrufe).
static func _merge(root: Node3D) -> void:
	var by := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.get_child_count() > 0:
			continue
		var t := mi.transform
		var n := mi.get_parent()
		while n != root:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		if not by.has(mi.material_override):
			by[mi.material_override] = SurfaceTool.new()
			by[mi.material_override].begin(Mesh.PRIMITIVE_TRIANGLES)
		var src: Mesh = mi.mesh
		var a := src.surface_get_arrays(0)   # nur Ecken und Normalen, damit alle Netze zusammenpassen
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]
		b[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
		b[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(a[Mesh.ARRAY_VERTEX].size()))   # gemischt mit und ohne Index verliert Flächen
		var plain := ArrayMesh.new()
		plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		by[mi.material_override].append_from(plain, 0, t)
		mi.get_parent().remove_child(mi)
		mi.free()
	for m in by:
		var mi := MeshInstance3D.new()
		mi.mesh = by[m].commit()
		mi.material_override = m
		mi.visibility_range_end = 90.0
		root.add_child(mi)


static func _mat(key: String, col: Color, rough := 0.9, spec := 0.3) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic_specular = spec
	if key != "tar":   # Maserung nach Weltlage, ohne UV
		var tex := "stone" if key in ["rock", "coal", "bone", "iron"] else "wood"
		m.albedo_texture = load("res://assets/textures/bark_oak.png") if key in ["bark", "dead"] else Parts.GRAIN[tex]
		m.albedo_color = Color(col.r * 2.8, col.g * 2.8, col.b * 2.8) if key in ["bark", "dead"] else Color(col.r * 1.25, col.g * 1.25, col.b * 1.25)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * (0.8 if key in ["bark", "dead"] else 1.6)
	_mats[key] = m
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, seg := 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## Pechfleck: welliger Umriss, liegt auf dem Gelände, der Rand taucht in den Boden.
static func _blot(root: Node3D, world: Node3D, p: Vector3, s: float, r: RandomNumberGenerator, mat: Material) -> void:
	const SEG := 44
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f := [r.randf() * TAU, r.randf() * TAU, r.randf() * TAU]
	var rings := []
	for i in 3:
		var ring := []
		for k in SEG:
			var a := k * TAU / SEG
			var d: float = s * [0.35, 0.75, 1.0][i] * (0.74 + 0.18 * sin(a * 2.0 + f[0]) + 0.13 * sin(a * 3.0 + f[1]) + 0.06 * sin(a * 5.0 + f[2]))
			var x := p.x + cos(a) * d
			var z := p.z + sin(a) * d
			ring.append([Vector3(x, float(world.ground_y(x, z)) + [0.035, 0.03, -0.03][i], z), Vector3(cos(a) * [0.0, 0.15, 0.8][i], 1.0, sin(a) * [0.0, 0.15, 0.8][i]).normalized()])
		rings.append(ring)
	var mid := [Vector3(p.x, float(world.ground_y(p.x, p.z)) + 0.035, p.z), Vector3.UP]
	for k in SEG:
		var n := (k + 1) % SEG
		var tris := [mid, rings[0][k], rings[0][n]]
		for i in 2:
			tris += [rings[i][k], rings[i + 1][k], rings[i + 1][n], rings[i][k], rings[i + 1][n], rings[i][n]]
		for q in tris:
			st.set_normal(q[1])
			st.add_vertex(q[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)


static func decorate(world: Node3D, ps: Dictionary, with_camp: bool) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(ps.center.x) * 7919 + int(ps.center.y) * 104729 + 17
	var root := Node3D.new()
	root.name = "PitchDeco"
	world.add_child(root)
	var mid := Vector2(ps.center.x + 0.5, ps.center.y + 0.5)
	var R: float = world.PITCH_R
	var used := {}
	var spot := func(rmin: float, rmax: float) -> Vector3:
		for t in 30:
			var a := r.randf() * TAU
			var d := r.randf_range(rmin, rmax)
			var p := mid + Vector2(cos(a), sin(a)) * d
			var c := Vector2i(floori(p.x), floori(p.y))
			if used.has(c):
				continue
			used[c] = true
			return Vector3(p.x, world.ground_y(p.x, p.y), p.y)   # auf dem geglätteten Gelände, nicht auf Blockhöhe
		return Vector3.INF
	# Platz der Truhe frei halten
	var out := mid.normalized()
	var cp := mid + out * (R + 1.2)
	used[Vector2i(floori(cp.x), floori(cp.y))] = true

	var bark := _mat("bark", Color(0.22, 0.17, 0.13))
	var dead := _mat("dead", Color(0.3, 0.24, 0.18))
	var coal := _mat("coal", Color(0.06, 0.05, 0.05))
	var bone := _mat("bone", Color(0.86, 0.83, 0.74), 0.7)
	var tar := _mat("tar", Color(0.03, 0.025, 0.02), 0.55, 0.12)
	var rock := _mat("rock", Color(0.24, 0.22, 0.21))
	var wood := _mat("wood", Color(0.42, 0.3, 0.17))
	var iron := _mat("iron", Color(0.25, 0.25, 0.27), 0.5, 0.6)

	# Tote Büsche: kahle, verdrehte Zweige
	for i in r.randi_range(7, 11):
		var p: Vector3 = spot.call(R + 2.0, R + 11.0)
		if p == Vector3.INF:
			continue
		var bush := Node3D.new()
		bush.position = p
		bush.rotation.y = r.randf() * TAU
		root.add_child(bush)
		for b in r.randi_range(4, 7):
			var ln := r.randf_range(0.35, 0.8)
			var tilt := Vector3(r.randf_range(-0.9, 0.9), r.randf() * TAU, r.randf_range(-0.9, 0.9))
			var twig := Node3D.new()
			twig.rotation = tilt
			bush.add_child(twig)
			var w1 := r.randf_range(-0.12, 0.12)
			var w2 := r.randf_range(-0.12, 0.12)
			_tube(twig, [Vector3.ZERO, Vector3(w1, ln * 0.4, w2), Vector3(w1 * 0.3, ln * 0.75, w2 * 1.6), Vector3(w1 * 1.8, ln * 1.1, w2)], 0.026, 0.005, dead, 5)
			for q in r.randi_range(1, 3):   # Seitenzweige
				var h0 := r.randf_range(0.35, 0.7)
				var sd := Vector3(r.randf_range(-1, 1), 0.7, r.randf_range(-1, 1)).normalized() * ln * 0.45
				var o := Vector3(w1, ln * 0.4, w2).lerp(Vector3(w1 * 0.3, ln * 0.75, w2 * 1.6), h0)
				_tube(twig, [o, o + sd * 0.5 + Vector3(0, -0.02, 0), o + sd], 0.013, 0.003, dead, 4)

	# Verkohlte Baumstümpfe
	for i in r.randi_range(2, 4):
		var p: Vector3 = spot.call(R + 4.0, R + 11.0)
		if p == Vector3.INF:
			continue
		var h := r.randf_range(0.35, 0.9)
		var lean := Vector3(r.randf_range(-0.12, 0.12), 0, r.randf_range(-0.12, 0.12))
		_tube(root, [p + Vector3(0, -0.1, 0), p + Vector3(0, 0.12, 0) + lean * 0.2, p + Vector3(0, h * 0.6, 0) + lean * 0.7, p + Vector3(0, h, 0) + lean], 0.4, 0.24, bark, 11)
		_ball(root, Vector3(0.47, 0.14, 0.47), p + Vector3(0, h - 0.02, 0) + lean, coal)
		for k in r.randi_range(4, 6):   # abgesplitterter, verkohlter Rand
			var a := r.randf() * TAU
			var e := p + lean + Vector3(cos(a) * 0.2, h - 0.08, sin(a) * 0.2)
			_tube(root, [e, e + Vector3(cos(a) * 0.02, r.randf_range(0.15, 0.38), sin(a) * 0.02)], 0.055, 0.008, coal, 5)
		for k in 5:   # Wurzeln
			var a := k * TAU / 5.0 + r.randf_range(-0.4, 0.4)
			var d := Vector3(cos(a), 0, sin(a))
			_tube(root, [p + d * 0.22 + Vector3(0, 0.2, 0), p + d * 0.45 + Vector3(0, 0.07, 0), p + d * r.randf_range(0.7, 1.0) + Vector3(0, -0.06, 0)], 0.11, 0.03, bark, 6)

	# Tierknochen: Brustkorb und Schädel (hier ist schon mancher steckengeblieben)
	for i in r.randi_range(2, 3):
		var p: Vector3 = spot.call(R + 0.8, R + 7.0)
		if p == Vector3.INF:
			continue
		var skel := Node3D.new()
		skel.position = p
		skel.rotation.y = r.randf() * TAU
		root.add_child(skel)
		skeleton(skel, r, bone, coal)

	# Einzelne Knochen und Pechflecken verstreut
	for i in r.randi_range(4, 7):
		var p: Vector3 = spot.call(R + 1.0, R + 9.0)
		if p != Vector3.INF:
			var d := Basis(Vector3.UP, r.randf() * TAU) * Vector3(0, 0, r.randf_range(0.16, 0.28))
			p.y += 0.035
			_tube(root, [p - d, p, p + d], 0.022, 0.02, bone)
			for e in [-1.0, 1.0]:   # Gelenkköpfe
				for q in [-0.022, 0.022]:
					_ball(root, Vector3.ONE * 0.065, p + d * e + d.normalized().cross(Vector3.UP) * q, bone)
	for i in r.randi_range(8, 13):
		var p: Vector3 = spot.call(R + 0.6, R + 8.0)
		if p == Vector3.INF:
			continue
		var s := r.randf_range(0.35, 0.9)
		_blot(root, world, p, s * 0.6, r, tar)

	# Dunkle, pechverschmierte Steine am Ufer
	for i in r.randi_range(6, 10):
		var a := r.randf() * TAU
		var d := R + r.randf_range(0.2, 1.4)
		var p := Vector3(mid.x + cos(a) * d, float(world.ground_y(mid.x + cos(a) * d, mid.y + sin(a) * d)) - 0.05, mid.y + sin(a) * d)   # auf dem glatten Gelände, nicht auf Blockhöhe
		var s := r.randf_range(0.25, 0.55)
		var turn := Vector3(r.randf_range(-0.3, 0.3), r.randf() * TAU, r.randf_range(-0.3, 0.3))
		for q in [[1.0, 0.0, rock], [0.97, 0.05, tar]]:   # Pech läuft oben über den Stein
			var st := _ball(root, Vector3.ONE, p + Vector3(0, s * (0.25 + q[1]), 0), q[2])
			st.mesh = world.high.rock_mesh()
			st.basis = Basis.from_euler(turn).scaled_local(Vector3(s * 1.3, s, s * 1.6) * q[0])

	# Verlassener Pechsammler-Platz (nur an einer Quelle)
	if with_camp:
		var side := Vector2(-out.y, out.x)
		var base2 := mid + side * (R + 2.6)
		var p := Vector3(base2.x, world.ground_y(base2.x, base2.y), base2.y)
		var camp := Node3D.new()
		camp.position = p
		camp.rotation.y = atan2(side.x, side.y)
		root.add_child(camp)
		# umgekipptes Fass, aus dem Pech läuft
		_cyl(camp, 0.33, 0.33, 0.8, Vector3(0, 0.33, 0), wood, Vector3(0, 0, PI / 2), 12)
		for x in [-0.28, 0.0, 0.28]:
			_cyl(camp, 0.345, 0.345, 0.06, Vector3(x, 0.33, 0), iron, Vector3(0, 0, PI / 2), 12)
		_cyl(camp, 0.3, 0.3, 0.02, Vector3(0.405, 0.33, 0), tar, Vector3(0, 0, PI / 2), 12)
		_cyl(camp, 0.7, 0.7, 0.02, Vector3(0.95, 0.012, 0.1), tar, Vector3.ZERO, 14)
		# Eimer mit Schöpfkelle
		_cyl(camp, 0.2, 0.16, 0.34, Vector3(-0.8, 0.17, 0.5), wood)
		_cyl(camp, 0.18, 0.18, 0.02, Vector3(-0.8, 0.3, 0.5), tar)
		_box(camp, Vector3(0.03, 0.03, 0.6), Vector3(-0.8, 0.42, 0.5), iron, Vector3(0.9, 0, 0))
		_cyl(camp, 0.07, 0.05, 0.06, Vector3(-0.8, 0.31, 0.25), iron)
		# Holzgestell (Dreibein) mit Kessel, darunter alte Asche
		for k in 3:
			var a := k * TAU / 3.0
			_cyl(camp, 0.03, 0.045, 1.5, Vector3(cos(a) * 0.3, 0.7, sin(a) * 0.3 - 1.0), wood, Vector3(-sin(a) * 0.3, 0, cos(a) * 0.3), 8)
		_cyl(camp, 0.26, 0.18, 0.3, Vector3(0, 0.55, -1.0), iron)
		_cyl(camp, 0.24, 0.24, 0.02, Vector3(0, 0.71, -1.0), tar)
		_box(camp, Vector3(0.015, 0.5, 0.015), Vector3(0, 0.95, -1.0), iron)
		_cyl(camp, 0.4, 0.45, 0.06, Vector3(0, 0.03, -1.0), coal)
		for k in 4:
			_cyl(camp, 0.035, 0.045, 0.55, Vector3(0, 0.08, -1.0), coal, Vector3(0, k * PI / 4.0, PI / 2), 7)
		# zerbrochenes Brett mit eingeritzter Warnung
		var board := _box(camp, Vector3(0.6, 0.35, 0.05), Vector3(1.2, 0.75, -0.9), wood, Vector3(0, -0.3, 0.12))
		_box(camp, Vector3(0.07, 0.9, 0.07), Vector3(1.2, 0.45, -0.95), wood, Vector3(0, -0.3, 0.12))
		var lbl := Label3D.new()
		lbl.text = "DO NOT\nFALL IN"
		lbl.font_size = 28
		lbl.pixel_size = 0.004
		lbl.modulate = Color(0.12, 0.08, 0.05)
		lbl.outline_size = 0
		lbl.position = Vector3(0, 0, 0.03)
		board.add_child(lbl)
	_merge(root)


## Gerippe eines Tiers: Wirbelsäule, Rippenbogen, Schädel mit Hörnern (auch biome_deco.gd).
static func skeleton(skel: Node3D, r: RandomNumberGenerator, bone: Material, coal: Material) -> void:
	_tube(skel, [Vector3(0, 0.2, -0.62), Vector3(0, 0.32, -0.3), Vector3(0, 0.36, 0.05), Vector3(0, 0.28, 0.4), Vector3(0, 0.16, 0.6)], 0.022, 0.03, bone)
	for k in 11:   # Wirbel mit Dornfortsatz
		var t := k / 10.0
		var y := 0.2 + sin(t * PI) * 0.16
		_ball(skel, Vector3(0.075, 0.07, 0.06), Vector3(0, y, -0.6 + t * 1.15), bone)
		_tube(skel, [Vector3(0, y, -0.6 + t * 1.15), Vector3(0, y + 0.09, -0.63 + t * 1.15)], 0.014, 0.005, bone, 4)
	for k in 7:   # Rippen: vom Rücken im Bogen nach unten, manche abgebrochen
		var z := -0.36 + k * 0.125
		var w := 0.26 * sin((k + 1.2) / 8.4 * PI)
		for side in [-1.0, 1.0]:
			var arc := [Vector3(0, 0.33, z), Vector3(side * w * 0.8, 0.31, z + 0.01), Vector3(side * w * 1.15, 0.18, z + 0.02), Vector3(side * w * 0.95, 0.03, z + 0.04), Vector3(side * w * 0.5, -0.04, z + 0.05)]
			_tube(skel, arc.slice(0, 3 if r.randf() < 0.2 else 5), 0.016, 0.009, bone, 5)
	# Schädel mit Augenhöhlen, Schnauze und Hörnern
	var skull := Node3D.new()
	skull.position = Vector3(0, 0.13, 0.78)
	skull.rotation = Vector3(0.2, r.randf_range(-0.6, 0.6), r.randf_range(-0.3, 0.3))
	skel.add_child(skull)
	_ball(skull, Vector3(0.22, 0.2, 0.26), Vector3(0, 0.02, 0), bone)
	_tube(skull, [Vector3(0, 0.0, 0.03), Vector3(0, -0.01, 0.2), Vector3(0, -0.045, 0.36)], 0.09, 0.045, bone, 9)
	_ball(skull, Vector3(0.05, 0.035, 0.03), Vector3(0, -0.03, 0.365), coal)
	for side in [-1.0, 1.0]:
		_ball(skull, Vector3(0.03, 0.065, 0.075), Vector3(side * 0.095, 0.03, 0.07), coal, Vector3(0, side * 0.25, 0))
		_tube(skull, [Vector3(side * 0.07, 0.08, -0.04), Vector3(side * 0.2, 0.12, -0.07), Vector3(side * 0.28, 0.22, -0.04), Vector3(side * 0.25, 0.33, 0.03)], 0.03, 0.005, bone, 7)
