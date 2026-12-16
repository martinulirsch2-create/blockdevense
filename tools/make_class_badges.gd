extends SceneTree
## Klassenabzeichen (assets/ui/class_<id>.png, 128 px): rundes Medaillon aus dem Buch des Wissens,
## mit Rand in der Klassenfarbe. Aufruf: godot --headless --path . -s tools/make_class_badges.gd
const BADGES := {"krieger": [Vector2(313, 303), Color(0.86, 0.15, 0.15)], "schuetze": [Vector2(418, 372), Color(0.09, 0.64, 0.29)],
	"bauer": [Vector2(313, 720), Color(0.85, 0.47, 0.02)], "gelehrter": [Vector2(312, 512), Color(0.01, 0.52, 0.78)]}
func _init():
	var book: Image = load("res://assets/models/Skilltree_Buch.png").get_image()
	book.decompress()
	book.convert(Image.FORMAT_RGBA8)
	for id in BADGES:
		var c: Vector2 = BADGES[id][0]
		var col: Color = BADGES[id][1]
		var out := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var d := Vector2(x - 63.5, y - 63.5).length()
				if d > 63.0:
					continue
				if d > 52.0:   # Rand in Klassenfarbe, außen dunkler
					var k := (d - 52.0) / 11.0
					out.set_pixel(x, y, col.lerp(Color(0.12, 0.07, 0.03), k * 0.6))
					continue
				var src := c + Vector2(x - 63.5, y - 63.5) * (36.0 / 52.0)
				out.set_pixel(x, y, book.get_pixelv(Vector2i(src)))
		out.save_png("res://assets/ui/class_%s.png" % id)
	# Magier: kein Bild im Buch – Arkanstab-Symbol auf dunklem Pergament, Rand violett
	var wand: Image = Image.load_from_file("res://assets/icons/wand_arcane.png")
	wand.convert(Image.FORMAT_RGBA8)
	wand.resize(92, 92, Image.INTERPOLATE_LANCZOS)
	var col := Color(0.58, 0.3, 0.9)
	var mg := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var d := Vector2(x - 63.5, y - 63.5).length()
			if d > 63.0:
				continue
			if d > 52.0:
				mg.set_pixel(x, y, col.lerp(Color(0.12, 0.07, 0.03), (d - 52.0) / 11.0 * 0.6))
				continue
			var bg := Color(0.2, 0.13, 0.22).lerp(Color(0.42, 0.3, 0.5), 1.0 - d / 52.0)   # violetter Schein zur Mitte
			var wx := x - 18
			var wy := y - 18
			if wx >= 0 and wy >= 0 and wx < 92 and wy < 92:
				var w := wand.get_pixel(wx, wy)
				bg = bg.lerp(Color(w.r, w.g, w.b), w.a)
			mg.set_pixel(x, y, bg)
	mg.save_png("res://assets/ui/class_magier.png")
	print("ok")
	quit()
