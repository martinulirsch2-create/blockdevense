extends Node
## Holzblock gibt es nicht mehr; die Hängebrücke kommt nur aus der Forschung.
func _ready() -> void:
	Game.reset()
	for b in Game.BLUEPRINT_EXTRAS:
		if not Game.research_blueprint(b):
			Game.unlock_blueprint(b)
	var ok := "rope_bridge" not in Game.blueprints and "wood_block" not in Game.blueprints and not Game.research_known("rope_bridges")
	print("TEST ", "OK   " if ok else "FAIL ", "ohne Forschung keine Hängebrücke, kein Holzblock")
	Game.research["rope_bridges"] = 1
	for b in Game.RESEARCH.rope_bridges.blueprint:
		Game.unlock_blueprint(b)
	print("TEST ", "OK   " if "rope_bridge" in Game.blueprints else "FAIL ", "Forschung bringt die Hängebrücke")
	get_tree().quit()
