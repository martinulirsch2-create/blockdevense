extends SceneTree
## Symbole aus den Bildern des Nutzers (grauer Hintergrund) -> assets/icons/coal.png, cobble.png, stone_tip.png (128 px).
## Hintergrund: vom Rand her flächig füllen, solange die Farbe hellgrau und ungesättigt ist (Umriss/Gegenstand stoppt).
func _init() -> void:
	var coal := _load("res://assets/models/Kohleicon.png")
	_save(_cut(coal), "coal")
	var both := _load("res://assets/models/Pfeilspitze_und_Pflasterstein.png")
	var w := both.get_width()
	_save(_cut(both.get_region(Rect2i(0, 0, w / 2, both.get_height()))), "cobble")
	_save(_cut(both.get_region(Rect2i(w / 2, 0, w - w / 2, both.get_height()))), "stone_tip")
	quit()


func _load(path: String) -> Image:
	var img := Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	return img


func _bg(c: Color) -> bool:
	return c.s < 0.16 and c.v > 0.42


func _cut(img: Image) -> Image:
	var sz := img.get_size()
	var mark := PackedByteArray()
	mark.resize(sz.x * sz.y)
	var stack: Array[Vector2i] = []
	for x in sz.x:
		stack.append(Vector2i(x, 0)); stack.append(Vector2i(x, sz.y - 1))
	for y in sz.y:
		stack.append(Vector2i(0, y)); stack.append(Vector2i(sz.x - 1, y))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= sz.x or p.y >= sz.y:
			continue
		var i := p.y * sz.x + p.x
		if mark[i] == 1 or not _bg(img.get_pixelv(p)):
			continue
		mark[i] = 1
		stack.append(p + Vector2i.RIGHT); stack.append(p + Vector2i.LEFT); stack.append(p + Vector2i.DOWN); stack.append(p + Vector2i.UP)
	for y in sz.y:
		for x in sz.x:
			if mark[y * sz.x + x] == 1:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:   # Randpixel neben Hintergrund halb durchsichtig (weicher Umriss)
				var n := 0
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < sz.x and q.y < sz.y and mark[q.y * sz.x + q.x] == 1:
						n += 1
				if n > 0:
					var c := img.get_pixel(x, y)
					c.a = 1.0 - n * 0.2
					img.set_pixel(x, y, c)
	var r := img.get_used_rect()
	var side := maxi(r.size.x, r.size.y)
	var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
	sq.blit_rect(img, r, Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
	return sq


func _save(img: Image, id: String) -> void:
	img.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://assets/icons/%s.png" % id)
	print("ICON ", id)
