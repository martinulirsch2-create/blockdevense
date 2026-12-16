extends SceneTree
## Minimap-Rahmen (assets/models/Minimap.png, grauer Hintergrund) -> assets/ui/minimap_frame.png:
## grauer Hintergrund außen und innen (vom Rand und von der Mitte aus erreichbar) wird durchsichtig, 512 px.
## Aufruf: godot --headless --path . -s tools/cut_minimap.gd


static func _bg(c: Color) -> bool:
	return c.s < 0.2 and c.v > 0.47


func _init() -> void:
	var img := Image.load_from_file("res://assets/models/Minimap.png")
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack: Array[Vector2i] = [Vector2i(0, 0), Vector2i(w - 1, 0), Vector2i(0, h - 1), Vector2i(w - 1, h - 1), Vector2i(w / 2, h / 2 + 20)]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or seen[p.y * w + p.x]:
			continue
		if not _bg(img.get_pixelv(p)):
			continue
		seen[p.y * w + p.x] = 1
		stack.append_array([p + Vector2i.LEFT, p + Vector2i.RIGHT, p + Vector2i.UP, p + Vector2i.DOWN])
	var out := img.duplicate()
	for y in h:
		for x in w:
			if seen[y * w + x]:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
			else:   # weicher Rand: Pixel neben Hintergrund halb durchsichtig
				var n := 0
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and seen[q.y * w + q.x]:
						n += 1
				if n > 0:
					var c := img.get_pixel(x, y)
					c.a = 1.0 - n * 0.2
					out.set_pixel(x, y, c)
	# Öffnung vermessen: waagerecht/senkrecht durch die Mitte
	var cy := h / 2 + 20
	var x0 := w / 2
	while x0 > 0 and seen[cy * w + x0 - 1]:
		x0 -= 1
	var x1 := w / 2
	while x1 < w - 1 and seen[cy * w + x1 + 1]:
		x1 += 1
	var y0 := cy
	while y0 > 0 and seen[(y0 - 1) * w + w / 2]:
		y0 -= 1
	var y1 := cy
	while y1 < h - 1 and seen[(y1 + 1) * w + w / 2]:
		y1 += 1
	print("HOLE x ", x0, "..", x1, " y ", y0, "..", y1, "  (senkrecht stört das N-Schild; hud.gd nutzt einen rundum eingemessenen Kreis)")
	out.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	out.save_png("res://assets/ui/minimap_frame.png")
	print("CUT minimap DONE")
	quit()
