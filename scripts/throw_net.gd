extends Node3D
## Wurfnetz: fliegt zusammengerollt los, geht im Flug auf und legt sich über ein Schaf oder Huhn (animal.gd snare).
## Trifft es nichts, bleibt es zum Aufheben liegen. Tiere rechnet jeder Spieler für sich, darum braucht es kein Netzereignis.

const Traps := preload("res://scripts/traps.gd")
const REACH := 1.45      # so nah am Tier muss das offene Netz vorbeikommen
const OPEN := 0.28       # Sekunden, bis es ganz offen ist

var vel := Vector3.ZERO
var wear := 0.0
var torn := false         # letzter Wurf: nichts mehr aufzuheben
var world: Node
var _t := 0.0
var _sheet: MeshInstance3D


## Rundes Netz mit Bleikugeln am Rand, Halbmesser 1. bell: hängt wie eine Glocke (über dem Tier), sonst flach und wellig.
static func sheet(bell := 0.0) -> MeshInstance3D:
	const RINGS := 7
	const SIDES := 26
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(r: int, s: int) -> Vector3:
		var k := r / float(RINGS)
		var a := TAU * s / SIDES
		var fold := 0.06 * sin(a * 7.0) * k
		var flat := Vector3(cos(a) * k, 0.05 * sin(a * 5.0 + k * 4.0) * k, sin(a) * k)
		var w := lerpf(0.0, 1.0, sin(minf(1.0, k * 1.25) * PI / 2)) + maxf(0.0, k - 0.75) * 1.2
		var hung := Vector3(cos(a) * w * (0.78 + fold * 2.0), cos(minf(1.0, k * 1.12) * PI / 2), sin(a) * w * (0.78 + fold * 2.0))
		return flat.lerp(hung, bell)
	for r in RINGS:
		for s in SIDES:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var p: Vector3 = at.call(r + q[0], s + q[1])
				var k: float = (r + q[0]) / float(RINGS)
				var a: float = TAU * (s + q[1]) / SIDES
				st.set_uv(Vector2(cos(a), sin(a)) * k * 1.7)
				st.set_smooth_group(0)
				st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Traps.net_material()
	var lead := MultiMesh.new()   # Bleikugeln am Saum
	lead.transform_format = MultiMesh.TRANSFORM_3D
	var ball := SphereMesh.new()
	ball.radius = 0.032
	ball.height = 0.064
	ball.radial_segments = 8
	ball.rings = 5
	lead.mesh = ball
	lead.instance_count = SIDES / 2
	for i in lead.instance_count:
		lead.set_instance_transform(i, Transform3D(Basis(), at.call(RINGS, i * 2)))
	var lm := MultiMeshInstance3D.new()
	lm.multimesh = lead
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.2, 0.22)
	m.metallic = 0.5
	m.roughness = 0.55
	lm.material_override = m
	mi.add_child(lm)
	return mi


## In der Hand: Netz in Schlaufen gelegt, darunter hängt der Saum.
static func held(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 9:   # Stoffbahnen, die aus der Faust hängen
		var a := TAU * i / 9.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP) * rng.randf_range(0.05, 0.08)
		var long := rng.randf_range(0.26, 0.42)
		for k in 6:
			for q in [[0, -1], [1, -1], [1, 1], [0, -1], [1, 1], [0, 1]]:
				var h: float = (k + q[0]) / 6.0
				var p := out * (0.012 + 0.07 * sin(maxf(0.0, h - 0.08) * PI * 0.8) + 0.012 * sin(h * 9.0 + i)) + Vector3.DOWN * (h * long + 0.05) + side * float(q[1]) * (0.25 + h)
				st.set_uv(Vector2(q[1] * 0.12 + i, h * 0.9))
				st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Traps.net_material()
	root.add_child(mi)
	var rope := MeshInstance3D.new()   # Bund, den die Faust hält
	rope.mesh = preload("res://scripts/small_look.gd").lathe([[0.0, -0.075], [0.02, -0.065], [0.017, -0.045], [0.0165, 0.0], [0.016, 0.045], [0.02, 0.058], [0.012, 0.07], [0.0, 0.072]], 9, 0.002, 0.03, 2.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.41, 0.28)
	m.roughness = 1.0
	rope.material_override = m
	root.add_child(rope)


func _ready() -> void:
	_sheet = sheet()
	_sheet.scale = Vector3.ONE * 0.15
	add_child(_sheet)
	look_at(global_position + vel)
	_sheet.rotation.x = PI / 2 - 0.5   # öffnet sich quer zur Flugrichtung


func _physics_process(delta: float) -> void:
	_t += delta
	vel.y -= 9.0 * delta
	vel *= 1.0 - 0.35 * delta
	var from := global_position
	var to := from + vel * delta
	var k := minf(1.0, _t / OPEN)
	_sheet.scale = Vector3.ONE * lerpf(0.15, 1.05, sqrt(k))
	_sheet.rotation.x = lerp_angle(_sheet.rotation.x, 0.0, delta * 1.6)
	_sheet.rotate_object_local(Vector3.UP, delta * 5.0)
	global_position = to
	for a in get_tree().get_nodes_in_group("animals"):
		if a.hp > 0 and a.has_method("snare") and a.kind in a.CATCH and not a.caught:
			var d: Vector3 = a.global_position + Vector3.UP * 0.4 - to
			if Vector2(d.x, d.z).length() < REACH * (0.5 + 0.5 * k) and d.y > -1.9 and d.y < 0.9:
				a.snare(wear, torn)
				queue_free()
				return
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + Vector3.DOWN * 0.1, 1))
	if not hit.is_empty() or _t > 6.0:
		var at: Vector3 = hit.position if not hit.is_empty() else to
		for a in get_tree().get_nodes_in_group("animals"):   # rutscht beim Aufkommen noch ein Stück: ein flinkes Huhn dicht daneben hängt auch drin
			if a.hp > 0 and a.has_method("snare") and a.kind in a.CATCH and not a.caught and a.global_position.distance_to(at) < REACH * 1.6:
				a.snare(wear, torn)
				queue_free()
				return
		Sfx.play("land", at, -10.0, 0.1, 0.05)
		if at.y > -60.0 and not torn:
			world.drop_items(at + Vector3.UP * 0.25, {"throw_net": 1}, false, wear)
		queue_free()
