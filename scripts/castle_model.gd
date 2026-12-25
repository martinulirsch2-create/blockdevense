extends Node3D
## Burg-Modell (Meshy, nach der Burg des Spielers; tools/make_castle.py) statt der Block-Burg.
## Maße in Modell-Metern bei 26 m Breite (BASE): Tor vorn (+z) mit Steintreppe, Hof auf 2,2 m Höhe,
## Wehrgang 5,4 m, Haupthaus hinten links (x -12..-6, z -12..-2), Rampe vor dem Tor bis z = 12.
const MODEL := "res://assets/models/castle_model.glb"
const CITADEL := "res://assets/models/citadel_model.glb"   # tools/make_citadel.py, gleiche Maße, schon in Metern und mittig
const BASE := 26.0
const YARD_Y := 2.2
const WALL_Y := 5.4
const FRONT_Z := 6.5     # Außenkante der Torseite


static var _look := {}   # Material des Modells -> Mauerwerk (shaders/castle.gdshader)
static var _hull := {}   # Mesh -> Kollisionsform


static func _stone(from: BaseMaterial3D) -> ShaderMaterial:
	if not _look.has(from):
		var s := ShaderMaterial.new()
		s.shader = preload("res://shaders/castle.gdshader")
		s.set_shader_parameter("tex", from.albedo_texture)
		s.set_shader_parameter("nor", from.normal_texture)
		s.set_shader_parameter("stone", preload("res://assets/textures/wall_stone.png"))
		s.set_shader_parameter("stone_n", preload("res://assets/textures/wall_stone_n.png"))
		s.set_shader_parameter("rock_c", preload("res://assets/ground/rock_c.webp"))
		s.set_shader_parameter("rock_n", preload("res://assets/ground/rock_n.webp"))
		_look[from] = s
	return _look[from]


## Fertige Burg: Ursprung = Mitte unten, Breite width.
static func make(width: float, citadel := false) -> Node3D:
	var root := Node3D.new()
	root.name = "CastleModel"
	var m: Node3D = load(CITADEL if citadel else MODEL).instantiate()
	var ab := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.transform * mi.mesh.get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	if not citadel:   # Hörner und Eisendornen der Endburg stehen über: ihr Umriss taugt nicht als Maß
		var k := BASE / maxf(ab.size.x, ab.size.z)
		m.scale = Vector3.ONE * k
		m.position = -Vector3(ab.get_center().x, ab.position.y, ab.get_center().z) * k
	root.add_child(m)
	if citadel:   # über dem Tor der Kopf der alten Totems (tools/make_citadel_skull.py)
		var sk: Node3D = load("res://assets/models/citadel_skull.glb").instantiate()
		var tot: Node3D = load("res://assets/models/totem.glb").instantiate()
		(sk.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override = (tot.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_active_material(0)
		tot.free()
		sk.position = Vector3(0, 4.5, 6.5)
		sk.scale = Vector3.ONE * 8.0
		m.add_child(sk)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "Burg":
			mi.set_surface_override_material(0, _stone(mi.mesh.surface_get_material(0)))
		if _hull.has(mi.mesh):   # vier Burgen aus demselben Modell: die Form nur einmal rechnen (0,3 s je Burg)
			var b := StaticBody3D.new()
			var c := CollisionShape3D.new()
			c.shape = _hull[mi.mesh]
			b.add_child(c)
			mi.add_child(b)
		else:
			mi.create_trimesh_collision()   # begehbar: Hof, Treppen, Mauerkrone
			_hull[mi.mesh] = (mi.get_child(-1).get_child(0) as CollisionShape3D).shape
	var body := StaticBody3D.new()   # unsichtbare Lauframpe auf der Tortreppe: bei der großen Königsburg wären die Stufen zu hoch
	var cs := CollisionShape3D.new()
	var ramp := ConvexPolygonShape3D.new()
	ramp.points = PackedVector3Array([Vector3(-2.3, 0, 5.95), Vector3(2.3, 0, 5.95), Vector3(-2.3, 2.25, 2.7), Vector3(2.3, 2.25, 2.7),
		Vector3(-2.3, 0, 2.3), Vector3(2.3, 0, 2.3), Vector3(-2.3, 2.25, 2.3), Vector3(2.3, 2.25, 2.3)])
	cs.shape = ramp
	body.add_child(cs)
	if citadel:   # die Kante zum Hof der Endburg ist zu hoch zum Hinauflaufen
		var c2 := CollisionShape3D.new()
		var keil := ConvexPolygonShape3D.new()
		keil.points = PackedVector3Array([Vector3(-4, 2.2, 2.3), Vector3(4, 2.2, 2.3), Vector3(-4, 2.57, 0.9), Vector3(4, 2.57, 0.9), Vector3(-4, 2.2, 0.5), Vector3(4, 2.2, 0.5), Vector3(-4, 2.57, 0.5), Vector3(4, 2.57, 0.5)])
		c2.shape = keil
		body.add_child(c2)
	root.add_child(body)
	root.scale = Vector3.ONE * (width / BASE)
	return root
