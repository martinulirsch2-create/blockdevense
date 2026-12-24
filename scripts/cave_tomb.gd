extends RefCounted
## Große Höhlen: die Gruft (gemauerte Grabnischen mit Toten in Leinen, geborstene Säulen, steinerner König, blaue Totenlichter)
## und die Halle des Kristallgolems (Kreis aus Runensteinen, Geröll und Schädel). Plätze folgen aus der Form, also bei allen gleich.

const Deco := preload("res://scripts/cave_deco.gd")
const DD := preload("res://scripts/dungeon_deco.gd")
const Works := preload("res://scripts/cave_works.gd")
const STONE := Color(0.5, 0.52, 0.56)
const LINEN := Color(0.62, 0.57, 0.46)
const SOUL := Color(0.35, 0.75, 1.0)
const W := 2.5       # Breite einer Grabnische
const H := 2.35


static func furnish(cave: Node3D, i: int, root: Node3D, lots: Dictionary) -> void:
	_crypt(cave, cave.sites[i], root, lots, i)
	_den(cave, cave.sites[i], root, lots, i)


## Freie Stücke Felswand rund um mid: [Stelle am Boden, Richtung in den Raum]; breit genug für ein Stück von w × h.
static func _walls(s: Dictionary, root: Node3D, mid: Vector3, far: float, w: float, h: float, most: int, uneven: float) -> Array:
	var space := root.get_world_3d().direct_space_state
	var out := []
	for a in 72:
		if out.size() >= most:
			break
		var d := Vector3(cos(a * TAU / 72.0), 0, sin(a * TAU / 72.0))
		var side := Vector3.UP.cross(d)
		var near := INF
		var deep := 0.0
		var ok := true
		for q in [-0.5, 0.0, 0.5]:
			for y in [0.35, 0.6, 1.0]:
				var from := root.to_global(mid + side * q * w + Vector3.UP * (0.25 + h * y))
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * far, 1))
				if hit.is_empty():
					ok = false
					break
				var l: float = from.distance_to(hit.position)
				near = minf(near, l)
				deep = maxf(deep, l)
			if not ok:
				break
		if not ok or deep - near > uneven or near < 3.0:
			continue
		var at := mid + d * near
		if out.any(func(o: Array) -> bool: return o[0].distance_to(at) < w + 0.35):
			continue
		if s.pts.keys().any(func(k: String) -> bool:   # Durchgänge, Truhe, Kristalle bleiben frei
			var p: Vector3 = root.to_local(s.pts[k])
			return Vector2(p.x - at.x, p.z - at.z).length() < w * 0.5 + 0.9 and absf(p.y - at.y) < 4.0):
			continue
		var fl := Works._floor(root, at - d * 0.5)
		if fl.is_empty() or fl.n.y < 0.85 or absf(fl.at.y - mid.y) > 0.8:
			continue
		out.append([Vector3(at.x, fl.at.y, at.z), -d])
	return out


## Quader in ein gemeinsames Netz.
static func _boxes(l: Array) -> Mesh:
	var st := SurfaceTool.new()
	for q in l:
		var b := BoxMesh.new()
		b.size = q[0]
		st.append_from(b, 0, q[1])
	return st.commit()


# ------------------------------------------------------------ Gruft
static func _crypt(cave: Node3D, s: Dictionary, root: Node3D, lots: Dictionary, i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 140 + i
	var mid: Vector3 = root.to_local(s.pts.P_crypt)
	var n := 0
	for w in _walls(s, root, mid, 16.0, W, H, 9, 1.6):
		_niche(cave, root, lots, w[0] + w[1] * 0.85, w[1], n, rng)   # vor den Fels, sonst ragt er in die Nische
		n += 1
	# geborstene Säulen zu beiden Seiten, auf manchen brennt noch ein Totenlicht
	var chest: Vector3 = root.to_local(s.pts.X_crypt)
	var back := ((chest - mid) * Vector3(1, 0, 1)).normalized()
	var side := Vector3.UP.cross(back)
	var put := 0
	for q in [[-1, 1.6], [1, 1.6], [-1, -2.0], [1, -2.0], [-1, 4.4], [1, 4.4], [-1, -3.8], [1, -3.8]]:
		var at: Vector3 = mid + side * q[0] * 2.9 + back * q[1]
		if put >= 4 or _on_way(s, root, at, 1.5) or s.pts.keys().any(func(k: String) -> bool:
			var p: Vector3 = root.to_local(s.pts[k])
			return Vector2(p.x - at.x, p.z - at.z).length() < 1.3 and absf(p.y - at.y) < 4.0):
			continue
		var fl := Works._floor(root, at)
		if fl.is_empty() or fl.n.y < 0.9 or absf(fl.at.y - mid.y) > 0.5 or not _clear(root, fl.at, 0.75):
			continue
		_column(cave, root, fl.at, [1.15, 2.5, 1.75][(put + i) % 3], put % 2 == 0, rng)
		put += 1
	# der König wacht hinter der Truhe
	for b: Vector2 in [Vector2(1.7, 0), Vector2(1.4, 0), Vector2(2.0, 0), Vector2(1.2, 1.4), Vector2(1.2, -1.4), Vector2(0.4, 2.0), Vector2(0.4, -2.0), Vector2(-0.6, 2.2), Vector2(-0.6, -2.2)]:
		var fl := Works._floor(root, chest + back * b.x + side * b.y)
		if not fl.is_empty() and absf(fl.at.y - chest.y) < 0.5 and _clear(root, fl.at, 0.55) and not _on_way(s, root, fl.at, 1.5):
			var turn := atan2(-back.x, -back.z) - b.y * 0.2
			DD._add(root, _boxes([[Vector3(1.5, 0.3, 1.3), Transform3D(Basis(), Vector3(0, 0.1, 0))], [Vector3(1.25, 0.3, 1.05), Transform3D(Basis(), Vector3(0, 0.38, 0))]]), _hewn(), fl.at, Vector3(0, turn, 0))
			root.set_meta("king", Transform3D(Basis(Vector3.UP, turn), fl.at))
			DD._statue(root, "king", fl.at + Vector3.UP * 0.52, turn, 1.25, STONE.darkened(0.3))
			Deco._body(root, fl.at + Vector3.UP * 1.2, Vector3(1.2, 2.4, 1.0), turn)
			break
	root.set_meta("tomb", [n, put])


## Liegt die Stelle auf dem Weg der Gegner durch die Gruft?
static func _on_way(s: Dictionary, root: Node3D, at: Vector3, r: float) -> bool:
	var a: Vector3 = root.to_local(s.pts.P_crypt)
	for k in ["P_u2", "P_t0"]:
		var b: Vector3 = root.to_local(s.pts[k])
		if Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(at.x, at.z)) < r:
			return true
	return false


## Steht dort schon etwas (Sarg, Kristall)?
static func _clear(root: Node3D, at: Vector3, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CylinderShape3D.new()
	c.radius = r
	c.height = 1.0
	q.shape = c
	q.collision_mask = 1
	q.transform = Transform3D(Basis(), root.to_global(at + Vector3.UP * 0.95))
	return root.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Gemauerte Nische mit zwei Lagen: Pfeiler, Bogen, Rückwand. z = 0 ist die Vorderkante am Fels, +z zeigt in den Raum.
static func _niche(cave: Node3D, root: Node3D, lots: Dictionary, at: Vector3, out: Vector3, n: int, rng: RandomNumberGenerator) -> void:
	var m := DD._mesh("tomb_niche", func():
		var l := []
		var p := func(size: Vector3, pos: Vector3, tilt := 0.0) -> void: l.append([size, Transform3D(Basis(Vector3.BACK, tilt), pos)])
		p.call(Vector3(W + 0.16, 0.34, 2.8), Vector3(0, 0.05, -0.93))           # Sockel
		p.call(Vector3(W - 0.5, 0.13, 1.3), Vector3(0, 1.08, -0.4))              # Zwischenboden
		p.call(Vector3(W, 2.6, 0.2), Vector3(0, 1.2, -1.0))                      # Rückwand
		for q in [-1.0, 1.0]:
			for k in 5:   # Pfeiler aus versetzten Blöcken
				var wide := 0.46 if k % 2 == 0 else 0.38
				p.call(Vector3(wide, 0.335, 2.6), Vector3(q * (W * 0.5 - wide * 0.5), 0.39 + k * 0.34, -1.04 + 0.03 * (k % 2)))   # tief in den Fels
		for k in 9:   # flacher Bogen, Schlussstein ragt vor
			var a := (k - 4) / 4.0 * 0.62
			var c := Vector3(sin(a) * 1.98, cos(a) * 1.98 + 0.42, -1.0)
			p.call(Vector3(0.29, 0.4 if k != 4 else 0.52, 2.6 if k != 4 else 2.76), c, -a)
		return _boxes(l))
	var turn := atan2(out.x, out.z)
	var t := Transform3D(Basis(Vector3.UP, turn), at)
	DD._add(root, m, DD.stone(STONE), at, Vector3(0, turn, 0)).set_meta("niche", true)
	Deco._body(root, t * Vector3(0, 1.2, -0.38), Vector3(W, 2.4, 1.5), turn)
	for lay in 2:
		var y := 0.22 if lay == 0 else 1.145
		var kind := (n * 2 + lay + rng.randi() % 2) % 4
		var flip := PI if rng.randf() < 0.5 else 0.0
		var bed := t * Transform3D(Basis(Vector3.UP, flip), Vector3(0, y, -0.32))
		if kind < 3:   # in Leinen gewickelter Toter, der Kopf liegt manchmal frei
			DD._add(root, _shroud(), _linen(), bed.origin, Vector3(0, turn + flip + rng.randf_range(-0.04, 0.04), 0))
		else:   # nur noch Knochen und ein Schädel
			for k in 2:
				Deco._add(lots, "tomb", "bones", bed * Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.62), Vector3(-0.3 + k * 0.6, 0.0, 0)))
			Deco._add(lots, "tomb", "skull", bed * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)).scaled(Vector3.ONE * 0.6), Vector3(-0.62, 0.1, 0.12)))
	if n % 3 == 1:   # Totenlicht am Fuß
		Deco._add(lots, "tomb", "candles", t * Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.8), Vector3(rng.randf_range(-0.7, 0.7), 0.2, 0.3)))
	elif n % 3 == 0:
		Deco._light(cave, root, t * Vector3(0, 1.5, 0.9), SOUL, 4.5, 0.9)


## Alter behauener Stein: das Felsbild des Bodens, dunkel und stumpf.
static func _hewn() -> StandardMaterial3D:
	if not DD._mats.has("tomb_hewn"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = preload("res://assets/ground/rock_c.webp")
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/ground/rock_n.webp")
		m.normal_scale = 0.7
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.8
		m.albedo_color = Color(0.72, 0.76, 0.84)
		m.roughness = 0.9
		DD._mats["tomb_hewn"] = m
	return DD._mats["tomb_hewn"]


static func _shroud() -> Mesh:
	return DD._mesh("shroud", func():
		var st := Works._st()
		# von den Füßen (+x) zum Kopf (-x): Halbmesser entlang des Körpers, die Binden als feine Stufen
		var prof := [[0.86, 0.03], [0.84, 0.1], [0.74, 0.1], [0.6, 0.095], [0.4, 0.125], [0.15, 0.15], [-0.05, 0.175], [-0.3, 0.18], [-0.5, 0.2], [-0.58, 0.15], [-0.64, 0.085], [-0.68, 0.1], [-0.77, 0.125], [-0.86, 0.105], [-0.9, 0.03]]
		var rings := []
		for k in 54:
			var x := lerpf(0.86, prof[-1][0], k / 53.0)
			var r := 0.03
			for j in prof.size() - 1:
				if x <= prof[j][0] and x >= prof[j + 1][0]:
					r = lerpf(prof[j][1], prof[j + 1][1], smoothstep(0.0, 1.0, (prof[j][0] - x) / (prof[j][0] - prof[j + 1][0])))
			rings.append([x, r * (1.035 if k % 3 == 0 else 0.985)])
		const N := 18
		var p := func(k: int, a: int) -> Vector3:
			var w := TAU * (a % N) / N
			var r: float = rings[k][1]
			return Vector3(rings[k][0] + 0.022 * sin(w * 1.0 + k), maxf(0.0, r * 0.85 + sin(w) * r * (0.95 if sin(w) > 0.0 else 0.85)), cos(w) * r * 1.22)
		for k in 53:
			var c := LINEN.darkened(0.06 * (k % 3) + 0.1 * absf(sin(k * 0.7)))
			for a in N:
				for v in [[k, a], [k + 1, a], [k, a + 1], [k, a + 1], [k + 1, a], [k + 1, a + 1]]:
					st.set_color(c)
					st.add_vertex(p.call(v[0], v[1]))
		st.index()
		st.generate_normals()
		return st.commit())


static func _linen() -> StandardMaterial3D:
	if not DD._mats.has("tomb_linen"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = preload("res://assets/textures/stone_grain.jpg")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.5, 7.0, 7.0)
		m.albedo_color = Color(0.85, 0.8, 0.72)
		m.roughness = 0.95
		DD._mats["tomb_linen"] = m
	return DD._mats["tomb_linen"]


static func _column(cave: Node3D, root: Node3D, at: Vector3, h: float, lit: bool, rng: RandomNumberGenerator) -> void:
	var m := DD._mesh("tomb_column%.2f" % h, func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const N := 24
		var prof := [[0.5, 0.18], [0.5, 0.26], [0.42, 0.34], [0.36, 0.4], [0.33, 0.5], [0.31, h - 0.25], [0.3, h]]
		var p := func(k: int, a: int) -> Vector3:
			var w := TAU * (a % N) / N
			var r: float = prof[k][0]
			var y: float = prof[k][1]
			if k >= 4:   # Kannelierung, oben schräg abgebrochen
				r -= 0.028 * (a % 2)
			if k == 6:
				y += 0.17 * sin(w + 0.6) + 0.06 * sin(w * 3.0)
			return Vector3(cos(w) * r, y, sin(w) * r)
		for k in 6:
			for a in N:
				for v in [[k, a], [k, a + 1], [k + 1, a], [k + 1, a], [k, a + 1], [k + 1, a + 1]]:
					st.set_smooth_group(-1)
					st.add_vertex(p.call(v[0], v[1]))
		for a in N:   # Bruchfläche
			for v in [Vector3(0, h - 0.05, 0), p.call(6, a), p.call(6, a + 1)]:
				st.set_smooth_group(-1)
				st.add_vertex(v)
		st.generate_normals()
		return st.commit())
	DD._block(root, Vector3(1.12, 0.3, 1.12), _hewn(), at + Vector3.UP * 0.05, Vector3(0, 0.3, 0))
	DD._add(root, m, _hewn(), at, Vector3(0, rng.randf() * TAU, 0))
	Deco._body(root, at + Vector3.UP * h * 0.5, Vector3(0.75, h, 0.75))
	if lit and h < 2.0:
		cave.world._torch_light(root.to_global(at + Vector3.UP * (h + 0.04)), SOUL, 7.5)


# ------------------------------------------------------------ Halle des Golems
static func _den(cave: Node3D, s: Dictionary, root: Node3D, lots: Dictionary, i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 190 + i
	var mid: Vector3 = root.to_local(s.pts.X_boss)
	var n := 0
	for w in _walls(s, root, mid, 26.0, 2.6, 3.4, 9, 2.6):
		var at: Vector3 = w[0] + w[1] * 1.3
		var fl := Works._floor(root, at)
		if fl.is_empty() or not _clear(root, fl.at, 0.7):
			continue
		var h: float = [3.3, 2.7, 3.7, 2.2][n % 4]
		var b := Basis(Vector3.UP, atan2(w[1].x, w[1].z) + rng.randf_range(-0.15, 0.15)) * Basis.from_euler(Vector3(rng.randf_range(-0.05, 0.09), 0, rng.randf_range(-0.1, 0.1)))
		var t := Transform3D(b, fl.at)
		var mi := DD._add(root, _menhir(n % 3), Deco.rock(), fl.at)
		mi.basis = b.scaled_local(Vector3(1, h, 1))
		DD._runes(root, Vector2(0.5, h * 0.62), 1.0, t * Transform3D(Basis(), Vector3(0, h * 0.48, 0.335)))
		Deco._body(root, fl.at + Vector3.UP * h * 0.5, Vector3(1.15, h, 0.7), b.get_euler().y)
		if n % 2 == 0:
			Deco._light(cave, root, t * Vector3(0, 1.6, 1.1), Color(0.5, 0.6, 1.0), 6.0, 1.3)
		for k in 3:   # was von früheren Besuchern übrig ist
			var g := Works._floor(root, t * Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(0.7, 1.8)))
			if not g.is_empty():
				Deco._add(lots, "boss", ["skull", "bones", "rock"][k], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 0.95)), g.at))
		n += 1
	root.set_meta("menhirs", n)


## Aufgerichteter Stein, Höhe 1 (wird gestreckt): unregelmäßiger Querschnitt, nach oben schmaler, schräge Spitze.
static func _menhir(v: int) -> Mesh:
	return DD._mesh("menhir%d" % v, func():
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + v
		var base := [Vector2(-0.52, 0.2), Vector2(-0.4, 0.33), Vector2(0.42, 0.33), Vector2(0.54, 0.17), Vector2(0.46, -0.25), Vector2(0.1, -0.36), Vector2(-0.44, -0.28)]
		var rings := []
		for y in [-0.1, 0.12, 0.4, 0.68, 0.88, 1.0]:
			var ring := []
			var k: float = [1.08, 1.0, 0.95, 0.86, 0.74, 0.46][rings.size()]
			for q: Vector2 in base:
				var j := rng.randf_range(0.95, 1.05)
				ring.append(Vector3(q.x * k * j, y + (q.x * 0.1 * (1 - 2 * (v % 2)) if y > 0.8 else 0.0), q.y * (k if q.y < 0.3 else 1.0 - 0.1 * float(y > 0.8)) * (j if q.y < 0.3 else 1.0)))
			rings.append(ring)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
			for p in [a, b, c]:
				st.set_smooth_group(-1)
				st.set_color(Color.WHITE)
				st.add_vertex(p)
		for r in 5:
			for a in 7:
				var w := (a + 1) % 7
				tri.call(rings[r][a], rings[r + 1][a], rings[r][w])
				tri.call(rings[r][w], rings[r + 1][a], rings[r + 1][w])
		for a in range(1, 6):
			tri.call(rings[5][0], rings[5][a + 1], rings[5][a])
		st.generate_normals()
		return st.commit())
