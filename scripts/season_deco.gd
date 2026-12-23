extends Node3D
## Jahreszeiten im Dorf (nur Schmuck, folgt allein der Uhr der Welt – im Mehrspieler von selbst gleich):
## Frühling und Sommer Blumenkästen unter den Fenstern, Herbst Laub am Boden, Winter Schnee auf den Dächern
## (snow_cap.gdshader über world._snow_caps) und Eiszapfen an der Traufe.
const VILLAGE_R := 90.0   # bis hierhin gilt ein Bauwerk als Dorf
const LEAVES := 2200
const LEAF_COLS := [Color(0.62, 0.2, 0.05), Color(0.72, 0.38, 0.06), Color(0.7, 0.52, 0.12), Color(0.4, 0.2, 0.07), Color(0.5, 0.1, 0.04)]
const FLOWER_COLS := [Color(0.8, 0.08, 0.1), Color(0.92, 0.75, 0.15), Color(0.85, 0.3, 0.5), Color(0.9, 0.88, 0.85)]

var world: Node3D
var frost := 0.0          # 0..1: so tief ist das Dorf verschneit
var leaves: MultiMeshInstance3D
var _t := 0.0
var _rev := -1
var _parts := {}          # gemerkte Netze
var _eaves := {}          # Modell -> [Traufhöhe, halbe Breite, halbe Länge]


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 1.0
	var y: float = world.year_pos()
	frost = smoothstep(12.0, 12.8, y) * (1.0 - smoothstep(14.3, 15.0, y))
	_leaf_tick(world.autumn_k)
	for h: Node3D in get_tree().get_nodes_in_group("huts"):
		if h.is_queued_for_deletion():
			continue
		var ice := h.get_node_or_null("Icicles") as Node3D
		var cold := maxf(frost, world.season_amount(h.global_position.x, h.global_position.z, world.BIOME_SNOW))
		if cold > 0.15 and ice == null:
			ice = _icicles(h)
		if ice:
			ice.visible = cold > 0.15
			ice.scale.y = clampf(cold, 0.2, 1.0)   # wachsen und tauen
		var boxes := h.get_node_or_null("FlowerBoxes") as Node3D
		var bloom := y > 0.15 and y < 8.0 and cold < 0.15
		if bloom and boxes == null:
			boxes = _flower_boxes(h)
		if boxes:
			boxes.visible = bloom
		if h.has_node("YardPlants"):
			h.get_node("YardPlants").visible = cold < 0.3   # im Winter ist das Beet leer


## Laub: liegt in Haufen ums Totem und an den Häusern; neu ausgestreut, wenn im Herbst gebaut wurde.
func _leaf_tick(k: float) -> void:
	if k <= 0.01:
		if leaves:
			leaves.queue_free()
			leaves = null
		return
	if leaves == null or _rev != world.build_rev:
		_rev = world.build_rev
		_scatter()
	leaves.multimesh.visible_instance_count = int(k * LEAVES)


func _scatter() -> void:
	if leaves == null:
		leaves = MultiMeshInstance3D.new()
		leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.85
		leaves.material_override = mat
		add_child(leaves)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _leaf_mesh()
	mm.instance_count = LEAVES
	var rng := RandomNumberGenerator.new()
	rng.seed = world.world_seed + 77
	var spots: Array[Vector3] = [Vector3(0, 0, 9.0)]   # Mitte x, z, Streuung
	for h: Node3D in get_tree().get_nodes_in_group("huts"):
		if h.global_position.length() < VILLAGE_R:
			spots.append(Vector3(h.global_position.x, h.global_position.z, 2.4))
	for i in LEAVES:
		var s := spots[0] if rng.randf() < 0.35 or spots.size() == 1 else spots[1 + rng.randi() % (spots.size() - 1)]
		var p := Vector2(s.x, s.y) + Vector2.from_angle(rng.randf() * TAU) * (1.0 + s.z * sqrt(rng.randf()))
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))).scaled(Vector3.ONE * rng.randf_range(0.07, 0.12))
		mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, world.ground_y(p.x, p.y) + 0.025, p.y)))
		mm.set_instance_color(i, LEAF_COLS[rng.randi() % LEAF_COLS.size()] * rng.randf_range(0.3, 0.6))
	leaves.multimesh = mm


## Blatt: spitzoval, an der Mittelrippe geknickt.
func _leaf_mesh() -> Mesh:
	if not _parts.has("leaf"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rib := [Vector3(0, 0, -0.5), Vector3(0, 0.02, -0.1), Vector3(0, 0.0, 0.25), Vector3(0, 0.1, 0.6)]
		var wide := [0.0, 0.34, 0.26, 0.0]
		for side in [-1.0, 1.0]:
			for k in 3:
				var a: Vector3 = rib[k] + Vector3(side * wide[k], wide[k] * 0.35, 0)
				var b: Vector3 = rib[k + 1] + Vector3(side * wide[k + 1], wide[k + 1] * 0.35, 0)
				for v in [rib[k], a, b, rib[k], b, rib[k + 1]]:
					st.set_normal(Vector3(-side * 0.3, 1, 0).normalized())
					st.add_vertex(v)
		_parts.leaf = st.commit()
	return _parts.leaf


## Traufe eines Hauses aus dem Modell messen: Unterkante der äußersten Dachpunkte links und rechts.
func _eave(h: Node3D) -> Array:
	if _eaves.has(_eave_key(h)):
		return _eaves[_eave_key(h)]
	var pts := PackedVector3Array()
	for m: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or m.mesh is PrimitiveMesh:   # Fensterlicht und Blumenkästen zählen nicht
			continue
		var x := Transform3D(Basis(), -_off(h)) * h.global_transform.affine_inverse() * m.global_transform
		for v in m.mesh.get_faces():
			pts.append(x * v)
	var hi := Vector3.ZERO
	for v in pts:
		hi = hi.max(v.abs())
	var y := INF
	var z := 0.0
	for v in pts:
		if absf(v.x) > hi.x - 0.05 and v.y > hi.y * 0.35:
			y = minf(y, v.y)
			z = maxf(z, absf(v.z))
	_eaves[_eave_key(h)] = [y if y < INF else hi.y * 0.6, hi.x - 0.03, z]
	return _eaves[_eave_key(h)]


func _eave_key(h: Node3D) -> String:
	return h.id + (" small" if h.has_meta("small") else "")


## Das Haus steht nicht mitten auf dem Grundstück (house_yard.gd).
func _off(h: Node3D) -> Vector3:
	return Vector3.ZERO if h.has_meta("small") else world.HouseYard.PLACE[h.id]


func _icicles(h: Node3D) -> Node3D:
	var e := _eave(h)
	var root := Node3D.new()
	root.name = "Icicles"
	root.position = _off(h) + Vector3.UP * e[0]
	if not _parts.has("ice"):
		var c := CylinderMesh.new()
		c.top_radius = 0.02
		c.bottom_radius = 0.001
		c.height = 1.0
		c.radial_segments = 6
		c.rings = 1
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.75, 0.87, 0.97, 0.72)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.08
		mat.metallic_specular = 0.9
		mat.rim_enabled = true
		c.material = mat
		_parts.ice = c
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _parts.ice
	var n := int(e[2] * 2.0 / 0.085)
	mm.instance_count = n * 2
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(h.global_position))
	for i in n * 2:
		var ln := 0.05 + 0.3 * pow(rng.randf(), 2.2)
		var side := -1.0 if i < n else 1.0
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.6 + ln * 2.0, ln, 0.6 + ln * 2.0)),
			Vector3(side * e[1], 0.015 - ln * 0.5, (float(i % n) + rng.randf()) / n * e[2] * 2.0 - e[2])))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	root.add_child(mi)
	h.add_child(root)
	return root


## Holzkasten mit Erde und Blumen unter jeder Fensterscheibe (Scheiben: world.gd "WinLight").
func _flower_boxes(h: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "FlowerBoxes"
	h.add_child(root)
	var win := h.get_node_or_null("WinLight")
	if win == null:
		return root
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(h.global_position)) + 5
	for pane in win.get_children():
		if not pane is MeshInstance3D or pane.mesh.size.y < 0.45:   # nicht an kleinen Giebelfenstern
			continue
		var w: float = pane.mesh.size.x + 0.16
		var box := Node3D.new()
		box.transform = pane.transform * Transform3D(Basis(), Vector3(0, -pane.mesh.size.y * 0.5 - 0.14, 0.12))
		root.add_child(box)
		for s in [[Vector3(w, 0.13, 0.02), Vector3(0, 0, 0.07)], [Vector3(w, 0.13, 0.02), Vector3(0, 0, -0.07)], [Vector3(0.02, 0.13, 0.14), Vector3(w * 0.5, 0, 0)],
				[Vector3(0.02, 0.13, 0.14), Vector3(-w * 0.5, 0, 0)], [Vector3(w, 0.02, 0.14), Vector3(0, -0.055, 0)], [Vector3(w - 0.02, 0.02, 0.12), Vector3(0, 0.035, 0)]]:
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = s[0]
			bm.material = _soil() if s[1].y > 0.0 else _wood()
			m.mesh = bm
			m.position = s[1]
			m.visibility_range_end = 60.0
			box.add_child(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _leaf_mesh()
		var plants := int(w / 0.075)
		mm.instance_count = plants * 13
		var col: Color = FLOWER_COLS[rng.randi() % FLOWER_COLS.size()]
		for i in plants:
			var at := Vector3((i + 0.5) / plants * (w - 0.08) - w * 0.5 + 0.04, 0.06, rng.randf_range(-0.03, 0.04))
			for k in 7:   # Blattbusch
				var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -rng.randf_range(0.2, 1.1))
				mm.set_instance_transform(i * 13 + k, Transform3D(b.scaled(Vector3.ONE * 0.1), at + b * Vector3(0, 0, 0.05) + Vector3.UP * rng.randf_range(0.0, 0.05)))
				mm.set_instance_color(i * 13 + k, Color(0.07, 0.2, 0.04).lerp(Color(0.16, 0.34, 0.08), rng.randf()))
			var top := at + Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(0.09, 0.15), rng.randf_range(0.0, 0.05))
			var tilt := Basis.from_euler(Vector3(rng.randf_range(0.3, 1.0), rng.randf_range(-0.6, 0.6), 0))
			for k in 6:   # Blüte aus sechs Blättern
				var b := tilt * Basis(Vector3.UP, TAU * k / 6.0) * Basis(Vector3.RIGHT, -0.25)
				mm.set_instance_transform(i * 13 + 7 + k, Transform3D(b.scaled(Vector3.ONE * 0.055), top + b * Vector3(0, 0, 0.028)))
				mm.set_instance_color(i * 13 + 7 + k, col * rng.randf_range(0.5, 0.75))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.8
		mi.material_override = mat
		mi.visibility_range_end = 60.0
		box.add_child(mi)
	return root


func _wood() -> Material:
	if not _parts.has("wood"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/bark_oak.png")
		m.albedo_color = Color(0.75, 0.55, 0.4)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 2.5
		_parts.wood = m
	return _parts.wood


func _soil() -> Material:
	if not _parts.has("soil"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.09, 0.055, 0.03)
		_parts.soil = m
	return _parts.soil
