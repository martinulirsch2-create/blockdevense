extends Node
## Welche Gegenstände/Bauwerke haben noch ein gemaltes statt eines gerenderten Symbols?
func _ready() -> void:
	var H = load("res://scripts/hud.gd")
	var miss := []
	for id in Game.BLUEPRINTS.keys() + Game.ITEM_NAMES.keys():
		if id not in miss and H.model_icon(id) == null and not Game.BLUEPRINTS.get(id, {}).get("hidden", false):
			miss.append(id)
	print("TEST gemalt ", miss.size(), " ", miss)
	get_tree().quit()
