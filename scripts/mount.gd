extends Node3D
## Das Pferd unter einem Gegner (Kind von enemy.gd). Der Reiter bleibt, was er ist (Ork, Skelettkrieger, Mann der Könige); hier stehen Ritt und Taktik:
## in vollem Galopp durch den Gegner hindurch, in weitem Bogen wenden, wieder anreiten. Vor Mauern und in engen Gassen sitzt er ab.
## Eine Falle im Galopp, ein schwerer Treffer oder viele Wunden werfen ihn aus dem Sattel, das Pferd läuft davon.

const Horse := preload("res://scripts/horse.gd")
const Pose := preload("res://scripts/work_pose.gd")
const HitBody := preload("res://scripts/hit_body.gd")
const TOP := 9.5          # Galopp beim Anreiten (m/s)
const CRUISE := 5.2       # Trab zum Ziel
const CHARGE := 26.0      # ab hier reitet er an, wenn die Bahn frei ist
const SEAT := Horse.SEAT
const HIP := 0.93         # Hüfthöhe des Spielers, zu der SEAT passt

var e: Node3D             # der Reiter; null = das Pferd läuft allein davon
var world: Node3D
var coat := 0
var v := 0.0
var turn := 0.0
var mode := "ride"        # ride, pass (hindurch), wheel (wenden)
var past := Vector3.ZERO  # wohin der Schwung ihn trägt
var t := 0.0
var cramped := 0          # so oft kam er nach dem Anreiten nicht durch
var passes := 0
var _sk: Skeleton3D
var _hip := -1
var _foot := Vector3.ZERO  # Lage des Reiters zu Fuß
var model: Node3D
var gait: Horse.Gait
var pose: SkeletonModifier3D
var _parts := {}
var _probe := 0.0
var _side := 0.0
var _last := Vector3.ZERO
var _yaw := 0.0
var _beat := 0
var _tilt := 0.0
var _gone := 0.0


func setup(rider: Node3D, c: int) -> void:
	e = rider
	coat = c
	world = e.player.get_parent()
	model = load("res://assets/models/horse.glb").instantiate()
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		_parts[str(mi.name)] = mi
		mi.visibility_range_end = 130.0
	_parts.Horses.material_override = Horse.paint(_parts.Horses, coat)
	var hsk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	gait = Horse.Gait.new(hsk)
	if e.STATS[e.kind].has("tint"):   # Satteldecke in der Farbe seines Herrn
		var m: BaseMaterial3D = _parts.Decke.get_active_material(0).duplicate()
		m.albedo_color = e.STATS[e.kind].tint
		_parts.Decke.material_override = m
	# Trefferfläche des Rumpfs: meldet den Reiter als Getroffenen
	var b := hsk.find_bone("body")
	var h := HitBody.new()
	h.who = e
	h.sk = hsk
	h.set_meta("list", [["body", hsk.get_bone_global_rest(b).affine_inverse() * Vector3(0, 1.15, 0), Vector3(0.56, 0.8, 1.7)]])
	add_child(h)
	position.z = Horse.BACK
	var sks: Array = e.model.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		pose = Pose.new()
		pose.ride = true
		sks[0].add_child(pose)
		for n in Pose.BONES["hips"]:
			_hip = maxi(_hip, sks[0].find_bone(n))
		_sk = sks[0]
	_foot = e.model.position
	e.model.position.y += SEAT
	for n in [e.hp_bar, e.label]:
		if n:
			n.position.y += SEAT


## Das Becken bleibt im Sattel, was der Oberkörper auch tut (Ausholen, Vorbeugen).
func _sit() -> void:
	if _hip >= 0:
		var h: Vector3 = e.to_local(_sk.global_transform * _sk.get_bone_global_pose(_hip).origin)
		e.model.position += Vector3(-h.x, SEAT + HIP - h.y + 0.05 * sin(gait.phase * TAU * (2.0 if v < 7.0 else 1.0)) * smoothstep(1.0, 6.0, v), -h.z)


func _ready() -> void:
	_last = global_position
	_yaw = global_rotation.y


# ------------------------------------------------------------ Taktik (nur beim Host)
## Ein Schritt im Sattel. goal: nächster Wegpunkt oder das Ziel selbst, k: Bremse durch Netz, Kälte oder Betäubung (0..1).
func ride(delta: float, target: Node3D, td: float, goal: Vector3, k: float) -> bool:
	t -= delta
	_probe -= delta
	if e.path_walls.size() > 0 and e.path_walls[0] != null and _flat(e.path_pts[0]) < 6.0 or is_instance_valid(e.blocker) and e.blocker.is_in_group("structures") \
			or target != null and (target.is_in_group("structures") and td < 7.0 or not e.path_found and td < 25.0) or cramped > 2:
		drop(false)   # hier hilft kein Pferd: zu Fuß weiter
		return false
	var f := Vector3(sin(e.rotation.y), 0, cos(e.rotation.y))
	var at := goal
	var want := CRUISE if target or mode != "ride" else CRUISE * 0.8
	var off := absf(_angle(goal))
	match mode:
		"pass":
			at = past
			want = TOP
			if t <= 0.0 or _flat(past) < 3.0:
				mode = "wheel"
				t = 3.0
		"wheel":   # erst Abstand, dann wenden: aus dem Stand schlägt er kaum zu
			if target == null or td > 13.0 or t <= 0.0:
				mode = "ride"
			else:
				at = e.global_position + f * 10.0
				want = 7.5
		_:
			if target and e._see and td < CHARGE and e.path_walls.all(func(x): return x == null):   # freie Sicht: geradewegs drauflos
				at = target.global_position
				off = absf(_angle(at))
				want = TOP if off < 0.5 else 4.0
				if td < maxf(v, 1.0) * 0.47 + 1.7 and off < 0.7 and e.attack_cd <= 0.0:   # ausholen, der Hieb sitzt im Vorbeireiten
					e.attack_cd = 1.4
					e._attack(target)
					passes += 1
					_through(f, td + 14.0)
				elif td < 3.0:
					_through(f, 14.0)
	var a := _angle(at)
	var w := a * 2.2
	if _probe <= 0.0:
		_probe = 0.12
		_side = 0.0
		if not _free(f, 0.0):
			_side = 1.0 if _free(f, 0.7) else (-1.0 if _free(f, -0.7) else 2.0)
			if mode == "pass" and absf(_side) > 1.5:   # Schwung zu Ende
				mode = "ride"
				cramped += 1
	if _side != 0.0:
		w = 1.7 * (1.0 if _side > 0.0 else -1.0)
		want = minf(want, 5.0 if _side != 2.0 else 1.2)
	elif absf(a) > 1.2:
		want = minf(want, 3.5)
	want *= k
	v = move_toward(v, want, (3.4 if want > v else 6.0) * delta)
	var m := Horse.max_turn(v)
	turn = move_toward(turn, clampf(w, -m, m), 6.0 * delta) if k > 0.0 else 0.0
	e.rotation.y += turn * delta
	f = Vector3(sin(e.rotation.y), 0, cos(e.rotation.y))
	e.velocity.x = f.x * v
	e.velocity.z = f.z * v
	return v > 0.3


## Wucht des Hiebs: aus dem Stand wie zu Fuß, in vollem Galopp fast das Doppelte.
func force() -> float:
	return 1.0 + 0.8 * clampf(v / TOP, 0.0, 1.0)


func _through(f: Vector3, far: float) -> void:
	past = e.global_position + f * far
	mode = "pass"
	t = 2.6


func _flat(p: Vector3) -> float:
	return Vector2(p.x - e.global_position.x, p.z - e.global_position.z).length()


func _angle(p: Vector3) -> float:
	return wrapf(atan2(p.x - e.global_position.x, p.z - e.global_position.z) - e.rotation.y, -PI, PI)


func _free(f: Vector3, off: float) -> bool:
	var r := 2.0 + v * 0.6
	var from := e.global_position + Vector3.UP
	var far := e.global_position + f.rotated(Vector3.UP, off) * r
	var y: float = world.ground_y(far.x, far.z)
	if absf(y - e.global_position.y) > 0.6 + r * 0.6 or world.water_level(far.x, far.z) > y + 0.6:
		return false
	far.y = y + 1.0
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, far, 1 | 8, [e.get_rid()])).is_empty()


# ------------------------------------------------------------ Absitzen, Sturz
func drop(thrown: bool) -> void:
	if e == null:
		return
	var r := e
	e = null
	r.mount = null
	if pose:
		pose.queue_free()
	var tw := r.create_tween()
	tw.tween_property(r.model, "position", _foot, 0.3 if thrown else 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	for n in [r.hp_bar, r.label]:
		if n:
			n.position.y -= SEAT
	for h in get_children():
		if h is HitBody:
			h.queue_free()
	if thrown and r.hp > 0:
		r.stun = maxf(r.stun, 1.4)
		r.path_t = 0.0
	if is_inside_tree():
		_gone = 9.0
		_parts.Zuegel.hide()
		turn = randf_range(-0.7, 0.7)
		reparent.call_deferred(world)


func _process(delta: float) -> void:
	if e == null:
		if get_parent() != world:
			return
		_gone -= delta
		v = move_toward(v, 9.0, 4.0 * delta)
		turn = move_toward(turn, 0.0, 0.3 * delta)
		rotation.y += turn * delta
		var f := Vector3(sin(rotation.y), 0, cos(rotation.y))
		var q := global_position + f * v * delta
		var y: float = world.ground_y(q.x + f.x * 2.0, q.z + f.z * 2.0)
		if absf(y - global_position.y) > 1.8 or world.water_level(q.x, q.z) > y + 0.6 \
				or not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, q + f * 2.5 + Vector3.UP, 1 | 8)).is_empty():
			v = minf(v, 2.0)
			turn = 1.7   # Hindernis: im Bogen daran vorbei
		else:
			q.y = lerpf(global_position.y, world.ground_y(q.x, q.z), minf(1.0, delta * 10.0))
			global_position = q
		if _gone <= 0.0:
			queue_free()
			return
	else:
		var go := global_position - _last   # auch beim Mitspieler: gemessen statt gemeldet
		v = v if not e.puppet else lerpf(v, go.dot(global_transform.basis.z) / maxf(delta, 0.001), minf(1.0, delta * 8.0))
		if e.puppet:
			turn = lerpf(turn, wrapf(global_rotation.y - _yaw, -PI, PI) / maxf(delta, 0.001), minf(1.0, delta * 6.0))
	_last = global_position
	_yaw = global_rotation.y
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(global_position) if cam else 0.0
	if d < 130.0:
		_look(delta, d)
		if e:
			_sit()


## Haltung am Hang, Kurvenlage und Hufschlag (wie horse.gd _look, aber ohne Eigenleben).
func _look(delta: float, d: float) -> void:
	var f := global_transform.basis.z
	var p := global_position
	var a: float = world.ground_y(p.x + f.x * 0.8, p.z + f.z * 0.8) - world.ground_y(p.x - f.x * 0.8, p.z - f.z * 0.8)
	if absf(world.ground_y(p.x, p.z) - p.y) > 0.8 or absf(a) > 1.6:
		a = 0.0
	_tilt = lerp_angle(_tilt, -atan2(a, 1.6), minf(1.0, delta * 6.0))
	Horse.tilt(model, _tilt)
	gait.look = lerpf(gait.look, clampf(turn * 0.3, -0.35, 0.35), minf(1.0, delta * 3.0))
	gait.lean = lerpf(gait.lean, clampf(-turn * v * 0.016, -0.16, 0.16), minf(1.0, delta * 5.0))
	gait.tick(delta, v)
	var beats := 4 if v < 3.3 else (2 if v < 8.0 else 3)
	var b := floori(gait.phase * beats)
	if b != _beat and absf(v) > 0.5:
		_beat = b
		if d < 45.0:   # man hört sie kommen
			Sfx.play("step_grass", p, -13.0 if v < 3.3 else -6.0, 0.12, 0.0)
			if v > 6.0:
				Fx.puff(world, p + Vector3.UP * 0.05 - f * 0.7, Color(0.52, 0.45, 0.32), 5, 1.3, 0.12)
