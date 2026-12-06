extends StaticBody3D
## Truhe in einer Ruine: enthält Material und manchmal einen Bauplan.

var loot: Dictionary = {}
var blueprint := ""
var opened := false
var lid: Node3D


func _ready() -> void:
	add_to_group("chests")


## Mehrspieler: ein Mitspieler hat die Truhe schon geplündert.
func open_quiet() -> void:
	if opened:
		return
	opened = true
	if lid:
		create_tween().tween_property(lid, "rotation:x", -1.9, 0.4)


func get_prompt() -> String:
	return "" if opened else "[E] Truhe öffnen"


func interact(_player: Node) -> void:
	if opened:
		return
	opened = true
	Net.send("chest", [global_position])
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
	var found := []
	for bp in blueprint.split(",", false):   # auch mehrere Baupläne, durch Komma getrennt
		if Game.unlock_blueprint(bp.strip_edges()):
			found.append(Game.blueprint_title(bp.strip_edges()))
	if not found.is_empty():
		Game.announce("Neue Blaupause: %s" % ", ".join(found))
	else:
		Game.announce("Truhe geplündert!")
	if lid:
		var tw := create_tween()
		tw.tween_property(lid, "rotation:x", -1.9, 0.4)
