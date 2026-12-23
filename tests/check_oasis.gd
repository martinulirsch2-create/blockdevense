extends Node
## Oasen: neue Welt hat zwei, ein alter Spielstand behält seine Seen und bekommt Palmen nur dort, wo nichts gebaut ist.
func _ready() -> void:
	var a := await _world({})
	var save: Dictionary = a.save_data()
	var pos := _palms(a)
	var lakes: Array = a.lakes.map(func(l): return l.name)
	print("TEST ", "OK   " if save.oasis and pos.size() > 10 else "FAIL ", "neue Welt: ", pos.size(), " Palmen, ", lakes)
	a.free()
	var b := await _world(save.duplicate(true))
	print("TEST ", "OK   " if _palms(b) == pos else "FAIL ", "geladen: gleiche Palmen (", _palms(b).size(), ")")
	b.free()
	save.erase("oasis")
	var at: Vector3 = pos[0]
	save.structures = [{"id": "torch", "cell": Vector3i(floori(at.x), roundi(at.y), floori(at.z)), "rot": 0, "hp": 10.0}]
	var c := await _world(save)
	var near := _palms(c).filter(func(q): return Vector2(q.x - at.x, q.z - at.z).length() < 3.9)
	print("TEST ", "OK   " if near.is_empty() and not c.lakes.any(func(l): return l.name.begins_with("Oasis")) and c.lakes.size() <= lakes.size() else "FAIL ", "alter Spielstand: ", c.lakes.size(), " Seen, ", _palms(c).size(), " Palmen, neben dem Bau ", near.size())
	get_tree().quit()


func _world(save: Dictionary) -> Node3D:
	Game.reset()
	Game.load_pending = not save.is_empty()
	Game.load_data = save
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(0.5).timeout
	m.autosave_t = -1e9
	return m


func _palms(m: Node3D) -> Array:
	var out := []
	for b in get_tree().get_nodes_in_group("palms"):
		if m.is_ancestor_of(b):
			out.append(b.global_position.snappedf(0.01))
	return out
