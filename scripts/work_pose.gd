extends SkeletonModifier3D
## Arbeitsbewegung der Arbeiter (das Modell hat nur Stehen und Gehen):
## hebt den rechten Arm mit dem Werkzeug und schlägt zu. swing: 0 = Ruhe,
## 1 = ausgeholt, negativ = durchgeschlagen. Läuft nach der Animation.

var swing := 0.0
var bend := 0.0   # Oberkörper nach vorn beugen (Hacken, Ernten)
var aim := 0.0    # Schütze: beide Arme nach vorn (Bogen halten / Geschütz greifen)
var draw := 0.0   # Schütze: rechte Hand zieht die Sehne zurück bzw. kurbelt
var wave := 0.0   # Winken: linker Arm hoch, Unterarm schwingt (0 = aus, 1 = voll)
var _ids := {}


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or (absf(swing) < 0.01 and bend < 0.01 and aim < 0.01 and wave < 0.01):
		return
	if _ids.is_empty():
		for b in ["upperarm01.R", "lowerarm01.R", "spine03", "upperarm01.L", "lowerarm01.L"]:
			_ids[b] = sk.find_bone(b)
	if aim > 0.01:
		# Schießhaltung: linker Arm gestreckt nach vorn, rechter Arm angewinkelt an der Sehne
		_turn(sk, "upperarm01.L", Vector3.RIGHT, aim * 0.9)
		_turn(sk, "lowerarm01.L", Vector3.RIGHT, -aim * 0.8)   # Bogenarm gestreckt
		_turn(sk, "upperarm01.R", Vector3.RIGHT, aim * (0.8 - draw * 0.1))
		_turn(sk, "lowerarm01.R", Vector3.RIGHT, aim * draw * 1.6)
		return
	if wave > 0.01:
		var t := Time.get_ticks_msec() / 1000.0
		_turn(sk, "upperarm01.L", Vector3.RIGHT, wave * 2.6)
		_turn(sk, "upperarm01.L", Vector3.FORWARD, wave * (0.25 + 0.3 * sin(t * 9.0)))
		_turn(sk, "lowerarm01.L", Vector3.RIGHT, wave * 0.5)
	_turn(sk, "upperarm01.R", Vector3.RIGHT, swing * 2.3)
	_turn(sk, "lowerarm01.R", Vector3.RIGHT, maxf(swing, 0.0) * 0.9)
	_turn(sk, "upperarm01.L", Vector3.RIGHT, swing * 0.6)
	_turn(sk, "spine03", Vector3.RIGHT, bend * 0.5 - swing * 0.12)


func _turn(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i: int = _ids.get(bone, -1)
	if i < 0:
		return
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(axis, angle))
