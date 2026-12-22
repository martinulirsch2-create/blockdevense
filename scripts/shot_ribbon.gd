extends MeshInstance3D
## Durchgehendes Schweifband hinter einem Geschoss: folgt einem Knoten, dreht sich zur Kamera, verweht nach dem Einschlag.

const SHADER := preload("res://shaders/shot_ribbon.gdshader")
const MAX := 13
static var _mats := {}

var follow: Node3D
var life := 0.2     # so alt (s) wird das Band
var width := 0.05
var grow := 0.0     # wird nach hinten um diesen Faktor breiter (Rauch)
var col := Color.WHITE
var _pts := PackedVector3Array()
var _age := PackedFloat32Array()
var _since := 0.0


static func add(to: Node3D, c: Color, w: float, t: float, hot := true, g := 0.0) -> Node:
	var r := (load("res://scripts/shot_ribbon.gd") as GDScript).new() as MeshInstance3D
	if not _mats.has(hot):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("hot", 1.0 if hot else 0.0)
		_mats[hot] = m
	r.material_override = _mats[hot]
	r.follow = to
	r.col = c
	r.width = w
	r.life = t
	r.grow = g
	r.mesh = ImmediateMesh.new()
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.top_level = true
	to.get_tree().current_scene.add_child(r)   # nicht am Geschoss: das Band verweht erst nach dem Treffer
	return r


func _process(delta: float) -> void:
	_since += delta
	for i in _age.size():
		_age[i] += delta
	var on := is_instance_valid(follow) and follow.is_inside_tree() and follow.is_visible_in_tree()
	if on:
		var p := follow.global_position
		if _pts.is_empty() or _since >= life / (MAX - 2) and _pts[0].distance_to(p) > 0.02:
			_pts.insert(0, p)
			_age.insert(0, 0.0)
			_since = 0.0
		else:
			_pts[0] = p   # Spitze klebt am Geschoss
			_age[0] = 0.0
	while _age.size() > 0 and (_age[-1] > life or _age.size() > MAX):
		_age.remove_at(_age.size() - 1)
		_pts.remove_at(_pts.size() - 1)
	var im: ImmediateMesh = mesh
	im.clear_surfaces()
	if _pts.size() < 2:
		if not on:
			queue_free()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	im.surface_set_color(col)
	for i in _pts.size():
		var dir := _pts[maxi(i - 1, 0)] - _pts[mini(i + 1, _pts.size() - 1)]
		var side := dir.cross(eye - _pts[i]).normalized()
		var f := clampf(_age[i] / life, 0.0, 1.0)
		var w := side * width * (1.0 + grow * f)
		im.surface_set_uv(Vector2(f, 0))
		im.surface_add_vertex(_pts[i] - w)
		im.surface_set_uv(Vector2(f, 1))
		im.surface_add_vertex(_pts[i] + w)
	im.surface_end()
