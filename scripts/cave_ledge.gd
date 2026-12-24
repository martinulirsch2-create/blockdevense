extends RefCounted
## Felskanzeln in der großen Höhle: ein Pfeiler an der Wand, oben liegt eine Truhe, hinauf kommt man nur an den Lianen davor.
## Der Platz folgt aus der Form der Höhle, ist also bei allen Mitspielern gleich.

const Deco := preload("res://scripts/cave_deco.gd")
const WIDE := 1.55      # halbe Breite des Pfeilers
const HIGH := 4.3
const ROOMS := {"P_wood": {"gold": 110, "crystal": 5, "silver_bar": 2}, "P_mid": {"gold": 140, "crystal": 8, "iron": 8}}


static func raise(cave: Node3D, i: int, root: Node3D) -> void:
	for f in 3:   # der Fels muss erst in der Physik stehen
		await cave.get_tree().physics_frame
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var s: Dictionary = cave.sites[i]
	s.climbs = []
	var space := root.get_world_3d().direct_space_state
	for k: String in ROOMS:
		var t := _place(space, s.pts, s.pts[k])
		if not t.is_empty():
			_make(cave, s, root, t, ROOMS[k], hash(k) + i)


static func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


## Sucht ringsum eine Wand mit ebenem Boden davor, genug Luft darüber und Abstand zu allen Wegen.
static func _place(space: PhysicsDirectSpaceState3D, pts: Dictionary, mid: Vector3, high := HIGH, most := 2.6, fits := Callable()) -> Dictionary:
	var best := {}
	for a in 36:
		var d := Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 36.0)
		var up := mid + Vector3.UP * (high + 0.9)
		var hi := _ray(space, up, up + d * 24.0)
		var lo := _ray(space, mid + Vector3.UP * 1.2, mid + Vector3.UP * 1.2 + d * 24.0)
		if hi.is_empty() or lo.is_empty():
			continue
		var wall := minf(Vector2(hi.position.x - mid.x, hi.position.z - mid.z).length(), Vector2(lo.position.x - mid.x, lo.position.z - mid.z).length() + 1.2)
		var c := mid + d * (wall - 1.0)
		var foot := _ray(space, c - d * 1.9 + Vector3.UP * 2.0, c - d * 1.9 + Vector3.DOWN * 3.0)
		var roof := _ray(space, Vector3(c.x, mid.y + high + 0.3, c.z) - d * 0.4, Vector3(c.x, mid.y + high + 9.0, c.z) - d * 0.4)
		if wall < 5.0 or foot.is_empty() or foot.normal.y < 0.85 or absf(foot.position.y - mid.y) > 0.9 or roof.is_empty() or roof.position.y < mid.y + high + 2.7:
			continue
		var free := 99.0
		for k: String in pts:
			free = minf(free, Vector2(pts[k].x - c.x, pts[k].z - c.z).length())
		if free > most and (not fits.is_valid() or fits.call(Vector3(c.x, foot.position.y, c.z), -d)):
			most = free
			best = {"at": Vector3(c.x, foot.position.y, c.z), "out": -d}
	return best


static func _make(cave: Node3D, s: Dictionary, root: Node3D, t: Dictionary, loot: Dictionary, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var out: Vector3 = t.out
	var n := Node3D.new()
	n.name = "Ledge"
	root.add_child(n)
	n.global_transform = Transform3D(Basis(out.cross(Vector3.DOWN).normalized(), Vector3.UP, out), t.at)
	var rock := MeshInstance3D.new()
	rock.mesh = _crag(rng)
	rock.material_override = s.rock
	n.add_child(rock)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = rock.mesh.create_trimesh_shape()
	body.add_child(cs)
	rock.add_child(body)
	# Lianen vorn herunter: sie weichen nicht aus, man hält sich ja daran fest
	var m: Mesh = Deco.mesh("liane_long")
	var box := m.get_aabb()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = m
	mm.instance_count = 7
	for k in 7:
		var tall := (HIGH + 0.15 - (0.0 if k < 5 else rng.randf_range(0.8, 1.8))) / box.size.y
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(0.55, tall, 0.55)),
			Vector3((k - 2) * 0.24 if k < 5 else (k * 2 - 11) * 1.05, HIGH + 0.12 - box.end.y * tall, WIDE + 0.16)))
		mm.set_instance_color(k, Color(0.95, 1.0, 0.8))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Deco._mat.liane.duplicate()
	mi.material_override.set_shader_parameter("who", Vector3(0, 1e5, 0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	for k in 5:   # Leuchtpilze auf der Kante: von unten zu sehen
		cave._shroom(root, n.global_transform * Vector3((k - 2) * 0.52 + rng.randf_range(-0.12, 0.12), HIGH, -0.5 if k in [1, 2, 3] else 0.75), seed_ % 7 + k)
	Deco._light(cave, root, root.to_local(n.global_transform * Vector3(0, HIGH + 1.0, 0.7)), Color(0.45, 1.0, 0.8), 6.5, 1.5)
	cave.world._make_chest(n.global_transform * Vector3(0, HIGH, -0.15), loot, "")
	s.climbs.append(n)


## Pfeiler: kantiger Grundriss, unten breiter, Fläche oben eben. Vorn (+z) steht er fast senkrecht.
static func _crag(rng: RandomNumberGenerator) -> ArrayMesh:
	const SEG := 22
	const ROWS := 12
	var off := []
	for k in SEG:
		off.append(rng.randf_range(-0.09, 0.09))
	var p := func(k: int, r: int) -> Vector3:
		var a := TAU * (k % SEG) / SEG
		var v := float(r) / ROWS
		var x := cos(a)
		var z := sin(a)
		var sq := 1.0 / pow(pow(absf(x), 3.5) + pow(absf(z), 3.5), 1.0 / 3.5)
		var bump: float = off[k % SEG] + 0.07 * sin(v * 9.0 + k * 1.9) + 0.05 * sin(v * 17.0 - k * 0.8)
		var front := smoothstep(0.5, 0.9, z)
		var w := WIDE * (1.0 + (0.24 * pow(1.0 - v, 2.0) + bump) * (1.0 - front) - 0.06 * smoothstep(0.93, 1.0, v))
		return Vector3(x * sq * w, -0.5 + v * (HIGH + 0.5), z * sq * w)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.72, 0.98, 0.84))
	for k in SEG:
		for r in ROWS:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_smooth_group(0)
				st.add_vertex(p.call(k + q[0], r + q[1]))
		st.set_smooth_group(1)
		for v in [Vector3(0, HIGH, 0), p.call(k, ROWS), p.call(k + 1, ROWS)]:
			st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()


## Hängt jemand an dieser Stelle in den Kletterlianen?
static func climb_at(cave: Node3D, p: Vector3) -> Node:
	for s: Dictionary in cave.sites:
		for n: Node3D in s.get("climbs", []):
			if is_instance_valid(n):
				var q := n.global_transform.affine_inverse() * p
				if absf(q.x) < 0.75 and q.z > WIDE - 0.4 and q.z < WIDE + 0.95 and q.y > -0.4 and q.y < HIGH + 0.12:
					return n
	return null
