extends Node
func _ready() -> void:
	var m: Node3D = load("res://assets/models/catapult.glb").instantiate()
	add_child(m)
	await get_tree().process_frame
	var arm: Node3D = m.find_child("Arm", true, false)
	var head: Node3D = m.find_child("Head", true, false)
	print("TEST head=", head.global_position if head else null, " arm=", arm.global_position if arm else null, " armrot=", arm.rotation if arm else null)
	for mi in arm.find_children("*", "MeshInstance3D", true, false) + ([arm] if arm is MeshInstance3D else []):
		var ab: AABB = mi.get_aabb()
		var lo: Transform3D = arm.global_transform.affine_inverse() * mi.global_transform
		print("TEST mesh ", mi.name, " aabb_in_arm=", lo * ab)
	get_tree().quit()
