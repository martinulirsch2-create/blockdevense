extends SceneTree
## Gemüse-Palette des Nutzers (assets/models/Palette_Gemüse.png, mit Alphakanal) -> 6 Symbole in assets/icons (128 px).
const CUTS := {"wheat": Rect2i(20, 250, 230, 250), "seed_wheat": Rect2i(250, 250, 200, 250), "carrot": Rect2i(450, 250, 230, 250),
	"seed_carrot": Rect2i(690, 250, 190, 250), "potato": Rect2i(895, 250, 200, 250), "seed_potato": Rect2i(1100, 250, 230, 250)}


func _init() -> void:
	var pal := Image.load_from_file("res://assets/models/Palette_Gemüse.png")
	pal.convert(Image.FORMAT_RGBA8)
	print("corner alpha=", pal.get_pixel(5, 5).a, " mid alpha=", pal.get_pixel(150, 380).a)
	for id in CUTS:
		var img := pal.get_region(CUTS[id])
		var r := img.get_used_rect()
		img = img.get_region(r)
		var s := maxi(r.size.x, r.size.y)
		var sq := Image.create(s, s, false, Image.FORMAT_RGBA8)
		sq.blit_rect(img, Rect2i(Vector2i.ZERO, r.size), Vector2i((s - r.size.x) / 2, (s - r.size.y) / 2))
		sq.resize(120, 120, Image.INTERPOLATE_LANCZOS)
		var out := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		out.blit_rect(sq, Rect2i(0, 0, 120, 120), Vector2i(4, 4))
		out.save_png("res://assets/icons/%s.png" % id)
		print(id, " used=", r)
	quit()
