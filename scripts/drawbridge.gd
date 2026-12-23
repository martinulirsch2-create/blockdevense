extends Node3D
## Klappbrücke am Torrahmen (Kind "Draw"): liegt über dem Graben oder steht hochgezogen im Tor. Merkmal "up" am Bauwerk.
const LEN := 4.1       # von der Angel bis zur Spitze: überspannt bis zu drei Felder Graben
const WIDE := 2.26
const HINGE := Vector3(0, -0.06, 0.52)
const TOP := Vector3(1.0, 2.95, 0.45)   # hier laufen die Ketten in die Winden

var deck: Node3D
var body: AnimatableBody3D
var chains := []
var k := 0.0           # 0 liegt, 1 steht
var _up := false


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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 13
	for i in n:   # Bohlen quer, jede ein wenig anders
		var z := (i + 0.5) * LEN / n
		_bar(st, Vector3(WIDE - 0.03 * (i % 3), 0.1, LEN / n - 0.02), Vector3(0.01 * (i % 2), 0.0, z))
	for x in [-0.85, 0.0, 0.85]:
		_bar(st, Vector3(0.16, 0.14, LEN), Vector3(x, -0.12, LEN / 2))
	for z in [0.35, LEN - 0.3]:
		_bar(iron, Vector3(WIDE + 0.03, 0.03, 0.12), Vector3(0, 0.06, z))
	for x in [-1.0, 1.0]:
		_bar(iron, Vector3(0.12, 0.12, 0.12), Vector3(x, 0.1, LEN - 0.3))
	var m := ArrayMesh.new()
	st.generate_normals()
	st.generate_tangents()
	iron.generate_normals()
	st.commit(m)
	iron.commit(m)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.29, 0.18)
	wood.roughness = 0.9
	m.surface_set_material(0, wood)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.17, 0.17, 0.19)
	metal.roughness = 0.6
	metal.metallic = 0.6
	m.surface_set_material(1, metal)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	deck.add_child(mi)
	for x in [-1.0, 1.0]:
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.028
		cm.bottom_radius = 0.028
		cm.height = 1.0
		cm.radial_segments = 6
		cm.rings = 1
		cm.material = metal
		c.mesh = cm
		add_child(c)
		chains.append(c)
	_pose()


static func _bar(st: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(Basis(), at))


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
	deck.add_child(body)


func _ready() -> void:
	_up = get_parent().get_meta("up", false) if body else false
	k = 1.0 if _up else 0.0
	_pose()


func _physics_process(delta: float) -> void:
	if body == null:
		return
	var up: bool = get_parent().get_meta("up", false)
	if up != _up:   # umgestellt (hier oder bei einem Mitspieler): Wege neu suchen
		_up = up
		var w := get_parent().get_parent()
		w.nav_cache.clear()
		w.enemy_nav.clear()
		w.nav_rev += 1
	var want := 1.0 if up else 0.0
	if k != want:
		k = move_toward(k, want, delta * (0.45 if up else 0.7))
		_pose()
		if k == want:
			Sfx.play("hit_wood", global_position, -2.0)


func _pose() -> void:
	deck.rotation.x = -k * PI / 2
	for i in 2:
		var a := Vector3(TOP.x * (-1 if i == 0 else 1), TOP.y, TOP.z)
		var b: Vector3 = deck.transform * Vector3(a.x, 0.14, LEN - 0.3)
		var d := b - a
		chains[i].transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(1, d.length(), 1)), (a + b) / 2)


## Steht jemand auf der Brücke (Spieler, Arbeiter)?
func busy() -> bool:
	for g in ["player", "workers", "remote_players"]:
		for p in get_tree().get_nodes_in_group(g):
			if p is Node3D and p.visible:
				var q := to_local(p.global_position)
				if absf(q.x) < 1.4 and q.z > 0.2 and q.z < LEN + 0.7 and absf(q.y) < 1.5:
					return true
	return false
