extends StaticBody3D
## Wildes Gemüse am Seeufer: Weizen, Kartoffeln oder Karotten.
## Mit E ernten (oder ein Bauer erntet es); wildes Gemüse gibt es nur einmal (WILD_REGROWS).

const WILD_REGROWS := false   # wildes Gemüse wächst nicht nach, nur einmal erntbar
const REGROW := 600.0   # Sekunden, bis wildes Gemüse nach der Ernte wieder reif ist
const GROW := 180.0     # Sekunden, bis eine frisch gepflanzte Pflanze reif ist

var item := "carrot"
var ripe := true
var planted := false    # vom Spieler gesät: startet als Keimling
var farm_perk := false  # Pflanzer hat "Ackerbau" erforscht: wächst 15 % schneller (wilde Pflanzen: Forschung des Teams)
var plant: Node3D
var grow_left := 0.0   # Sekunden bis reif (Regen lässt es schneller wachsen)
var sprout: Node3D
var wet := 0.0   # Sekunden, die das Gießen noch wirkt (Wassereimer): wächst dann schneller
const WET_TIME := 300.0
const WET_BOOST := 1.6
const DITCH := 2         # so weit reicht das Wasser aus einem Graben, Bach oder See in den Acker
var ditch := false
var _ditch_t := randf() * 4.0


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


## Modelle (aus Gemüse.glb, tools/dec12_models.py): Ursprung am Boden, über dem Boden 1 hoch.
const VEG_MODELS := {"wheat": ["res://assets/models/veg_wheat.glb", 0.85], "carrot": ["res://assets/models/veg_carrot.glb", 0.42],
	"potato": ["res://assets/models/veg_potato.glb", 0.55]}


static func _shared(kind: String) -> MeshInstance3D:
	if VEG_MODELS.has(kind) and ResourceLoader.exists(VEG_MODELS[kind][0]):
		if not _meshes.has(kind):
			var inst: Node = load(VEG_MODELS[kind][0]).instantiate()
			var src: MeshInstance3D = inst.find_children("*", "MeshInstance3D", true, false)[0]
			_meshes[kind] = src.mesh
			inst.free()
		var m := MeshInstance3D.new()
		m.mesh = _meshes[kind]
		m.scale = Vector3.ONE * VEG_MODELS[kind][1]
		m.visibility_range_end = 80.0
		m.visibility_range_end_margin = 4.0
		return m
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
	if ripe:
		return "[E] Harvest %s" % Game.item_name(item)
	if ditch:
		return "%s is growing (watered by the ditch) ..." % Game.item_name(item)
	if wet > 0.0:
		return "%s is growing (watered) ..." % Game.item_name(item)
	return "%s is growing ...  (water with a bucket: faster)" % Game.item_name(item)


## Steht Wasser im Boden daneben? (Graben, Bach, See; höchstens 1,5 m tiefer als das Beet)
func _by_water() -> bool:
	var w := Net.world()
	if w == null or not w.has_method("water_level"):
		return false
	for dx in range(-DITCH, DITCH + 1):
		for dz in range(-DITCH, DITCH + 1):
			if w.water_level(global_position.x + dx, global_position.z + dz) > global_position.y - 1.5:
				return true
	return false


func interact(_player: Node) -> void:
	if not ripe:
		return
	Net.send("harvest", [global_position])
	harvest(false, Game.harvest_amount(randi_range(1, 2)) * (2 if randf() < Game.ts("farm_double") else 1))   # Talentbaum: doppelte Ernte
	Game.add_xp("farming", 2.0 * Game.HARVEST_XP)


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
	if not WILD_REGROWS:   # wildes Gemüse ist weg; der Platz wird gespeichert, damit es nach dem Laden nicht wiederkommt
		Net.world().wild_picked.append(global_position)
		queue_free()
		return n
	ripe = false
	plant.scale = Vector3.ONE * 0.3   # wilde Pflanze bleibt stehen (klein) und wächst sichtbar nach
	grow_left = REGROW
	return n


func _process(delta: float) -> void:
	if ripe:
		return
	var boost := 1.0
	_ditch_t -= delta
	if _ditch_t <= 0.0:
		_ditch_t = 4.0
		ditch = planted and _by_water()
	if ditch:
		wet = maxf(wet, 8.0)
	if wet > 0.0:
		wet -= delta
		boost = WET_BOOST
	grow_left -= delta * boost * Game.PLANT_SPEED * Game.rule("grow") * Game.growth_mult * (1.0 - Net.world().season_amount(global_position.x, global_position.z, 1)) * (1.15 if (farm_perk if planted else Game.team_has("farming")) else 1.0) * (1.0 + (Game.ts("grow_speed") if planted else 0.0))
	if not planted:
		plant.scale = Vector3.ONE * lerpf(1.0, 0.3, clampf(grow_left / REGROW, 0.0, 1.0))
	if grow_left <= 0.0:
		_regrow()


## Gießen: wirkt eine Weile, die Erde darunter wird dunkler.
func water() -> void:
	wet = WET_TIME
	var d := get_node_or_null("Wet")
	if d == null:
		d = MeshInstance3D.new()
		d.name = "Wet"
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.9, 0.9)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.08, 0.05, 0.45)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.material = m
		d.mesh = pm
		d.position.y = 0.03
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(d)
	d.visible = true
	get_tree().create_timer(WET_TIME).timeout.connect(func(): if is_instance_valid(d) and wet <= 0.0: d.visible = false)


func _regrow() -> void:
	ripe = true
	plant.scale = Vector3.ONE
	plant.visible = true
	sprout.visible = false
