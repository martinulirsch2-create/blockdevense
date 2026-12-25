extends SceneTree
## Schneidet den blassen Freistellrand der Blüten in assets/textures/blossoms.png weg (nach tools/make_blossoms.py laufen lassen).
## godot --headless --path . -s tools/trim_blossoms.gd
const CELLS := [2, 5, 6]   # Löwenzahn, Butterblume, Ringelblume: kräftige Farbe, der Rand ist blass

func _init() -> void:
	var path := "res://assets/textures/blossoms.png"
	var im := Image.load_from_file(ProjectSettings.globalize_path(path))
	im.convert(Image.FORMAT_RGBA8)
	for cell in CELLS:
		var todo: Array[Vector2i] = []
		var seen := {}
		for x in 128:
			for y in 128:
				if im.get_pixel(cell * 128 + x, y).a < 0.3 or x in [0, 127] or y in [0, 127]:
					todo.append(Vector2i(x, y))
					seen[Vector2i(x, y)] = true
		while not todo.is_empty():   # von außen nach innen, bis kräftige Farbe kommt
			var p: Vector2i = todo.pop_back()
			var c := im.get_pixel(cell * 128 + p.x, p.y)
			im.set_pixel(cell * 128 + p.x, p.y, Color(c, 0.0))
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = p + d
				if seen.has(q) or q.x < 0 or q.y < 0 or q.x > 127 or q.y > 127:
					continue
				var k := im.get_pixel(cell * 128 + q.x, q.y)
				if k.s < 0.8 or k.v < 0.62:
					seen[q] = true
					todo.append(q)
	im.save_png(ProjectSettings.globalize_path(path))
	quit()
