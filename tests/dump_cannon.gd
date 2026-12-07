extends Node
func _ready() -> void:
	var m: Node3D = load("res://assets/models/cannon.glb").instantiate()
	add_child(m)
	await get_tree().process_frame
	var head: Node3D = m.find_child("Head", true, false)
	print("TEST head=", head.global_position)
	for mi in head.find_children("*", "MeshInstance3D", true, false):
		var lo: Transform3D = head.global_transform.affine_inverse() * mi.global_transform
		print("TEST mesh ", mi.name, " aabb_in_head=", lo * mi.get_aabb())
	get_tree().quit()
