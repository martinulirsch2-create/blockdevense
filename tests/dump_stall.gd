extends Node
func _ready() -> void:
	var m := StaticBody3D.new()
	m.set_script(preload("res://scripts/merchant.gd"))
	add_child(m)
	await get_tree().process_frame
	var stall: Node3D = m.get_child(0)
	for mi in stall.find_children("*", "MeshInstance3D", true, false):
		var mdt := MeshDataTool.new()
		var am: ArrayMesh = mi.mesh
		for si in am.get_surface_count():
			mdt.create_from_surface(am, si)
			var hist := {}
			var xf: Transform3D = m.global_transform.affine_inverse() * mi.global_transform
			for i in mdt.get_vertex_count():
				var p: Vector3 = xf * mdt.get_vertex(i)
				if absf(p.x) < 0.4 and p.y > 0.5 and p.y < 1.4:
					var k := "%.2f|z%.1f" % [snappedf(p.y, 0.05), snappedf(p.z, 0.1)]
					hist[k] = hist.get(k, 0) + 1
			var ks := hist.keys()
			ks.sort()
			for k in ks:
				if hist[k] > 15:
					print("TEST stall ", k, " ", hist[k])
	var fig: Node3D = m.get_child(m.get_child_count() - 1)
	for c in m.get_children():
		if c is Node3D and c.get_child_count() > 0 and c.get_child(0).name != stall.name:
			for mi in c.find_children("*", "MeshInstance3D", true, false):
				var ab: AABB = mi.get_aabb()
				print("TEST fig ", c.name, " ", (m.global_transform.affine_inverse() * mi.global_transform) * ab)
	get_tree().quit()
