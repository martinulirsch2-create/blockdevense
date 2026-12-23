extends Node
## Listet zu jedem Modell alle Texturen (Material, Kanal, Größe): Projekt und entpackte Zip müssen dasselbe ausgeben (make_zip.py rechnet Bilder um)
func _ready() -> void:
	for dir in ["res://assets/models/", "res://assets/models/items/"]:
		var names := {}
		for f in DirAccess.get_files_at(dir):
			if f.trim_suffix(".import").ends_with(".glb"):
				names[f.trim_suffix(".import")] = true
		for n in names:
			var ps = load(dir + n)
			if ps == null:
				print("TEX ", n, " LADEFEHLER")
				continue
			var root: Node = ps.instantiate()
			var k := 0
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				for i in mi.mesh.get_surface_count():
					var m = mi.mesh.surface_get_material(i)
					if m is BaseMaterial3D:
						var parts := []
						for c in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture"]:
							var t: Texture2D = m.get(c)
							parts.append("%s %s" % [c.left(3), t.get_size() if t else "-"])
						print("TEX ", n, " ", k, " ", ", ".join(parts))
					k += 1
			root.free()
	print("TEST DONE")
	get_tree().quit()
