extends SceneTree
## Hauptmenü-Knöpfe aus assets/models/Hauptmenü_Buttons.png (5 Tafeln auf grauem Grund) ->
## assets/ui/menu_btn_0..4.png: Grau wird durchsichtig, der Schlagschatten bleibt als weicher dunkler Rand.
## Aufruf: godot --headless --path . -s tools/cut_menu_buttons.gd


static func _soft(c: Color) -> bool:
	return c.s < 0.16 and c.v > 0.36


func _init() -> void:
	var img := Image.load_from_file("res://assets/models/Hauptmenü_Buttons.png")
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack: Array[Vector2i] = []
	for x in w:
		stack.append(Vector2i(x, 0))
		stack.append(Vector2i(x, h - 1))
	for y in h:
		stack.append(Vector2i(0, y))
		stack.append(Vector2i(w - 1, y))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or seen[p.y * w + p.x]:
			continue
		if not _soft(img.get_pixelv(p)):
			continue
		seen[p.y * w + p.x] = 1
		stack.append_array([p + Vector2i.LEFT, p + Vector2i.RIGHT, p + Vector2i.UP, p + Vector2i.DOWN])
	var out := img.duplicate()
	for y in h:
		for x in w:
			if seen[y * w + x]:   # Grund: hell -> durchsichtig, dunkler (Schatten) -> halbdurchsichtiges Schwarz
				var v := img.get_pixel(x, y).v
				out.set_pixel(x, y, Color(0, 0, 0, clampf((0.56 - v) / 0.22, 0.0, 0.75)))
	# Tafeln = Zeilen mit festem Inhalt
	var rows: Array = []
	var inside := false
	var y0 := 0
	for y in h:
		var solid := 0
		for x in range(0, w, 4):
			if not seen[y * w + x]:
				solid += 1
		var on := solid > w / 16
		if on and not inside:
			y0 = y
		if not on and inside and y - y0 > 40:   # dünne Streifen (Kratzer im Grund) zählen nicht
			rows.append([y0, y])
		inside = on
	print("ROWS ", rows)
	for i in rows.size():
		var r: Array = rows[i]
		var xa := w
		var xb := 0
		for y in range(r[0], r[1]):
			for x in w:
				if not seen[y * w + x]:
					xa = mini(xa, x)
					xb = maxi(xb, x)
		var pad := 6
		var rect := Rect2i(maxi(xa - pad, 0), maxi(r[0] - pad, 0), mini(xb + pad, w - 1) - maxi(xa - pad, 0), mini(r[1] + pad, h) - maxi(r[0] - pad, 0))
		out.get_region(rect).save_png("res://assets/ui/menu_btn_%d.png" % i)
		print("BTN ", i, " ", rect)
	quit()
