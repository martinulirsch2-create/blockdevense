extends MeshInstance3D
## Angelschnur von der Rutenspitze zum Schwimmer: hängt durch, solange nichts zieht (slack 1), und strafft sich beim Biss (0).

const PARTS := 16
var from: Node3D
var to: Node3D
var slack := 1.0
var _im := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.78, 0.72, 0.6, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m


func _process(_d: float) -> void:
	_im.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(from) or not is_instance_valid(to) or not from.is_visible_in_tree() or not to.visible:
		return
	var a := from.global_position
	var b := to.global_position + Vector3.UP * 0.07
	global_transform = Transform3D(Basis(), a)
	var sag := a.distance_to(b) * 0.06 * slack
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in PARTS + 1:
		var k := i / float(PARTS)
		var p := a.lerp(b, k) + Vector3.DOWN * sag * 4.0 * k * (1.0 - k)
		if p.y < b.y - 0.07:
			p.y = b.y - 0.07   # liegt auf dem Wasser auf
		var eye := cam.global_position - p
		var side := (b - a).cross(eye).normalized() * maxf(0.0012, eye.length() * 0.0011)
		_im.surface_add_vertex(p + side - a)
		_im.surface_add_vertex(p - side - a)
	_im.surface_end()
