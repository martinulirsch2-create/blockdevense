extends Node3D
## Burg-Modell des Spielers (Burg.glb, verkleinert zu castle_model.glb) statt der Block-Burg.
## Maße in Modell-Metern bei 26 m Breite (BASE): Tor vorn (+z) mit Holztreppe, Hof auf 2 m Höhe,
## Mauerkrone ~5,6 m, Haupthaus hinten links (x -12..-7, z -12..-3), Rampe vor dem Tor bis z = 12.
const MODEL := "res://assets/models/castle_model.glb"
const BASE := 26.0
const YARD_Y := 2.0
const WALL_Y := 5.6
const FRONT_Z := 5.5     # Außenkante der Torseite
## Löcher neben der Eingangstreppe im Modell: mit Stein füllen [Mitte, Größe] (Modell-Meter)
const PATCHES := [[Vector3(2.4, 1.0, 3.6), Vector3(1.8, 2.0, 2.8)], [Vector3(-2.4, 1.0, 3.6), Vector3(1.8, 2.0, 2.8)]]


## Fertige Burg: Ursprung = Mitte unten, Breite width. atlas/tiles/stone_tile: Stein-Muster des Spiels.
static func make(width: float, atlas: Texture2D, tiles: float, stone_tile: float) -> Node3D:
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
	var sh := preload("res://shaders/castle_model.gdshader")
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(si)
			var mat := ShaderMaterial.new()
			mat.shader = sh
			if src is BaseMaterial3D:
				mat.set_shader_parameter("albedo_tex", src.albedo_texture)
			mat.set_shader_parameter("atlas", atlas)
			mat.set_shader_parameter("tiles", tiles)
			mat.set_shader_parameter("stone_tile", stone_tile)
			mi.set_surface_override_material(si, mat)
		mi.create_trimesh_collision()   # begehbar: Hof, Treppen, Mauerkrone
	var pm := ShaderMaterial.new()   # Flicken: einfarbig hellgrau -> bekommt ganz das Stein-Muster
	pm.shader = sh
	var gi := Image.create(4, 4, false, Image.FORMAT_RGB8)
	gi.fill(Color(0.72, 0.71, 0.68))
	pm.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(gi))
	pm.set_shader_parameter("atlas", atlas)
	pm.set_shader_parameter("tiles", tiles)
	pm.set_shader_parameter("stone_tile", stone_tile)
	for p in PATCHES:
		var body := StaticBody3D.new()
		body.position = p[0]
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = p[1]
		cs.shape = bs
		body.add_child(cs)
		var vis := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		vis.mesh = bm
		vis.material_override = pm
		body.add_child(vis)
		root.add_child(body)
	root.scale = Vector3.ONE * (width / BASE)
	return root
