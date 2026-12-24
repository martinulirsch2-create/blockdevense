extends RefCounted
## Große Höhlen: das verlassene Bergwerk (Gleise von Stollen zu Stollen, Loren, Förderschacht, Gerüst, Laternen) und die
## Schatzkammer der Zwerge (Goldberge, Steinwächter, Säulen mit Feuerschalen). Plätze folgen aus der Form, also bei allen gleich.

const Deco := preload("res://scripts/cave_deco.gd")
const DD := preload("res://scripts/dungeon_deco.gd")
const Small := preload("res://scripts/small_look.gd")
const Ledge := preload("res://scripts/cave_ledge.gd")
const WOOD := Color(0.6, 0.45, 0.31)
const HIGH := 2.2      # Höhe des Gerüsts


## Gleislinien der Mine als Stützpunkte [Anfang, Zug, Ende] in Modellkoordinaten: quer hindurch und die Abzweigung zur Schatzkammer.
static func lines(P: Callable) -> Array:
	var mid: Vector3 = P.call("P_mine")
	var main := [P.call("P_m3"), mid, P.call("P_d0")]
	var join := _bez(main, 0.8)      # Weiche: läuft in Fahrtrichtung in das Hauptgleis ein
	var along := (_bez(main, 0.82) - _bez(main, 0.78)).normalized()
	return [main, [P.call("P_w0"), join - along * 4.5, join]]


static func _bez(l: Array, t: float) -> Vector3:
	return l[0].lerp(l[1], t).lerp(l[1].lerp(l[2], t), t)


## Liegt die Stelle auf einem Gleis? (dann kommt dort kein Geröll hin)
static func on_track(ls: Array, at: Vector3, far := 1.5) -> bool:
	for l in ls:
		for k in 25:
			var q := _bez(l, k / 24.0)
			if Vector2(q.x - at.x, q.z - at.z).length() < far:
				return true
	return false


static func furnish(cave: Node3D, i: int, root: Node3D) -> void:
	for f in 4:   # der Fels muss erst in der Physik stehen
		await cave.get_tree().physics_frame
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var s: Dictionary = cave.sites[i]
	var lots := {}
	_mine(cave, s, root, lots, i)
	_vault(cave, s, root, lots, i)
	preload("res://scripts/cave_tomb.gd").furnish(cave, i, root, lots)
	preload("res://scripts/cave_ways.gd").furnish(cave, i, root)
	Deco._emit(root, lots, s.rock)


## Boden (Modellkoordinaten) unter einer Stelle; {} = keiner.
static func _floor(root: Node3D, at: Vector3) -> Dictionary:
	var g := root.to_global(at)
	var h := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 1.8, g + Vector3.DOWN * 3.0, 1))
	if h.is_empty() or h.normal.y < 0.6:
		return {}
	return {"at": root.to_local(h.position), "n": h.normal}


# ------------------------------------------------------------ Bergwerk
static func _mine(cave: Node3D, s: Dictionary, root: Node3D, lots: Dictionary, i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + i
	var P := func(k: String) -> Vector3: return root.to_local(s.pts[k])
	var ls := lines(P)
	var posts := 0
	for l_n in ls.size():
		var l: Array = ls[l_n]
		var long := 0.0
		for k in 40:
			long += _bez(l, k / 40.0).distance_to(_bez(l, (k + 1) / 40.0))
		var n := ceili(long)
		for k in n:
			var a := _floor(root, _bez(l, float(k) / n))
			var b := _floor(root, _bez(l, float(k + 1) / n))
			if a.is_empty() or b.is_empty():
				continue
			var z: Vector3 = (b.at - a.at).normalized()
			var x := Vector3.UP.cross(z).normalized()
			var mid: Vector3 = (a.at + b.at) * 0.5 - Vector3.UP * 0.03
			Deco._add(lots, "mine", "rail", Transform3D(Basis(x, z.cross(x), z), mid))
			if k % 6 == 3 and posts < 5:   # Laternenpfosten neben dem Gleis
				var side := x * (1.75 if posts % 2 == 0 else -1.75)
				var fl := _floor(root, mid + side)
				if not fl.is_empty() and not on_track(ls, fl.at, 1.3):
					_lamp(cave, root, lots, fl.at, -side.normalized(), posts % 2 == 0)
					posts += 1
			if l_n == 0 and k == int(n * 0.62) or l_n == 1 and k == int(n * 0.35):   # eine Lore steht noch auf dem Gleis
				DD._cart(root, mid + Vector3.UP * 0.12, atan2(z.x, z.z) + PI / 2, lots)
	_hoist(cave, s, root, lots, ls, rng)
	_scaffold(cave, s, root, lots, ls, rng)


static func _lamp(cave: Node3D, root: Node3D, lots: Dictionary, at: Vector3, out: Vector3, light: bool) -> void:
	var m := DD._mesh("cave_lamp", func():
		var st := _st()
		Deco._tube(st, [Vector3(0, -0.2, 0), Vector3(0.02, 1.2, 0), Vector3(0, 2.35, 0.02)], [0.075, 0.068, 0.06], 7, WOOD, 0.05)
		Deco._tube(st, [Vector3(0, 2.18, 0), Vector3(0, 2.24, 0.62)], [0.045, 0.04], 6, WOOD)
		Deco._tube(st, [Vector3(0, 1.8, 0), Vector3(0, 2.2, 0.42)], [0.035, 0.035], 6, WOOD.darkened(0.15))
		return st.commit())
	var turn := atan2(out.x, out.z)
	DD._add(root, m, Deco._mat.frame, at, Vector3(0, turn, 0))
	var hang := at + out * 0.56 + Vector3.UP * 1.72
	Deco._add(lots, "mine", "lantern", Transform3D(Basis(Vector3.UP, turn), hang))
	if light:
		Deco._light(cave, root, hang, Color(1.0, 0.7, 0.36), 9.0, 2.2)


## Förderschacht: gezimmerter Rand, darunter schwarze Tiefe, darüber ein Dreibein mit Seilrolle und Kübel.
static func _hoist(cave: Node3D, s: Dictionary, root: Node3D, lots: Dictionary, ls: Array, rng: RandomNumberGenerator) -> void:
	var mid: Vector3 = root.to_local(s.pts.P_mine)
	var best := Vector3.INF
	var most := 2.4
	for a in 24:
		for r: float in [4.0, 5.2, 6.4]:
			var c := mid + Vector3(cos(a * TAU / 24.0), 0, sin(a * TAU / 24.0)) * r
			var fl := _floor(root, c)
			if fl.is_empty() or fl.n.y < 0.93:
				continue
			var free := 5.0
			for l in ls:
				for k in 25:
					free = minf(free, Vector2(_bez(l, k / 24.0).x - c.x, _bez(l, k / 24.0).z - c.z).length())
			for k: String in s.pts:
				var p: Vector3 = root.to_local(s.pts[k])
				if absf(p.y - c.y) < 4.0:
					free = minf(free, Vector2(p.x - c.x, p.z - c.z).length() + 0.4)
			if free > most:
				most = free
				best = fl.at
	if best == Vector3.INF:
		return
	var m := DD._mesh("cave_hoist", func():
		var st := _st()
		for k in 4:   # Rahmen, zwei Balken übereinander
			var b := Basis(Vector3.UP, k * PI / 2)
			for y in [0.1, 0.34]:
				Deco._tube(st, [b * Vector3(-1.12, y, 0.95), b * Vector3(1.12, y + 0.01, 0.95)], [0.13, 0.12], 8, WOOD.darkened(0.12 * (k % 2)), 0.05)
		for k in 3:
			var d := Vector3(cos(k * TAU / 3.0 + 0.5), 0, sin(k * TAU / 3.0 + 0.5))
			Deco._tube(st, [d * 1.55 + Vector3.DOWN * 0.15, d * 0.75 + Vector3.UP * 1.65, d * -0.08 + Vector3.UP * 3.5], [0.1, 0.09, 0.075], 8, WOOD.lightened(0.05), 0.05)
		return st.commit())
	var turn := rng.randf() * TAU
	var n := Node3D.new()
	n.position = best
	n.rotation.y = turn
	root.add_child(n)
	DD._add(n, m, Deco._mat.frame, Vector3.ZERO)
	var pit := StandardMaterial3D.new()
	pit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pit.albedo_color = Color(0.008, 0.007, 0.006)
	DD._block(n, Vector3(1.75, 0.02, 1.75), pit, Vector3.UP * 0.3)
	var rope := DD._mesh("cave_rope", func():
		var st := _st()
		Deco._tube(st, [Vector3(0.02, 3.2, 0), Vector3(0.0, 1.35, 0.0)], [0.022, 0.022], 6, Color(0.5, 0.4, 0.26))
		Deco._tube(st, [Vector3(0, 3.2, 0.05), Vector3(0.45, 1.9, 0.78), Vector3(0.68, 0.45, 1.1)], [0.02, 0.02, 0.02], 6, Color(0.5, 0.4, 0.26))
		return st.commit())
	DD._add(n, rope, Deco._mat.frame, Vector3.ZERO)
	if not DD._mats.has("iron"):
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.13, 0.12, 0.12)
		iron.metallic = 0.5
		iron.roughness = 0.6
		DD._mats["iron"] = iron
	DD._add(n, Small.ring(0.13, 0.05), DD._mats.iron, Vector3(0, 3.22, 0), Vector3(PI / 2, 0, 0))
	var bucket: Node3D = load("res://assets/models/items/bucket.glb").instantiate()   # hängt am Seil und pendelt leise
	n.add_child(bucket)
	var box := _box_of(bucket)
	var k := 0.55 / maxf(box.size.y, 0.01)
	bucket.scale = Vector3.ONE * k
	bucket.position = Vector3(0, 1.35 - box.end.y * k, 0) - Vector3(box.get_center().x, 0, box.get_center().z) * k
	Deco._body(n, Vector3(0, 0.6, 0), Vector3(2.3, 1.2, 2.3))
	var t := root.create_tween().set_loops()
	t.tween_property(bucket, "rotation:y", 0.35, 3.1).set_trans(Tween.TRANS_SINE)
	t.tween_property(bucket, "rotation:y", -0.35, 3.1).set_trans(Tween.TRANS_SINE)
	# Abraum daneben: ein Haufen Erz
	for q in 12:
		var a := q * 2.4
		var at := n.transform * (Vector3(1.9, 0, -0.6) + Vector3(cos(a), 0, sin(a)) * 0.17 * sqrt(q))
		Deco._add(lots, "mine", "ore", Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * rng.randf_range(1.0, 1.7)), at + Vector3.UP * maxf(0.0, 0.34 - 0.035 * q)))


## Holzgerüst an der Wand mit Rampe hinauf; oben die letzte Ader, an der gearbeitet wurde.
static func _scaffold(cave: Node3D, s: Dictionary, root: Node3D, lots: Dictionary, ls: Array, rng: RandomNumberGenerator) -> void:
	var way := {}      # Seite der Rampe: dort muss Boden sein, kein Gleis und kein Fels
	var space := root.get_world_3d().direct_space_state
	var t: Dictionary = Ledge._place(space, s.pts, s.pts.P_mine, HIGH, 1.2, func(at: Vector3, out: Vector3) -> bool:
		var x := Vector3.UP.cross(out).normalized()
		for side: float in [1.0, -1.0]:
			var ok := true
			for k in 10:   # vom freien Ende der Plattform bis hinter den Fuß der Rampe
				var q := at + x * side * lerpf(-2.3, 6.7, k / 9.0) + out * 0.1
				var fl := _floor(root, root.to_local(q))
				if fl.is_empty() or absf(fl.at.y - root.to_local(at).y) > 0.75 or on_track(ls, fl.at, 1.5 if k < 5 else 1.1):
					ok = false
					break
			var top := at + x * side * -2.0 + Vector3.UP * (HIGH + 1.0)
			if ok and Ledge._ray(space, top, at + x * side * 6.6 + Vector3.UP * 1.1 + out * 0.1).is_empty() and Ledge._ray(space, top + out * 0.6, at + x * side * 6.6 + Vector3.UP * 1.1 + out * 0.7).is_empty():
				way[at] = side
				return true
		return false)
	if t.is_empty():
		return
	var flip: float = way[t.at]
	var n := Node3D.new()
	root.add_child(n)
	var out: Vector3 = t.out
	n.global_transform = Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), t.at)
	n.set_meta("scaffold", flip)
	var st := _st()
	const W := 2.3       # halbe Breite
	const D := 0.95      # halbe Tiefe
	for x in [-W, 0.0, W]:
		for z in [-D, D]:
			Deco._tube(st, [Vector3(x, -0.6, z), Vector3(x + 0.02, 1.4, z), Vector3(x, HIGH + (0.95 if z > 0.0 else -0.05), z)], [0.1, 0.09, 0.08], 8, WOOD, 0.05)
		Deco._tube(st, [Vector3(x, HIGH - 0.16, -D - 0.2), Vector3(x + 0.01, HIGH - 0.15, D + 0.2)], [0.08, 0.08], 7, WOOD.darkened(0.15))
	for h in [[-W, 0.0], [W, 0.0]]:   # Kreuzstreben
		Deco._tube(st, [Vector3(h[0], 0.1, D + 0.05), Vector3(h[1], HIGH - 0.3, D + 0.06)], [0.05, 0.045], 6, WOOD.darkened(0.2))
	Deco._tube(st, [Vector3(-W - 0.15, HIGH + 0.85, D), Vector3(0, HIGH + 0.81, D + 0.02), Vector3(W + 0.15, HIGH + 0.86, D)], [0.05, 0.045, 0.05], 6, WOOD.lightened(0.05))
	var planks := 6
	for k in planks:
		var z := lerpf(-D - 0.05, D + 0.05, (k + 0.5) / planks)
		var c := WOOD.darkened(rng.randf_range(0.0, 0.25))
		Deco._box(st, Vector3(rng.randf_range(-0.08, 0.08), HIGH - 0.03, z), Vector3(2.0 * W + 0.4, 0.06, 0.31), c)
	# Rampe an der Seite, mit Trittleisten
	var long := HIGH * 1.5
	var tilt := Basis(Vector3.BACK, -atan2(HIGH, long) * flip)
	var run := sqrt(HIGH * HIGH + long * long)
	var mid := Vector3((W + 0.15 + long * 0.5) * flip, HIGH * 0.5 - 0.04, 0.1)
	var rs := _st()
	for k in 4:
		Deco._box(rs, Vector3(0, 0, -0.48 + k * 0.32), Vector3(run + 0.1, 0.07, 0.3), WOOD.darkened(rng.randf_range(0.05, 0.25)))
	for k in 8:
		Deco._box(rs, Vector3((k - 3.5) * run / 8.3, 0.06, 0), Vector3(0.07, 0.06, 1.2), WOOD.darkened(0.3))
	DD._add(n, st.commit(), Deco._mat.frame, Vector3.ZERO)
	var ramp := DD._add(n, rs.commit(), Deco._mat.frame, mid)
	ramp.basis = tilt
	Deco._body(n, Vector3(0, HIGH - 0.1, 0), Vector3(2.0 * W + 0.4, 0.2, 2.0 * D + 0.1))
	var rb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(run + 0.1, 0.12, 1.3)
	rb.add_child(cs)
	rb.transform = Transform3D(tilt, mid)
	n.add_child(rb)
	var k_ := n.transform
	for q in 9:   # die Ader
		Deco._add(lots, "mine", "ore", k_ * Transform3D(Basis(Vector3.RIGHT, PI / 2).scaled(Vector3.ONE * rng.randf_range(1.0, 1.8)), Vector3(-1.7 + q * 0.42, HIGH + 0.75 + 0.35 * sin(q * 1.3), -D - 0.05)))
	Deco._add(lots, "mine", "crate", k_ * Transform3D(Basis(Vector3.UP, 0.3), Vector3(-W + 0.5, HIGH, 0.35)))
	Deco._add(lots, "mine", "barrel", k_ * Transform3D(Basis.IDENTITY, Vector3(-W + 0.4, 0, 0.1)))
	Deco._add(lots, "mine", "barrel", k_ * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.1), Vector3(-W + 1.1, 0, -0.2)))
	var pick: Node3D = load("res://assets/models/items/pickaxe.glb").instantiate()   # Spitzhacke lehnt am Geländer
	n.add_child(pick)
	var box := _box_of(pick)
	pick.scale = Vector3.ONE * (0.95 / maxf(box.size.y, 0.01))
	pick.position = Vector3(1.2, HIGH - box.position.y * pick.scale.x, D - 0.32)
	pick.rotation = Vector3(0.26, 0.5, 0)
	var hang := k_ * Vector3(0.0, HIGH + 0.35, D - 0.14)
	Deco._add(lots, "mine", "lantern", Transform3D(k_.basis, hang))
	Deco._light(cave, root, hang, Color(1.0, 0.7, 0.36), 8.5, 2.2)


# ------------------------------------------------------------ Schatzkammer
static func _vault(cave: Node3D, s: Dictionary, root: Node3D, lots: Dictionary, i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90 + i
	var mid: Vector3 = root.to_local(s.pts.P_vault)
	var chest: Vector3 = root.to_local(s.pts.X_vault)
	var back := (chest - mid) * Vector3(1, 0, 1)
	back = back.normalized()
	var side := Vector3.UP.cross(back)
	var turn := atan2(-back.x, -back.z)   # Blick zur Mitte
	var stone := Color(0.4, 0.35, 0.3)
	# Goldberge hinter und neben der Truhe: ein flacher Hügel, darauf lose Münzen, Steine, Kelche und Schwerter
	var spots := []
	var busy := [[chest + side * 3.5 + back * 0.6, 0.75], [chest - side * 3.5 + back * 0.6, 0.75]]   # Steinwächter, Erz und Kristalle
	for k: String in s.pts:
		if k.begins_with("K_") or k.begins_with("O_"):
			busy.append([root.to_local(s.pts[k]), 0.65])
	for h in [[1.5, 1.0], [1.25, 0.8], [1.2, 0.7], [0.85, 0.42], [0.8, 0.38], [0.7, 0.32]]:   # die größten am nächsten bei der Truhe
		var best := {}
		var least := 6.0
		for gx in range(-10, 11):
			for gz in range(-9, 7):
				var off := side * gx * 0.5 + back * gz * 0.5
				var far := (off - back * 0.8).length()
				if far >= least or off.length() < h[0] * 0.9 or gz < 0 and absi(gx) * 0.5 < h[0] + 0.7:   # vor der Truhe bleibt der Weg frei
					continue
				var at := chest + off
				if busy.any(func(q: Array) -> bool: return Vector2(q[0].x - at.x, q[0].z - at.z).length() < q[1] + h[0]):
					continue
				var fl := _floor(root, at)
				if fl.is_empty() or fl.n.y < 0.9 or absf(fl.at.y - chest.y) > 0.4:
					continue
				least = far
				best = fl
		if not best.is_empty():
			spots.append([best.at - Vector3.UP * 0.05, h[0], h[1]])
			busy.append([best.at, h[0] * 0.55])
	var coins: Array[Transform3D] = []
	for h in spots:
		var m := DD._add(root, _heap(), _gold(), h[0], Vector3(0, rng.randf() * TAU, 0), Vector3(h[1], h[2], h[1]))
		m.set_meta("gold", true)
		for k in int(230 * h[1]):
			var r := sqrt(rng.randf()) * 1.12
			var a := rng.randf() * TAU
			var y: float = _hill(r) * h[2]
			var slope: float = atan((_hill(maxf(r - 0.05, 0.0)) - _hill(r + 0.05)) * h[2] / (0.1 * h[1]))
			var b := Basis(Vector3(-sin(a), 0, cos(a)), -slope) * Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35)))
			coins.append(Transform3D(b.scaled(Vector3.ONE * rng.randf_range(0.85, 1.25)), h[0] + Vector3(cos(a) * r * h[1], y + 0.02, sin(a) * r * h[1])))
		for k in int(3.0 * h[1]):   # Edelsteine
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.2, 0.75)
			Deco._add(lots, "vault", "gem", Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.8, 0.8), a, 0.5)).scaled(Vector3.ONE * rng.randf_range(0.1, 0.17)), h[0] + Vector3(cos(a) * r * h[1], _hill(r) * h[2] - 0.03, sin(a) * r * h[1])))
	for k in 60:   # verstreut bis vor die Haufen
		var fl := _floor(root, chest + Vector3(rng.randfn(0.0, 1.7), 0, rng.randfn(0.0, 1.7)))
		if not fl.is_empty() and absf(fl.at.y - chest.y) < 0.2:
			coins.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, 0)), fl.at + Vector3.UP * 0.02))
	_coins(root, coins)
	var goblet := DD._mesh("goblet", func(): return Small.lathe([[0.075, 0.0], [0.07, 0.015], [0.016, 0.04], [0.02, 0.09], [0.014, 0.13], [0.05, 0.16], [0.075, 0.22], [0.078, 0.28], [0.068, 0.28], [0.05, 0.19], [0.0, 0.175]], 16))
	for k in 5:
		var h: Array = spots[k % maxi(1, mini(3, spots.size()))] if not spots.is_empty() else [chest, 1.0, 0.5]
		var a := k * 2.1 + 0.6
		DD._add(root, goblet, _gold(), h[0] + Vector3(cos(a) * 0.6 * h[1], _hill(0.6) * h[2] - 0.02, sin(a) * 0.6 * h[1]), Vector3(rng.randf_range(-0.9, 0.9), a, rng.randf_range(-0.9, 0.9)))
	if not spots.is_empty():
		var top: Array = spots[0]
		DD._add(root, _crown(), _gold(), top[0] + Vector3.UP * (top[2] - 0.02), Vector3(0.18, turn, 0.1))
		for k in 3:   # Schwerter stecken im Gold
			var h: Array = spots[k % mini(3, spots.size())]
			var sw: Node3D = load("res://assets/models/items/%s.glb" % ["sword_silver", "sword_iron", "sword_silver"][k]).instantiate()
			root.add_child(sw)
			var box := _box_of(sw)
			var g := 1.15 / maxf(box.size.y, 0.01)
			sw.scale = Vector3.ONE * g
			var a := k * 2.3 + 0.8
			var b := Basis.from_euler(Vector3(PI + rng.randf_range(-0.3, 0.3), a, rng.randf_range(-0.3, 0.3)))   # Klinge nach unten
			sw.basis = b.scaled(Vector3.ONE * g)
			sw.position = h[0] + Vector3(cos(a) * 0.5 * h[1], _hill(0.5) * h[2] - 0.42, sin(a) * 0.5 * h[1]) - sw.basis * Vector3(box.get_center().x, box.end.y, box.get_center().z)
	Deco._light(cave, root, chest - back * 1.6 + Vector3.UP * 2.4, Color(1.0, 0.75, 0.42), 7.5, 1.6)
	# Zwergenwächter aus Stein, Säulen mit Feuerschalen
	for q in [-1.0, 1.0]:
		var fl := _floor(root, chest + side * q * 3.5 + back * 0.6)
		if not fl.is_empty():
			DD._block(root, Vector3(1.2, 0.55, 1.2), DD.smooth(stone.darkened(0.1)), fl.at + Vector3.UP * 0.2, Vector3(0, turn, 0))
			DD._block(root, Vector3(1.0, 0.12, 1.0), _gold(), fl.at + Vector3.UP * 0.5, Vector3(0, turn, 0))
			DD._statue(root, "dwarf", fl.at + Vector3.UP * 0.56, turn + q * 0.25, 1.25, stone)
			Deco._body(root, fl.at + Vector3.UP * 1.1, Vector3(1.1, 2.2, 1.1), turn)
		for z in [-0.6, 0.9, -2.0, 2.2, 3.4]:   # nicht auf oder in einen Kristall
			var at: Vector3 = mid + side * q * 3.4 - back * z
			var taken: bool = s.pts.keys().any(func(k: String) -> bool:
				var p: Vector3 = root.to_local(s.pts[k])
				return Vector2(p.x - at.x, p.z - at.z).length() < 1.7 and absf(p.y - at.y) < 4.0)
			fl = _floor(root, at)
			if not taken and not fl.is_empty() and absf(fl.at.y - mid.y) < 0.6:
				_bowl(cave, root, fl.at, stone)
				break


static func _bowl(cave: Node3D, root: Node3D, at: Vector3, stone: Color) -> void:
	var m := DD._mesh("vault_bowl", func(): return Small.lathe([[0.46, 0.0], [0.46, 0.14], [0.36, 0.2], [0.26, 0.28], [0.25, 0.95], [0.33, 1.05], [0.33, 1.12], [0.5, 1.28], [0.56, 1.46], [0.5, 1.46], [0.24, 1.33], [0.0, 1.3]], 8))
	DD._add(root, m, DD.smooth(stone), at)
	for y in [0.32, 0.86]:
		DD._add(root, Small.ring(0.265, 0.035), _gold(), at + Vector3.UP * y)
	Deco._body(root, at + Vector3.UP * 0.75, Vector3(0.75, 1.5, 0.75))
	cave.world._torch_light(root.to_global(at + Vector3.UP * 1.42), Color(1.0, 0.66, 0.3), 8.0)


## Höhe des Hügels bei r (0 Mitte .. 1 Rand).
static func _hill(r: float) -> float:
	return pow(maxf(0.0, 1.0 - r * 0.92), 1.15) * (1.0 - 0.25 * smoothstep(0.35, 0.0, r)) * 1.2 if r < 1.087 else 0.0


static func _heap() -> Mesh:
	return DD._mesh("gold_heap", func():
		var st := _st()
		const N := 40
		const R := 14
		var p := func(r: int, a: int) -> Vector3:
			var f := float(r) / R * 1.087
			var w := TAU * (a % N) / N
			return Vector3(cos(w) * f, _hill(f) + 0.018 * sin(w * 5.0 + r * 2.1) * f, sin(w) * f)
		for r in R:
			for a in N:
				for v in [[r, a], [r + 1, a], [r, a + 1], [r, a + 1], [r + 1, a], [r + 1, a + 1]]:
					st.set_color(Color.WHITE)
					st.add_vertex(p.call(v[0], v[1]))
		st.index()
		st.generate_normals()
		return st.commit())


static func _crown() -> Mesh:
	return DD._mesh("vault_crown", func():
		var st := _st()
		const N := 32
		for a in N:
			for face in [1.0, 0.93]:
				var q := func(k: int, up: bool) -> Vector3:
					var w := TAU * k / N
					var top := 0.12 + 0.1 * absf(cos(w * 4.0))
					return Vector3(cos(w) * 0.17 * face, top if up else 0.0, sin(w) * 0.17 * face)
				var l := [[a, false], [a, true], [a + 1, false], [a + 1, false], [a, true], [a + 1, true]]
				if face == 1.0:
					l.reverse()
				for v in l:
					st.set_color(Color.WHITE)
					st.set_normal(q.call(v[0], false).normalized() * (1.0 if face == 1.0 else -1.0))
					st.add_vertex(q.call(v[0], v[1]))
		return st.commit())


static func _gold() -> StandardMaterial3D:
	if not DD._mats.has("cave_gold"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.62, 0.17)
		m.metallic = 0.6      # in der dunklen Kammer spiegelt sich wenig: nicht ganz Metall, sonst wird es schwarz
		m.roughness = 0.34
		m.emission_enabled = true
		m.emission = Color(0.4, 0.2, 0.03)
		m.emission_energy_multiplier = 0.25
		DD._mats["cave_gold"] = m
	return DD._mats["cave_gold"]


static func _coins(root: Node3D, at: Array[Transform3D]) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.052
	c.bottom_radius = 0.052
	c.height = 0.012
	c.radial_segments = 10
	c.rings = 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = c
	mm.instance_count = at.size()
	for k in at.size():
		mm.set_instance_transform(k, at[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _gold()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 40.0
	root.add_child(mi)


# ------------------------------------------------------------ Hilfen
static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return st


## Hülle aller Netze eines Modells, in seinen eigenen Koordinaten.
static func _box_of(m: Node3D) -> AABB:
	var out := AABB()
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node3D = mi
		while n != m:
			t = n.transform * t
			n = n.get_parent()
		var b: AABB = t * mi.get_aabb()
		out = b if out.size == Vector3.ZERO else out.merge(b)
	return out
