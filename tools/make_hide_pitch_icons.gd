extends SceneTree
## Fell- und Pech-Symbol aus assets/models/Fell_und_Pech.png (grauer Hintergrund) -> assets/icons/hide.png, pitch.png (128 px).
## Hintergrund: graue, nicht dunkle Pixel, die mit dem Rand verbunden sind (Füllung vom Rand aus).
func _bg(c: Color) -> bool:
	return c.s < 0.16 and c.v > 0.38


func _init() -> void:
	var img := Image.load_from_file("res://assets/models/Fell_und_Pech.png")
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack: Array[Vector2i] = []
	for x in w:
		stack.append(Vector2i(x, 0)); stack.append(Vector2i(x, h - 1))
	for y in h:
		stack.append(Vector2i(0, y)); stack.append(Vector2i(w - 1, y))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or seen[p.y * w + p.x]:
			continue
		if not _bg(img.get_pixelv(p)):
			continue
		seen[p.y * w + p.x] = 1
		img.set_pixelv(p, Color(0, 0, 0, 0))
		stack.append(p + Vector2i.RIGHT); stack.append(p + Vector2i.LEFT); stack.append(p + Vector2i.DOWN); stack.append(p + Vector2i.UP)
	# weicher Rand: Pixel neben dem Hintergrund halb durchsichtig
	var out := img.duplicate()
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if seen[y * w + x]:
				continue
			var n := int(seen[y * w + x - 1]) + int(seen[y * w + x + 1]) + int(seen[(y - 1) * w + x]) + int(seen[(y + 1) * w + x])
			if n > 0:
				var c := img.get_pixel(x, y)
				c.a = 1.0 - n * 0.22
				out.set_pixel(x, y, c)
	for p in [["hide", Rect2i(0, 0, w / 2, h)], ["pitch", Rect2i(w / 2, 0, w - w / 2, h)]]:
		var half: Image = out.get_region(p[1])
		var r: Rect2i = half.get_used_rect()
		var side := maxi(r.size.x, r.size.y)
		var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
		sq.blit_rect(half, r, Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
		sq.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		sq.save_png("res://assets/icons/%s.png" % p[0])
		print("ICON ", p[0], " ", r)
	quit()
