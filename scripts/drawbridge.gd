extends Node3D
## Klappbrücke am Torrahmen (Kind "Draw"): liegt über dem Graben oder steht hochgezogen im Tor. Merkmal "up" am Bauwerk.
const LEN := 4.1       # von der Angel bis zur Spitze: überspannt bis zu drei Felder Graben
const WIDE := 2.26
const HINGE := Vector3(0, 0.01, 0.52)
const TOP := Vector3(1.0, 2.95, 0.45)   # hier laufen die Ketten in die Winden

var deck: Node3D
var body: AnimatableBody3D
var chains := []
var k := 0.0           # 0 liegt, 1 steht
var _up := false
var _rest := 0.0       # Neigung, mit der sie unten aufliegt (ansteigender Boden)
var _rev := -1


static func make() -> Node3D:
	var n := Node3D.new()
	n.name = "Draw"
	n.set_script(load("res://scripts/drawbridge.gd"))
	n._build()
	return n


func _build() -> void:
	deck = Node3D.new()
	deck.position = HINGE
	add_child(deck)
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := 12
	for i in n:   # dicke Bohlen quer: gefast, verschieden lang, leicht verzogen und verschieden alt
		var z := (i + 0.5) * LEN / n
		var w := WIDE - rng.randf_range(0.0, 0.14)
		var pl := MeshInstance3D.new()
		pl.mesh = _plank(Vector3(w, 0.13, LEN / n - rng.randf_range(0.015, 0.035)), rng)
		pl.position = Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.012, 0.012), z)
		pl.rotation = Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.012, 0.012), rng.randf_range(-0.006, 0.006))
		pl.material_override = _timber(rng.randi() % 4)
		deck.add_child(pl)
		for x in [-0.82, 0.82]:   # zwei Nägel je Bohle und Träger
			for dz in [-0.07, 0.07]:
				_stud(iron, Vector3(x + rng.randf_range(-0.02, 0.02), 0.075, z + dz), 0.024)
	for x in [-0.82, 0.0, 0.82]:   # drei Tragbalken darunter
		var be := MeshInstance3D.new()
		be.mesh = _plank(Vector3(LEN - 0.06, 0.2, 0.19), rng)
		be.rotation.y = PI / 2
		be.position = Vector3(x, -0.16, LEN / 2)
		be.material_override = _timber(3)
		deck.add_child(be)
	for z in [0.3, LEN - 0.28]:   # Eisenbänder um die Kanten, mit Nieten
		_bar(iron, Vector3(WIDE + 0.05, 0.025, 0.11), Vector3(0, 0.08, z))
		for x in [-1.0, 1.0]:
			_bar(iron, Vector3(0.025, 0.2, 0.11), Vector3(x * (WIDE / 2 + 0.02), -0.01, z))
		for i in 7:
			_stud(iron, Vector3(-0.96 + i * 0.32, 0.095, z), 0.03)
	for x in [-1.0, 1.0]:   # Ringe für die Ketten
		var t := TorusMesh.new()
		t.inner_radius = 0.055
		t.outer_radius = 0.09
		t.rings = 14
		t.ring_segments = 6
		iron.append_from(t, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.15, LEN - 0.28)))
	var m := iron.commit()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.2, 0.19, 0.19)
	metal.roughness = 0.62
	metal.metallic = 0.7
	m.surface_set_material(0, metal)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	deck.add_child(mi)
	for x in [-1.0, 1.0]:   # echte Kette: jedes zweite Glied quer
		var c := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var link := TorusMesh.new()
		link.inner_radius = 0.026
		link.outer_radius = 0.048
		link.rings = 10
		link.ring_segments = 5
		link.material = metal
		mm.mesh = link
		mm.instance_count = 64
		c.multimesh = mm
		c.custom_aabb = AABB(Vector3(-2, -1, -1), Vector3(4, 5, 6))
		add_child(c)
		chains.append(c)
	_pose()


const GAP := 0.082   # Abstand der Kettenglieder
static var _timbers := []


## Vier Holzarten aus der Bohlentextur: heller, dunkler, verwittert, Balken.
static func _timber(i: int) -> StandardMaterial3D:
	if _timbers.is_empty():
		for c in [Color(0.5, 0.52, 0.5), Color(0.4, 0.42, 0.41), Color(0.52, 0.58, 0.6), Color(0.32, 0.33, 0.32)]:
			var m := StandardMaterial3D.new()
			m.albedo_texture = preload("res://assets/textures/wood_planks.jpg")
			m.albedo_color = c
			m.roughness = 0.92
			_timbers.append(m)
	return _timbers[i]


## Bohle entlang x mit gefasten Kanten; Maserung läuft längs, jede schneidet sich ein anderes Stück aus der Textur.
static func _plank(size: Vector3, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size / 2.0
	var f := 0.018
	var ring := [Vector2(-h.y + f, -h.z), Vector2(h.y - f, -h.z), Vector2(h.y, -h.z + f), Vector2(h.y, h.z - f), Vector2(h.y - f, h.z), Vector2(-h.y + f, h.z), Vector2(-h.y, h.z - f), Vector2(-h.y, -h.z + f)]
	var off := Vector2(rng.randf(), rng.randf())
	var put := func(p: Vector3, uv: Vector2) -> void:
		st.set_uv(uv + off)
		st.add_vertex(p)
	var run := 0.0
	for i in 8:
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % 8]
		var l := a.distance_to(b)
		var A := [Vector3(-h.x, a.x, a.y), Vector3(h.x, a.x, a.y), Vector3(h.x, b.x, b.y), Vector3(-h.x, b.x, b.y)]
		var U := [Vector2(run, 0), Vector2(run, size.x), Vector2(run + l, size.x), Vector2(run + l, 0)]
		for q in [0, 1, 2, 0, 2, 3]:
			put.call(A[q], U[q] * 0.45)
		run += l
		for s in [-1.0, 1.0]:   # Stirnseiten
			var t := [Vector3(s * h.x, 0, 0), Vector3(s * h.x, a.x, a.y), Vector3(s * h.x, b.x, b.y)]
			for q in [0, 2, 1] if s < 0 else [0, 1, 2]:
				put.call(t[q], Vector2(t[q].z, t[q].y) * 0.45)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _stud(st: SurfaceTool, at: Vector3, r: float) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 1.1
	s.radial_segments = 7
	s.rings = 3
	st.append_from(s, 0, Transform3D(Basis(), at))


## Begehbar machen (nur beim gebauten Stück, nicht in der Vorschau).
func solid() -> void:
	body = AnimatableBody3D.new()
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDE, 0.22, LEN)
	cs.shape = box
	cs.position = Vector3(0, -0.06, LEN / 2)
	body.add_child(cs)
	var lip := CollisionShape3D.new()   # Auffahrt: an der Spitze bleibt sonst jeder an der Kante hängen
	var wedge := ConvexPolygonShape3D.new()
	var w := WIDE / 2.0
	wedge.points = PackedVector3Array([Vector3(-w, 0.05, LEN), Vector3(w, 0.05, LEN), Vector3(-w, -0.45, LEN), Vector3(w, -0.45, LEN), Vector3(-w, -0.45, LEN + 0.8), Vector3(w, -0.45, LEN + 0.8)])
	lip.shape = wedge
	body.add_child(lip)
	deck.add_child(body)


func _ready() -> void:
	_up = get_parent().get_meta("up", false) if body else false
	k = 1.0 if _up else 0.0
	_pose()


func _physics_process(delta: float) -> void:
	if body == null:
		return
	var up: bool = get_parent().get_meta("up", false)
	if up != _up and is_inside_tree():
		_noise(up)
	if up != _up:   # umgestellt (hier oder bei einem Mitspieler): Wege neu suchen
		_up = up
		var w := get_parent().get_parent()
		w.nav_cache.clear()
		w.enemy_nav.clear()
		w.nav_rev += 1
	var land := get_parent().get_parent()
	if land and land.get("nav_rev") != null and land.nav_rev != _rev:   # gebaut oder gegraben: liegt sie noch richtig auf?
		_rev = land.nav_rev
		var r := _lie(land)
		if absf(r - _rest) > 0.002:
			_rest = r
			_pose()
	var want := 1.0 if up else 0.0
	if k != want:
		k = move_toward(k, want, delta * (0.3 if up else 0.42))   # schwer: gut drei Sekunden hinauf
		_pose()
		if k == want:
			Sfx.play("draw_thud", global_position, -2.0 if not up else -8.0)


## Auf ansteigendem Boden liegt das Blatt obenauf, statt in der Erde zu verschwinden; über dem Graben waagerecht.
func _lie(land: Node) -> float:
	var hinge := to_global(HINGE)
	var best := 0.0
	var tip := to_global(HINGE + Vector3(0, 0, LEN + 0.1))
	var most := atan((land.ground_y(tip.x, tip.z) - hinge.y + 0.2) / LEN)   # an der Spitze höchstens eine kleine Stufe: man muss hinaufkommen
	for x in [-1.0, 0.0, 1.0]:
		for i in range(2, 9):
			var z := LEN * i / 8.0
			var p := to_global(HINGE + Vector3(x, 0, z))
			best = maxf(best, atan((land.ground_y(p.x, p.z) - hinge.y) / z))
	return clampf(minf(best, most), 0.0, 0.4)


func _pose() -> void:
	deck.rotation.x = -lerpf(_rest, PI / 2, k)
	for i in 2:
		var a := Vector3(TOP.x * (-1 if i == 0 else 1), TOP.y, TOP.z)
		var b: Vector3 = deck.transform * Vector3(a.x, 0.14, LEN - 0.3)
		var d := b - a
		var mm: MultiMesh = chains[i].multimesh
		var turn := Basis(Quaternion(Vector3.UP, d.normalized()))
		mm.visible_instance_count = mini(mm.instance_count, int(d.length() / GAP) + 1)
		for j in mm.visible_instance_count:   # von oben aus der Winde: eingezogene Glieder verschwinden oben
			var lb := turn * Basis(Vector3.UP, PI / 2 * (j % 2)) * Basis(Vector3.RIGHT, PI / 2) * Basis.from_scale(Vector3(0.8, 1.0, 1.25))
			mm.set_instance_transform(j, Transform3D(lb, b - d.normalized() * GAP * j))


## Knarrendes Holz und rasselnde Kette, solange sie sich bewegt.
func _noise(_going_up: bool) -> void:
	Sfx.play("draw_creak", global_position + Vector3.UP, -1.0)
	Sfx.play("draw_chain", global_position + Vector3.UP * 2.5, -5.0)


## Steht jemand auf der Brücke (Spieler, Arbeiter)?
func busy() -> bool:
	for g in ["player", "workers", "remote_players"]:
		for p in get_tree().get_nodes_in_group(g):
			if p is Node3D and p.visible:
				var q := to_local(p.global_position)
				if absf(q.x) < 1.4 and q.z > 0.2 and q.z < LEN + 0.7 and absf(q.y) < 1.5:
					return true
	return false


static func _bar(st: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(Basis(), at))
