extends RefCounted
## Schmuck rund um eine Pechquelle: tote Büsche, verkohlte Stümpfe, ausgebleichte
## Tierknochen, Pechflecken, dunkle Steine und ein verlassener Pechsammler-Platz
## (umgekipptes Fass mit Pechlache, Eimer mit Schöpfkelle, Holzgestell).
## Eigener Zufall, damit der Rest der Welt gleich bleibt.

static var _mats := {}


static func _mat(key: String, col: Color, rough := 0.9, spec := 0.3) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic_specular = spec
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
			_box(twig, Vector3(0.05, ln, 0.05), Vector3(0, ln * 0.5, 0), dead)
			if r.randf() < 0.6:   # Seitenzweig
				_box(twig, Vector3(0.035, ln * 0.5, 0.035), Vector3(0.08, ln * 0.75, 0), dead, Vector3(0, 0, -0.7))

	# Verkohlte Baumstümpfe
	for i in r.randi_range(2, 4):
		var p: Vector3 = spot.call(R + 4.0, R + 11.0)
		if p == Vector3.INF:
			continue
		var h := r.randf_range(0.35, 0.9)
		_box(root, Vector3(0.6, h, 0.6), p + Vector3(0, h * 0.5, 0), bark, Vector3(0, r.randf() * TAU, 0))
		_box(root, Vector3(0.62, 0.12, 0.62), p + Vector3(0, h - 0.04, 0), coal, Vector3(0, r.randf() * TAU, 0))
		for k in 3:   # Wurzeln
			var a := r.randf() * TAU
			_box(root, Vector3(0.14, 0.12, 0.5), p + Vector3(cos(a) * 0.4, 0.05, sin(a) * 0.4), bark, Vector3(0, -a + PI / 2, 0))

	# Tierknochen: Brustkorb und Schädel (hier ist schon mancher steckengeblieben)
	for i in r.randi_range(2, 3):
		var p: Vector3 = spot.call(R + 0.8, R + 7.0)
		if p == Vector3.INF:
			continue
		var skel := Node3D.new()
		skel.position = p
		skel.rotation.y = r.randf() * TAU
		root.add_child(skel)
		_box(skel, Vector3(0.08, 0.08, 1.0), Vector3(0, 0.05, 0), bone)   # Wirbelsäule
		for k in 5:   # Rippen, nach oben gebogen
			var z := -0.35 + k * 0.17
			for side in [-1, 1]:
				_box(skel, Vector3(0.32, 0.04, 0.04), Vector3(side * 0.15, 0.12, z), bone, Vector3(0, 0, side * 0.7))
				_box(skel, Vector3(0.04, 0.22, 0.04), Vector3(side * 0.3, 0.3, z), bone, Vector3(0, 0, side * 0.25))
		# Schädel mit Augenhöhlen und Hörnern
		var skull := Node3D.new()
		skull.position = Vector3(0, 0.14, 0.7)
		skull.rotation = Vector3(0.2, r.randf_range(-0.6, 0.6), r.randf_range(-0.3, 0.3))
		skel.add_child(skull)
		_box(skull, Vector3(0.26, 0.22, 0.3), Vector3.ZERO, bone)
		_box(skull, Vector3(0.18, 0.14, 0.22), Vector3(0, -0.03, 0.22), bone)
		for side in [-1, 1]:
			_box(skull, Vector3(0.07, 0.06, 0.02), Vector3(side * 0.07, 0.04, 0.15), coal)
			_box(skull, Vector3(0.05, 0.05, 0.28), Vector3(side * 0.16, 0.1, -0.12), bone, Vector3(0.6, side * 0.5, 0))

	# Einzelne Knochen und Pechflecken verstreut
	for i in r.randi_range(4, 7):
		var p: Vector3 = spot.call(R + 1.0, R + 9.0)
		if p != Vector3.INF:
			_box(root, Vector3(0.07, 0.07, r.randf_range(0.3, 0.6)), p + Vector3(0, 0.04, 0), bone, Vector3(0, r.randf() * TAU, 0))
	for i in r.randi_range(8, 13):
		var p: Vector3 = spot.call(R + 0.6, R + 8.0)
		if p == Vector3.INF:
			continue
		var s := r.randf_range(0.35, 0.9)
		_cyl(root, s, s, 0.02, p + Vector3(r.randf_range(-0.2, 0.2), 0.012, r.randf_range(-0.2, 0.2)), tar, Vector3.ZERO, 12)
		if r.randf() < 0.5:   # kleiner Nebenfleck
			_cyl(root, s * 0.4, s * 0.4, 0.02, p + Vector3(s * 0.9, 0.012, s * 0.3), tar, Vector3.ZERO, 8)

	# Dunkle, pechverschmierte Steine am Ufer
	for i in r.randi_range(6, 10):
		var a := r.randf() * TAU
		var d := R + r.randf_range(0.2, 1.4)
		var c := Vector2i(floori(mid.x + cos(a) * d), floori(mid.y + sin(a) * d))
		var p := Vector3(mid.x + cos(a) * d, world.h_at(c.x, c.y), mid.y + sin(a) * d)
		var s := r.randf_range(0.25, 0.55)
		_box(root, Vector3(s, s * 0.7, s * r.randf_range(0.8, 1.3)), p + Vector3(0, s * 0.3, 0), rock, Vector3(r.randf_range(-0.3, 0.3), r.randf() * TAU, r.randf_range(-0.3, 0.3)))
		_box(root, Vector3(s * 1.02, s * 0.15, s * 0.6), p + Vector3(0, s * 0.62, 0), tar, Vector3(0, r.randf() * TAU, 0))

	# Verlassener Pechsammler-Platz (nur an einer Quelle)
	if with_camp:
		var side := Vector2(-out.y, out.x)
		var base2 := mid + side * (R + 2.6)
		var bc := Vector2i(floori(base2.x), floori(base2.y))
		var p := Vector3(base2.x, world.h_at(bc.x, bc.y), base2.y)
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
			_box(camp, Vector3(0.07, 1.5, 0.07), Vector3(cos(a) * 0.3, 0.7, sin(a) * 0.3 - 1.0), wood, Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35))
		_cyl(camp, 0.26, 0.18, 0.3, Vector3(0, 0.55, -1.0), iron)
		_cyl(camp, 0.24, 0.24, 0.02, Vector3(0, 0.71, -1.0), tar)
		_box(camp, Vector3(0.015, 0.5, 0.015), Vector3(0, 0.95, -1.0), iron)
		_cyl(camp, 0.4, 0.45, 0.06, Vector3(0, 0.03, -1.0), coal)
		for k in 4:
			_box(camp, Vector3(0.5, 0.08, 0.08), Vector3(0, 0.08, -1.0), coal, Vector3(0, k * PI / 4.0, 0))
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
