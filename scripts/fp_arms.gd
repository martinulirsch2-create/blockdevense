extends SkeletonModifier3D
## Ich-Ansicht: führt die Hände der eigenen Figur an die Griffe des Werkzeugs vor der Kamera.
## Griff (Node3D): +Y = Stiel zum Kopf hin, +Z = Schneide bzw. Finger, Meta "hand" = [Haltung, Radius, Drehspiel]. Läuft nach Animation und WorkPose.

const WorkPose := preload("res://scripts/work_pose.gd")
var pose: WorkPose          # liefert Ruhehaltung und Armrechnung
var hands := {}             # "R"/"L" -> Hand mit Fingern (hand_pose.gd)
var grips: Callable         # -> [Griff rechts, Griff links], null = Arm bleibt frei
var _bone := {}             # Handraum -> Handknochen


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or not grips.is_valid():
		return
	if pose._r.is_empty():
		pose._rest_data(sk)
	var want: Array = grips.call()
	var inv := sk.global_transform.affine_inverse()
	for n in 2:
		var sd: String = ["R", "L"][n]
		var b: Dictionary = pose._r.b
		var g: Dictionary = pose._r.g
		var h: Node3D = hands[sd]
		var sx := 1.0 if sd == "L" else -1.0
		if not _bone.has(sd):   # hängende Hand: Finger entlang des Knochens, Daumen nach vorn, Handrücken nach außen
			var y: Vector3 = g["ha." + sd].basis.y.normalized()
			var x := (Vector3.BACK - y * y.z).normalized() * sx
			_bone[sd] = Basis(x, y, x.cross(y)).inverse() * g["ha." + sd].basis.orthonormalized()
		var to_bone: Basis = _bone[sd]
		if want[n] == null:
			h.take("rest", 0.0, 0.0, delta, null)
			var w := sk.get_bone_global_pose(b["ha." + sd])
			h.global_transform = (sk.global_transform * Transform3D(w.basis.orthonormalized() * to_bone.inverse(), w.origin)).orthonormalized()
			h.bend(sk.global_transform * sk.get_bone_global_pose(b["lo." + sd]).origin, sk.global_transform * sk.get_bone_global_pose(b["up." + sd]).origin)
			continue
		var how: Array = want[n].get_meta("hand", ["wrap", 0.012, 0.5])
		var goal: Transform3D = inv * (want[n] as Node3D).global_transform
		goal.basis = goal.basis.orthonormalized()
		var size := 1.0 / sk.global_basis.get_scale().x   # Hand in echter Größe, Skelett ist skaliert
		var root0: Vector3 = sk.get_bone_global_pose(b["up." + sd]).origin
		var root := root0
		var lean: float = h.TILTS[1]
		var fr: Transform3D = h.wrap_frame(how[1], lean) if how[0] == "wrap" else h.pose_frame(how[0])
		var wrist: Basis = goal.basis * fr.basis.inverse()
		var at: Vector3 = goal.origin - wrist * fr.origin * size
		var l: Array
		if want[n].has_meta("strap"):   # Schild: der Unterarm liegt in der Schlaufe, Ellbogen und Schulter folgen ihm
			var l1: float = (g["lo." + sd].origin - g["up." + sd].origin).length()
			var elb: Vector3 = at - goal.basis.z.normalized() * (g["ha." + sd].origin - g["lo." + sd].origin).length()
			root = elb + (root0 - elb).normalized() * l1
			l = pose._limb("up." + sd, "lo." + sd, "ha." + sd, root, at, elb - (root + at) * 0.5, true)
		for i in 0 if want[n].has_meta("strap") else 3:   # die Hand dreht sich am Griff ein Stück zum Unterarm hin, so knickt das Gelenk weniger
			var far: Vector3 = at - root0   # Schulter geht mit nach vorn, wenn der Arm sonst zu kurz wäre
			root = root0 + far.normalized() * clampf(far.length() - (pose._r.arm - WorkPose.PALM) * 0.97, 0.0, 0.25)
			l = pose._limb("up." + sd, "lo." + sd, "ha." + sd, root, at, Vector3(0.6 * sx, -1.0, -0.2), true)
			if i == 2:
				break
			var elbow: Vector3 = root + l[0] * (g["lo." + sd].origin - g["up." + sd].origin)
			var f: Vector3 = goal.basis.inverse() * (at - elbow).normalized()
			var turn := clampf(atan2(f.x, f.z), -how[2], how[2])
			if how[0] == "wrap":
				lean = clampf(atan2(f.y, Vector2(f.x, f.z).length()), h.TILTS[0], h.TILTS[-1])
				fr = h.wrap_frame(how[1], lean)
			wrist = goal.basis * Basis(Vector3.UP, turn) * fr.basis.inverse()
			at = goal.origin - wrist * fr.origin * size
		var up: Basis = l[0] * g["up." + sd].basis
		var lo: Basis = l[1] * g["lo." + sd].basis
		var ha: Basis = wrist * to_bone
		# halbe Drehung des Handgelenks übernimmt der Unterarm, sonst wringt sich der Ärmel zusammen
		var axis := lo.y.normalized()
		var rest_ha: Basis = l[1] * g["ha." + sd].basis
		var q: Quaternion = (ha * rest_ha.orthonormalized().inverse()).get_rotation_quaternion()
		var tw: float = 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w)
		lo = Basis(axis, wrapf(tw, -PI, PI) * 0.5) * lo
		var mid: Vector3 = root + up * (g["up." + sd].basis.inverse() * (g["lo." + sd].origin - g["up." + sd].origin))
		sk.set_bone_global_pose(b["up." + sd], Transform3D(up, root))
		sk.set_bone_global_pose(b["lo." + sd], Transform3D(lo, mid))
		sk.set_bone_global_pose(b["ha." + sd], Transform3D(ha, l[2]))
		h.take(how[0], how[1], lean, delta, want[n])
		h.global_transform = (sk.global_transform * Transform3D(wrist, at)).orthonormalized()
		h.bend(sk.global_transform * mid, sk.global_transform * root)
