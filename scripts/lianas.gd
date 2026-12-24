extends Node3D
## Schmuck, der erst in der Nähe entsteht: Tropfsteine und Wurzeln in den kleinen Höhlen und Lianen an den alten Eichen und Buchen tief im Wald (nur Schmuck). Sie hängen am Baum selbst: fällt er, fallen sie mit.
## Welcher Baum welche trägt, folgt aus dem Platz, also ist es bei allen Mitspielern gleich. Gebaut wird nur in der Nähe.
const Deco := preload("res://scripts/cave_deco.gd")
const NEAR := 46.0
var world: Node3D
var _at := Vector3.INF
var _t := 0.0
var _who := Vector3.ZERO


func _process(delta: float) -> void:
	_t -= delta
	if world.player and not Deco._mat.is_empty():   # Lianen und Farne geben nach, wo man hindurchgeht (mit etwas Schwung zurück)
		var to: Vector3 = world.player.global_position + Vector3.UP * 1.1
		_who = to if _who.distance_to(to) > 6.0 else _who.lerp(to, minf(1.0, delta * 7.0))
		Deco._mat.liane.set_shader_parameter("who", _who)
	var cam := get_viewport().get_camera_3d()
	if _t > 0.0 or cam == null or world.veg_noise == null or cam.global_position.y < -30.0 or cam.global_position.distance_to(_at) < 9.0:
		return
	_t = 0.8
	_at = cam.global_position
	for m in world.mines:
		if not m.has("dressed") and Vector2(_at.x, _at.z).distance_to(m.center) < 42.0:
			m.dressed = true
			Deco.dress_mine(world, m)
	Deco._materials()
	for t: Node3D in get_tree().get_nodes_in_group("harvest_wood"):
		if t.has_meta("liane") or t.global_position.distance_squared_to(_at) > NEAR * NEAR:
			continue
		t.set_meta("liane", true)
		var c := Vector2i(floori(t.global_position.x), floori(t.global_position.z))
		var hv := absi(hash(c * 7919))
		if not hv % 4 in [0, 3] or (hv / 32) % 5 > 1 or t.age >= 0.0 or world.veg_noise.get_noise_2d(c.x, c.y) < world.FOREST + 0.06 \
				or world.season_amount(c.x, c.y, world.BIOME_SNOW) > 0.1:
			continue
		t.add_child(_hang(hv))


func _hang(hv: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hv
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Deco.mesh("liane")
	mm.instance_count = 5 + hv % 4
	for n in mm.instance_count:
		var a := TAU * n / mm.instance_count + rng.randf_range(-0.5, 0.5)
		var r := rng.randf_range(1.3, 2.7)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(0.8, rng.randf_range(0.7, 1.15), 0.8))
		mm.set_instance_transform(n, Transform3D(b, Vector3(cos(a) * r, rng.randf_range(2.9, 3.5), sin(a) * r)))
		mm.set_instance_color(n, Color(0.85, 0.95, 0.8))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Deco._mat.liane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = NEAR
	mi.visibility_range_end_margin = 4.0
	return mi
