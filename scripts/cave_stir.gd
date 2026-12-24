extends Node3D
## Die große Höhle rührt sich, wenn man hindurchgeht: lose Zapfen an der Decke knirschen, rieseln und stürzen herab;
## Leuchtpilze flammen auf und stäuben Sporen. Rechnet jeder Spieler für sich; nur der Host verletzt damit auch Gegner.

const Deco := preload("res://scripts/cave_deco.gd")
const Fx := preload("res://scripts/fx.gd")
const LOOSE := ["r1", "r4", "n2", "f1", "u1", "t1", "t3", "m2", "d1", "d4", "v1", "w1"]   # Wegpunkte mit losem Zapfen
const WARN := 0.85        # so lange knirscht er, bevor er fällt
const HURT := 16.0
const AGAIN := 240.0      # Sekunden, bis ein neuer nachgewachsen ist (nur wenn niemand in der Nähe ist)
var cave: Node3D
var _fear := Vector3(1e5, 0, 0)
var rocks := []           # {n, top, floor, state: 0 hängt / 1 knirscht / 2 fällt / 3 weg, t, v}
var shrooms := []         # {n, t, size}
var _lamp: OmniLight3D
var _t := 0.0
var _fish: MultiMeshInstance3D


func fill(space: PhysicsDirectSpaceState3D, pts: Dictionary, rock: Material, rng: RandomNumberGenerator) -> void:
	for k: String in LOOSE:
		if not pts.has("P_" + k):
			continue
		for tries in 6:
			var at: Vector3 = pts["P_" + k] + Vector3(rng.randf_range(-1.0, 1.0), 1.2, rng.randf_range(-1.0, 1.0))
			var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * 14.0, 1))
			var dn := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 4.0, 1))
			if up.is_empty() or dn.is_empty() or up.position.y - dn.position.y < 3.4 or up.normal.y > -0.6:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = Deco.mesh("drop0")
			mi.material_override = rock
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 45.0
			var size: float = clampf((up.position.y - dn.position.y - 2.3) / mi.mesh.get_aabb().size.y, 0.5, 1.6)
			mi.scale = Vector3.ONE * size
			mi.rotation.y = rng.randf() * TAU
			add_child(mi)
			mi.global_position = up.position + Vector3.UP * 0.1
			rocks.append({"n": mi, "top": mi.global_position, "floor": dn.position.y, "len": mi.mesh.get_aabb().size.y * size, "state": 0, "t": 0.0, "v": 0.0})
			break


## Kleine Pilze um den Fuß der großen.
func brood(space: PhysicsDirectSpaceState3D, rng: RandomNumberGenerator) -> void:
	var all: Array[Transform3D] = []
	for s in shrooms:
		var c: Vector3 = s.n.global_position
		for n in rng.randi_range(1, 5):
			var d: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.18, 0.75) * s.size.x
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + d + Vector3.UP * 0.6, c + d + Vector3.DOWN * 0.8, 1))
			if hit and hit.normal.y > 0.6:
				var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.22, 0.22))
				all.append(Transform3D(b.scaled(s.size * rng.randf_range(0.16, 0.42)), to_local(hit.position) - Vector3.UP * 0.02))
	if all.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shrooms[0].n.mesh
	mm.instance_count = all.size()
	for n in all.size():
		mm.set_instance_transform(n, all[n])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = shrooms[0].n.material_override
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _physics_process(delta: float) -> void:
	var p: Node3D = cave.world.player
	if p == null:
		return
	for r in rocks:
		match r.state:
			0:
				if p.hp > 0 and p.global_position.y > r.floor - 1.5 and p.global_position.y < r.top.y and _flat(p.global_position, r.top) < 1.9:
					r.state = 1
					r.t = WARN
					Sfx.play("mine", r.top, -4.0, 0.15, 0.0)
					Fx._chips(cave.world, r.top + Vector3.DOWN * 0.4, [Color(0.3, 0.28, 0.26), Color(0.42, 0.4, 0.37)], 14, 0.8, 0.05)
					Fx._dust(cave.world, r.top + Vector3.DOWN * 0.3, Color(0.5, 0.47, 0.43, 0.7), 6, 0.7)
			1:
				r.t -= delta
				r.n.global_position = r.top + Vector3(randf_range(-0.03, 0.03), -0.04 * (1.0 - r.t / WARN), randf_range(-0.03, 0.03))
				if r.t <= 0.0:
					r.state = 2
					r.v = 0.0
			2:
				r.v += 17.0 * delta
				r.n.global_position.y -= r.v * delta
				if r.n.global_position.y - r.len <= r.floor:
					_crash(r, p)
			3:
				r.t -= delta
				if r.t <= 0.0:
					if _flat(p.global_position, r.top) < 40.0:
						r.t = 10.0
					else:
						r.n.global_position = r.top
						r.n.visible = true
						r.state = 0
	_t -= delta
	if _t <= 0.0:
		_t = 0.12
		_touch(p.global_position)
		if _fish:
			_fear = _fear.lerp(_fish.to_local(p.global_position), 0.35) if _fear.length() < 40.0 else _fish.to_local(p.global_position)
			_fish.material_override.set_shader_parameter("fear", _fear)


## Schwarm im See: die Bahn rechnet cave_fish.gdshader.
func shoal(at: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ribs := [[0.17, 0.0], [0.13, 0.026], [0.05, 0.043], [-0.04, 0.036], [-0.12, 0.014], [-0.15, 0.01]]   # z, halbe Höhe
	for k in ribs.size() - 1:
		for q in 6:
			var a := q * TAU / 6.0
			var b := (q + 1) * TAU / 6.0
			for v in [[k, a], [k + 1, a], [k + 1, b], [k, a], [k + 1, b], [k, b]]:
				var h: float = ribs[v[0]][1]
				st.set_uv(Vector2(1.0 if absf(sin(v[1])) < 0.1 else 0.0, 0))   # Leuchtstreifen an der Flanke
				st.set_normal(Vector3(cos(v[1]), sin(v[1]), 0))
				st.add_vertex(Vector3(cos(v[1]) * h * 0.55, sin(v[1]) * h, ribs[v[0]][0]))
	for t in [[Vector3(0, 0, -0.14), Vector3(0, 0.06, -0.24), Vector3(0, 0.0, -0.2)], [Vector3(0, 0, -0.14), Vector3(0, 0.0, -0.2), Vector3(0, -0.06, -0.24)],
			[Vector3(0, 0.04, 0.06), Vector3(0, 0.085, -0.02), Vector3(0, 0.034, -0.05)]]:   # Schwanz und Rückenflosse
		for v in t:
			st.set_uv(Vector2(0.6, 0))
			st.set_normal(Vector3.RIGHT)
			st.add_vertex(v)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = 34
	for n in mm.instance_count:
		mm.set_instance_transform(n, Transform3D.IDENTITY)
		mm.set_instance_custom_data(n, Color(rng.randf(), rng.randf_range(1.6, 6.0), -rng.randf_range(0.22, 0.75), rng.randf_range(0.5, 1.1) * (1.0 if n % 4 else -1.0)))
	_fish = MultiMeshInstance3D.new()
	_fish.multimesh = mm
	_fish.material_override = ShaderMaterial.new()
	_fish.material_override.shader = preload("res://shaders/cave_fish.gdshader")
	_fish.custom_aabb = AABB(Vector3(-11, -2, -11), Vector3(22, 3, 22))
	_fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fish.visibility_range_end = 45.0
	add_child(_fish)
	_fish.global_position = at


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _crash(r: Dictionary, p: Node3D) -> void:
	r.state = 3
	r.t = AGAIN
	r.n.visible = false
	var at := Vector3(r.top.x, r.floor + 0.15, r.top.z)
	Sfx.play("break", at, 1.0, 0.12, 0.0)
	Fx._chips(cave.world, at, [Color(0.28, 0.26, 0.24), Color(0.4, 0.38, 0.35), Color(0.5, 0.47, 0.43)], 34, 5.0, 0.13)
	Fx._dust(cave.world, at + Vector3.UP * 0.3, Color(0.52, 0.49, 0.45, 0.9), 16, 1.5)
	if _flat(p.global_position, at) < 0.95 and absf(p.global_position.y - r.floor) < 2.0:
		p.take_damage(HURT)
	if not Net.is_client():   # wer einen Gegner darunterlockt, hat Glück
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.hp > 0 and _flat(e.global_position, at) < 1.2 and absf(e.global_position.y - r.floor) < 2.0:
				e.take_damage(HURT * 2.5)


## Pilze: wer daran vorbeistreift, lässt sie aufleuchten.
func _touch(at: Vector3) -> void:
	for s in shrooms:
		s.t -= 0.12
		if s.t > 0.0 or s.n.global_position.distance_squared_to(at) > 2.9:
			continue
		s.t = 7.0
		var n: MeshInstance3D = s.n
		var tw := create_tween()   # zuckt zusammen und richtet sich federnd auf
		tw.tween_property(n, "scale", s.size * Vector3(1.12, 0.8, 1.12), 0.09)
		tw.tween_property(n, "scale", s.size, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		var top: Vector3 = n.global_position + Vector3.UP * (n.mesh.get_aabb().end.y * s.size.y)
		Fx.soft_burst(cave.world, top, [Color(0.35, 0.9, 1.0, 0.7), Color(0.2, 0.6, 1.0, 0.0)], 14, 0.7, 0.07)
		Sfx.play("plop", top, -14.0, 0.25, 0.0)
		if _lamp == null:
			_lamp = OmniLight3D.new()
			_lamp.light_color = Color(0.35, 0.8, 1.0)
			_lamp.omni_range = 6.0
			_lamp.light_energy = 0.0
			add_child(_lamp)
		_lamp.global_position = top + Vector3.UP * 0.3
		var lt := create_tween()
		lt.tween_property(_lamp, "light_energy", 2.2, 0.15)
		lt.tween_property(_lamp, "light_energy", 0.0, 1.6)
		return   # höchstens einer je Takt
