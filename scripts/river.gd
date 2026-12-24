extends RefCounted
## Der große Fluss zwischen Wiese und Wüste (nur neue Welten, world.river): ein breiter Lauf auf Meereshöhe von Küste zu
## Küste. Seine Mitte ist eine Linie z(x), die sich um Burgen, Lager und Höhlen herumwindet. Gelände, Ufer, Karte und
## Schwimmen kennen ihn über world.coast_d (er ist ein Arm des Meeres), die Wüste beginnt an seinem Südufer (_build_biomes).
## Drei große Brücken verbinden die Handelsstraßen beider Ufer.

const HALF_W := 13.0      # halbe Breite der Wasserfläche
const LO := 84.0         # so weit nördlich / südlich darf die Mitte liegen
const HI := 248.0
const STEP := 8           # Stützpunkte alle 8 m, dazwischen weich
const BANK := 20.0        # so weit neben dem Wasser bleibt alles Gebaute weg
const BRIDGE_SCALE := 11.0   # die kleinen Brücken haben 5.5 (world.BRIDGE_W)
const CROSS := [0.0, -165.0, 165.0]


## Alles, dem der Fluss ausweicht: [Mitte, Radius]
static func _sites(w: Node) -> Array:
	var out := [[Vector2.ZERO, 92.0]]   # das Dorf und der Platz, an dem die Wellen antreten
	for r in w.ruins:
		out.append([Vector2(r.center), w.RUIN_FLAT + 3.0])
	for c in w.caves:
		out.append([Vector2(c.center), w.castle_style(c).r + 10.0])
	for c in w.camps:
		out.append([Vector2(c.center), w.CAMP_RING + 5.0])
	for q in w.quarries:
		out.append([Vector2(q.center), w.QUARRY_FLAT])
	for p in w.pitch_spots:
		out.append([Vector2(p.center), 14.0])
	for m in w.mines:
		out.append([Vector2(m.lo + m.hi) * 0.5, maxi(m.hi.x - m.lo.x, m.hi.y - m.lo.y) * 0.5 - 2.0])
	for d in w.dungeons:   # langes Rechteck: drei Kreise
		for f in [0.0, 0.5, 1.0]:
			out.append([Vector2(d.origin) + Vector2(d.fwd) * (w._dg_len(d) * f - 4.0), w._dg_hw(d) + 10.0])
	return out


static func plan(w: Node) -> void:
	var ph := fmod(w.world_seed * 0.0171, TAU)
	var sites := _sites(w)
	var nx: int = w.SIZE / STEP + 1
	var nz := int((HI - LO) / 4.0) + 1
	var sum := []      # je Stützpunkt: beste Kosten bis hierher
	var from := []
	for i in nx:
		var x: float = i * STEP - w.HALF
		var want := 182.0 + 17.0 * sin(x * 0.0165 + ph) + 8.0 * sin(x * 0.041 + ph * 2.3)
		var row := PackedFloat32Array()
		var back := PackedInt32Array()
		for j in nz:
			var p := Vector2(x, LO + j * 4.0)
			var c := pow((p.y - want) / 9.0, 2.0)
			for s in sites:
				var miss: float = s[1] + HALF_W + BANK - p.distance_to(s[0])
				if miss > 0.0:
					c += miss * miss + pow(maxf(0.0, miss - BANK + 6.0), 2.0) * 60.0
			var best := 0.0
			var bj := j
			if i > 0:
				best = INF
				for k in range(maxi(0, j - 3), mini(nz, j + 4)):
					var v: float = sum[i - 1][k] + absf(k - j) * 1.5
					if v < best:
						best = v
						bj = k
			row.append(c + best)
			back.append(bj)
		sum.append(row)
		from.append(back)
	var j := 0
	for k in nz:
		if sum[-1][k] < sum[-1][j]:
			j = k
	var zs := PackedFloat32Array()
	zs.resize(nx)
	for i in range(nx - 1, -1, -1):
		zs[i] = LO + j * 4.0
		j = from[i][j]
	for t in 2:
		var sm := zs.duplicate()
		for i in range(1, nx - 1):
			sm[i] = (zs[i - 1] + zs[i] * 2.0 + zs[i + 1]) * 0.25
		zs = sm
	w.river_z.resize(w.SIZE)
	w.river_cos.resize(w.SIZE)
	w.river_hw.resize(w.SIZE)
	for x in w.SIZE:
		var i := mini(x / STEP, nx - 2)
		w.river_z[x] = cubic_interpolate(zs[i], zs[i + 1], zs[maxi(i - 1, 0)], zs[mini(i + 2, nx - 1)], float(x % STEP) / STEP)
	for x in w.SIZE:
		var dz: float = (w.river_z[mini(x + 2, w.SIZE - 1)] - w.river_z[maxi(x - 2, 0)]) / 4.0
		w.river_cos[x] = 1.0 / sqrt(1.0 + dz * dz)
		w.river_hw[x] = HALF_W + 1.6 * sin(x * 0.047 + ph) + 1.0 * sin(x * 0.11 + ph * 1.7)
	for ps in w.pitch_spots:   # Pechquellen rücken vom Ufer ab
		var c := Vector2(ps.center)
		var need: float = 16.0 - w.river_out(c.x, c.y)
		if need > 0.0:
			var i := clampi(int(c.x) + int(w.HALF), 0, int(w.SIZE) - 1)
			ps.center.y += roundi((need / w.river_cos[i] + 1.0) * (1.0 if c.y > w.river_z[i] else -1.0))
	# Seen, durch die er fließen würde, gibt es nicht (der See am Dorf liegt nie im Weg)
	for l in w.lakes.slice(1):
		if w.river_out(l.center.x, l.center.y) < l.r * w.LAKE_WOB + BANK:
			w.lakes.erase(l)


## Fließrichtung an dieser Stelle (nach Osten).
static func dir(w: Node, x: float) -> Vector2:
	var i := clampi(floori(x) + int(w.HALF), 2, int(w.SIZE) - 3)
	return Vector2(4.0, w.river_z[i + 2] - w.river_z[i - 2]).normalized()


## Strömung (m/s): in der Mitte voll, am Ufer steht das Wasser fast.
static func flow(w: Node, x: float, z: float) -> Vector2:
	var out: float = w.river_out(x, z)
	if out > 0.0 or absf(x) > w.HALF:
		return Vector2.ZERO
	return dir(w, x) * smoothstep(0.0, 9.0, -out) * smoothstep(w.HALF - 14.0, w.HALF - 34.0, w.sea_d(x, z))


## Plätze für die großen Brücken: [{"a", "b"}], a im Norden. Beide Köpfe auf freiem, ungefähr gleich hohem Ufer.
static func crossings(w: Node) -> Array:
	var out := []
	for want in CROSS:
		var best := {}
		var bs := INF
		for x in range(int(want) - 80, int(want) + 81, 4):
			var i: int = x + w.HALF
			var c := Vector2(x, w.river_z[i])
			var d := dir(w, x)
			var n := Vector2(-d.y, d.x)
			var far: float = w.river_hw[i] + 6.5
			var a := c - n * far
			var b := c + n * far
			if [a, a - n * 7.0, b, b + n * 7.0].any(func(p): return w._road_blocked(p) or w.sea_d(p.x, p.y) > w.HALF - 45.0):
				continue
			var ya: float = w.ground_y(a.x - n.x * 2.0, a.y - n.y * 2.0)
			var yb: float = w.ground_y(b.x + n.x * 2.0, b.y + n.y * 2.0)
			var s := absf(x - want) * 0.08 + absf(ya - yb) * 4.0 + absf(d.y) * 10.0 + maxf(0.0, maxf(ya, yb) - 5.0) * 3.0
			for o in w.camps + w.ruins + w.caves:   # nicht in Schussweite eines Lagers
				s += maxf(0.0, 55.0 - c.distance_to(Vector2(o.center))) * 0.4
			if s < bs:
				bs = s
				best = {"a": a, "b": b, "n": n}
		if not best.is_empty() and out.all(func(o): return o.a.distance_to(best.a) > 50.0):
			out.append(best)
	return out


## Steinpfeiler gibt es im Modell nicht: Holzjoche tragen das lange Deck.
static func trestles(w: Node, node: Node3D, br: Dictionary) -> void:
	var mat: Material = preload("res://scripts/biome_deco.gd")._mat(Color(0.33, 0.24, 0.16), "wood")
	var a: Vector2 = br.a
	var b: Vector2 = br.b
	var n := (b - a).normalized()
	var side := n.orthogonal()
	var count := maxi(2, roundi(a.distance_to(b) / 7.0) - 1)
	var wide: float = br.w * 0.2
	for i in count:
		var p := a.lerp(b, (i + 1.0) / (count + 1.0))
		var top: float = w.bridge_y(p.x, p.y) - 0.045 * br.w
		for s in [-1.0, 1.0]:
			var q: Vector2 = p + side * s * wide
			_beam(node, mat, Vector3(q.x + side.x * s * 0.35, w.ground_y(q.x, q.y) - 0.6, q.y + side.y * s * 0.35), Vector3(q.x, top, q.y), 0.2)
		_beam(node, mat, Vector3(p.x - side.x * (wide + 0.5), top - 0.1, p.y - side.y * (wide + 0.5)), Vector3(p.x + side.x * (wide + 0.5), top - 0.1, p.y + side.y * (wide + 0.5)), 0.17)
		var lo: float = w.SEA_Y + 0.35
		_beam(node, mat, Vector3(p.x - side.x * wide * 1.1, lo, p.y - side.y * wide * 1.1), Vector3(p.x + side.x * wide, top - 0.3, p.y + side.y * wide), 0.1)
		_beam(node, mat, Vector3(p.x + side.x * wide * 1.1, lo, p.y + side.y * wide * 1.1), Vector3(p.x - side.x * wide, top - 0.3, p.y - side.y * wide), 0.1)


static func _beam(node: Node3D, mat: Material, from: Vector3, to: Vector3, r: float) -> void:
	var cy := CylinderMesh.new()
	cy.top_radius = r * 0.9
	cy.bottom_radius = r
	cy.height = from.distance_to(to)
	cy.radial_segments = 9
	cy.rings = 1
	cy.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cy
	node.add_child(mi)
	var up := (to - from).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(x, up, x.cross(up)), (from + to) * 0.5)
