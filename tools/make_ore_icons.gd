extends SceneTree
## Erz-Symbole aus den großen Bildern (assets/models/Eisenerz.png, Kupfererz.png) -> assets/icons/*_ore.png (128 px).
func _init() -> void:
	for p in [["Eisenerz", "iron_ore"], ["Kupfererz", "copper_ore"]]:
		var img := Image.load_from_file("res://assets/models/%s.png" % p[0])
		img.convert(Image.FORMAT_RGBA8)
		var r := img.get_used_rect()   # durchsichtigen Rand abschneiden, quadratisch lassen
		var side := maxi(r.size.x, r.size.y)
		var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
		sq.blit_rect(img, r, Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
		sq.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		sq.save_png("res://assets/icons/%s.png" % p[1])
		print("ICON ", p[1], " ", r)
	quit()
