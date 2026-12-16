extends SceneTree
## Provisorische Symbole: Zauberstäbe (schräger Holzstab, leuchtender Stein) und Opferaltar -> assets/icons/*.png (128 px).
## Aufruf: Godot --headless --path . -s tools/make_magic_icons.gd


func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
	return p.distance_to(a + (b - a) * t)


func _wand(id: String, col: Color) -> void:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var a := Vector2(26, 104)
	var b := Vector2(92, 36)
	var gem := Vector2(98, 30)
	for y in 128:
		for x in 128:
			var p := Vector2(x + 0.5, y + 0.5)
			var c := Color(0, 0, 0, 0)
			var dg := p.distance_to(gem)
			var glow := clampf(1.0 - dg / 30.0, 0.0, 1.0)
			c = Color(col, glow * glow * 0.8)
			var ds := _seg(p, a, b)
			if ds < 6.5:   # Stab mit dunklem Rand und hellerer Mitte
				var wood := Color(0.45, 0.3, 0.16).lerp(Color(0.62, 0.44, 0.25), clampf(1.0 - ds / 4.0, 0.0, 1.0))
				c = Color(0.18, 0.11, 0.05) if ds > 5.0 else wood
			if dg < 13.0:
				var k := dg / 13.0
				c = Color(1, 1, 1).lerp(col, clampf(k * 1.4, 0.0, 1.0)) if k < 0.85 else col.darkened(0.45)
			img.set_pixel(x, y, c)
	img.save_png("res://assets/icons/%s.png" % id)
	print("ICON ", id)


func _altar() -> void:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var stone := Color(0.42, 0.4, 0.45)
	var rects := [[Rect2(18, 100, 92, 14), stone.darkened(0.3)], [Rect2(30, 62, 68, 40), stone], [Rect2(20, 52, 88, 12), stone.lightened(0.15)],
		[Rect2(26, 40, 6, 12), Color(0.93, 0.9, 0.8)], [Rect2(96, 40, 6, 12), Color(0.93, 0.9, 0.8)],
		[Rect2(26, 34, 6, 6), Color(1, 0.75, 0.3)], [Rect2(96, 34, 6, 6), Color(1, 0.75, 0.3)]]
	var gem := Vector2(64, 30)
	for y in 128:
		for x in 128:
			var p := Vector2(x + 0.5, y + 0.5)
			var dg := p.distance_to(gem)
			var c := Color(0.65, 0.3, 1.0, clampf(1.0 - dg / 28.0, 0.0, 1.0) * 0.7)
			for r in rects:
				if r[0].has_point(p):
					c = r[1]
					if p.x < r[0].position.x + 2 or p.y > r[0].end.y - 2:
						c = c.darkened(0.35)
			if absf(p.x - gem.x) + absf(p.y - gem.y) * 0.6 < 11.0:
				c = Color(0.85, 0.65, 1.0) if p.x < gem.x else Color(0.55, 0.22, 0.9)
			img.set_pixel(x, y, c)
	img.save_png("res://assets/icons/altar.png")
	print("ICON altar")


func _init() -> void:
	_wand("wand_arcane", Color(0.7, 0.35, 1.0))
	_wand("wand_fire", Color(1.0, 0.45, 0.1))
	_wand("wand_frost", Color(0.4, 0.85, 1.0))
	_altar()
	quit()
