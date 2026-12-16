extends Node
func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = n.global_transform.affine_inverse() * mi.global_transform
		var a: AABB = t * mi.get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out
func _ready() -> void:
	for p in ["stone_wall", "palisade", "gate_door", "ladder"]:
		var path := "res://assets/models/%s.glb" % p
		if ResourceLoader.exists(path):
			var s: Node3D = load(path).instantiate()
			add_child(s)
			print("TEST ", p, " ", _aabb(s))
	var r := Node3D.new()
	add_child(r)
	preload("res://scripts/siege_ladder.gd").make_ladder(r, 2.3)
	print("TEST leiter2.3 ", _aabb(r))
	get_tree().quit()
