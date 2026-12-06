extends Node
## Höhlen: wo liegen sehr hohe Säulen (= Klippen)?
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	for m in main.mines:
		var bad := []
		for q in m.cells:
			if q in m.hall:
				continue
			var span: int = m.cells[q].y - m.cells[q].x
			if span > 7:
				var r := Vector2(q).distance_to(Vector2(m.hall[m.hall.size() / 2]))
				bad.append([span, m.index.get(q, -1), snappedf(r, 0.1)])
		bad.sort()
		print("TEST mine path=", m.path.size(), " bad=", bad.size(), " worst=", bad.slice(-6))
	get_tree().quit()
