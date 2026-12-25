extends Node3D
## Alles, was mit Körpern im Wasser passiert: Strömung, Spritzer beim Eintauchen, Ringe beim Waten und Schwimmen.
## Rein örtlich: jeder Rechner zeigt es für die Figuren, die er sieht.

const Fx := preload("res://scripts/fx.gd")
const FAR := 40.0

var world: Node3D
var _t := 0.0
var _dive: MeshInstance3D
var _seen := {}   # Körper -> [Ort, im Wasser, Zeit bis zum nächsten Ring]
static var _quad: QuadMesh


## Strömung in m/s (dieselbe, mit der die Shader das Muster treiben lassen); Seen und Meer stehen still.
func flow(p: Vector3) -> Vector3:
	var c := Vector2i(floori(p.x), floori(p.z))
	var lw = world.live_water
	if lw and not is_nan(lw.level(c)):
		var i: int = lw._idx(c)
		var k: float = 0.5 / maxf(lw.d[i], 0.12)
		return Vector3(clampf((lw.fx[i] + lw.fx[i - 1]) * k, -3.5, 3.5), 0, clampf((lw.fz[i] + lw.fz[i - lw.S]) * k, -3.5, 3.5)) * 0.6
	var d: Vector2 = world.stream_dir.get(c, Vector2.ZERO)
	if d == Vector2.ZERO and world.river and world.river_out(p.x, p.z) < 0.0:
		d = world.River.flow(world, p.x, p.z)
	return Vector3(d.x, 0, d.y) * 1.1


## So stark nimmt die Strömung jemanden mit, der so tief im Wasser steht: am Knöchel nichts, ab Brusthöhe ganz.
func drag(p: Vector3) -> Vector3:
	var deep: float = world.water_level(p.x, p.z) - p.y
	return flow(p) * smoothstep(0.35, 1.2, deep) if deep > 0.35 else Vector3.ZERO


## Unter Wasser: Sicht verliert sich im Blaugrün, Lichtnetze wandern über den Grund.
func dive(cam: Camera3D, top: float) -> void:
	if _dive == null:
		if top == -INF:
			return
		_dive = MeshInstance3D.new()
		_dive.mesh = QuadMesh.new()
		_dive.mesh.size = Vector2(2, 2)
		_dive.extra_cull_margin = 16000.0
		_dive.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/underwater.gdshader")
		m.render_priority = 100
		_dive.material_override = m
		add_child(_dive)
	_dive.visible = top > -INF
	if _dive.visible:
		_dive.global_position = cam.global_position - cam.global_basis.z
		_dive.material_override.set_shader_parameter("top", top)
		_dive.material_override.set_shader_parameter("night", world.water_mat.get_shader_parameter("night"))


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var p := cam.global_position
		var wl: float = world.water_level(p.x, p.z)
		dive(cam, wl if p.y < wl else -INF)


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.1
	var cam := get_viewport().get_camera_3d()
	if cam == null or world.player == null:
		return
	var old := _seen
	_seen = {}
	for n in [world.player] + Net.remotes.values() + get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("horses") + get_tree().get_nodes_in_group("animals"):
		if not is_instance_valid(n) or not n.is_inside_tree() or n.global_position.distance_squared_to(cam.global_position) > FAR * FAR:
			continue
		var p: Vector3 = n.global_position
		var wl: float = world.water_level(p.x, p.z)
		var o: Array = old.get(n, [p, p.y < wl - 0.1, 0.0])
		var v: Vector3 = (p - o[0]) / 0.1
		var wet := p.y < wl - 0.1 and p.y > wl - 2.2   # ganz abgetaucht: oben bleibt es ruhig
		var big: bool = n.is_in_group("horses") or n.is_in_group("bosses")
		var next: float = o[2] - 0.1
		if wet and v.length() < 40.0:
			var top := Vector3(p.x, wl, p.z)
			if not o[1] and v.y < -3.0:
				splash(top, clampf(-v.y / 9.0, 0.4, 1.4) * (1.4 if big else 1.0))
				next = 0.3
			elif next <= 0.0 and Vector2(v.x, v.z).length() > 0.7:
				var run := clampf(Vector2(v.x, v.z).length() / 5.0, 0.2, 1.2)
				ring(top, (0.7 + run * 0.6) * (1.6 if big else 1.0), 0.5)
				if run > 0.5 and wl - p.y < 1.0:   # watet zügig: Wasser spritzt auf
					Fx.burst(world, top + Vector3(v.x, 0, v.z) * 0.06, _drops(), 7 if not big else 14, 1.6 + run, 0.045)
				if n != world.player:   # eigene Schritte klingen schon (player.gd)
					Sfx.play("step_water", top, -12.0 if big else -18.0, 0.08, 0.0)
				next = lerpf(0.5, 0.28, minf(run, 1.0))
		_seen[n] = [p, p.y < wl - 0.1, next]


## Tropfen leuchten nicht: nachts nur so hell wie das Wasser.
func _drops() -> Color:
	return Color(0.78, 0.89, 0.97).lerp(Color(0.16, 0.2, 0.32), float(world.water_mat.get_shader_parameter("night")))


## size 1 = ein Mensch springt hinein
func splash(at: Vector3, size: float) -> void:
	Fx.burst(world, at, _drops(), int(46 * size), 3.0 + 2.4 * size, 0.035)
	Fx.puff(world, at, _drops(), int(10 * size) + 2, 1.6 * size, 0.2 * size)
	for i in 3:
		get_tree().create_timer(i * 0.16, false).timeout.connect(ring.bind(at, (1.3 + i * 0.5) * size, 0.7))
	Sfx.play("splash", at, linear_to_db(clampf(size, 0.15, 1.2)) - 4.0, 0.1)


## Ein Ring, der auf der Wasserfläche ausläuft.
func ring(at: Vector3, size: float, strong := 0.75) -> void:
	if _quad == null:
		var g := Gradient.new()
		g.offsets = [0.0, 0.55, 0.8, 0.9, 0.99]
		g.colors = [Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)]
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 128
		tex.height = 128
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.albedo_color = Color(0.85, 0.93, 0.98)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.2
		m.render_priority = 1
		_quad = QuadMesh.new()
		_quad.orientation = PlaneMesh.FACE_Y
		_quad.size = Vector2(2, 2)
		_quad.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = _quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transparency = 1.0 - strong
	add_child(mi)
	mi.global_position = at + Vector3.UP * 0.03
	mi.scale = Vector3.ONE * 0.12
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * size, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mi, "transparency", 1.0, 1.2)
	tw.tween_callback(mi.queue_free)
