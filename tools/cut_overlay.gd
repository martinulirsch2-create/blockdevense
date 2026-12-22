extends SceneTree
## Schneidet die HUD-Teile aus den beiden Overlay-Bildern (mit/ohne Erfahrungsflasche) aus: assets/ui/ov_*.png.
## Aufruf: godot --headless --path . --script tools/cut_overlay.gd
const SRC := "res://assets/models/Overlay_%s_xpflasche.png"
const PARTS := {"parchment": Rect2i(4, 2, 210, 113), "compass": Rect2i(320, 4, 689, 49),
	"slot": Rect2i(236, 617, 87, 87), "minimap": Rect2i(1098, 512, 214, 212), "left_mit": Rect2i(0, 450, 275, 275)}


func _init() -> void:
	var mit := _load("mit")
	for n in PARTS:
		var img := mit.get_region(PARTS[n])
		if n == "compass":   # aufgemalte Buchstaben und Striche weg: das Spiel zeichnet sie selbst, je nach Blickrichtung
			for r in [[56, 22], [104, 10], [133, 34], [187, 10], [218, 32], [269, 10], [297, 36], [352, 10], [384, 32], [435, 10], [465, 34], [517, 10], [549, 30], [600, 10], [631, 32]]:
				var a: int = r[0]
				var w: int = r[1]
				for y in range(12, 39):
					var l := img.get_pixel(a - 1, y)
					var e := img.get_pixel(a + w, y)
					for x in w:
						img.set_pixel(a + x, y, l.lerp(e, float(x + 1) / (w + 1)))
		_save(n, img)
		if n == "slot":   # gewähltes Feld: derselbe Rahmen in Gold
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					var rim: bool = mini(mini(x, y), mini(86 - x, 86 - y)) < 11
					var v := c.get_luminance()
					img.set_pixel(x, y, Color(minf(1, v * 2.6 + 0.16), minf(1, v * 2.0 + 0.09), v * 0.9 + 0.02, c.a) if rim else Color(c.r + 0.1, c.g + 0.07, c.b + 0.02, c.a))
			_save("slot_sel", img)
	_save("left_ohne", _load("ohne").get_region(PARTS.left_mit))
	quit()


func _load(n: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC % n))
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():   # unsichtbare Reste des Hintergrunds
		for x in img.get_width():
			if img.get_pixel(x, y).a < 0.03:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return img


func _save(n: String, img: Image) -> void:
	img.save_png("res://assets/ui/ov_%s.png" % n)
	print("CUT ", n, " ", img.get_size())
