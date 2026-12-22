extends SceneTree
## Färbt den türkisen Leuchtpilz braun um (Modelltextur und Item-Icon).
## Aufruf: godot --headless -s tools/make_shroom_brown.gd -- QUELLE.png ZIEL.png
func brown(c: Color) -> Color:
	if c.a < 0.01 or c.b <= c.r + 0.015:
		return c
	var l := c.get_luminance()
	if l < 0.42 or (c.b - c.r < 0.13 and l < 0.8):   # Stiel: blaugrau -> cremefarben
		var k := clampf(l / 0.62, 0.25, 1.0)
		return Color(0.86 * k, 0.77 * k, 0.62 * k, c.a)
	var t := clampf((l - 0.42) / 0.5, 0.0, 1.0)   # Hut: türkis -> braun
	if c.b - c.r < 0.1:
		return Color(0.78, 0.66, 0.5, c.a).lerp(Color(0.9, 0.82, 0.68, c.a), t)
	return Color(0.27, 0.15, 0.08, c.a).lerp(Color(0.66, 0.43, 0.25, c.a), t)


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var im := Image.load_from_file(a[0])
	im.convert(Image.FORMAT_RGBA8)
	for y in im.get_height():
		for x in im.get_width():
			im.set_pixel(x, y, brown(im.get_pixel(x, y)))
	im.save_png(a[1])
	quit()
