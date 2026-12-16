extends StaticBody3D
## Truhe in einer Ruine: enthält Material und manchmal einen Bauplan.
## Jeder Spieler kann jede Truhe einmal für sich öffnen (Game.opened_chests gehört zum Spielstand des Spielers).

var loot: Dictionary = {}
var blueprint := ""
var lid: Node3D
var _lid_open := false


func _ready() -> void:
	add_to_group("chests")


func key() -> String:
	return "%d,%d" % [roundi(global_position.x), roundi(global_position.z)]


## Hat dieser Spieler sie schon geplündert?
func is_open() -> bool:
	return Game.opened_chests.has(key())


func _show_lid() -> void:
	if _lid_open or lid == null:
		return
	_lid_open = true
	create_tween().tween_property(lid, "rotation:x", -1.9, 0.4)


func get_prompt() -> String:
	if is_open():
		_show_lid()
		return ""
	return "[E] Open chest"


func interact(_player: Node) -> void:
	if is_open():
		return
	Game.opened_chests.append(key())
	var got := loot.duplicate()
	if got.has("gold"):   # Spielregel Belohnungen
		got.gold = roundi(got.gold * Game.rule("gold"))
	Net.world().drop_items(global_position + Vector3.UP * 0.8, got)   # die Beute springt heraus
	var found := []
	for bp in blueprint.split(",", false):   # auch mehrere Baupläne, durch Komma getrennt
		if Game.unlock_blueprint(bp.strip_edges()):
			found.append(Game.blueprint_title(bp.strip_edges()))
	if not found.is_empty():
		Game.announce("New blueprint: %s" % ", ".join(found))
	else:
		Game.announce("Chest looted!")
	if has_meta("ambush"):   # Pyramide: Hinterhalt (im Mehrspieler erzeugt ihn der Host)
		var a: Array = get_meta("ambush")
		if Net.is_client():
			Net.ambush.rpc_id(1, a[0], a[1], global_position)
		else:
			Net.world().chest_ambush(a[0], a[1], global_position, true)
	_show_lid()
