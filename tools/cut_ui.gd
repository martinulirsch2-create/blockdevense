extends SceneTree
## Schneidet die HUD-Teile und das Ladebild aus den fertigen Vorlagen (assets/ui/vorlage) aus:
## weißer Hintergrund wird durchsichtig, eingemalte Texte/Zahlen werden übermalt.
## Aufruf: godot --headless --path . --script tools/cut_ui.gd

const SRC := "res://assets/ui/vorlage/"
const OUT := "res://assets/ui/"


func _init() -> void:
	var hud := Image.load_from_file(SRC + "hud_vorlage.png")
	hud.convert(Image.FORMAT_RGBA8)
	_parchment(hud)
	_compass(hud)
	_needs(hud)
	_orb(hud)
	_slots(hud)
	_loading()
	print("CUT_UI DONE")
	quit()


# ---------------------------------------------------------------- Hilfen
## Weißen Hintergrund, der vom Rand aus erreichbar ist, durchsichtig machen (weiche Schatten bleiben halbdurchsichtig).
static func clear_white(img: Image, limit := 0.8) -> void:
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
		var c := img.get_pixelv(p)
		if minf(c.r, minf(c.g, c.b)) < limit:
			continue
		seen[p.y * w + p.x] = 1
		var a := 1.0 - minf(c.r, minf(c.g, c.b))   # Farbe-zu-Alpha gegen Weiß
		a = clampf(a * 1.6, 0.0, 1.0)
		if a < 0.03:
			img.set_pixelv(p, Color(0, 0, 0, 0))
		else:
			var k := 1.0 - a
			img.set_pixelv(p, Color(clampf((c.r - k) / a, 0, 1), clampf((c.g - k) / a, 0, 1), clampf((c.b - k) / a, 0, 1), a))
		stack.append(p + Vector2i.RIGHT)
		stack.append(p + Vector2i.LEFT)
		stack.append(p + Vector2i.DOWN)
		stack.append(p + Vector2i.UP)


## Rechteck zeilenweise zwischen dem linken und rechten Nachbarpixel überblenden (Text weg).
static func erase_h(img: Image, r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		var a := img.get_pixel(r.position.x - 1, y)
		var b := img.get_pixel(r.end.x, y)
		for x in range(r.position.x, r.end.x):
			img.set_pixel(x, y, a.lerp(b, float(x - r.position.x + 1) / (r.size.x + 1)))


## Rechteck spaltenweise zwischen oberem und unterem Nachbarpixel überblenden.
static func erase_v(img: Image, r: Rect2i) -> void:
	for x in range(r.position.x, r.end.x):
		var a := img.get_pixel(x, r.position.y - 1)
		var b := img.get_pixel(x, r.end.y)
		for y in range(r.position.y, r.end.y):
			img.set_pixel(x, y, a.lerp(b, float(y - r.position.y + 1) / (r.size.y + 1)))


func _save(img: Image, name: String) -> void:
	img.save_png(OUT + name)
	print("CUT ", name, " ", img.get_size())


# ---------------------------------------------------------------- Teile
## Pergament oben links: Text weg, indem die textfreie rechte Hälfte nach links gespiegelt wird.
func _parchment(hud: Image) -> void:
	var img := hud.get_region(Rect2i(0, 0, 218, 112))
	var src := img.duplicate()
	for x in 125:
		var sx := 125 + int((125 - x) * 75.0 / 125.0)   # gespiegelt und gestreckt: keine Naht
		for y in img.get_height():
			img.set_pixel(x, y, src.get_pixel(sx, y))
	clear_white(img)
	_save(img, "parchment.png")


## Kompassleiste: Buchstaben, Striche und Marken weg, das saubere Stück dazwischen wird gekachelt.
func _compass(hud: Image) -> void:
	var img := hud.get_region(Rect2i(236, 0, 574, 44))
	var src := img.duplicate()
	var s0 := 466 - 236   # glattes Stück ohne Risse und Striche
	var s1 := 500 - 236
	for span in [[278, 307], [321, 725], [738, 766]]:
		for x in range(span[0] - 236, span[1] - 236):
			var k := posmod(x, s1 - s0)
			var sx := s0 + (k if (x / (s1 - s0)) % 2 == 0 else (s1 - s0 - 1 - k))   # abwechselnd gespiegelt: keine harten Nähte
			for y in 44:
				img.set_pixel(x, y, src.get_pixel(sx, y))
	clear_white(img)
	_save(img, "compass.png")


## Regal mit Essensflasche und Wasserflasche: Prozentzahlen weg, Wasserflasche innen leer.
func _needs(hud: Image) -> void:
	var r := Rect2i(8, 350, 156, 85)
	var img := hud.get_region(r)
	erase_h(img, Rect2i(Vector2i(37, 405) - r.position, Vector2i(35, 14)))   # „51 %“ auf dem Schild
	erase_h(img, Rect2i(Vector2i(104, 391) - r.position, Vector2i(32, 15)))   # „17 %“ auf der Wasserflasche
	clear_white(img)
	# roten Warnschein um die Wasserflasche entfernen (das Spiel malt ihn selbst, wenn es knapp wird)
	var fc := Vector2(112, 48)
	for y in 58:
		for x in img.get_width():
			var d := Vector2(x, y).distance_to(fc)
			var neck := x >= 104 and x <= 120 and y < 34
			if d > 19.0 and d < 42.0 and x > 82 and not neck:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif x > 82 and y >= 18 and (d <= 19.0 or neck):   # Glas ohne roten Schimmer
				var c := img.get_pixel(x, y)
				var l := c.get_luminance()
				img.set_pixel(x, y, Color(c.lerp(Color(l * 0.95, l * 1.0, l * 1.08), 0.8), c.a))
	_save(img, "needs.png")


## Lebenskugel mit Runenring: „100“ weg.
func _orb(hud: Image) -> void:
	var r := Rect2i(8, 433, 150, 147)
	var img := hud.get_region(r)
	erase_v(img, Rect2i(Vector2i(57, 492) - r.position, Vector2i(50, 25)))
	clear_white(img)
	_save(img, "orb.png")


## Hotbar-Felder (Gold = ausgewählt, Eisen = normal): Ziffer oben links weg.
func _slots(hud: Image) -> void:
	for s in [["slot_selected.png", Rect2i(178, 496, 74, 73), Rect2i(184, 502, 11, 14)], ["slot.png", Rect2i(255, 496, 74, 73), Rect2i(262, 502, 10, 14)]]:
		var img := hud.get_region(s[1])
		erase_h(img, Rect2i(s[2].position - s[1].position, s[2].size))
		clear_white(img)
		_save(img, s[0])


## Ladebild: Balken leer machen (leeres Holz kacheln) und die goldene Füllung als eigenes Bild.
func _loading() -> void:
	var src := Image.load_from_file(SRC + "ladebild_vorlage.png")
	src.convert(Image.FORMAT_RGBA8)
	var fill := src.get_region(Rect2i(147, 690, 348, 46))
	_save(fill, "loading_fill.png")
	var img := src.duplicate()
	var t0 := 660
	var t1 := 840
	for x in range(145, 655):
		var sx: int
		if x < 156:
			sx = 1000 - x   # runde linke Kante: rechte Kante gespiegelt
		else:
			var k := (x - 156) % (t1 - t0)
			sx = t0 + k if ((x - 156) / (t1 - t0)) % 2 == 0 else t1 - 1 - k
		for y in range(684, 741):
			img.set_pixel(x, y, src.get_pixel(sx, y))
	# Übergang zum echten Ende der Rinne weich machen
	for x in range(645, 655):
		var f := (x - 645) / 10.0
		for y in range(684, 741):
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(src.get_pixel(x, y), f))
	# Goldspritzer in und über der Rinne: mit dem Holz links daneben überdecken
	for patch in [Rect2i(512, 676, 76, 10), Rect2i(502, 726, 28, 12), Rect2i(657, 726, 16, 12)]:
		var sh: int = patch.size.x + 4
		for y in range(patch.position.y, patch.end.y):
			for x in range(patch.position.x, patch.end.x):
				img.set_pixel(x, y, img.get_pixel(x - sh, y))
	img = img.get_region(Rect2i(6, 6, 986, 992))
	_save(img, "loading.png")
