extends RefCounted
## Essen und Tränke in der Hand: Modell je Gegenstand, so verschoben, dass der Griff im Ursprung liegt.

const DIR := "res://assets/models/"
## id -> [Modell, längste Seite in Metern, Griffhöhe 0..1 (0 unten, 1 oben), Drehung, Färbung]
const LOOKS := {
	"heal_potion": ["potion", 0.098, 0.4, Vector3.ZERO, Color.WHITE],
	"mana_potion": ["potion_blue", 0.098, 0.4, Vector3.ZERO, Color.WHITE],
	"bread": ["bread", 0.17, 0.0, Vector3(0, 0.1, 0), Color.WHITE],
	"cooked_meat": ["meat_leg", 0.26, 0.2, Vector3(PI / 2, 0, 0), Color.WHITE],
	"meat": ["meat_leg", 0.26, 0.2, Vector3(PI / 2, 0, 0), Color(1.0, 0.62, 0.6)],
	"mushroom_soup": ["soup_bowl", 0.15, 0.0, Vector3.ZERO, Color.WHITE],
	"carrot": ["veg_carrot", 0.22, 0.1, Vector3.ZERO, Color.WHITE],
	"potato": ["veg_potato", 0.095, 0.0, Vector3.ZERO, Color.WHITE],
	"baked_potato": ["veg_potato", 0.095, 0.0, Vector3.ZERO, Color(0.8, 0.58, 0.36)],
	"fish": ["fish", 0.24, 0.0, Vector3(0, PI / 2, 0), Color.WHITE],
	"cooked_fish": ["fish", 0.24, 0.0, Vector3(0, PI / 2, 0), Color(0.82, 0.52, 0.28)],
	"smoked_meat": ["meat_leg", 0.26, 0.2, Vector3(PI / 2, 0, 0), Color(0.5, 0.26, 0.17)],
	"smoked_fish": ["fish", 0.24, 0.0, Vector3(0, PI / 2, 0), Color(0.55, 0.34, 0.16)],
	"honey": ["potion", 0.098, 0.4, Vector3.ZERO, Color(1.0, 0.72, 0.2)],
	"mushroom": ["glow_shroom", 0.12, 0.0, Vector3.ZERO, Color.WHITE],
}
## In der Faust gehalten: [Radius des Griffs, Mitte x, z]; alles andere liegt auf der flachen Hand.
const FIST := {"smoked_meat": [0.029, 0.0, 0.0055], "honey": [0.0378, -0.002, -0.002], "heal_potion": [0.0378, -0.002, -0.002], "mana_potion": [0.0378, -0.002, -0.002], "meat": [0.029, 0.0, 0.0055], "cooked_meat": [0.029, 0.0, 0.0055], "carrot": [0.0195, -0.006, 0.005]}
const LIFT := {"egg": 0.036, "fried_egg": 0.0125, "bread": 0.013, "mushroom_soup": 0.0035, "fish": 0.0045, "cooked_fish": 0.0045, "smoked_fish": 0.0045}
const DRINKS := ["heal_potion", "mana_potion", "mushroom_soup"]


static func make(id: String) -> Node3D:
	var root := Node3D.new()
	if not LOOKS.has(id):   # Eier: glatte Form ohne eigenes Modell
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.028
		sm.height = 0.072
		mi.mesh = sm
		mi.material_override = _mat(Color(0.93, 0.87, 0.77))
		root.add_child(mi)
		mi.position.y = LIFT[id]   # liegt auf der Hand
		if id == "fried_egg":
			mi.scale = Vector3(2.0, 0.16, 1.8)
			var yolk := MeshInstance3D.new()
			yolk.mesh = sm
			yolk.scale = Vector3(0.85, 0.3, 0.85)
			yolk.position.y = 0.012
			yolk.material_override = _mat(Color(0.98, 0.68, 0.12))
			root.add_child(yolk)
		return root
	var l: Array = LOOKS[id]
	if not ResourceLoader.exists(DIR + l[0] + ".glb"):
		return root
	var m: Node3D = load(DIR + l[0] + ".glb").instantiate()
	m.rotation = l[3]
	root.add_child(m)
	var box := AABB()
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != root:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var b: AABB = t * mi.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
		if l[4] != Color.WHITE:
			var mat: BaseMaterial3D = mi.get_active_material(0).duplicate()
			mat.albedo_color = l[4]
			mi.material_override = mat
	var k: float = l[1] / box.get_longest_axis_size()
	m.scale *= k
	m.position = m.position * k - Vector3(box.get_center().x, box.position.y + box.size.y * l[2], box.get_center().z) * k
	m.position.y += LIFT.get(id, 0.0)   # nicht in den Handballen
	if FIST.has(id):
		m.position -= Vector3(FIST[id][1], 0, FIST[id][2])
	return root


static func hold(id: String) -> Array:
	return ["wrap", FIST[id][0], 0.9] if FIST.has(id) else ["tray", 0.0, 0.2]


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.45
	return m
