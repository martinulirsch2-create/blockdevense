extends StaticBody3D
## Anschaubare Stelle in einer Wohnstube (house_room.gd): Tür oder Platz für ein Möbelstück.

var kind := ""
var room: Node3D


func get_prompt() -> String:
	if kind == "door":
		return "[E] Go outside"
	var it: String = room.house.furn().get(kind, "") if is_instance_valid(room.house) else ""
	return "%s\n[E] Furnish and upgrade" % (Game.item_name(it) if it != "" else tr("Empty place: %s") % tr(kind))


func interact(p: Node) -> void:
	if kind == "door":
		room.leave()
	elif p.get("hud") and is_instance_valid(room.house):
		p.hud.open_building(room.house)
