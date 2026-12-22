extends Node
## Tote Tiere: Höhe des tiefsten Punkts (Haut) und der Füße über dem Boden, soll nahe 0 sein.
func _ready() -> void:
	for k in ["deer", "sheep", "rabbit"]:
		var d: Node3D = preload("res://scripts/animal.gd").new()
		d.setup(k)
		add_child(d)
		d.set_physics_process(false)
		var sk: Skeleton3D = d.find_children("*", "Skeleton3D", true, false)[0]
		var mi: MeshInstance3D = sk.find_children("*", "MeshInstance3D", true, false)[0]
		var ar := mi.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var bs: PackedInt32Array = ar[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
		var n := bs.size() / vs.size()
		for c in [["dead", 1.0], ["dead2", 0.3], ["dead2", 0.5], ["dead2", 0.62], ["dead2", 1.0]]:
			d.anim.play(c[0], 0.0)
			d.anim.seek(c[1] * d.anim.get_animation(c[0]).length, true)
			await get_tree().process_frame
			var bt := []
			for i in mi.skin.get_bind_count():
				var b := mi.skin.get_bind_bone(i)
				if b < 0:
					b = sk.find_bone(mi.skin.get_bind_name(i))
				bt.append(sk.get_bone_global_pose(b) * mi.skin.get_bind_pose(i))
			var low := {}
			for i in range(0, vs.size(), 3):
				var p := Vector3.ZERO
				var top := 0
				for j in n:
					p += (bt[bs[i * n + j]] as Transform3D) * vs[i] * ws[i * n + j]
					if ws[i * n + j] > ws[i * n + top]:
						top = j
				var bn: String = mi.skin.get_bind_name(bs[i * n + top])
				if bn == "":
					bn = sk.get_bone_name(mi.skin.get_bind_bone(bs[i * n + top]))
				low[bn] = minf(low.get(bn, 9.0), p.y)
			var o := ""
			for b in low:
				o += "%s %.2f  " % [b, low[b]]
			print("TEST ", k, " ", c, " ", o)
		d.free()
	print("TEST DONE")
	get_tree().quit()
