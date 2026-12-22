extends SkeletonModifier3D
## Ich-Ansicht: führt die Hände der eigenen Figur an die Griffe des Werkzeugs vor der Kamera.
## Griff (Node3D): +Y = Stiel zum Kopf hin, +Z = Schneide bzw. Finger. Läuft nach Animation und WorkPose.

const WorkPose := preload("res://scripts/work_pose.gd")
var pose: WorkPose          # liefert Ruhehaltung und Armrechnung
var hold := {}              # "R"/"L" -> Haltepunkt an der Hand (hand / bow_hand der Figur)
var grips: Callable         # -> [Griff rechts, Griff links], null = Arm bleibt frei


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or not grips.is_valid():
		return
	if pose._r.is_empty():
		pose._rest_data(sk)
	var want: Array = grips.call()
	var inv := sk.global_transform.affine_inverse()
	for n in 2:
		if want[n] == null:
			continue
		var sd: String = ["R", "L"][n]
		var b: Dictionary = pose._r.b
		var g: Dictionary = pose._r.g
		var goal: Transform3D = inv * (want[n] as Node3D).global_transform
		goal.basis = goal.basis.orthonormalized()
		var h: Transform3D = hold[sd].transform
		var wrist := goal.basis * h.basis.orthonormalized().inverse()
		var at := goal.origin - wrist * h.origin
		var sx := 1.0 if sd == "L" else -1.0
		var root: Vector3 = sk.get_bone_global_pose(b["up." + sd]).origin
		var far: Vector3 = at - root   # Schulter geht mit nach vorn, wenn der Arm sonst zu kurz wäre
		root += far.normalized() * clampf(far.length() - (pose._r.arm - WorkPose.PALM) * 0.97, 0.0, 0.2)
		var l: Array = pose._limb("up." + sd, "lo." + sd, "ha." + sd, root, at, Vector3(0.6 * sx, -1.0, -0.2), true)
		var up: Basis = l[0] * g["up." + sd].basis
		var lo: Basis = l[1] * g["lo." + sd].basis
		# halbe Drehung des Handgelenks übernimmt der Unterarm, sonst wringt sich der Ärmel zusammen
		var axis := lo.y.normalized()
		var rest_ha: Basis = l[1] * g["ha." + sd].basis
		var q := (wrist * rest_ha.orthonormalized().inverse()).get_rotation_quaternion()
		var tw := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w)
		lo = Basis(axis, wrapf(tw, -PI, PI) * 0.5) * lo
		var mid: Vector3 = root + up * (g["up." + sd].basis.inverse() * (g["lo." + sd].origin - g["up." + sd].origin))
		sk.set_bone_global_pose(b["up." + sd], Transform3D(up, root))
		sk.set_bone_global_pose(b["lo." + sd], Transform3D(lo, mid))
		sk.set_bone_global_pose(b["ha." + sd], Transform3D(wrist, l[2]))
