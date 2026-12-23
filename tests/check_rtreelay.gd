extends Node
## Forschungsbaum: kein Knoten liegt auf einem anderen.
func _ready() -> void:
	var nd := Game.research_tree_data()
	var bad := []
	for a in nd:
		for b in nd:
			if a < b and nd[a].pos.distance_to(nd[b].pos) < 44.0:
				bad.append([a, b, roundi(nd[a].pos.distance_to(nd[b].pos))])
	print("TEST knoten=", nd.size(), " fehler=", bad)
	get_tree().quit()
