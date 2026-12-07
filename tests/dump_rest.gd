extends Node
func _ready() -> void:
	for m in ["skeleton", "dark_knight", "orc", "troll"]:
		var n: Node = load("res://assets/models/%s.glb" % m).instantiate()
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		print("== ", m, " skel_xf=", sk.transform, " parent_xf=", (sk.get_parent() as Node3D).transform if sk.get_parent() is Node3D else "")
		for b in ["hips", "thigh.L", "shin.L", "foot.L", "upperarm.R", "forearm.R"]:
			var i := sk.find_bone(b)
			var g := sk.get_bone_global_rest(i)
			print("  ", b, " o=", g.origin.snapped(Vector3.ONE * 0.01), " dir=", g.basis.y.normalized().snapped(Vector3.ONE * 0.01), " scale=", g.basis.get_scale().snapped(Vector3.ONE * 0.01))
		n.free()
	get_tree().quit()
