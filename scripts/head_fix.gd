extends SkeletonModifier3D
## Stellt Knochen gerade, die schon im Modell verdreht sind (Reh: Hals und Kopf
## schauen zur Seite). Die Drehung um die Hochachse gilt für die Ruhehaltung und
## wird im Knochen-Raum angehängt, sodass sie beim Senken des Kopfes mitgeht.

var turns := {}   # Knochenname -> Winkel (Bogenmaß) um die Hochachse in Ruhehaltung
var _fix := {}    # Knochenindex -> Korrektur im Knochen-Raum


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _fix.is_empty():
		for bone_name in turns:
			var i := sk.find_bone(bone_name)
			if i >= 0:
				var rest := sk.get_bone_global_rest(i).basis
				_fix[i] = Transform3D(rest.inverse() * Basis(Vector3.UP, turns[bone_name]) * rest, Vector3.ZERO)
	for i in _fix:   # Reihenfolge wie in turns: Hals vor Kopf
		sk.set_bone_global_pose(i, sk.get_bone_global_pose(i) * _fix[i])
