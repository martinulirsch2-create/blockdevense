extends SceneTree
## Schneidet die HUD-Teile und das Ladebild aus den fertigen Vorlagen (assets/ui/vorlage) aus:
## weißer Hintergrund wird durchsichtig, eingemalte Texte/Zahlen werden übermalt.
## Aufruf: godot --headless --path . --script tools/cut_ui.gd

const SRC := "res://assets/ui/vorlage/"
const OUT := "res://assets/ui/"


func _init() -> void:
	var hud := Image.load_from_file(SRC + "hud_vorlage2.webp")   # sauberes Bild mit durchsichtigem Hintergrund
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


## Text auf Pergament wegmalen: dunkle Tinte samt hellem Schein (2 px drumherum) markieren
## und von außen nach innen mit dem Mittel der Nachbarn auffüllen.
static func erase_ink(img: Image, r: Rect2i, dark := 0.45, grow := 2, pick := Callable()) -> void:
	var mask := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			if (c.get_luminance() < dark) if pick.is_null() else pick.call(c):
				for dy in range(-grow, grow + 1):
					for dx in range(-grow, grow + 1):
						mask[Vector2i(x + dx, y + dy)] = true
	while not mask.is_empty():
		var done := []
		for p in mask:
			var sum := Color(0, 0, 0, 0)
			var n := 0
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				var q: Vector2i = p + d
				if not mask.has(q):
					sum += img.get_pixelv(q)
					n += 1
			if n >= 2:
				done.append([p, sum / n])
		if done.is_empty():
			break
		for e in done:
			img.set_pixelv(e[0], e[1])
			mask.erase(e[0])


# ---------------------------------------------------------------- Teile
# Maße in Pixeln von hud_vorlage2.webp (1681 x 936).
const ORB_C := Vector2(141.5, 780.0)   # Mitte der Lebenskugel
const ORB_R := 126.5


## Pergament oben links: die drei Zeilen weg.
func _parchment(hud: Image) -> void:
	var r := Rect2i(14, 6, 350, 192)
	var img: Image = hud.duplicate()
	# Textfeld mit dem textfreien rechten Teil (x 236..340) überdecken, gespiegelt gekachelt, Ränder weich
	var box := Rect2i(30, 20, 202, 150)
	var s0 := 236
	var span := 104
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var k := posmod(x - box.position.x, span)
			var sx := s0 + (k if ((x - box.position.x) / span) % 2 == 1 else span - 1 - k)
			var e := minf(minf(x - box.position.x, box.end.x - 1 - x), minf(y - box.position.y, box.end.y - 1 - y))
			var f := clampf(e / 8.0, 0.0, 1.0)
			img.set_pixel(x, y, hud.get_pixel(x, y).lerp(hud.get_pixel(sx, y), f))
	_save(img.get_region(r), "parchment.png")


## Kompassleiste: Buchstaben, Striche und Sanduhr weg; ein glattes Stück wird gekachelt.
func _compass(hud: Image) -> void:
	var img: Image = hud.duplicate()
	var s0 := 925   # glattes Stück ohne Risse und Striche
	var s1 := 1005
	var span := s1 - s0
	for seg in [[440, 492], [511, 1167], [1186, 1237]]:
		for x in range(seg[0], seg[1]):
			var k := posmod(x - seg[0], span)
			var sx := s0 + (k if ((x - seg[0]) / span) % 2 == 0 else span - 1 - k)   # abwechselnd gespiegelt: keine Nähte
			for y in range(12, 94):
				img.set_pixel(x, y, hud.get_pixel(sx, y))
	for y in range(94, 112):   # Sanduhr unter der Leiste
		for x in range(850, 900):
			img.set_pixel(x, y, Color(0, 0, 0, 0))
	_save(img.get_region(Rect2i(384, 12, 912, 84)), "compass.png")


## Regal mit Brotkorb und Wasserflasche. Die Brote kommen in ein eigenes Bild (sie sinken im Spiel
## in den Korb, wenn der Hunger steigt); dahinter ein dunkles Korbinneres. Zahlen weg.
func _needs(hud: Image) -> void:
	var r := Rect2i(14, 500, 264, 168)
	var img: Image = hud.duplicate()
	erase_h(img, Rect2i(60, 615, 62, 19))    # Zeichen auf dem Korbschild
	erase_ink(img, Rect2i(181, 586, 58, 29), 0, 2, func(c: Color): return c.r > c.b * 0.6 or c.get_luminance() > 0.55)   # „100%“ auf der Flasche
	var bread := Image.create(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
	var inner := Image.create(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
	for y in range(516, 594):
		for x in range(22, 162):
			var c := img.get_pixel(x, y)
			if c.a < 0.05:
				continue
			var warm := (c.r > 0.35 and c.r - c.b > 0.22 and c.r - c.g > 0.08) or c.get_luminance() > 0.62
			if y < 558 or warm:
				bread.set_pixel(x - r.position.x, y - r.position.y, c)
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				if y >= 556:
					inner.set_pixel(x - r.position.x, y - r.position.y, Color(0.1, 0.07, 0.05, 1))
	# Oberkante der Lebenskugel gehört nicht zum Regal
	for y in range(640, r.end.y):
		for x in range(r.position.x, r.end.x):
			if Vector2(x, y).distance_to(ORB_C) < ORB_R + 1.5:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	_save(img.get_region(r), "needs.png")
	_save(bread, "bread.png")
	_save(inner, "basket_inner.png")


## Lebenskugel mit Runenring: „100“ weg, Regalwinkel oben weg.
func _orb(hud: Image) -> void:
	var r := Rect2i(14, 652, 256, 256)
	var img: Image = hud.duplicate()
	erase_ink(img, Rect2i(100, 750, 84, 56), 0, 2, func(c: Color): return c.get_luminance() > 0.4 or c.r < 0.3)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if Vector2(x, y).distance_to(ORB_C) > ORB_R + 1.5:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	_save(img.get_region(r), "orb.png")


## Hotbar-Felder (Gold = ausgewählt, Eisen = normal): Ziffer oben links weg.
func _slots(hud: Image) -> void:
	for s in [["slot_selected.png", Rect2i(296, 769, 121, 121)], ["slot.png", Rect2i(424, 769, 121, 121)]]:
		var img: Image = hud.get_region(s[1])
		erase_ink_light(img, Rect2i(8, 6, 22, 26))
		_save(img, s[0])


## Helle Ziffer wegmalen (wie erase_ink, nur für helle Schrift auf dunklem Metall).
static func erase_ink_light(img: Image, r: Rect2i) -> void:
	img.convert(Image.FORMAT_RGBA8)
	var inv: Image = img.duplicate()
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			inv.set_pixel(x, y, Color(1 - c.r, 1 - c.g, 1 - c.b, c.a))
	erase_ink(inv, r, 0.45)
	for y in img.get_height():
		for x in img.get_width():
			var c := inv.get_pixel(x, y)
			img.set_pixel(x, y, Color(1 - c.r, 1 - c.g, 1 - c.b, c.a))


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
