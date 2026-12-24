extends StaticBody3D
## Das zerrissene Buch neben dem Feuer (torn_book.gd). Jeder Spieler findet es selbst; lose Seiten liegen drumherum, eine flattert im Wind.

const Small := preload("res://scripts/small_look.gd")
const Deco := preload("res://scripts/biome_deco.gd")

var _t := 0.0
var _flap: Node3D


func _ready() -> void:
	name = "TornBook"
	var slab := MeshInstance3D.new()
	slab.mesh = Small.boulder(11, 0.5, 0.7)
	slab.material_override = Deco._mat(Color(0.33, 0.31, 0.28))
	slab.scale = Vector3(0.62, 0.2, 0.5)
	slab.position.y = 0.04
	add_child(slab)
	var bk := Small.book(0.62, 0.42)
	bk.position.y = 0.04 + slab.mesh.get_aabb().end.y * 0.2 - 0.005
	bk.rotation = Vector3(0.05, 0.35, -0.04)
	add_child(bk)
	var hull := MeshInstance3D.new()   # Lederdeckel darunter
	var hm := BoxMesh.new()
	hm.size = Vector3(0.66, 0.016, 0.46)
	hull.mesh = hm
	hull.material_override = Deco._mat(Color(0.2, 0.11, 0.06))
	hull.transform = bk.transform
	add_child(hull)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 5:   # herausgerissene Seiten auf dem Boden
		var a := r.randf() * TAU
		var pg := _page(i)
		pg.position = Vector3(cos(a), 0, sin(a)) * r.randf_range(0.5, 0.85) + Vector3.UP * (0.03 + i * 0.004)
		pg.rotation = Vector3(r.randf_range(-0.08, 0.08), r.randf() * TAU, r.randf_range(-0.08, 0.08))
		add_child(pg)
		_flap = pg
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 0.5, 0.65)
	cs.shape = box
	cs.position.y = 0.25
	add_child(cs)
	show_state()


## Einzelnes Blatt mit Eselsohr und ausgerissenem Rand.
func _page(i: int) -> MeshInstance3D:
	var r := RandomNumberGenerator.new()
	r.seed = 50 + i
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 8
	var rim := []
	for k in N + 1:
		rim.append(r.randf_range(-0.012, 0.012))
	var p := func(x: int, z: int) -> void:
		var u := x / float(N)
		var v := z / float(N)
		var tear: float = rim[z] if x == 0 else 0.0
		st.set_uv(Vector2(0.52 + u * 0.46, v))
		st.add_vertex(Vector3((u - 0.5) * 0.24 + tear, 0.02 * sin(u * 4.0 + i) * u + 0.05 * maxf(0.0, u + v - 1.6), (v - 0.5) * 0.32))
	st.set_smooth_group(0)
	for x in N:
		for z in N:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				p.call(x + q[0], z + q[1])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	Small.book(0.1, 0.1).free()   # legt die beschriebene Seite an
	m.albedo_texture = Small._page
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func show_state() -> void:
	visible = not Game.has_book
	collision_layer = 1 if visible else 0


func _process(delta: float) -> void:
	if visible == Game.has_book:
		show_state()
	if visible and _flap:
		_t += delta
		_flap.rotation.x = 0.1 + 0.13 * maxf(0.0, sin(_t * 1.7)) * (1.0 + 0.4 * sin(_t * 11.0))


func get_prompt() -> String:
	return "" if Game.has_book else "[E] Pick up the torn book"


func interact(p: Node) -> void:
	if Game.has_book:
		return
	Game.has_book = true
	show_state()
	Game.quest_changed.emit()
	p.hud.book.open()
