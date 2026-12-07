extends StaticBody3D
## Wildes Gemüse am Seeufer: Weizen, Kartoffeln oder Karotten.
## Mit E ernten (oder ein Bauer erntet es), danach wächst es nach.

const REGROW := 240.0   # Sekunden bis zur nächsten Ernte
const GROW := 180.0     # Sekunden, bis eine frisch gepflanzte Pflanze reif ist

var item := "carrot"
var ripe := true
var planted := false    # vom Spieler gesät: startet als Keimling
var plant: Node3D
var grow_left := 0.0   # Sekunden bis reif (Regen lässt es schneller wachsen)
var sprout: Node3D


func _ready() -> void:
	add_to_group("crops")
	plant = Node3D.new()
	plant.add_child(_shared(item))
	add_child(plant)
	sprout = Node3D.new()
	sprout.add_child(_shared("sprout"))
	sprout.visible = false
	add_child(sprout)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 0.6, 0.6)
	cs.shape = box
	cs.position.y = 0.3
	add_child(cs)
	collision_layer = 2   # nicht im Weg, aber anvisierbar
	collision_mask = 0
	if planted:
		ripe = false
		plant.visible = false
		sprout.visible = true
		grow_left = GROW


## Leistung: jede Pflanzensorte ist EIN Mesh (Farben als Vertexfarben), das alle Pflanzen teilen.
static var _meshes := {}
static var _mat: StandardMaterial3D


static func _shared(kind: String) -> MeshInstance3D:
	if not _meshes.has(kind):
		var parts := []   # [Größe, Farbe, Transform]
		match kind:
			"sprout":
				parts.append([Vector3(0.05, 0.12, 0.05), Color(0.35, 0.6, 0.25), Transform3D(Basis(), Vector3(0, 0.06, 0))])
			"wheat":
				for i in 7:
					var a := i * 2.4
					var r := 0.12 + (i % 3) * 0.08
					var p := Vector3(cos(a) * r, 0, sin(a) * r)
					parts.append([Vector3(0.03, 0.7, 0.03), Color(0.75, 0.68, 0.3), Transform3D(Basis(), p + Vector3(0, 0.35, 0))])
					parts.append([Vector3(0.07, 0.16, 0.07), Color(0.9, 0.78, 0.35), Transform3D(Basis(), p + Vector3(0, 0.76, 0))])
			"potato":
				for i in 5:
					var a := i * 1.3
					parts.append([Vector3(0.22, 0.18, 0.22), Color(0.22, 0.45, 0.16), Transform3D(Basis(), Vector3(cos(a) * 0.15, 0.12 + (i % 2) * 0.1, sin(a) * 0.15))])
				parts.append([Vector3(0.12, 0.08, 0.1), Color(0.6, 0.45, 0.25), Transform3D(Basis(), Vector3(0.2, 0.03, 0.1))])
			_:
				parts.append([Vector3(0.09, 0.12, 0.09), Color(0.95, 0.5, 0.1), Transform3D(Basis(), Vector3(0, 0.05, 0))])
				for i in 4:
					parts.append([Vector3(0.04, 0.35, 0.04), Color(0.25, 0.6, 0.2), Transform3D(Basis.from_euler(Vector3(0.35, i * PI / 2, 0)), Vector3(0, 0.27, 0))])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pt in parts:
			var bm := BoxMesh.new()
			bm.size = pt[0]
			var arr := bm.get_mesh_arrays()
			var xf: Transform3D = pt[2]
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for i in ix:
				st.set_color(pt[1])
				st.set_normal((xf.basis * ns[i]).normalized())
				st.add_vertex(xf * vs[i])
		_meshes[kind] = st.commit()
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[kind]
	mi.material_override = _mat
	mi.visibility_range_end = 80.0
	mi.visibility_range_end_margin = 4.0
	return mi


func get_prompt() -> String:
	return "[E] %s ernten" % Game.item_name(item) if ripe else "%s wächst nach ..." % Game.item_name(item)


func interact(_player: Node) -> void:
	if not ripe:
		return
	Net.send("harvest", [global_position])
	harvest(false, randi_range(1, 2) + (1 if randf() < Game.skill_frac("farming") * 0.7 else 0))
	Game.add_xp("farming", 2.0)


## Gibt Ertrag; amount > 0 überschreibt die Menge (Bauern mit hohem Anbau-Wert).
## into: Arbeiter tragen die Ernte selbst zum Lager (sonst direkt in den Vorrat).
func harvest(quiet: bool, amount := 0, into = null) -> int:
	if not ripe:
		return 0
	var n := amount if amount > 0 else randi_range(1, 2)
	var seed := "seed_" + item
	if into is Dictionary:
		into[item] = into.get(item, 0) + n
		into[seed] = into.get(seed, 0) + 1
	else:
		Net.world().drop_items(global_position + Vector3.UP * 0.4, {item: n, seed: 1})   # jede Ernte gibt auch Saatgut
	if planted:   # Acker-Pflanze: geerntet ist geerntet, der Acker wird wieder frei
		queue_free()
		return n
	ripe = false
	plant.visible = false
	sprout.visible = true
	grow_left = REGROW
	return n


func _process(delta: float) -> void:
	if ripe:
		return
	grow_left -= delta * Game.PLANT_SPEED * Game.rule("grow") * Game.growth_mult * (1.4 if Game.has_research("farming") else 1.0)
	if grow_left <= 0.0:
		_regrow()


func _regrow() -> void:
	ripe = true
	plant.visible = true
	sprout.visible = false
