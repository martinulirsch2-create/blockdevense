extends StaticBody3D
## Eingang oder Ausgang einer großen Höhle (big_cave.gd).

var kind := ""
var site := 0
var cave: Node3D


func get_prompt() -> String:
	return "[E] Climb down into the deep cave" if kind == "in" else ("[E] Climb out through the shaft" if kind == "climb" else "[E] Go outside")


func interact(_p: Node) -> void:
	if kind == "in":
		cave.enter(site)
	else:
		cave.leave(site)
