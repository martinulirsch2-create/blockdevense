extends Node3D
## Burg-Modell (Meshy, nach der Burg des Spielers; tools/make_castle.py) statt der Block-Burg.
## Maße in Modell-Metern bei 26 m Breite (BASE): Tor vorn (+z) mit Steintreppe, Hof auf 2,2 m Höhe,
## Wehrgang 5,4 m, Haupthaus hinten links (x -12..-6, z -12..-2), Rampe vor dem Tor bis z = 12.
const MODEL := "res://assets/models/castle_model.glb"
const BASE := 26.0
const YARD_Y := 2.2
const WALL_Y := 5.4
const FRONT_Z := 6.5     # Außenkante der Torseite


## Fertige Burg: Ursprung = Mitte unten, Breite width.
static func make(width: float) -> Node3D:
	var root := Node3D.new()
	root.name = "CastleModel"
	var m: Node3D = load(MODEL).instantiate()
	var ab := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.transform * mi.mesh.get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	var k := BASE / maxf(ab.size.x, ab.size.z)
	m.scale = Vector3.ONE * k
	m.position = -Vector3(ab.get_center().x, ab.position.y, ab.get_center().z) * k
	root.add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.create_trimesh_collision()   # begehbar: Hof, Treppen, Mauerkrone
	var body := StaticBody3D.new()   # unsichtbare Lauframpe auf der Tortreppe: bei der großen Königsburg wären die Stufen zu hoch
	var cs := CollisionShape3D.new()
	var ramp := ConvexPolygonShape3D.new()
	ramp.points = PackedVector3Array([Vector3(-2.3, 0, 5.95), Vector3(2.3, 0, 5.95), Vector3(-2.3, 2.25, 2.7), Vector3(2.3, 2.25, 2.7),
		Vector3(-2.3, 0, 2.3), Vector3(2.3, 0, 2.3), Vector3(-2.3, 2.25, 2.3), Vector3(2.3, 2.25, 2.3)])
	cs.shape = ramp
	body.add_child(cs)
	root.add_child(body)
	root.scale = Vector3.ONE * (width / BASE)
	return root
