extends StaticBody3D
## Truhe in einer Ruine: enthält Material und manchmal einen Bauplan.

var loot: Dictionary = {}
var blueprint := ""
var opened := false
var lid: Node3D


func get_prompt() -> String:
	return "" if opened else "[E] Truhe öffnen"


func interact(_player: Node) -> void:
	if opened:
		return
	opened = true
	var lines := []
	for id in loot:
		if id == "gold":
			Game.add_money(loot[id])
			lines.append("+%d Gold" % loot[id])
			continue
		Game.add_item(id, loot[id])
		lines.append("+%d %s" % [loot[id], Game.item_name(id)])
	for l in lines:
		Game.notify(l)
	if blueprint != "" and Game.unlock_blueprint(blueprint):
		Game.announce("Bauplan gefunden: %s\n(F: Baumenü)" % Game.BLUEPRINTS[blueprint].name)
	else:
		Game.announce("Truhe geplündert!")
	if lid:
		var tw := create_tween()
		tw.tween_property(lid, "rotation:x", -1.9, 0.4)
