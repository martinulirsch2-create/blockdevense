extends RefCounted
## Einsturz eines Bauwerks: das sichtbare Modell zerfällt in Brocken, die mit echter Schwerkraft
## herunterfallen, aufschlagen und liegen bleiben, dazu Staubwolken (beim Losbrechen und beim Aufprall).
## Reine Grafik: das Bauwerk selbst entfernt der Aufrufer.

const LAYER := 512          # Brocken stoßen nur an Gelände, Bauwerke und einander
const MAX_PIECES := 160     # mehr Brocken gibt es nie gleichzeitig (danach fällt ein Bauwerk am Stück)
const MAX_TRIS := 6000      # größere Modelle fallen am Stück
const CLIP_TRIS := 400      # kleine Modelle (Blöcke) werden sauber zerschnitten, große nach Dreiecken verteilt
const SOLID := ["wood_block", "stone_block", "dirt_block", "stone_wall", "rampart"]   # massiv: Brocken sind innen gefüllt
const WallMesh := preload("res://scripts/wall_mesh.gd")
const LIFE := 3.2           # so lange liegen die Brocken, dann verschwinden sie

static var _live := 0


static func crumble(world: Node, s: Node3D) -> void:
	var cam := s.get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(s.global_position) > 110.0:
		return
	var frame := s.global_transform.orthonormalized()
	var inv := frame.affine_inverse()
	var parts := []
	var box := AABB()
	var tris := 0
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf := inv * mi.global_transform
		var b: AABB = xf * mi.mesh.get_aabb()
		box = b if parts.is_empty() else box.merge(b)
		parts.append([mi, xf])
		for i in mi.mesh.get_surface_count():
			if mi.mesh is ArrayMesh:
				var n: int = mi.mesh.surface_get_array_index_len(i)
				tris += (n if n > 0 else mi.mesh.surface_get_array_len(i)) / 3
			else:
				tris += 12
	if parts.is_empty():
		return
	var whole := tris > MAX_TRIS or _live > MAX_PIECES
	var grid := Vector3i.ONE
	if not whole:
		for a in 3:
			grid[a] = clampi(roundi(box.size[a] / 0.6), 1, 3 if a != 0 or box.size.x < 2.5 else 6)
	if whole:
		grid = Vector3i.ONE
	var clip := tris <= CLIP_TRIS and not whole
	var pieces := _cut(parts, box, grid, clip) if clip else _sort(parts, box, grid)
	var dust := _dust_color(s.id)
	var solid: bool = s.id in SOLID
	for c: Vector3i in pieces:
		_spawn(world, frame, pieces[c], _core(box, grid, c) if solid else AABB(), Game.BLUEPRINTS[s.id].color.darkened(0.25))
	# Staub: beim Losbrechen eine kleine Wolke, beim Aufprall eine große, die sich am Boden ausbreitet
	var mid: Vector3 = frame * box.get_center()
	var wide := clampf(maxf(box.size.x, box.size.z), 1.0, 4.0)
	dust = dust * Color(1.2, 1.05, 0.84)   # gegen das bläuliche Himmelslicht
	_cloud(world, mid, dust, 10, wide * 0.5, 0.7)
	var low: float = (frame * box).position.y
	var floor_y := _floor_below(world, s, Vector3(mid.x, low + 0.1, mid.z))
	var t := sqrt(maxf(0.0, low - floor_y) * 2.0 / 9.8)
	world.get_tree().create_timer(maxf(0.08, t), false).timeout.connect(func():
		var at := Vector3(mid.x, floor_y + 0.15, mid.z)
		_cloud(world, at, dust, 26, wide * 0.6, 1.7)
		Fx.burst(world, at, dust.darkened(0.3), 16, 4.0, 0.08)
		Sfx.play("break", at, 1.0, 0.15)
		if world.player and world.player.global_position.distance_to(at) < 8.0:
			world.player.shake = maxf(world.player.shake, 0.12))


static func _dust_color(id: String) -> Color:
	if id == "dirt_block":
		return Color(0.46, 0.36, 0.25)
	var cost: Dictionary = Game.BLUEPRINTS[id].cost
	if id in ["stone_block", "stone_wall", "rampart"] or cost.get("stone", 0) > cost.get("wood", 0):
		return Color(0.62, 0.6, 0.57)
	return Color(0.6, 0.5, 0.38)


## Höhe, auf der die Trümmer landen (Boden oder Bauwerk darunter).
static func _floor_below(world: Node, s: Node3D, from: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, 1)
	if s is CollisionObject3D:
		q.exclude = [s.get_rid()]
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else from.y


## Wie _cut, aber ohne Schneiden und viel schneller: ganze Dreiecke nach ihrer Mitte verteilen.
## Ergebnis: {Feld: {Material: [Ecken, Normalen, UV, Farben]}} als gepackte Felder
static func _sort(parts: Array, box: AABB, grid: Vector3i) -> Dictionary:
	var out := {}
	var cell := box.size / Vector3(grid)
	var k3 := Vector3.ONE / (cell.max(Vector3.ONE * 0.01) * 3.0)
	var lim := grid - Vector3i.ONE
	for p in parts:
		var mi: MeshInstance3D = p[0]
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = p[1] * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var ns := PackedVector3Array()
			if arr[Mesh.ARRAY_NORMAL] != null:
				ns = Transform3D(p[1].basis.orthonormalized(), Vector3.ZERO) * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			ns.resize(vs.size())
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			uv.resize(vs.size())
			var co: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			if co.is_empty():
				co.resize(vs.size())
				co.fill(Color.WHITE)
			var mat := mi.get_active_material(si)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				idx = PackedInt32Array(range(vs.size()))
			var per := {}   # Feld -> Eckennummern
			for t in range(0, idx.size() - 2, 3):
				var c := Vector3i(((vs[idx[t]] + vs[idx[t + 1]] + vs[idx[t + 2]] - box.position * 3.0) * k3).floor()).clamp(Vector3i.ZERO, lim)
				if not per.has(c):
					per[c] = []
				per[c].append(t)
			for c in per:
				if not out.has(c):
					out[c] = {}
				var o: Array = out[c].get(mat, [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray()])
				var pv: PackedVector3Array = o[0]
				var pn: PackedVector3Array = o[1]
				var pu: PackedVector2Array = o[2]
				var pc: PackedColorArray = o[3]
				for t in per[c]:
					for j in 3:
						var v := idx[t + j]
						pv.append(vs[v])
						pn.append(ns[v])
						pu.append(uv[v])
						pc.append(co[v])
				out[c][mat] = [pv, pn, pu, pc]
	return out


## Alle Dreiecke (im Rahmen des Bauwerks) auf die Felder eines groben Gitters verteilen.
## Ergebnis: {Feld: {Material: [Ecken …]}}, Ecke = [Lage, Normale, UV, Farbe]
static func _cut(parts: Array, box: AABB, grid: Vector3i, clip: bool) -> Dictionary:
	var out := {}
	var cell := box.size / Vector3(grid)
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var xf: Transform3D = p[1]
		var nb := xf.basis.inverse().transposed()
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var mat := mi.get_active_material(si)
			var idx = arr[Mesh.ARRAY_INDEX]
			var ns = arr[Mesh.ARRAY_NORMAL]
			var uv = arr[Mesh.ARRAY_TEX_UV]
			var co = arr[Mesh.ARRAY_COLOR]
			var n: int = idx.size() if idx != null and not idx.is_empty() else vs.size()
			var indexed: bool = idx != null and not idx.is_empty()
			for t in range(0, n - 2, 3):
				var poly := []
				for k in 3:
					var v: int = idx[t + k] if indexed else t + k
					poly.append([xf * vs[v], (nb * ns[v]).normalized() if ns != null and not ns.is_empty() else Vector3.UP,
						uv[v] if uv != null and not uv.is_empty() else Vector2.ZERO, co[v] if co != null and not co.is_empty() else Color.WHITE])
				var polys := [poly]
				if clip:
					for a in 3:
						for i in range(1, grid[a]):
							var at := box.position[a] + cell[a] * i
							var next := []
							for q in polys:
								for half in [_half(q, a, at, 1.0), _half(q, a, at, -1.0)]:
									if half.size() >= 3:
										next.append(half)
							polys = next
				for q in polys:
					var m := Vector3.ZERO
					for e in q:
						m += e[0]
					m = (m / q.size() - box.position) / cell
					var c := Vector3i(clampi(floori(m.x), 0, grid.x - 1), clampi(floori(m.y), 0, grid.y - 1), clampi(floori(m.z), 0, grid.z - 1))
					if not out.has(c):
						out[c] = {}
					if not out[c].has(mat):
						out[c][mat] = []
					for k in range(1, q.size() - 1):
						out[c][mat].append_array([q[0], q[k], q[k + 1]])
	return out


## Teil eines Vielecks auf einer Seite der Ebene (Achse a, Lage at).
static func _half(poly: Array, a: int, at: float, side: float) -> Array:
	var out := []
	for i in poly.size():
		var p = poly[i]
		var q = poly[(i + 1) % poly.size()]
		var dp: float = (p[0][a] - at) * side
		var dq: float = (q[0][a] - at) * side
		if dp >= 0.0:
			out.append(p)
		if (dp > 0.0 and dq < 0.0) or (dp < 0.0 and dq > 0.0):
			var k := dp / (dp - dq)
			out.append([p[0].lerp(q[0], k), p[1].lerp(q[1], k), p[2].lerp(q[2], k), p[3].lerp(q[3], k)])
	return out


## Füllung eines Brockens (etwas kleiner als das Gitterfeld, damit die Außenhaut davor liegt).
static func _core(box: AABB, grid: Vector3i, c: Vector3i) -> AABB:
	var cell := box.size / Vector3(grid)
	return AABB(box.position + cell * Vector3(c), cell).grow(-0.015)


static func _spawn(world: Node, frame: Transform3D, mats: Dictionary, core: AABB, col: Color) -> void:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for m in mats:
		var pts: Array = mats[m]
		if pts[0] is PackedVector3Array:   # aus _sort
			for e: Vector3 in pts[0]:
				lo = lo.min(e)
				hi = hi.max(e)
			continue
		for e in pts:
			lo = lo.min(e[0])
			hi = hi.max(e[0])
	var mid := (lo + hi) * 0.5
	var body := RigidBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 1 | LAYER
	var vis := Node3D.new()
	body.add_child(vis)
	for m in mats:
		if mats[m][0] is PackedVector3Array:
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = Transform3D(Basis(), -mid) * (mats[m][0] as PackedVector3Array)
			arr[Mesh.ARRAY_NORMAL] = mats[m][1]
			arr[Mesh.ARRAY_TEX_UV] = mats[m][2]
			arr[Mesh.ARRAY_COLOR] = mats[m][3]
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var ai := MeshInstance3D.new()
			ai.mesh = am
			ai.material_override = m
			vis.add_child(ai)
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for e in mats[m]:
			st.set_normal(e[1])
			st.set_uv(e[2])
			st.set_color(e[3])
			st.add_vertex(e[0] - mid)
		if m is BaseMaterial3D and m.normal_enabled:
			st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		vis.add_child(mi)
	if core.size != Vector3.ZERO:
		var ci := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = core.size
		var cm := StandardMaterial3D.new()
		cm.albedo_color = col
		if mats.keys().any(func(m): return m == WallMesh.material()):   # Mauer: innen derselbe Stein
			cm.albedo_color = Color(0.75, 0.75, 0.75)
			cm.albedo_texture = preload("res://assets/textures/wall_stone.png")
			cm.uv1_scale = Vector3(0.25, 0.5, 0.25)
			cm.uv1_triplanar = true
		cm.roughness = 1.0
		bm.material = cm
		ci.mesh = bm
		ci.position = core.get_center() - mid
		vis.add_child(ci)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = ((hi - lo) * 0.82).max(Vector3.ONE * 0.06)
	cs.shape = sh
	body.add_child(cs)
	body.mass = clampf(sh.size.x * sh.size.y * sh.size.z * 60.0, 0.5, 60.0)
	world.add_child(body)
	body.global_transform = frame * Transform3D(Basis(), mid)
	var away := (frame.basis * mid) * Vector3(1, 0, 1)
	body.linear_velocity = away.limit_length(1.0) * randf_range(0.5, 1.4) + Vector3(randf_range(-0.4, 0.4), randf_range(-0.6, 0.5), randf_range(-0.4, 0.4))
	body.angular_velocity = Vector3(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5), randf_range(-2.5, 2.5))
	_live += 1
	body.tree_exited.connect(func(): _live -= 1)
	var tw := body.create_tween()
	tw.tween_interval(LIFE + randf_range(0.0, 1.2))
	tw.tween_property(vis, "scale", Vector3.ONE * 0.01, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(body.queue_free)


## Staubwolke: weiche Ballen, die auseinandertreiben, größer werden und verblassen.
static func _cloud(world: Node, pos: Vector3, col: Color, amount: int, radius: float, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 2.2
	p.one_shot = true
	p.explosiveness = 0.85
	p.randomness = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(radius, 0.2, radius)
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed * 1.3
	p.gravity = Vector3(0, 0.12, 0)
	p.damping_min = 0.8
	p.damping_max = 1.6
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(0.35, 0.85))
	grow.add_point(Vector2(1, 1))
	p.scale_amount_curve = grow
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(col.lightened(0.15), 0.0))
	g.add_point(0.08, Color(col, 0.5))
	g.add_point(0.45, Color(col.lightened(0.1), 0.28))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 1.3
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.5
	q.material = m
	p.mesh = q
	preload("res://scripts/fx.gd").smoky(p)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	world.add_child(p)
	p.global_position = pos
	p.emitting = true
	world.get_tree().create_timer(2.8, false).timeout.connect(p.queue_free)
