extends Node3D
## Leben am Strand: Möwen kreisen über dem Ufer und sitzen im Sand, bis jemand kommt; Krabben huschen seitwärts ins Wasser.
## Nur Zierde rund um den eigenen Spieler, jeder sieht seine eigenen.

const GULLS := 11
const CRABS := 14
var world: Node
var _gm: MultiMesh
var _cm: MultiMesh
var _gull := []    # [Ort, Blick (Bogenmaß), Sitzen 0..1 (1 = sitzt), Zufall, Halbmesser, Höhe, Drehsinn, Mitte]
var _crab := []    # [Ort, Laufrichtung, Tempo, Größe 0..1, Zufall, Takt]
var _cry := 3.0
var _on := false
var _look := 0.0


func _ready() -> void:
	_gm = _many(_gull_mesh(), GULLS, preload("res://shaders/gull.gdshader"))
	_cm = _many(_crab_mesh(), CRABS, preload("res://shaders/crab.gdshader"))
	for i in GULLS:
		_gull.append([Vector3.INF, 0.0, 0.0, randf(), randf_range(7.0, 20.0), randf_range(8.0, 19.0), 1.0 if randf() < 0.5 else -1.0, Vector3.INF])
	for i in CRABS:
		_crab.append([Vector3.INF, 0.0, 0.0, 0.0, randf(), 0.0])


func _many(mesh: Mesh, n: int, sh: Shader) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3.ONE * -1000.0, Vector3.ONE * 2000.0)
	mi.set_meta("far_view", true)   # sonst blendet die Welt sie aus (Mitte der großen Hülle liegt weit weg)
	add_child(mi)
	return mm


func _process(delta: float) -> void:
	if world == null or world.player == null:
		return
	var p: Vector3 = world.player.global_position
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		_on = absf(p.x) < world.HALF + 40.0 and absf(p.z) < world.HALF + 40.0 and world.coast_d(p.x, p.z) > world.HALF - 85.0 and world.cave_dim < 0.5
		visible = _on
	if not _on:
		return
	delta = minf(delta, 0.05)
	_gulls(p, delta)
	_crabs(p, delta)


## Zufälliger Platz auf dem Strand zwischen lo und hi über dem Meer, sonst INF.
func _beach(p: Vector3, near: float, far: float, lo: float, hi: float) -> Vector3:
	for k in 5:
		var a := randf() * TAU
		var r := randf_range(near, far)
		var q := Vector3(p.x + cos(a) * r, 0, p.z + sin(a) * r)
		if absf(q.x) > world.HALF - 3.0 or absf(q.z) > world.HALF - 3.0 or world.coast_d(q.x, q.z) < world.HALF - 24.0:
			continue
		q.y = world.ground_y(q.x, q.z)
		if q.y > lo and q.y < hi:
			return q
	return Vector3.INF


func _gulls(p: Vector3, delta: float) -> void:
	var day: bool = world.hour > 5.6 and world.hour < 20.0 and world.weather_storm_k < 0.6
	var now := Time.get_ticks_msec() / 1000.0
	for i in GULLS:
		var g: Array = _gull[i]
		if g[7] == Vector3.INF or g[7].distance_squared_to(p) > 90.0 * 90.0:   # neuer Platz am Ufer in der Nähe
			var at := _beach(p, 14.0, 60.0, 0.9, 1.9)
			if at == Vector3.INF:
				_gm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), p))
				continue
			g[7] = at
			g[2] = 1.0 if i < 5 else 0.0
			g[0] = at if i < 5 else at + Vector3(0, g[5], 0)
			g[1] = randf() * TAU
		var size := 1.0 if day else 0.0001
		if g[2] >= 1.0:   # sitzt
			if day and (g[0].distance_squared_to(p) < 49.0 or randf() < delta * 0.012):
				g[2] = 0.98
				if g[0].distance_squared_to(p) < 60.0:
					Sfx.play("gull", g[0], -8.0)
			_gm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, g[1]).scaled(Vector3.ONE * size), g[0]))
			_gm.set_instance_custom_data(i, Color(g[3], 0.0, 0.0))
			continue
		g[2] = maxf(g[2] - delta * 0.28, 0.0)   # abheben: vom Sand auf die Kreisbahn
		var speed: float = 7.5 / g[4]
		var a: float = g[3] * TAU + now * speed * g[6]
		var goal: Vector3 = g[7] + Vector3(cos(a) * g[4], g[5] + sin(now * 0.4 + g[3] * 20.0) * 2.0, sin(a) * g[4])
		var old: Vector3 = g[0]
		g[0] = old.move_toward(goal, delta * lerpf(11.0, 4.0, g[2]))
		var dir: Vector3 = g[0] - old
		if dir.length() > 0.001:
			var want := atan2(-dir.x, -dir.z)
			g[1] = lerp_angle(g[1], want, minf(delta * 5.0, 1.0))
		var flap := clampf(g[2] * 3.0 + smoothstep(0.35, 0.8, sin(now * 0.7 + g[3] * 30.0)) + (1.0 if old.distance_to(goal) > 3.0 else 0.0), 0.0, 1.0)
		var bank: float = 0.35 * -g[6] * (1.0 - g[2])
		_gm.set_instance_transform(i, Transform3D((Basis(Vector3.UP, g[1]) * Basis(Vector3.BACK, bank)).scaled(Vector3.ONE * size), g[0]))
		_gm.set_instance_custom_data(i, Color(g[3], 1.0, flap))
	_cry -= delta
	if _cry <= 0.0:
		_cry = randf_range(5.0, 16.0)
		var g: Array = _gull[randi_range(5, GULLS - 1)]
		if day and g[7] != Vector3.INF:
			Sfx.play("gull", g[0], -7.0, 0.12)


func _crabs(p: Vector3, delta: float) -> void:
	for i in CRABS:
		var c: Array = _crab[i]
		if c[0] == Vector3.INF or c[0].distance_squared_to(p) > 24.0 * 24.0 or c[0].y < 0.35:   # weg oder im Wasser verschwunden: anderswo aus dem Sand
			c[0] = _beach(p, 8.0, 20.0, 0.75, 1.6)
			if c[0] != Vector3.INF and world.biome_amount(c[0].x, c[0].z, world.BIOME_SNOW) > 0.3:   # nicht im Schnee
				c[0] = Vector3.INF
			c[3] = 0.0
			c[2] = 0.0
			c[1] = randf() * TAU
			if c[0] == Vector3.INF:
				_cm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), p))
				continue
		c[3] = minf(c[3] + delta * 1.2, 1.0)
		c[5] -= delta
		var away: Vector3 = c[0] - p
		away.y = 0.0
		if away.length() < 3.6:   # weg vom Störenfried, am liebsten zum Wasser
			var sea := Vector3(world.coast_d(c[0].x + 2.0, c[0].z) - world.coast_d(c[0].x - 2.0, c[0].z), 0, world.coast_d(c[0].x, c[0].z + 2.0) - world.coast_d(c[0].x, c[0].z - 2.0))
			var d := (away.normalized() + sea.normalized() * 0.9).normalized()
			c[1] = lerp_angle(c[1], atan2(-d.z, d.x), minf(delta * 9.0, 1.0))
			c[2] = 2.4
			c[5] = 0.7
		elif c[5] <= 0.0:   # sonst: ein Stück trippeln, stehen bleiben
			c[5] = randf_range(0.5, 3.5)
			c[2] = 0.0 if c[2] > 0.0 else 0.45
			c[1] += randf_range(-1.0, 1.0)
		var step: Vector3 = Vector3(cos(c[1]), 0, -sin(c[1])) * c[2] * delta   # seitwärts: x-Achse des Tiers voran
		c[0] += step
		c[0].y = world.ground_y(c[0].x, c[0].z)
		if c[2] < 1.0 and c[0].y < 0.7:   # von selbst nicht ins Wasser
			c[1] += PI
		var n := Vector3(world.ground_y(c[0].x - 0.3, c[0].z) - world.ground_y(c[0].x + 0.3, c[0].z), 0.6, world.ground_y(c[0].x, c[0].z - 0.3) - world.ground_y(c[0].x, c[0].z + 0.3)).normalized()
		var size: float = c[3] * (0.8 + 0.5 * c[4])
		_cm.set_instance_transform(i, Transform3D((Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, c[1])).scaled(Vector3.ONE * maxf(size, 0.0001)), c[0] - n * 0.05 * (1.0 - c[3])))
		_cm.set_instance_custom_data(i, Color(c[4], clampf(c[2] / 1.2, 0.0, 1.0), 0.0))


## Drehkörper längs z aus [z, Halbmesser, Höhe]; Teil steht in UV.x (0 Rumpf, 1 Flügel, 2 Beine).
static func _hull(st: SurfaceTool, rows: Array, flat: float, c: Color) -> void:
	st.set_uv(Vector2.ZERO)
	const N := 10
	for i in rows.size() - 1:
		for q in N:
			for v in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var r: Array = rows[i + v[0]]
				var a: float = TAU * (q + v[1]) / N
				var col: Color = r[3] if r.size() > 3 else c
				st.set_color(col)
				st.set_normal(Vector3(cos(a), sin(a) / flat, 0).normalized())
				st.add_vertex(Vector3(cos(a) * r[1], r[2] + sin(a) * r[1] * flat, r[0]))


## Möwe, Kopf nach -z, Spannweite 1,2 m, steht auf den Füßen.
static func _gull_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.86, 0.87, 0.88)
	var beak := Color(0.85, 0.5, 0.08)
	var grey := Color(0.45, 0.49, 0.54)
	_hull(st, [[-0.325, 0.002, 0.245, beak], [-0.3, 0.011, 0.253, beak], [-0.262, 0.015, 0.262, beak], [-0.26, 0.03, 0.265], [-0.225, 0.043, 0.27], [-0.18, 0.038, 0.262], [-0.14, 0.05, 0.232], [-0.07, 0.078, 0.2],
		[0.02, 0.083, 0.19], [0.1, 0.062, 0.193], [0.17, 0.034, 0.2], [0.2, 0.012, 0.203]], 0.95, white)
	st.set_uv(Vector2.ZERO)
	st.set_normal(Vector3.UP)
	for v in [Vector3(-0.022, 0.205, 0.15), Vector3(0.022, 0.205, 0.15), Vector3(0.062, 0.2, 0.3), Vector3(-0.022, 0.205, 0.15), Vector3(0.062, 0.2, 0.3), Vector3(-0.062, 0.2, 0.3)]:   # Schwanz
		st.set_color(white)
		st.add_vertex(v)
	for s in [-1.0, 1.0]:
		st.set_color(Color(0.02, 0.02, 0.02))
		for k in 4:   # Auge
			for a in [k * TAU / 4.0, (k + 1) * TAU / 4.0]:
				st.add_vertex(Vector3(s * 0.041, 0.281 + sin(a) * 0.008, -0.232 + cos(a) * 0.008))
			st.add_vertex(Vector3(s * 0.047, 0.281, -0.232))
		st.set_uv(Vector2(1, 0))
		var front := [Vector2(0.05, -0.1), Vector2(0.2, -0.14), Vector2(0.33, -0.12), Vector2(0.47, -0.04), Vector2(0.62, 0.08)]
		var back := [Vector2(0.05, 0.08), Vector2(0.2, 0.05), Vector2(0.33, 0.035), Vector2(0.47, 0.06), Vector2(0.62, 0.08)]
		for i in 4:
			var tip := Color(0.05, 0.05, 0.06) if i == 3 else grey
			for v: Vector2 in [front[i], front[i + 1], back[i + 1], front[i], back[i + 1], back[i]]:
				st.set_color(tip)
				st.add_vertex(Vector3(s * v.x, 0.225, v.y))
		st.set_uv(Vector2(2, 0))
		st.set_color(beak)
		for w in [Vector3(0.006, 0, 0), Vector3(0, 0, 0.006)]:   # Bein
			var a := Vector3(s * 0.03, 0.13, 0.02)
			var b := Vector3(s * 0.032, 0.005, 0.0)
			for v in [a - w, a + w, b + w, a - w, b + w, b - w]:
				st.add_vertex(v)
		for v in [Vector3(0, 0.008, 0.012), Vector3(-0.026, 0.006, -0.045), Vector3(0.026, 0.006, -0.045)]:   # Schwimmfuß
			st.add_vertex(v + Vector3(s * 0.032, 0, 0))
		st.set_uv(Vector2.ZERO)
	return st.commit()


## Krabbe, 16 cm breit, läuft längs x. UV.x = 2 Bein (UV.y Takt), 3 Schere.
static func _crab_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var red := Color(0.52, 0.16, 0.06)
	var pale := Color(0.72, 0.42, 0.22)
	_hull(st, [[-0.05, 0.02, 0.045], [-0.042, 0.055, 0.047], [-0.02, 0.078, 0.05], [0.01, 0.074, 0.05], [0.036, 0.05, 0.046], [0.048, 0.015, 0.042]], 0.36, red)
	for s in [-1.0, 1.0]:
		_stick(st, [Vector3(s * 0.022, 0.055, -0.045), Vector3(s * 0.024, 0.085, -0.055)], 0.005, red, Vector2.ZERO)
		_stick(st, [Vector3(s * 0.024, 0.085, -0.055), Vector3(s * 0.025, 0.098, -0.057)], 0.009, Color(0.02, 0.02, 0.02), Vector2.ZERO)
		for k in 4:
			var z := -0.025 + k * 0.02
			var out := (k - 1.3) * 0.028
			_stick(st, [Vector3(s * 0.055, 0.045, z), Vector3(s * 0.115, 0.075, z + out), Vector3(s * 0.155, 0.0, z + out * 1.9)], 0.0085, red.lerp(pale, 0.3), Vector2(2, k * 0.25 + (0.5 if s > 0 else 0.0)))
		_stick(st, [Vector3(s * 0.055, 0.045, -0.035), Vector3(s * 0.1, 0.05, -0.065), Vector3(s * 0.085, 0.05, -0.095)], 0.012, red, Vector2(3, 0))
		_stick(st, [Vector3(s * 0.085, 0.05, -0.09), Vector3(s * 0.072, 0.054, -0.115), Vector3(s * 0.05, 0.05, -0.135)], 0.021, pale, Vector2(3, 0))
		_stick(st, [Vector3(s * 0.08, 0.05, -0.105), Vector3(s * 0.052, 0.05, -0.11), Vector3(s * 0.038, 0.05, -0.126)], 0.012, pale, Vector2(3, 0))
	return st.commit()


## Spitz zulaufendes Glied durch die Punkte.
static func _stick(st: SurfaceTool, pts: Array, r: float, c: Color, uv: Vector2) -> void:
	st.set_color(c)
	st.set_uv(uv)
	for i in pts.size() - 1:
		var dir: Vector3 = (pts[i + 1] - pts[i]).normalized()
		var x := dir.cross(Vector3(0.12, 0.31, 0.94)).normalized()
		var y := x.cross(dir)
		for q in 5:
			for v in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var a: float = TAU * (q + v[1]) / 5.0
				var n := x * cos(a) + y * sin(a)
				st.set_normal(n)
				st.add_vertex(pts[i + v[0]] + dir * r * (0.7 * v[0] - 0.35) + n * r * (1.0 - 0.75 * float(i + v[0]) / (pts.size() - 1)))
