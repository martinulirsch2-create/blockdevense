extends SceneTree
## Baut aus den zwei Gemini-Bildern (voller / leerer Brotkorb mit Flasche auf dem Regal) die HUD-Ebenen:
##   assets/ui/needs2_back.png  – leerer Korb, Flasche, Regal (Hintergrund ausgeschnitten, Zahlen übermalt)
##   assets/ui/needs2_bread.png – nur die Brote (Unterschied voll/leer)
##   assets/ui/needs2_front.png – wie back, aber wo Brot liegt durchsichtig (Korbrand liegt davor)
## Start: Godot --headless --path . -s tools/make_needs_ui.gd

const FULL := "res://assets/models/Gemini_Generated_Image_snveussnveussnve.png"
const EMPTY := "res://assets/models/Gemini_Generated_Image_46eg9h46eg9h46eg.png"
const OUT_W := 420   # Breite der Ausgabe (wird im HUD verkleinert gezeichnet)


func _init() -> void:
	var full := Image.load_from_file(ProjectSettings.globalize_path(FULL))
	var empty := Image.load_from_file(ProjectSettings.globalize_path(EMPTY))
	full.convert(Image.FORMAT_RGBA8)
	empty.convert(Image.FORMAT_RGBA8)
	for im in [full, empty]:
		_erase_text(im)
	var w := full.get_width()
	var h := full.get_height()
	# Hintergrund: von den Rändern aus über graue, ungesättigte Pixel fluten (die dunkle Kontur hält auf)
	var bg_f := _flood_bg(full)
	var bg_e := _flood_bg(empty)
	var back := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bread := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var front := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var i := x + y * w
			var ce := empty.get_pixel(x, y)
			var cf := full.get_pixel(x, y)
			var e_in := not bg_e[i]
			var f_in := not bg_f[i]
			var diff := absf(ce.r - cf.r) + absf(ce.g - cf.g) + absf(ce.b - cf.b)
			var is_bread := f_in and x < 700 and y < 420 and (diff > 0.28 or not e_in)
			if e_in:
				back.set_pixel(x, y, Color(ce.r, ce.g, ce.b, 1.0))
				if not is_bread:
					front.set_pixel(x, y, Color(ce.r, ce.g, ce.b, 1.0))
			if is_bread:
				bread.set_pixel(x, y, Color(cf.r, cf.g, cf.b, 1.0))
	# Zuschnitt auf den Inhalt (beide Bilder gemeinsam)
	var r := back.get_used_rect().merge(bread.get_used_rect())
	r = r.grow(4).intersection(Rect2i(0, 0, w, h))
	var oh := roundi(OUT_W * float(r.size.y) / r.size.x)
	for pair in [[back, "back"], [bread, "bread"], [front, "front"]]:
		var im: Image = pair[0].get_region(r)
		_soften_edges(im)
		im.resize(OUT_W, oh, Image.INTERPOLATE_LANCZOS)
		im.save_png("res://assets/ui/needs2_%s.png" % pair[1])
	var k := float(OUT_W) / r.size.x
	print("NEEDS2 crop=", r, " out=", Vector2i(OUT_W, oh), " k=", k)
	# wichtige Punkte (Ausgabepixel): Flaschenmitte/-radius, Mitte des Korbschilds, Flaschenzahl
	print("NEEDS2 flask_c=", (Vector2(868, 442) - Vector2(r.position)) * k, " flask_r=", 178.0 * k)
	print("NEEDS2 plate_c=", (Vector2(352, 552) - Vector2(r.position)) * k, " basket_c=", (Vector2(345, 330) - Vector2(r.position)) * k)
	quit()


## Eingebrannte Prozentzahlen übermalen: Schild am Korb mit Holz von links daneben,
## Zahl in der Flasche mit einem senkrechten Verlauf aus dem Wasser darüber und darunter.
func _erase_text(im: Image) -> void:
	# Korbschild: Text etwa x 232..470, y 505..600; sauberes Holz x 130..230
	for y in range(500, 604):
		for x in range(232, 478):
			var sx := 130 + (x - 232) % 100
			im.set_pixel(x, y, im.get_pixel(sx, y))
	# Flasche: Text etwa x 760..968, y 398..482
	for x in range(756, 972):
		var top := im.get_pixel(x, 392)
		var bot := im.get_pixel(x, 490)
		for y in range(393, 490):
			im.set_pixel(x, y, top.lerp(bot, float(y - 392) / 98.0))


func _is_bgish(c: Color) -> bool:
	var mx := maxf(c.r, maxf(c.g, c.b))
	var mn := minf(c.r, minf(c.g, c.b))
	return mx - mn < 0.09 and mx > 0.42


func _flood_bg(im: Image) -> PackedByteArray:
	var w := im.get_width()
	var h := im.get_height()
	var bg := PackedByteArray()
	bg.resize(w * h)
	var stack: Array[int] = []
	for x in w:
		stack.append(x)
		stack.append(x + (h - 1) * w)
	for y in h:
		stack.append(y * w)
		stack.append(w - 1 + y * w)
	while not stack.is_empty():
		var i: int = stack.pop_back()
		if bg[i] == 1:
			continue
		var x := i % w
		var y := i / w
		if not _is_bgish(im.get_pixel(x, y)):
			continue
		bg[i] = 1
		if x > 0: stack.append(i - 1)
		if x < w - 1: stack.append(i + 1)
		if y > 0: stack.append(i - w)
		if y < h - 1: stack.append(i + w)
	return bg


## Kante: Pixel mit durchsichtigem Nachbarn halb durchsichtig (weniger Treppen nach dem Verkleinern).
func _soften_edges(im: Image) -> void:
	var w := im.get_width()
	var h := im.get_height()
	var src: Image = im.duplicate()
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var c: Color = src.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var n := 0
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if src.get_pixel(x + o.x, y + o.y).a < 0.5:
					n += 1
			if n > 0:
				c.a = 1.0 - n * 0.2
				im.set_pixel(x, y, c)
