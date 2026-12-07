extends Node
## Zählt Dreiecke, Netze und Texturgrößen je Modell (Gegner zuerst).
func _ready() -> void:
	for f in ["orc", "dwarf", "cultist", "orc_archer", "skeleton", "troll", "wolf", "spider", "wraith", "orc_chief", "dark_knight", "rat", "sheep", "deer", "chicken", "worker_lumber", "player", "black_market", "market_stall", "cannon", "catapult"]:
		var path := "res://assets/models/%s.glb" % f
		if not ResourceLoader.exists(path):
			continue
		var n: Node = load(path).instantiate()
		var tris := 0
		var meshes := 0
		var surfs := 0
		var tex := []
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			meshes += 1
			for s in mi.mesh.get_surface_count():
				surfs += 1
				var a = mi.mesh.surface_get_arrays(s)
				tris += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
				var m = mi.mesh.surface_get_material(s)
				if m is StandardMaterial3D and m.albedo_texture:
					tex.append(m.albedo_texture.get_width())
		print("TEST tris %-14s %7d meshes=%d surfaces=%d tex=%s" % [f, tris, meshes, surfs, tex])
		n.free()
	get_tree().quit()
