extends Node3D
## Nachbarschaft der Häuser: Brunnen, Markt und Backofen nebenan machen die Bewohner zufriedener, Rauch, Lärm und Gestank unzufriedener.
## Jede Art zählt nur einmal. Beim Bauen zeigen Bögen, was auf wen wirkt (grün = gut, rot = schlecht).

const REACH := 13.0      # Abstand der Mitten
const NEAR := {"well": 2, "market_post": 2, "oven": 1, "food_storage": 1, "beehives": 1, "path": 1,
	"charcoal_kiln": -4, "foundry": -3, "smokehouse": -2, "forge": -2, "sawmill": -2, "stonemason": -2}
const PATH_REACH := 5.0  # gepflasterter Weg vor der Tür
const GOOD := Color(0.2, 0.85, 0.15)
const BAD := Color(0.95, 0.12, 0.06)

var w: Node
var _at := Vector3.INF
var _id := ""
var _dots: MultiMeshInstance3D
var _hint := ""


func _ready() -> void:
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = MultiMesh.new()
	_dots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_dots.multimesh.use_colors = true
	var s := SphereMesh.new()
	s.radius = 0.08
	s.height = 0.16
	s.radial_segments = 8
	s.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.no_depth_test = true
	s.material = m
	_dots.multimesh.mesh = s
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dots)


static func _reaches(kind: String, a: Vector3, b: Vector3) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() <= (PATH_REACH if kind == "path" else REACH)


## Was wirkt auf ein Haus an dieser Stelle? Art -> nächstes Bauwerk dieser Art.
func around(at: Vector3) -> Dictionary:
	var out := {}
	for s in get_tree().get_nodes_in_group("structures"):
		if NEAR.has(s.id) and s.hp > 0 and not s.has_meta("rival") and _reaches(s.id, at, s.global_position) \
				and (not out.has(s.id) or at.distance_squared_to(s.global_position) < at.distance_squared_to(out[s.id].global_position)):
			out[s.id] = s
	return out


## Zufriedenheitspunkte der Lage (worker.gd mood_extras).
func score(at: Vector3) -> int:
	var sum := 0
	for k in around(at):
		sum += NEAR[k]
	return clampi(sum, -8, 8)


## Lage in Worten, für den Bauhinweis und das Hausfenster.
func words(at: Vector3) -> String:
	var near := around(at)
	var sum := score(at)
	var out := tr("Fine location" if sum >= 4 else ("Good location" if sum > 0 else ("Quiet location" if sum == 0 and near.is_empty() else ("Mixed location" if sum == 0 else "Bad location"))))
	for good in [true, false]:
		var names := near.keys().filter(func(k): return (NEAR[k] > 0) == good).map(func(k): return tr(Game.BLUEPRINTS[k].name).get_slice(" (", 0))
		if not names.is_empty():
			out += " · " + tr("Pleasant: %s" if good else "Disturbing: %s") % ", ".join(names)
	return out


## Vorschau beim Platzieren: at = Mitte des Bauwerks oder INF. Gibt den Hinweis zurück.
func preview(id: String, at: Vector3) -> String:
	if at == _at and id == _id:
		return _hint
	_at = at
	_id = id
	_hint = ""
	var links := []
	if at != Vector3.INF and Game.HOUSE_BEDS.has(id):
		var near := around(at)
		for k in near:
			links.append([near[k].global_position, NEAR[k] > 0])
		_hint = words(at)
	elif at != Vector3.INF and NEAR.has(id) and id != "path":
		for s in get_tree().get_nodes_in_group("huts"):
			if s.hp > 0 and not s.has_meta("rival") and _reaches(id, at, s.global_position):
				links.append([s.global_position, NEAR[id] > 0])
		if not links.is_empty():
			_hint = tr("The residents nearby will like this" if NEAR[id] > 0 else "This will disturb the residents nearby")
	_dots.multimesh.instance_count = 0
	_dots.multimesh.instance_count = links.size() * 24
	for i in links.size():
		var b: Vector3 = links[i][0]
		for j in 24:
			var u := (j + 0.5) / 24.0
			var p := at.lerp(b, u) + Vector3.UP * (0.9 + 1.5 * sin(u * PI))
			_dots.multimesh.set_instance_transform(i * 24 + j, Transform3D(Basis().scaled(Vector3.ONE * (0.7 + 0.6 * u)), p))
			_dots.multimesh.set_instance_color(i * 24 + j, GOOD if links[i][1] else BAD)
	return _hint
