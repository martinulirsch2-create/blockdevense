extends RefCounted
## Wache Gegner, je Bild einmal für alle gesammelt: in der Welt schlafen Hunderte Wächter, und jeder Gegner und jeder Arbeiter
## ging in jedem Schritt die ganze Liste durch (halbierte die Bildrate).

static var _key := -1
static var _list: Array = []
static var _map := {}
static var _map_key := -1


static func awake(tree: SceneTree) -> Array:
	# Physikschritt, Bild und Abschnitt: nach jedem räumt Godot gelöschte Gegner weg, die sonst noch in der Liste stünden
	var k := (Engine.get_physics_frames() * 100003 + Engine.get_process_frames()) * 2 + int(Engine.is_in_physics_frame())
	if k != _key:
		_key = k
		_list = tree.get_nodes_in_group("enemies").filter(func(e): return e.process_mode != Node.PROCESS_MODE_DISABLED and not e.at_peace() and not e.minds_own())
	return _list


## Feld von 1 m -> Orte der Gegner darin.
static func crowd(tree: SceneTree) -> Dictionary:
	var n := Engine.get_physics_frames()
	if n != _map_key:
		_map_key = n
		_map = {}
		for o in awake(tree):
			var p: Vector3 = o.global_position
			var c := Vector2i(floori(p.x), floori(p.z))
			if _map.has(c):
				_map[c].append(p)
			else:
				_map[c] = [p]
	return _map
