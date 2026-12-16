extends SceneTree
## Rahmen des Spielers (assets/ui/Skilltree_Rahmen_src.png) -> assets/ui/tree_frame.png:
## grauer Hintergrund innen wird durchsichtig, außen dunkel wie die Kopfzeile (dort soll der Baum nicht durchscheinen).
const OUTSIDE := Color(0.1, 0.075, 0.05, 1.0)


func _gray(c: Color) -> bool:
	return c.s < 0.16 and c.v > 0.42


func _fill(img: Image, seen: PackedByteArray, seeds: Array, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var stack: Array = seeds.duplicate()
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or seen[p.x + p.y * w] == 1:
			continue
		seen[p.x + p.y * w] = 1
		if not _gray(img.get_pixelv(p)):
			continue
		img.set_pixelv(p, col)
		stack.append(p + Vector2i.RIGHT)
		stack.append(p + Vector2i.LEFT)
		stack.append(p + Vector2i.UP)
		stack.append(p + Vector2i.DOWN)


func _init() -> void:
	var img := Image.load_from_file("res://assets/ui/Skilltree_Rahmen_src.png")
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	_fill(img, seen, [Vector2i(w / 2, h / 2)], Color(0, 0, 0, 0))
	var edge := []
	for x in w:
		edge.append(Vector2i(x, 0))
		edge.append(Vector2i(x, h - 1))
	for y in h:
		edge.append(Vector2i(0, y))
		edge.append(Vector2i(w - 1, y))
	_fill(img, seen, edge, OUTSIDE)
	for y in h:   # Reste außerhalb des Rahmens dunkel, mitten im Feld durchsichtig
		for x in w:
			if x < 66 or x > 1280 or y > 722 or (y < 68 and (x < 425 or x > 918)):
				if img.get_pixel(x, y).s < 0.3 or y < 60 and (x < 425 or x > 918):
					img.set_pixel(x, y, OUTSIDE)
			elif x > 250 and x < 1095 and y > 185 and y < 625:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	img = img.get_region(Rect2i(66, 28, 1215, 695))   # Rand außen weg: der Rahmen reicht bis an den Bildrand
	img.save_png("res://assets/ui/tree_frame.png")
	print("frame done ", img.get_width(), "x", img.get_height())
	quit()
