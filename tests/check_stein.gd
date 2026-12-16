extends Node
func _ready() -> void:
	var s: Node3D = load("res://assets/models/Stein.glb").instantiate()
	add_child(s)
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		var tris := 0
		for i in m.get_surface_count():
			tris += m.surface_get_array_index_len(i) / 3
		print("TEST mesh ", mi.name, " aabb ", mi.get_aabb(), " xf ", mi.global_transform, " tris ", tris, " surf ", m.get_surface_count())
	get_tree().quit()
