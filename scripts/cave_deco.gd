extends RefCounted
## Schmuck der großen Höhlen (big_cave.gd): Tropfsteine, Lianen, Farne, Netze, Kerzen, Gleise ... Die Stellen stehen als leere Punkte
## im Modell (tools/make_bigcave.py): D_ Boden, C_ Decke, W_ Wand (y = vom Fels weg), Z_ Säule, R_/T_ Gleis und Stützen, G_ große Stücke.
## Je Raum und Art ein MultiMesh, ohne eigene Körper (nur Säulen und große Stücke sind fest).

const TINT := {"hall": Color(0.86, 1.0, 0.74), "nest": Color(0.92, 0.92, 0.88), "wood": Color(0.72, 0.98, 0.84), "crypt": Color(0.84, 0.9, 1.0),
	"mine": Color(1.0, 0.86, 0.68), "vault": Color(1.0, 0.9, 0.66), "lava": Color(1.0, 0.62, 0.46), "lake": Color(0.8, 0.95, 1.0), "mine_c": Color(0.75, 0.74, 0.76)}
## Was wo wächst: Raum -> [Boden, Decke, Wand], jeweils Art und Anteil
const MIX := {
	"hall": [{"fern": 5, "rock": 3, "spike": 1}, {"liane": 6, "root": 3, "drop": 1}, {"shelf": 3, "fern": 2, "root": 1}],
	"crys": [{"spike": 5, "gem": 4, "rock": 4, "bones": 1}, {"drop": 6, "gem": 3, "liane": 3}, {"gem": 4, "spike": 2, "shelf": 2}],
	"grot": [{"spike": 3, "fern": 3, "gem": 2}, {"liane": 4, "drop": 4}, {"shelf": 3, "gem": 2}],
	"nest": [{"bones": 4, "skull": 2, "silk_up": 4, "rock": 3}, {"silk": 6, "cocoon": 5, "drop": 2}, {"web": 6, "spike": 2}],
	"wood": [{"fern": 9, "rock": 2, "spike": 1}, {"liane": 8, "root": 3, "drop": 1}, {"shelf": 6, "fern": 3}],
	"crypt": [{"candles": 5, "urn": 5, "bones": 4, "skull": 3, "rock": 2}, {"chain": 5, "drop": 4, "root": 2}, {"web": 3, "spike": 3, "root": 2}],
	"mine": [{"barrel": 3, "crate": 3, "rock": 6, "ore": 3}, {"root": 4, "drop": 3, "chain": 1}, {"ore": 7, "root": 1}],
	"vault": [{"crate": 3, "urn": 3, "coins": 6}, {"drop": 3, "chain": 2}, {"ore": 5, "gem": 1}],
	"lake": [{"reeds": 5, "spike": 4, "rock": 4, "fern": 2}, {"drop": 8, "liane": 4, "gem": 1}, {"shelf": 3, "gem": 3, "fern": 1}],
	"boss": [{"bones": 5, "skull": 3, "gem": 5, "rock": 5}, {"drop": 7, "gem": 3, "chain": 2}, {"gem": 5, "spike": 2}],
	"lava": [{"basalt": 6, "bones": 3, "skull": 1, "rock": 3}, {"drop": 7, "chain": 2}, {"basalt": 3, "spike": 2}],
}
const SOLID := {"sarg": ["res://assets/models/sarcophagus.glb", Vector3(2.3, 1.1, 1.3)], "nest": ["res://assets/models/spider_nest.glb", Vector3(1.3, 1.2, 1.3)],
	"lore": ["res://assets/models/mine_cart.glb", Vector3(1.2, 1.1, 0.85)]}

static var _mesh := {}
static var _mat := {}


## Alle Punkte des Modells in Schmuck verwandeln. s.pts bekommt die übrigen.
static func dress(cave: Node3D, i: int, root: Node3D) -> void:
	_materials()
	var s: Dictionary = cave.sites[i]
	var lots := {}      # "Raum|Art" -> [Transform]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + i
	var lamps := {"candles": 0, "T": 0}
	var tracks: Array = preload("res://scripts/cave_works.gd").lines(func(k: String) -> Vector3: return root.get_node(k).position)
	for c in root.get_children():
		if c is MeshInstance3D:
			continue
		var p := str(c.name).split("_")
		var t: Transform3D = c.transform
		var room: String = p[1] if p.size() > 1 else ""
		match p[0]:
			"D", "C", "W":
				var kind := _pick(MIX[room][["D", "C", "W"].find(p[0])], rng)
				if p[0] == "D" and room == "mine" and preload("res://scripts/cave_works.gd").on_track(tracks, t.origin):
					c.queue_free()
					continue
				_place(lots, room, kind, p[0], t, rng)
				if kind == "candles":
					lamps.candles += 1
					if lamps.candles % 2 == 1:
						_light(cave, root, t.origin + Vector3.UP * 0.7, Color(1.0, 0.66, 0.3), 6.5, 1.5)
			"Z":
				_add(lots, room, "column", t)
				_body(root, t.origin + Vector3.UP * t.basis.y.length() * 0.5, Vector3(1.5, t.basis.y.length(), 1.5))
			"R":
				_add(lots, room, "rail", t)
			"T":
				_add(lots, room, "frame", t)
				lamps.T += 1
				if lamps.T % 2 == 1:
					var at := t * Vector3(0.75, 1.72, 0)
					_add(lots, room, "lantern", Transform3D(t.basis, at))
					_light(cave, root, at, Color(1.0, 0.7, 0.36), 8.5, 2.0)
			"G":
				_big(root, room, t, rng)
				s.pts[str(c.name)] = c.global_position
			_:
				s.pts[str(c.name)] = c.global_position
				continue
		c.queue_free()
	_emit(root, lots, s.rock)
	_rooms(cave, i, root)


static func _emit(root: Node3D, lots: Dictionary, rock: Material, far := 50.0) -> void:
	for k: String in lots:
		var a := k.split("|")
		if a[1] == "web":
			_webs(root, lots[k], far)
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh(a[1])
		mm.instance_count = lots[k].size()
		for n in lots[k].size():
			mm.set_instance_transform(n, lots[k][n])
			mm.set_instance_color(n, TINT.get(a[0], Color.WHITE))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = rock if _mat[a[1]] == null else _mat[a[1]]
		if a[1] in ["crate", "reeds"]:
			mi.material_override = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if a[0] != "crys":
			mi.visibility_range_end = far   # weiter sieht man aus keinem Raum
		root.add_child(mi)


const SPOKES := 12


## Spinnennetze: jede Speiche läuft per Strahl bis zum Fels, dort hängt das Netz fest. Findet sich nirgends genug Halt, entfällt es.
static func _webs(root: Node3D, list: Array, far: float) -> void:
	for f in 3:   # der Fels muss erst in der Physik stehen
		await root.get_tree().physics_frame
		if not is_instance_valid(root) or not root.is_inside_tree():
			return
	var space := root.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = list.size() * 31 + 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for t: Transform3D in list:
		var g := root.global_transform * t
		var out := g.basis.y.normalized()
		var size := 1.7 * g.basis.get_scale().x
		var best := {}
		for e in 15:
			var c: Vector3 = g.origin + out * [0.3, 0.55, 0.85][e % 3]
			var m := (out.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))) + out * rng.randf_range(-0.5, 0.5)).normalized()
			var x := m.cross(out).normalized()
			if x.length() < 0.5 or space.intersect_ray(PhysicsRayQueryParameters3D.create(c, g.origin + out * 0.05, 1)):
				continue   # Mitte steckt im Fels oder dahinter
			var y := x.cross(m)
			var ends := []
			var hits := 0
			for q in SPOKES:
				var d := x * cos(TAU * q / SPOKES) + y * sin(TAU * q / SPOKES)
				var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(c, c + d * size, 1))
				ends.append(h.position + d * 0.03 if h else null)
				hits += 1 if h else 0
			var gap := 0
			var run := 0
			for q in SPOKES * 2:
				run = run + 1 if ends[q % SPOKES] == null else 0
				gap = maxi(gap, run)
			if hits > best.get("hits", 4) and gap <= 5:
				best = {"hits": hits, "c": c, "m": m, "ends": ends}
		if best.is_empty():
			continue
		n += 1
		var pts := []
		for q in SPOKES:
			if best.ends[q] != null:
				pts.append([best.ends[q], 1.0])
				continue
			var a: int = q
			var b: int = q
			while best.ends[posmod(a, SPOKES)] == null:   # freie Seite: der Rahmenfaden spannt sich gerade zwischen den nächsten Haltepunkten
				a -= 1
			while best.ends[b % SPOKES] == null:
				b += 1
			var p: Vector3 = best.ends[posmod(a, SPOKES)].lerp(best.ends[b % SPOKES], float(q - a) / (b - a))
			pts.append([p.lerp(best.c, 0.12), 0.88])
		var inv := root.global_transform.affine_inverse()
		var mid: Vector3 = inv * (best.c + Vector3.DOWN * 0.05)
		for q in SPOKES:
			var w: int = (q + 1) % SPOKES
			st.set_normal((inv.basis * best.m).normalized())
			st.set_color(Color(rng.randf() if q == 0 else 0.5, float(n % 7) / 7.0, 0))
			st.set_uv(Vector2.ZERO)
			st.add_vertex(mid)
			for v in [[pts[q], q], [pts[w], q + 1]]:
				st.set_uv(Vector2.from_angle(TAU * v[1] / SPOKES) * v[0][1])
				st.add_vertex(inv * v[0][0])
	root.set_meta("webs", root.get_meta("webs", []) + [Vector2i(n, list.size())])
	if n == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Webs"
	mi.mesh = st.commit()
	mi.material_override = _mat.web
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far + mi.get_aabb().size.length() * 0.5
	root.add_child(mi)


static var _rock: ShaderMaterial


## Fels der kleinen Höhlen (auch ihre Decke in world._make_mine).
static func rock() -> ShaderMaterial:
	if _rock == null:
		_rock = ShaderMaterial.new()
		_rock.shader = preload("res://shaders/cave_rock.gdshader")
		for t in ["rock_c", "rock_n", "moss_c"]:
			_rock.set_shader_parameter(t, load("res://assets/ground/%s.webp" % t))
	return _rock


## Die kleinen Höhlen (world.mines): am Eingang Lianen und Wurzeln, drinnen Tropfsteine, Geröll, Knochen, leuchtende Schwämme und Erz.
## Stellen per Strahl gesucht, darum erst bauen, wenn der Spieler nahe ist und der Fels steht.
static func dress_mine(world: Node3D, m: Dictionary) -> void:
	_materials()
	var space := world.get_world_3d().direct_space_state
	var ray := func(from: Vector3, dir: Vector3, far: float) -> Dictionary:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * far, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(m.start)
	var lots := {}
	var lights := []
	var lid: Dictionary = world._mine_lid(m)
	var path: Array = m.path
	var ore: String = m.get("ore", "stone")
	var mouth := -1
	for j in path.size():
		if not lid.has(path[j]):
			continue
		if mouth < 0:
			mouth = j
		var in_m := j - mouth       # Schritte seit dem Eingang
		var room := "hall" if in_m < 16 else ("nest" if ore == "copper" else "mine_c")
		var c: Vector3 = world._cell_point(m, path[j]) + Vector3.UP * 1.1
		var fwd := Vector2(path[mini(j + 2, path.size() - 1)] - path[maxi(j - 2, 0)]).normalized()
		var side := Vector3(-fwd.y, 0, fwd.x) * (1.0 if j % 2 == 0 else -1.0)
		for t in 2:
			var off := side * rng.randf_range(0.2, 1.1) * (1.0 if t == 0 else -1.0)
			var up: Dictionary = ray.call(c + off, Vector3.UP, 5.0)
			if up:
				var kind: String = "liane" if in_m < 4 else _pick({"root": 4, "drop": 3, "liane": 2} if in_m < 16 else {"drop": 7, "root": 1, "silk": 4 if ore == "copper" else 0}, rng)
				_place(lots, room, kind, "C", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (rng.randf_range(0.6, 0.8) if kind == "liane" else rng.randf_range(0.4, 0.9) * (1.0 if off.length() > 0.6 else 0.6))), up.position), rng)
		if in_m > 10 and in_m % 13 == 0:   # Leuchtpilze und Kristalle weisen den Weg
			var gw: Dictionary = ray.call(c - Vector3.UP * 0.5, side, 4.0)
			if gw and absf(gw.normal.y) < 0.6:
				var gx := Vector3.UP.cross(gw.normal).normalized()
				for t in 3:
					_place(lots, room, "shelf" if t < 2 and ore != "silver" else "gem", "W", Transform3D(Basis(gx, gw.normal, gx.cross(gw.normal)).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)),
						gw.position + gx * (t - 1) * 0.35 + Vector3.UP * rng.randf_range(-0.3, 0.5)), rng)
				var li := OmniLight3D.new()
				li.light_color = Color(0.35, 0.8, 0.7)
				li.light_energy = 0.7
				li.omni_range = 5.0
				li.distance_fade_enabled = true
				li.distance_fade_begin = 22.0
				li.distance_fade_length = 8.0
				li.position = gw.position + gw.normal * 0.6
				lights.append(li)
		for sd: Vector3 in [side, -side]:
			if rng.randf() > 0.55:
				continue
			var w: Dictionary = ray.call(c, sd, 4.0)
			if w and absf(w.normal.y) < 0.6:
				var n: Vector3 = w.normal
				var x := Vector3.UP.cross(n).normalized()
				_place(lots, room, _pick({"shelf": 3, "root": 2, "fern": 3} if in_m < 16 else {"shelf": 4, "spike": 2, "ore": 0 if ore == "stone" else 3, "web": 5 if ore == "copper" else 1}, rng), "W",
					Transform3D(Basis(x, n, x.cross(n)).scaled(Vector3.ONE * rng.randf_range(0.6, 1.0)), w.position), rng)
				var dn: Dictionary = ray.call(w.position + n * 0.45, Vector3.DOWN, 3.0)   # am Wandfuß, die Mitte bleibt frei
				if dn and dn.normal.y > 0.6:
					_place(lots, room, _pick({"fern": 5, "rock": 3} if in_m < 16 else {"rock": 4, "spike": 4, "bones": 2}, rng), "D", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.45, 0.8)), dn.position), rng)
	var root := Node3D.new()
	root.name = "MineDeco"
	for li in lights:
		root.add_child(li)
	world.add_child(root)
	_emit(root, lots, rock(), 60.0)


static func _pick(m: Dictionary, rng: RandomNumberGenerator) -> String:
	var sum := 0
	for k in m:
		sum += m[k]
	var r := rng.randi() % sum
	for k in m:
		r -= m[k]
		if r < 0:
			return k
	return m.keys()[0]


static func _add(lots: Dictionary, room: String, kind: String, t: Transform3D) -> void:
	var k := room + "|" + kind
	if not lots.has(k):
		lots[k] = []
	lots[k].append(t)


static func _place(lots: Dictionary, room: String, kind: String, side: String, t: Transform3D, rng: RandomNumberGenerator) -> void:
	var k := t.basis.get_scale().x
	var turn := Basis(Vector3.UP, rng.randf() * TAU)
	var at := t.origin
	if side == "C":
		if kind == "liane" and k > 1.35:
			kind = "liane_long"
			k *= 0.58
		elif kind == "gem" or kind == "web":
			turn = turn * Basis(Vector3.RIGHT, PI)
			k *= 0.55 if kind == "gem" else 0.9
		_add(lots, room, kind if kind != "drop" else "drop%d" % (rng.randi() % 2), Transform3D(turn.scaled(Vector3.ONE * k), at + Vector3.UP * 0.12))
		return
	var b := t.basis.orthonormalized()
	if side == "D" and not kind in ["rock", "gem", "spike"]:
		b = Basis.IDENTITY   # was steht, steht senkrecht
	if side == "W" and kind in ["fern", "root", "shelf", "skull"]:   # nach oben ausgerichtet, vom Fels weg
		var out := Vector3(b.y.x, 0, b.y.z).normalized()
		b = Basis(Vector3.UP.cross(out), Vector3.UP, out)
		turn = Basis.IDENTITY
		if kind == "root":
			at += out * 0.05
	if kind == "gem":
		k *= rng.randf_range(0.28, 0.5)
	elif kind == "spike" and side == "W":
		k *= 0.6
	elif kind in ["barrel", "crate", "urn", "skull", "candles", "reeds"]:
		k = clampf(k, 0.8, 1.1)
	_add(lots, room, kind, Transform3D((b * turn).scaled(Vector3.ONE * k), at))


static func _light(cave: Node3D, root: Node3D, at: Vector3, c: Color, r: float, e: float) -> void:
	var l: OmniLight3D = cave._glow(c, r, e, at.y)
	l.position = at
	l.distance_fade_begin = 28.0
	root.add_child(l)


static func _body(root: Node3D, at: Vector3, size: Vector3, turn := 0.0) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	b.add_child(cs)
	b.position = at
	b.rotation.y = turn
	root.add_child(b)


static func _big(root: Node3D, kind: String, t: Transform3D, rng: RandomNumberGenerator) -> void:
	var g: Node3D = load(SOLID[kind][0]).instantiate()
	g.position = t.origin - Vector3.UP * 0.04
	g.rotation.y = rng.randf() * TAU
	root.add_child(g)
	var size: Vector3 = SOLID[kind][1]
	_body(root, t.origin + Vector3.UP * size.y * 0.5, size, g.rotation.y)


## Licht, Teilchen und Lava je Raum.
static func _rooms(cave: Node3D, i: int, root: Node3D) -> void:
	var P: Dictionary = cave.sites[i].pts
	var o: Vector3 = root.global_position
	for r in [["P_nest", 3.2, Color(0.72, 0.85, 0.6), 13.0, 1.0], ["P_wood", 5.0, Color(0.35, 0.95, 0.8), 17.0, 1.6], ["P_crypt", 4.0, Color(0.5, 0.65, 1.0), 14.0, 0.9],
			["P_mine", 4.6, Color(1.0, 0.78, 0.5), 15.0, 1.1], ["P_vault", 3.0, Color(1.0, 0.8, 0.4), 9.0, 1.5]]:
		_light(cave, root, P[r[0]] - o + Vector3.UP * r[1], r[2], r[3], r[4])
	var hot: Vector3 = P.X_lava - o
	for a in 3:
		_light(cave, root, hot + Vector3(cos(a * 2.1) * 3.4, 1.4, sin(a * 2.1) * 3.4), Color(1.0, 0.4, 0.12), 13.0, 2.6)
	var disc := CylinderMesh.new()
	disc.top_radius = 8.2
	disc.bottom_radius = 8.2
	disc.height = 0.02
	var lava := MeshInstance3D.new()
	lava.mesh = disc
	lava.material_override = ShaderMaterial.new()
	lava.material_override.shader = preload("res://shaders/cave_lava.gdshader")
	lava.position = hot
	root.add_child(lava)
	_body(root, hot + Vector3.DOWN * 1.05, Vector3(13.0, 0.6, 12.0))   # flach genug, um wieder herauszuspringen
	var burn := Area3D.new()
	burn.set_script(preload("res://scripts/lava.gd"))
	burn.collision_mask = 0xFFFFFFFF
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 6.3
	cyl.height = 0.9
	cs.shape = cyl
	burn.add_child(cs)
	burn.position = P.X_lava + Vector3.DOWN * 0.42
	cave.world.add_child(burn)   # lava.gd fragt die Welt nach dem Spieler
	_fall(cave, i, root)
	_motes(root, hot + Vector3.UP * 2.5, Vector3(7, 2, 7), Color(1.0, 0.5, 0.15), 46, 0.05, Vector3(0, 0.8, 0))
	_motes(root, P.P_wood - o + Vector3.UP * 2.6, Vector3(11, 2.4, 10), Color(0.4, 1.0, 0.75), 80, 0.045, Vector3(0, 0.12, 0))
	_motes(root, P.P_hall - o + Vector3.UP * 2.0, Vector3(5, 1.8, 6), Color(0.8, 0.85, 0.7), 26, 0.02, Vector3(0, -0.05, 0))
	_motes(root, P.P_crypt - o + Vector3.UP * 1.6, Vector3(8, 1.4, 7), Color(0.5, 0.75, 1.0), 34, 0.04, Vector3(0, 0.1, 0))
	_motes(root, P.X_water - o + Vector3.UP * 5.5, Vector3(8, 0.4, 8), Color(0.7, 0.9, 1.0), 22, 0.035, Vector3(0, -5.0, 0))   # Tropfen


## Wasserfall: stürzt aus der Wand in den See, wo sie dem Ufer gegenüber liegt.
static func _fall(cave: Node3D, i: int, root: Node3D) -> void:
	for f in 3:   # der Fels muss erst in der Physik stehen
		await cave.get_tree().physics_frame
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var P: Dictionary = cave.sites[i].pts
	var mid: Vector3 = P.X_water
	var space := root.get_world_3d().direct_space_state
	var away: Vector3 = mid - P.P_shore
	away.y = 0.0
	away = away.normalized()
	for t in [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.3, -1.3]:
		var d := away.rotated(Vector3.UP, t)
		for h in [6.6, 5.8, 5.0, 4.2]:
			var from: Vector3 = mid + Vector3.UP * h
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * 20.0, 1))
			if hit.is_empty() or hit.position.distance_to(from) < 5.0:
				continue
			for k in range(3, 14):   # so weit hinaus, bis darunter Wasser ist
				var p: Vector3 = hit.position - d * k * 0.35
				var low := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * (h + 4.0), 1))
				if low.is_empty() or low.position.y < mid.y - 0.35:
					_pour(cave, root, hit.position + d * 0.35, -d, k * 0.35 + 0.65, h, mid.y)
					return


static func _pour(cave: Node3D, root: Node3D, top: Vector3, out: Vector3, far: float, h: float, water: float) -> void:
	var side := out.cross(Vector3.UP).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const NX := 6
	const NY := 16
	for layer in 2:   # zwei Schleier hintereinander: hat Tiefe
		for a in NX:
			for b in NY:
				for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
					var u := float(a + q[0]) / NX
					var v := float(b + q[1]) / NY
					var wide := (2.6 + 1.3 * v) * (1.0 if layer == 0 else 0.7)
					var bow := sin(u * PI) * 0.35 * (1.0 if layer == 0 else 1.7)   # gewölbt
					var p := top + side * (u - 0.5) * wide + out * (far * sqrt(v) + bow * minf(v * 4.0, 1.0)) + Vector3.DOWN * v * (top.y - water)
					st.set_uv(Vector2(u, v * h + layer * 3.7))
					st.set_uv2(Vector2(v, 0))
					st.set_normal((out + side * (u - 0.5)).normalized())
					st.add_vertex(root.to_local(p))
	var mi := MeshInstance3D.new()
	mi.name = "Fall"
	mi.mesh = st.commit()
	mi.material_override = ShaderMaterial.new()
	mi.material_override.shader = preload("res://shaders/cave_fall.gdshader")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	for s in [-1.0, 1.0, 0.0]:   # Felslippe um den Austritt
		var r := MeshInstance3D.new()
		r.mesh = cave.world.high.rock_mesh()
		r.material_override = cave.sites[cave.site_at(top)].rock if cave.site_at(top) >= 0 else rock()
		root.add_child(r)
		r.global_position = top + side * s * 1.75 + (Vector3.DOWN * 0.45 if s == 0.0 else Vector3.UP * 0.1)
		r.scale = Vector3(2.6, 0.8, 1.4) if s == 0.0 else Vector3(1.5, 2.0, 1.4)
		r.rotation.y = s * 1.3 + 0.4
	var foot := root.to_local(Vector3(top.x, water, top.z) + out * (far + 0.3))
	if cave.site_at(top) >= 0 and cave.sites[cave.site_at(top)].has("pool"):   # hier gehen die Wellen aus
		cave.sites[cave.site_at(top)].pool.material_override.set_shader_parameter("fall", root.to_global(foot))
	_motes(root, foot + Vector3.UP * 0.35, Vector3(1.9, 0.3, 1.0), Color(0.5, 0.65, 0.72, 0.3), 90, 0.8, Vector3(0, 0.5, 0))   # Gischt
	_motes(root, foot + Vector3.UP * 0.2, Vector3(0.9, 0.1, 0.6), Color(0.9, 1.0, 1.0), 50, 0.05, Vector3(0, 0.9, 0))
	_light(cave, root, foot + Vector3.UP * 2.4, Color(0.6, 0.9, 1.0), 9.0, 1.3)
	var hum := Node3D.new()
	root.add_child(hum)
	hum.position = foot + Vector3.UP
	Sfx.loop(hum, "waterfall_loop", -5.0, 5.0)


static func _motes(root: Node3D, at: Vector3, ext: Vector3, c: Color, n: int, size: float, drift: Vector3) -> void:
	var g := GPUParticles3D.new()
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = ext
	m.gravity = Vector3.ZERO
	m.direction = drift.normalized()
	m.spread = 25.0
	m.initial_velocity_min = drift.length() * 0.5
	m.initial_velocity_max = drift.length() * 1.3
	m.scale_min = 0.5
	m.scale_max = 1.4
	m.turbulence_enabled = drift.y > -1.0
	m.turbulence_noise_strength = 0.35
	m.turbulence_influence_min = 0.03
	m.turbulence_influence_max = 0.1
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	m.color_ramp = ft
	g.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size * (1.0 if drift.y > -1.0 else 5.0))
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.vertex_color_use_as_albedo = true
	qm.albedo_color = c
	qm.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
	q.material = qm
	g.draw_pass_1 = q
	g.amount = n
	g.lifetime = 1.3 if drift.y < -1.0 else 7.0
	g.preprocess = 5.0
	g.visibility_aabb = AABB(-ext * 1.5 + Vector3.DOWN * 6.0, ext * 3.0 + Vector3.UP * 12.0)
	g.position = at
	root.add_child(g)


# ------------------------------------------------------------ Stoffe
static func _materials() -> void:
	if not _mat.is_empty():
		return
	var plant := ShaderMaterial.new()
	plant.shader = preload("res://shaders/vines.gdshader")
	plant.set_shader_parameter("grow", 1000.0)
	plant.set_shader_parameter("sway", 0.035)
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/textures/wood_grain.jpg")
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3.ONE * 0.8
	wood.vertex_color_use_as_albedo = true
	wood.albedo_color = Color(0.55, 0.5, 0.46)
	wood.roughness = 0.85
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.roughness = 0.65
	var silk := StandardMaterial3D.new()
	silk.vertex_color_use_as_albedo = true
	silk.albedo_color = Color(0.86, 0.87, 0.84)
	silk.roughness = 0.5
	silk.rim_enabled = true
	silk.rim = 0.5
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.metallic = 0.75
	metal.roughness = 0.42
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://shaders/cave_glow.gdshader")
	var web := ShaderMaterial.new()
	web.shader = preload("res://shaders/cave_web.gdshader")
	for k in ["spike", "drop0", "drop1", "rock", "basalt", "column"]:
		_mat[k] = null   # Fels der Höhle
	for k in ["liane", "liane_long", "fern"]:
		_mat[k] = plant
	for k in ["root", "rail", "frame", "barrel"]:
		_mat[k] = wood
	for k in ["bones", "urn"]:
		_mat[k] = plain
	for k in ["silk", "silk_up", "cocoon"]:
		_mat[k] = silk
	for k in ["ore", "chain", "coins"]:
		_mat[k] = metal
	_mat.ore = ShaderMaterial.new()
	_mat.ore.shader = preload("res://shaders/ore_lump.gdshader")
	for t in ["rock_c", "rock_n"]:
		_mat.ore.set_shader_parameter(t, load("res://assets/ground/%s.webp" % t))
	_mat.shelf = glow
	_mat.candles = glow
	_mat.lantern = glow
	_mat.web = web
	_mat.gem = preload("res://scripts/big_cave.gd").crystal_material(Color(0.6, 0.85, 1.0))
	for k in ["crate", "reeds"]:
		_mat[k] = plain   # eigenes Material des Modells (siehe dress)
	_mat.skull = plain.duplicate()
	_mat.skull.albedo_color = Color(0.74, 0.66, 0.52)


# ------------------------------------------------------------ Formen
static func mesh(kind: String) -> Mesh:
	if _mesh.has(kind):
		return _mesh[kind]
	var m: Mesh
	match kind:
		"gem":
			m = preload("res://scripts/big_cave.gd").crystal_mesh()
		"crate":
			m = _file("res://assets/models/ammo_box.glb")
		"reeds":
			m = _file("res://assets/models/reed.glb")
		"skull":
			m = _file("res://assets/models/citadel_skull.glb")
		_:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(kind)
			_shape(st, kind, rng)
			st.index()
			m = st.commit()
	_mesh[kind] = m
	return m


static func _file(path: String) -> Mesh:
	var s: Node = load(path).instantiate()
	var m: Mesh = s.find_children("*", "MeshInstance3D", true, false)[0].mesh
	s.free()
	return m


static func _shape(st: SurfaceTool, kind: String, rng: RandomNumberGenerator) -> void:
	var white := Color.WHITE
	match kind:
		"spike":
			for a in [[0.0, 0.0, 1.0, 0.2], [0.24, 0.1, 0.55, 0.14], [-0.14, 0.22, 0.42, 0.12], [-0.12, -0.24, 0.3, 0.12]]:
				_horn(st, rng, Vector3(a[0], -0.12, a[1]), a[2], a[3], white)
		"drop0":
			for a in [[0.0, 0.0, 1.25, 0.2], [0.26, 0.05, 0.7, 0.13], [-0.2, 0.18, 0.85, 0.12], [-0.05, -0.27, 0.45, 0.11], [0.2, 0.3, 0.3, 0.09]]:
				_horn(st, rng, Vector3(a[0], 0.1, a[1]), -a[2], a[3], white)
		"drop1":   # Vorhang aus dünnen Zapfen
			for n in 9:
				var x := (n - 4) * 0.13
				_horn(st, rng, Vector3(x, 0.1, 0.06 * sin(n * 1.3)), -(0.35 + 0.55 * rng.randf()) * (1.0 - 0.1 * absf(n - 4)), 0.085, white)
		"rock":
			for a in [[0.0, 0.0, 0.34], [0.42, 0.12, 0.2], [-0.25, 0.36, 0.17], [-0.36, -0.2, 0.12]]:
				_lump(st, rng, Vector3(a[0], a[2] * 0.45, a[1]), a[2], white, 0.3)
		"column":
			_pillar(st, rng)
		"basalt":
			for n in 9:
				var a := n * 2.4
				var q := Vector3(cos(a), 0, sin(a)) * 0.2 * sqrt(n)
				_prism(st, q + Vector3.DOWN * 0.1, 0.17, 0.25 + 1.0 * rng.randf() * (1.0 - n * 0.06), Color(0.55, 0.5, 0.5))
		"liane", "liane_long":
			for n in (4 if kind == "liane" else 6):
				var a := rng.randf() * TAU
				var at := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.42)
				_strand(st, rng, at, rng.randf_range(1.0, 2.0) if kind == "liane" else rng.randf_range(2.6, 5.2))
		"fern":
			for n in 9:
				_frond(st, rng, n * TAU / 9.0 + rng.randf_range(-0.2, 0.2), rng.randf_range(0.55, 0.85))
		"root":
			for n in 5:
				var a := rng.randf() * TAU
				var p := Vector3(cos(a), 0.1, sin(a)) * Vector3(0.22, 1, 0.22)
				var pts := []
				var rad := []
				var len := rng.randf_range(0.6, 1.5)
				for q in 9:
					pts.append(p)
					rad.append(lerpf(0.045, 0.008, q / 8.0))
					p += Vector3(rng.randf_range(-0.07, 0.07), -len / 8.0, rng.randf_range(-0.07, 0.07))
				_tube(st, pts, rad, 5, Color(0.5, 0.36, 0.24))
		"silk", "silk_up":
			var up := 1.0 if kind == "silk_up" else -1.0
			for n in 6:
				var a := n * 1.05
				var p0 := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.2, 0.5)
				var pts := []
				var rad := []
				for q in 7:
					var k := q / 6.0
					pts.append(p0.lerp(Vector3(0, up * rng.randf_range(0.95, 1.05), 0) * (1.0 if up < 0.0 else 0.35), k) + Vector3.UP * up * -0.18 * sin(k * PI))
					rad.append(0.007 + 0.012 * absf(k - 0.5))
				_tube(st, pts, rad, 4, white)
		"cocoon":
			_tube(st, [Vector3(0, 0.1, 0), Vector3(0.01, -0.5, 0)], [0.014, 0.02], 5, white)
			var pts := []
			var rad := []
			for q in 11:
				pts.append(Vector3(0.02 * sin(q * 2.0), -0.48 - q * 0.088, 0))
				rad.append(0.03 + 0.17 * pow(sin(PI * q / 10.0), 0.7) * (1.0 + 0.12 * sin(q * 2.6)))
			_tube(st, pts, rad, 10, Color(0.8, 0.79, 0.72), 0.1)
		"web":
			for n in 16:   # leicht gewölbte Scheibe
				for q in 4:
					var a0 := TAU * n / 16.0
					var a1 := TAU * (n + 1) / 16.0
					var c := []
					for v in [[a0, q], [a1, q], [a0, q + 1], [a0, q + 1], [a1, q], [a1, q + 1]]:
						var r: float = v[1] / 4.0
						c.append(Vector2(cos(v[0]), sin(v[0])) * r)
					for v: Vector2 in c:
						st.set_uv(v)
						st.set_color(white)
						st.set_normal(Vector3.UP)
						st.add_vertex(Vector3(v.x * 1.25, 0.24 - 0.2 * v.length_squared(), v.y * 1.25))
		"shelf":   # Baumschwämme an der Wand: z zeigt vom Fels weg
			for n in 5:
				var r := rng.randf_range(0.16, 0.34)
				_cap(st, Vector3(rng.randf_range(-0.3, 0.3), (n - 2) * 0.17, -0.02), r)
		"bones":
			for n in 6:
				var a := rng.randf() * TAU
				var d := Vector3(cos(a), rng.randf_range(0.0, 0.25), sin(a))
				var at := Vector3(rng.randf_range(-0.3, 0.3), 0.05 + 0.02 * n, rng.randf_range(-0.3, 0.3))
				_tube(st, [at - d * 0.2, at - d * 0.17, at - d * 0.1, at + d * 0.1, at + d * 0.17, at + d * 0.2], [0.012, 0.038, 0.02, 0.02, 0.04, 0.012], 6, Color(0.5, 0.45, 0.34))
			for n in 4:   # Rippen
				var pts := []
				var rad := []
				for q in 7:
					var a := PI * q / 6.0
					pts.append(Vector3(cos(a) * 0.19 + 0.25, sin(a) * 0.24, n * 0.09 - 0.35))
					rad.append(0.014)
				_tube(st, pts, rad, 5, Color(0.47, 0.42, 0.32))
		"candles":
			for a in [[0.0, 0.0, 0.3, 0.05], [0.13, 0.05, 0.18, 0.045], [-0.07, 0.12, 0.23, 0.04], [-0.12, -0.06, 0.12, 0.05], [0.05, -0.13, 0.15, 0.04]]:
				var at := Vector3(a[0], 0, a[1])
				var h: float = a[2]
				_tube(st, [at, at + Vector3.UP * 0.02, at + Vector3.UP * 0.03, at + Vector3.UP * h, at + Vector3.UP * (h + 0.004)], [a[3] * 1.9, a[3] * 1.7, a[3], a[3] * 0.92, 0.005], 9, Color(0.96, 0.84, 0.66))
				_tube(st, [at + Vector3.UP * (h + 0.01), at + Vector3.UP * (h + 0.045), at + Vector3.UP * (h + 0.12)], [0.004, 0.02, 0.002], 6, Color(3.0, 1.9, 0.7))
		"urn":
			_lathe(st, [[0.09, 0.0], [0.1, 0.03], [0.17, 0.16], [0.2, 0.28], [0.17, 0.4], [0.09, 0.48], [0.08, 0.53], [0.12, 0.57], [0.1, 0.58], [0.06, 0.5]], Color(0.42, 0.27, 0.19))
		"barrel":
			_lathe(st, [[0.0, 0.0], [0.25, 0.0], [0.3, 0.18], [0.32, 0.36], [0.3, 0.55], [0.25, 0.72], [0.235, 0.72], [0.23, 0.69], [0.0, 0.69]], Color(0.72, 0.52, 0.34))
			for y in [0.12, 0.6]:
				_lathe(st, [[0.27, y], [0.3, y + 0.005], [0.312, y + 0.06], [0.28, y + 0.065]], Color(0.2, 0.19, 0.19))
		"ore":
			var pal := [Color(0.5, 0.25, 0.12), Color(0.3, 0.29, 0.29), Color(0.42, 0.2, 0.1), Color(0.24, 0.22, 0.21), Color(0.52, 0.53, 0.56)]
			for n in 9:
				var a := n * 2.4
				_lump(st, rng, Vector3(cos(a), 0.0, sin(a)) * Vector3(0.11 * sqrt(n), 1, 0.11 * sqrt(n)), rng.randf_range(0.07, 0.15), pal[n % 5], 0.5, 10)
		"coins":
			for n in 26:
				var r := 0.34 * sqrt(rng.randf())
				var a := rng.randf() * TAU
				_coin(st, Vector3(cos(a) * r, 0.02 + 0.16 * (1.0 - r / 0.34) * rng.randf(), sin(a) * r), Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))))
		"chain":
			for n in 9:
				var pts := []
				var rad := []
				for q in 11:
					var a := TAU * q / 10.0
					var v := Vector3(cos(a) * 0.045, sin(a) * 0.08, 0)
					pts.append((v if n % 2 == 0 else Vector3(0, v.y, v.x)) + Vector3.DOWN * (n * 0.125))
					rad.append(0.013)
				_tube(st, pts, rad, 5, Color(0.3, 0.27, 0.25))
		"rail":   # 1 m Gleis, längs z
			for x in [-0.42, 0.42]:
				_box(st, Vector3(x, 0.14, 0), Vector3(0.06, 0.08, 1.12), Color(0.36, 0.3, 0.27))
			for z in [-0.28, 0.28]:
				_box(st, Vector3(rng.randf_range(-0.04, 0.04), 0.06, z), Vector3(1.24, 0.1, 0.18), Color(0.55, 0.42, 0.3))
		"frame":   # Stollenholz
			for x in [-1.0, 1.0]:
				_tube(st, [Vector3(x * 1.3, -0.1, 0), Vector3(x * 1.22, 1.2, 0.02), Vector3(x * 1.12, 2.3, 0)], [0.12, 0.11, 0.105], 8, Color(0.62, 0.46, 0.32))
				_tube(st, [Vector3(x * 1.2, 1.7, 0), Vector3(x * 0.7, 2.3, 0)], [0.06, 0.06], 6, Color(0.55, 0.4, 0.28))
			_tube(st, [Vector3(-1.45, 2.36, 0.02), Vector3(0, 2.33, 0), Vector3(1.45, 2.38, -0.02)], [0.12, 0.12, 0.11], 8, Color(0.6, 0.45, 0.31))
		"lantern":
			_tube(st, [Vector3(0, 0.55, 0), Vector3(0, 0.2, 0)], [0.008, 0.008], 4, Color(0.1, 0.09, 0.08))
			_box(st, Vector3(0, 0.17, 0), Vector3(0.17, 0.04, 0.17), Color(0.09, 0.08, 0.07))
			_box(st, Vector3(0, -0.13, 0), Vector3(0.18, 0.05, 0.18), Color(0.09, 0.08, 0.07))
			_box(st, Vector3(0, 0.02, 0), Vector3(0.11, 0.24, 0.11), Color(4.2, 1.75, 0.45))
			for x in [-0.075, 0.075]:
				for z in [-0.075, 0.075]:
					_box(st, Vector3(x, 0.02, z), Vector3(0.018, 0.26, 0.018), Color(0.09, 0.08, 0.07))


## Zapfen: h > 0 steht, h < 0 hängt.
static func _horn(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, h: float, r: float, c: Color) -> void:
	var pts := []
	var rad := []
	var lean := Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06))
	for q in 9:
		var k := q / 8.0
		pts.append(at + Vector3.UP * h * k + lean * k * k)
		rad.append(r * (pow(1.0 - k, 1.25) + 0.45 * pow(1.0 - k, 7.0)) * rng.randf_range(0.93, 1.07) + 0.004)
	_tube(st, pts, rad, 8, c, 0.12)


## Zusammengewachsener Tropfstein: waagrechte Ringe, damit er sich auf jede Höhe strecken lässt.
static func _pillar(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	const N := 24
	const H := 26
	var f := func(q: int, n: int) -> Vector3:
		var y := float(n) / H
		var a := TAU * (q % N) / N
		var r := 0.5 + 1.0 * pow(absf(y - 0.5) * 2.0, 3.0) + 0.05 * sin(y * 31.0) + 0.03 * sin(y * 67.0)
		r *= 1.0 + 0.13 * sin(a * 3.0 + y * 2.0) + 0.08 * sin(a * 7.0 - y * 3.0) + 0.05 * sin(a * 11.0 + y * 9.0)
		return Vector3(cos(a) * r + 0.15 * sin(y * 5.0), y, sin(a) * r + 0.12 * cos(y * 4.0))
	for n in H:
		for q in N:
			for v in [[q, n], [q + 1, n], [q, n + 1], [q + 1, n], [q + 1, n + 1], [q, n + 1]]:
				var side: Vector3 = f.call(v[0] + 1, v[1]) - f.call(v[0] + N - 1, v[1])
				st.set_uv(Vector2.ZERO)
				st.set_color(Color.WHITE)
				st.set_normal(Vector3(side.z, 0, -side.x).normalized())
				st.set_custom(0, Color(0, 0, 0, 0))
				st.add_vertex(f.call(v[0], v[1]))


## Schlauch durch die Punkte. rough: der Umriss wird unrund.
static func _tube(st: SurfaceTool, pts: Array, rad: Array, seg: int, c: Color, rough := 0.0) -> void:
	var rings := []
	for n in pts.size():
		var d: Vector3 = (pts[mini(n + 1, pts.size() - 1)] - pts[maxi(n - 1, 0)]).normalized()
		var x := d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.FORWARD).normalized()
		var y := d.cross(x)
		var ring := []
		for q in seg:
			var a := TAU * q / seg
			ring.append(pts[n] + (x * cos(a) + y * sin(a)) * rad[n] * (1.0 + rough * (sin(a * 3.0 + n * 0.4) + 0.6 * sin(a * 5.0 - n * 0.7))))
		rings.append(ring)
	for n in pts.size() - 1:
		for q in seg:
			var w := (q + 1) % seg
			for v in [[n, q], [n + 1, q], [n, w], [n, w], [n + 1, q], [n + 1, w]]:
				var p: Vector3 = rings[v[0]][v[1]]
				st.set_uv(Vector2(-1, -1))
				st.set_color(Color(c, 0.0) if c.a < 0.5 else c)
				st.set_normal((p - pts[v[0]]).normalized())
				var o: Vector3 = p - pts[v[0]]
				st.set_custom(0, Color(o.x, o.y, o.z, 0))
				st.add_vertex(p)


static func _lathe(st: SurfaceTool, prof: Array, c: Color) -> void:
	const N := 14
	for n in prof.size() - 1:
		var a := Vector2(prof[n][0], prof[n][1])
		var b := Vector2(prof[n + 1][0], prof[n + 1][1])
		var o := Vector2(b.y - a.y, a.x - b.x).normalized()
		for q in N:
			for v in [[a, q], [a, q + 1], [b, q], [a, q + 1], [b, q + 1], [b, q]]:
				var w: float = TAU * v[1] / N
				st.set_uv(Vector2.ZERO)
				st.set_color(c)
				st.set_normal(Vector3(cos(w) * o.x, o.y, sin(w) * o.x))
				st.add_vertex(Vector3(cos(w) * v[0].x, v[0].y, sin(w) * v[0].x))


static func _lump(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, r: float, c: Color, rough: float, seg := 8) -> void:
	var s := rng.randf() * 9.0
	var f := func(i: int, j: int) -> Vector3:
		var a := TAU * (i % seg) / seg
		var b := PI * j / (seg / 2)
		var d := Vector3(cos(a) * sin(b), cos(b), sin(a) * sin(b))
		return d * r * (1.0 + rough * sin(d.x * 3.1 + s) * cos(d.y * 2.7 + s * 1.7) + rough * 0.6 * sin(d.z * 5.0 + s * 2.3))
	for i in seg:
		for j in seg / 2:
			for v in [[i, j], [i, j + 1], [i + 1, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var p: Vector3 = f.call(v[0], v[1])
				st.set_uv(Vector2.ZERO)
				st.set_color(c)
				st.set_normal(p.normalized())
				st.add_vertex(at + p)


static func _prism(st: SurfaceTool, at: Vector3, r: float, h: float, c: Color) -> void:
	for q in 6:
		var a := TAU * q / 6.0
		var b := TAU * (q + 1) / 6.0
		var p := Vector3(cos(a), 0, sin(a)) * r + at
		var w := Vector3(cos(b), 0, sin(b)) * r + at
		var up := Vector3.UP * h
		for v in [[p, 0], [w, 0], [p + up, 0], [w, 0], [w + up, 0], [p + up, 0], [at + up, 1], [p + up, 1], [w + up, 1]]:
			st.set_uv(Vector2.ZERO)
			st.set_color(c)
			st.set_normal(Vector3.UP if v[1] else (p + w - at * 2.0).normalized())
			st.add_vertex(v[0])


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, c: Color) -> void:
	for f in [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.BACK], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP]]:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var w := n.cross(u)
		for v in [[-1, -1], [-1, 1], [1, -1], [1, -1], [-1, 1], [1, 1]]:
			st.set_uv(Vector2.ZERO)
			st.set_color(c)
			st.set_normal(n)
			st.add_vertex(at + (n - w * v[0] + u * v[1]) * size * 0.5)


static func _coin(st: SurfaceTool, at: Vector3, b: Basis) -> void:
	for q in 8:
		var a := TAU * q / 8.0
		var w := TAU * (q + 1) / 8.0
		for v in [Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * 0.045, Vector3(cos(w), 0, sin(w)) * 0.045]:
			st.set_uv(Vector2.ZERO)
			st.set_color(Color(0.95, 0.7, 0.25))
			st.set_normal(b.y)
			st.add_vertex(at + b * v)


## Halbe Pilzkappe an der Wand.
static func _cap(st: SurfaceTool, at: Vector3, r: float) -> void:
	const N := 14
	# Hut in Ringen vom Fels zum Rand: braun und dunkel, der Rand leuchtet; [Anteil des Halbmessers, Höhe, Farbe]
	var rings := [[0.0, 0.42, Color(0.2, 0.13, 0.08)], [0.42, 0.38, Color(0.34, 0.22, 0.12)], [0.55, 0.32, Color(0.18, 0.12, 0.08)],
		[0.78, 0.22, Color(0.42, 0.3, 0.17)], [0.9, 0.13, Color(0.24, 0.24, 0.17)], [1.0, 0.03, Color(0.2, 1.1, 0.75)]]
	for q in N:
		var a := PI * q / N
		var b := PI * (q + 1) / N
		var da := Vector3(cos(a), 0, sin(a) * 0.85) * r * (1.0 + 0.06 * sin(a * 5.0 + r * 40.0))
		var db := Vector3(cos(b), 0, sin(b) * 0.85) * r * (1.0 + 0.06 * sin(b * 5.0 + r * 40.0))
		for k in rings.size() - 1:
			var i: Array = rings[k]
			var o: Array = rings[k + 1]
			for v in [[da, i], [db, o], [db, i], [da, i], [da, o], [db, o]]:
				st.set_uv(Vector2.ZERO)
				st.set_color(v[1][2])
				st.set_normal((v[0] / r * (0.25 + v[1][0] * 0.8) + Vector3.UP).normalized())
				st.add_vertex(at + v[0] * v[1][0] + Vector3.UP * r * v[1][1])
		for v in [[Vector3(0, r * 0.1, 0), 1.01], [db, 1.16], [da, 1.16]]:   # leuchtende Unterseite, zum Fels hin schwächer
			st.set_uv(Vector2.ZERO)
			st.set_color(Color(0.02, v[1], v[1] * 0.93))
			st.set_normal(Vector3.DOWN)
			st.add_vertex(at + v[0] + Vector3.UP * r * 0.02)


## Liane: Stängel mit Blättern, unten eine Knospe.
static func _strand(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, len: float) -> void:
	var p := at + Vector3.UP * 0.15
	var n := maxi(5, roundi(len / 0.2))
	var pts := []
	var rad := []
	var ph := rng.randf() * TAU
	for q in n + 1:
		pts.append(p)
		rad.append(lerpf(0.021, 0.007, float(q) / n))
		p += Vector3(0.035 * sin(ph + q * 0.8), -(len + 0.15) / n, 0.035 * cos(ph * 1.3 + q * 0.7))
	_tube(st, pts, rad, 5, Color(0.26, 0.23, 0.11, 0.0))
	for q in range(1, n + 1):
		for k in 2:
			if rng.randf() < 0.82:
				var a := rng.randf() * TAU
				_leaf(st, rng, pts[q], Vector3(cos(a), rng.randf_range(-0.7, 0.1), sin(a)).normalized(), rng.randf_range(0.11, 0.21))
	if rng.randf() < 0.6:
		for a in 5:
			_leaf(st, rng, pts[n], Vector3(cos(a * 1.257), -0.5, sin(a * 1.257)).normalized(), 0.12, Color(0.85, 0.5, 0.75))


static func _frond(st: SurfaceTool, rng: RandomNumberGenerator, a: float, len: float) -> void:
	var d := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-d.z, 0, d.x)
	var pts := []
	var rad := []
	for q in 9:
		var k := q / 8.0
		pts.append(d * len * k * 0.85 + Vector3.UP * len * (1.15 * k - 0.95 * k * k))
		rad.append(lerpf(0.011, 0.003, k))
	_tube(st, pts, rad, 4, Color(0.2, 0.3, 0.1, 0.0))
	for q in range(1, 9):
		var s := 0.24 * len * (1.15 - q / 8.0) + 0.03
		for w in [-1.0, 1.0]:
			_leaf(st, rng, pts[q], (side * w + d * 0.5 + Vector3.DOWN * 0.15).normalized(), s * 1.25, Color(0.15, 0.36, 0.1).lerp(Color(0.32, 0.5, 0.16), rng.randf()), 0.55)


static func _leaf(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, d: Vector3, s: float, c := Color(-1, 0, 0), slim := 1.0) -> void:
	if c.r < 0.0:
		c = Color(0.12, 0.28, 0.07).lerp(Color(0.3, 0.45, 0.13), rng.randf())
	var w := d.cross(Vector3.UP).normalized() * slim
	var up := w.cross(d).normalized()
	for sx in [-1.0, 1.0]:
		for q in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
			var u := Vector2(sx * q[0] * 0.5, q[1])
			st.set_uv(Vector2(u.x + 0.5, u.y))
			st.set_color(Color(c, 1.0))
			st.set_normal((up - w * sx * 0.35).normalized())
			var o := (w * u.x + d * u.y + up * absf(u.x) * 0.3) * s
			st.set_custom(0, Color(o.x, o.y, o.z, 0))
			st.add_vertex(at + o)
