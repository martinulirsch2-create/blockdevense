extends RefCounted
## Leben in der großen Höhle: Löcher in der Decke, durch die Tageslicht fällt, Lianenvorhänge in den Durchgängen und Fledermäuse.
## Die Stellen werden per Strahl gesucht, darum erst, wenn der Fels in der Physik steht.

const Deco := preload("res://scripts/cave_deco.gd")
const Bats := preload("res://scripts/cave_bats.gd")
const HOLES := {"P_wood": 1.7, "P_mid": 2.0, "P_lake": 1.5}                    # Raum -> Halbmesser des Lochs
const DRAPES := ["f1", "u0", "n1", "m0", "lk0", "grot0"]                        # Durchgänge mit Lianenvorhang
const ROOSTS := ["P_hall", "P_mid", "P_crypt", "P_mine", "P_lake", "P_boss", "P_r3"]


static func rise(cave: Node3D, i: int, root: Node3D) -> void:
	for f in 4:
		await cave.get_tree().physics_frame
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var s: Dictionary = cave.sites[i]
	var space := root.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 501 + i
	var lots := {}
	var rays: Array = []
	for k: String in HOLES:
		_hole(space, cave, root, s.pts[k], HOLES[k], lots, rays, rng)
	for k: String in DRAPES:
		_drape(space, root, s.pts, k, lots, rng)
	Deco._emit(root, lots, s.rock)
	for k: String in ROOSTS:
		_roost(space, cave, root, s.pts[k], rng)
	_day(cave, root, rays)
	s.stir.fill(space, s.pts, s.rock, rng)
	s.stir.brood(space, rng)


static func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, d: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + d, 1))


# ---------------------------------------------------------------- Tageslicht
static func _hole(space: PhysicsDirectSpaceState3D, cave: Node3D, root: Node3D, mid: Vector3, r: float, lots: Dictionary, rays: Array, rng: RandomNumberGenerator) -> void:
	var best := {}
	for a in 25:   # höchste, möglichst flache Stelle der Decke in der Nähe
		var p := mid + Vector3(cos(a * 2.4), 0, sin(a * 2.4)) * 1.1 * sqrt(a) + Vector3.UP * 1.5
		var up := _ray(space, p, Vector3.UP * 30.0)
		if up.is_empty() or up.normal.y > -0.8:
			continue
		if best.is_empty() or up.position.y > best.position.y:
			best = up
	if best.is_empty():
		return
	var top: Vector3 = best.position
	var foot := _ray(space, top + Vector3.DOWN * 1.0, Vector3.DOWN * 30.0)
	if foot.is_empty():
		return
	var tall: float = top.y - foot.position.y
	var at := root.to_local(top)
	# der Himmel im Loch: gezackte helle Scheibe, ringsum Fels und Lianen
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 22
	var rim := []
	for n in N:
		var a := TAU * n / N
		rim.append(Vector3(cos(a), 0, sin(a)) * r * (0.82 + 0.13 * sin(a * 3.0 + r * 5.0) + 0.09 * sin(a * 7.0)))
	for n in N:
		for v: Vector3 in [Vector3.ZERO, rim[(n + 1) % N], rim[n]]:
			st.set_normal(Vector3.DOWN)
			st.add_vertex(v)
	var sky := MeshInstance3D.new()
	sky.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	sky.material_override = m
	sky.position = at + Vector3.DOWN * 0.3
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sky)
	for n in N:
		var q: Vector3 = at + rim[n] * 1.12 + Vector3.DOWN * 0.28
		Deco._add(lots, "wood", "rock", Transform3D(Basis.from_euler(Vector3(PI + rng.randf_range(-0.4, 0.4), rng.randf() * TAU, 0)).scaled(Vector3.ONE * rng.randf_range(0.9, 1.35)), q))
		if n % 2 == 0:
			Deco._add(lots, "wood", "liane_long" if n % 4 == 0 else "liane", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(0.9, minf(1.3, (tall - 2.3) / 5.0) * rng.randf_range(0.8, 1.0), 0.9)), q + Vector3.UP * 0.1))
		elif n % 3 == 0:
			Deco._add(lots, "wood", "root", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 1.3), q))
	# Strahl: leicht schräger Kegel bis zum Boden
	var lean := Vector3(rng.randf_range(-0.14, 0.14), -1, rng.randf_range(-0.14, 0.14)) * (tall - 0.2)
	var cone := SurfaceTool.new()
	cone.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 2:
		var w := 1.0 if layer == 0 else 0.55
		for n in 32:
			for v in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var a: float = TAU * (n + v[0]) / 32.0
				var out := Vector3(cos(a), 0, sin(a))
				cone.set_uv(Vector2((n + v[0]) / 32.0, v[1]))
				cone.set_normal(out)
				cone.add_vertex(out * r * w * (0.85 + 0.45 * v[1]) + lean * v[1])
	var ray := MeshInstance3D.new()
	ray.mesh = cone.commit()
	ray.material_override = ShaderMaterial.new()
	ray.material_override.shader = preload("res://shaders/cave_ray.gdshader")
	ray.position = at + Vector3.DOWN * 0.32
	ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ray.visibility_range_end = 60.0
	root.add_child(ray)
	var spot := SpotLight3D.new()
	root.add_child(spot)
	spot.position = at + Vector3.DOWN * 0.5
	spot.look_at_from_position(spot.global_position, spot.global_position + lean, Vector3.RIGHT)
	spot.spot_range = tall + 5.0
	spot.spot_angle = rad_to_deg(atan(r * 1.5 / tall)) + 9.0
	spot.spot_attenuation = 0.6
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 45.0
	rays.append([m, ray.material_override, spot])
	var ground := root.to_local(foot.position) + Vector3(lean.x, 0, lean.z)
	Deco._motes(root, ground + Vector3.UP * tall * 0.45, Vector3(r * 0.8, tall * 0.4, r * 0.8), Color(0.95, 0.95, 0.8), 40, 0.022, Vector3(0, -0.06, 0))
	# wo Licht hinfällt, wächst es: Farne und bemooste Steine, die Mitte bleibt begehbar
	for n in 15:
		var a := n * 2.4
		var d := Vector3(cos(a), 0, sin(a)) * r * rng.randf_range(0.7, 1.55)
		var dn := _ray(space, root.to_global(ground + d) + Vector3.UP * 1.5, Vector3.DOWN * 4.0)
		if dn and dn.normal.y > 0.7:
			Deco._add(lots, "wood", "fern" if n % 4 != 3 else "rock", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.15)), root.to_local(dn.position)))


## Tag und Nacht scheinen durch die Löcher: alle zwei Sekunden nachstellen.
static func _day(cave: Node3D, root: Node3D, rays: Array) -> void:
	while is_instance_valid(root) and root.is_inside_tree():
		var hour: float = cave.world.hour
		var day := smoothstep(5.0, 8.0, hour) * (1.0 - smoothstep(18.0, 21.0, hour))
		var c := Color(0.45, 0.6, 1.0).lerp(Color(1.0, 0.95, 0.82), day)
		for q in rays:
			q[0].albedo_color = Color(0.03, 0.045, 0.1).lerp(Color(0.95, 1.15, 1.3), day)
			q[1].set_shader_parameter("tone", c)
			q[1].set_shader_parameter("day", lerpf(0.22, 1.0, day))
			q[2].light_color = c
			q[2].light_energy = lerpf(0.9, 7.0, day)
		await root.get_tree().create_timer(2.0, false).timeout


# ---------------------------------------------------------------- Lianenvorhang
static func _drape(space: PhysicsDirectSpaceState3D, root: Node3D, pts: Dictionary, k: String, lots: Dictionary, rng: RandomNumberGenerator) -> void:
	if not pts.has("P_" + k):
		return
	var at: Vector3 = pts["P_" + k] + Vector3.UP * 1.6
	var across := Vector3.RIGHT
	var least := 99.0
	for a in 18:   # quer zum Gang ist es am engsten
		var d := Vector3.RIGHT.rotated(Vector3.UP, a * PI / 18.0)
		var l := _ray(space, at, d * 12.0)
		var r := _ray(space, at, -d * 12.0)
		if l and r and l.position.distance_to(r.position) < least:
			least = l.position.distance_to(r.position)
			across = d
			pts["_drape"] = (l.position + r.position) * 0.5
	if least > 9.0:
		return
	var mid: Vector3 = pts["_drape"]
	pts.erase("_drape")
	var along := across.cross(Vector3.UP)
	var h := Deco.mesh("liane_long").get_aabb().size.y
	for row in 2:
		var x := -least * 0.5 + 0.15
		while x < least * 0.5:
			var p := mid + across * x + along * (row * 0.45 + rng.randf_range(-0.12, 0.12))
			x += rng.randf_range(0.42, 0.62)
			var up := _ray(space, p, Vector3.UP * 9.0)
			var dn := _ray(space, p, Vector3.DOWN * 5.0)
			if up.is_empty() or dn.is_empty():
				continue
			var len: float = (up.position.y - dn.position.y) - rng.randf_range(0.5, 1.5)
			if len < 1.0:
				continue
			Deco._add(lots, "wood", "liane_long", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(0.62, len / h, 0.62)), root.to_local(up.position) + Vector3.UP * 0.05))


# ---------------------------------------------------------------- Fledermäuse
static func _roost(space: PhysicsDirectSpaceState3D, cave: Node3D, root: Node3D, mid: Vector3, rng: RandomNumberGenerator) -> void:
	var a := rng.randf() * TAU
	var from := mid + Vector3(cos(a), 0, sin(a)) * 2.2 + Vector3.UP * 1.5
	var up := _ray(space, from, Vector3.UP * 30.0)
	if up.is_empty() or up.position.y - from.y < 1.6:
		return
	var b := Bats.new()
	b.world = cave.world
	var room := 4.5
	for k in 10:   # freier Platz knapp unter der Decke
		var d := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 10.0)
		var hit := _ray(space, up.position + Vector3.DOWN * 1.3, d * 6.0)
		if hit:
			room = minf(room, up.position.distance_to(hit.position) - 0.6)
	b.room = maxf(room, 0.7)
	root.add_child(b)
	b.global_position = up.position
	for n in 11:
		var off := Vector3(rng.randf_range(-0.75, 0.75), 0, rng.randf_range(-0.75, 0.75))
		var hit := _ray(space, up.position + off + Vector3.DOWN * 0.8, Vector3.UP * 3.0)
		if hit:   # kopfüber: Kopf (-z) nach unten
			b.roost.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI / 2), b.to_local(hit.position) + Vector3.DOWN * 0.13).scaled_local(Vector3.ONE * 1.5))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Bats.shape()
	mm.instance_count = b.roost.size()
	for n in b.roost.size():
		mm.set_instance_transform(n, b.roost[n])
		mm.set_instance_custom_data(n, Color(rng.randf(), 0, 0))
	b.multimesh = mm
	b.custom_aabb = AABB(Vector3(-6, -5, -6), Vector3(12, 6, 12))
	b.material_override = ShaderMaterial.new()
	b.material_override.shader = preload("res://shaders/cave_bat.gdshader")
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.visibility_range_end = 45.0
