extends Node3D
## Boden und Schmuck des Marktplatzes nach Dorfstufe: 1 festgetretene Erde, 2 Pflaster, 3 dazu Laternen, 4 dazu Banner.
## Nur Schmuck, jeder Spieler baut ihn selbst aus Mitte und Stufe. Wo ein Bauwerk steht, liegt kein Stein.
const R := [0.0, 5.0, 5.5, 7.5, 9.5]   # Halbmesser je Stufe
const CLOTH := [Color(0.5, 0.05, 0.05), Color(0.1, 0.17, 0.4)]

var world: Node
var lights: Array[OmniLight3D] = []
var flags: Array[Node3D] = []
var glass: StandardMaterial3D
var _t := 0.0


static func radius(lv: int) -> float:
	return R[clampi(lv, 1, 4)]


func build(w: Node, c: Vector3, lv: int) -> void:
	world = w
	name = "MarketFloor"
	if lv >= 2:
		_cobbles(c, radius(lv))
	if lv < 3:
		return
	glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.9, 0.7, 0.35)
	glass.emission = Color(1, 0.6, 0.22)
	var r := radius(lv) + 0.6
	for i in 8:
		if i % 2 == 1 and lv < 4:
			continue
		var a := i * TAU / 8.0 + PI / 8.0
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		var cell := Vector2i(floori(p.x), floori(p.z))
		var h: int = w.h_at(cell.x, cell.y)
		if w.structures.has(Vector3i(cell.x, h, cell.y)) or w.water_level(p.x, p.z) > -INF:
			continue
		p.y = w.ground_y(p.x, p.z) - 0.05
		var post := _lantern() if i % 2 == 0 else _banner(i / 2 % 2)
		post.position = p
		post.rotation.y = atan2(c.x - p.x, c.z - p.z)
		add_child(post)
	_process(9.0)


## Pflaster in Ringen, zum Rand hin lückig.
func _cobbles(c: Vector3, r: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(c.x), roundi(c.z)))
	var at: Array[Transform3D] = []
	var ring := 0.55
	while ring < r:
		var n := int(TAU * ring / 0.44)
		var off := rng.randf() * TAU
		for i in n:
			if ring > r - 1.6 and rng.randf() < (ring - r + 1.6) / 1.9:
				continue
			var a := off + (i + rng.randf_range(-0.12, 0.12)) * TAU / n
			var x := c.x + cos(a) * ring
			var z := c.z + sin(a) * ring
			var cx := floori(x)
			var cz := floori(z)
			var y: float = world.ground_y(x, z)
			if world.structures.has(Vector3i(cx, world.h_at(cx, cz), cz)) or absf(y - c.y) > 2.5:
				continue
			var up := Vector3(world.ground_y(x - 0.3, z) - world.ground_y(x + 0.3, z), 0.6, world.ground_y(x, z - 0.3) - world.ground_y(x, z + 0.3)).normalized()
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, -a + rng.randf_range(-0.12, 0.12))
			at.append(Transform3D(b * Basis.from_scale(Vector3(rng.randf_range(0.34, 0.44), 0.16, rng.randf_range(0.37, 0.44))), Vector3(x, y - 0.035 + rng.randf_range(-0.012, 0.012), z)))
		ring += 0.42
	var stone := SphereMesh.new()   # flach gedrückt und eckig: abgetretener Pflasterstein
	stone.radius = 0.56
	stone.height = 1.0
	stone.radial_segments = 7
	stone.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.35, 0.33)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	m.metallic_specular = 0.25
	stone.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = stone
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
		var k := rng.randf_range(0.65, 1.2)
		mm.set_instance_color(i, Color(k, k * rng.randf_range(0.95, 1.0), k * rng.randf_range(0.88, 1.0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 90.0
	add_child(mi)


func _lantern() -> Node3D:
	var n := Node3D.new()
	var wood := Color(0.27, 0.18, 0.11)
	var iron := Color(0.1, 0.1, 0.11)
	n.add_child(world._part_box(Vector3(0.14, 2.7, 0.14), wood, Vector3(0, 1.35, 0)))
	n.add_child(world._part_box(Vector3(0.1, 0.1, 0.75), wood, Vector3(0, 2.6, 0.3)))
	var brace: Node3D = world._part_box(Vector3(0.07, 0.6, 0.07), wood, Vector3(0, 2.38, 0.2))
	brace.rotation.x = 0.8
	n.add_child(brace)
	n.add_child(world._part_box(Vector3(0.02, 0.16, 0.02), iron, Vector3(0, 2.48, 0.58)))
	n.add_child(world._part_cyl(0.04, 0.17, 0.12, iron, Vector3(0, 2.36, 0.58)))
	n.add_child(world._part_box(Vector3(0.24, 0.04, 0.24), iron, Vector3(0, 2.0, 0.58)))
	for x in [-0.1, 0.1]:
		for z in [-0.1, 0.1]:
			n.add_child(world._part_box(Vector3(0.025, 0.3, 0.025), iron, Vector3(x, 2.16, 0.58 + z)))
	var pane := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.28, 0.18)
	pane.mesh = bm
	pane.material_override = glass
	pane.position = Vector3(0, 2.16, 0.58)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(pane)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.72, 0.42)
	l.omni_range = 9.0
	l.position = Vector3(0, 2.05, 0.62)
	l.distance_fade_enabled = true
	l.distance_fade_begin = 50.0
	l.distance_fade_length = 15.0
	n.add_child(l)
	lights.append(l)
	return n


func _banner(k: int) -> Node3D:
	var n := Node3D.new()
	n.add_child(world._part_cyl(0.05, 0.07, 4.2, Color(0.27, 0.18, 0.11), Vector3(0, 2.1, 0)))
	n.add_child(world._part_cyl(0.0, 0.09, 0.22, Color(0.7, 0.5, 0.16), Vector3(0, 4.3, 0)))
	var bar: Node3D = world._part_cyl(0.03, 0.03, 0.95, Color(0.27, 0.18, 0.11), Vector3(0, 3.95, 0.08))
	bar.rotation.z = PI / 2
	n.add_child(bar)
	var hang := Node3D.new()
	hang.position = Vector3(0, 3.95, 0.1)
	n.add_child(hang)
	flags.append(hang)
	var st := SurfaceTool.new()   # Schwalbenschwanz mit goldenem Rand und Raute
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gold := Color(0.62, 0.42, 0.1)
	for e in [[0.42, 1.9, 0.0, gold], [0.37, 1.83, 0.006, CLOTH[k]]]:
		_poly(st, [Vector2(-e[0], 0), Vector2(e[0], 0), Vector2(e[0], -e[1]), Vector2(0, -e[1] + 0.35), Vector2(-e[0], -e[1])], e[2], e[3])
	_poly(st, [Vector2(0, -0.4), Vector2(0.2, -0.72), Vector2(0, -1.04), Vector2(-0.2, -0.72)], 0.012, gold)
	_poly(st, [Vector2(0, -0.54), Vector2(0.11, -0.72), Vector2(0, -0.9), Vector2(-0.11, -0.72)], 0.018, CLOTH[k])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	hang.add_child(mi)
	return n


func _poly(st: SurfaceTool, pts: Array, z: float, col: Color) -> void:
	var ix := Geometry2D.triangulate_polygon(PackedVector2Array(pts))
	for s in [1.0, -1.0]:   # beide Seiten bedruckt
		for i in ix:
			st.set_color(col)
			st.set_normal(Vector3(0, 0, s))
			st.add_vertex(Vector3(pts[i].x, pts[i].y, z * s))


func _process(delta: float) -> void:
	_t += delta
	var wind := 0.05 if world.weather == "clear" else 0.16
	for i in flags.size():
		flags[i].rotation.x = -wind + sin(_t * 1.3 + i * 1.7) * wind + sin(_t * 2.9 + i) * wind * 0.3
	var on: bool = world.hour >= 18.2 or world.hour < 6.6
	for i in lights.size():
		lights[i].visible = on
		lights[i].light_energy = 3.2 + sin(_t * 7.0 + i * 2.0) * 0.08
	if glass:
		glass.emission_enabled = on
		glass.emission_energy_multiplier = 2.2
