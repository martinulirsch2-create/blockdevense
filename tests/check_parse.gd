extends Node
## Lädt alle Skripte: findet Schreibfehler in Sekunden, ohne die Welt zu bauen.
func _ready() -> void:
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			var s = load("res://scripts/" + f)
			if s == null or not s.can_instantiate():
				print("TEST kaputt ", f)
	print("TEST DONE")
	get_tree().quit()
