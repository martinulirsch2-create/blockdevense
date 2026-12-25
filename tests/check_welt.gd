extends Node
## Prüfsummen der erzeugten Welt (BD_SEED): vor und nach Umbauten am Weltaufbau vergleichen, sie müssen gleich bleiben.


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	var ruts := []
	for r in m._ruts:
		ruts.append(r[3])
	var foes := []
	for e in get_tree().get_nodes_in_group("enemies"):
		foes.append([e.kind, e.position])
	var shapes := []
	for c in m.find_children("*", "CollisionShape3D", true, false):
		if c.shape is ConcavePolygonShape3D:
			shapes.append(c.shape.get_faces().size())
	var grass := 0
	for k in m._grass_src:
		for e in m._grass_src[k]:
			grass += hash(e[0].multimesh.buffer)
	print("TEST Welt ", {"boden": hash(m.heights), "ecken": hash(m._corner_cache), "baeume": hash(m.tree_cells), "baeche": hash(m.stream_cells), "wege": hash(m.soil_img.get_data()), "bemalung": hash(m.splat_img.get_data()),
		"spuren": hash(ruts), "gegner": [foes.size(), hash(foes)], "felsen": get_tree().get_nodes_in_group("field_rocks").size(), "formen": [shapes.size(), hash(shapes)], "gras": grass, "zufall": m.rng.state})
	print("TEST DONE")
	get_tree().quit()
