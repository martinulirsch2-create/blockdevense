extends RefCounted
## Gezeichnete Schatzkarte (letters.gd): ein Ausschnitt der echten Umgebung als Tuscheskizze mit rotem Kreuz. Auf der großen
## Karte und im Kompass steht nichts – die Stelle erkennt man an Bach, Wald, Straße und Ruinen wieder und gräbt dort.

const R := 54.0        # halber Ausschnitt in Metern
const STEP := 6.0
const INK := Color(0.26, 0.16, 0.08)


## Skizze berechnen: [Zeichen, Lage -1..1]; der Schatz liegt nie genau in der Mitte (sonst wäre die Karte überflüssig).
static func sketch(w: Node, at: Vector3, seed_: int) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = seed_ * 7919 + 13
	var mid := Vector2(at.x, at.z) + Vector2.from_angle(g.randf() * TAU) * g.randf_range(8.0, 26.0)
	var out := []
	var base: float = w.ground_y(at.x, at.z)
	var n := int(R / STEP)
	for iz in range(-n, n + 1):
		for ix in range(-n, n + 1):
			var p := mid + Vector2(ix, iz) * STEP + Vector2(g.randf_range(-1.6, 1.6), g.randf_range(-1.6, 1.6))
			if maxf(absf(p.x), absf(p.y)) > w.HALF - 2:
				out.append(["sea", (p - mid) / R])
				continue
			var y: float = w.ground_y(p.x, p.y)
			var sign_ := ""
			if w.water_level(p.x, p.y) > y:
				sign_ = "water"
			elif w._near_ruin(p.x, p.y, 0.0):
				sign_ = ""
			elif y > base + 7.0:
				sign_ = "hill"
			elif w.biome_amount(p.x, p.y, w.BIOME_DESERT) > 0.5:
				sign_ = "sand"
			elif w.veg_noise.get_noise_2d(p.x, p.y) > w.FOREST:
				sign_ = "tree"
			elif w.biome_amount(p.x, p.y, w.BIOME_SNOW) > 0.5:
				sign_ = "snow"
			if sign_ != "":
				out.append([sign_, (p - mid) / R])
	for c in w.stream_cells:
		var p := (Vector2(c) + Vector2(0.5, 0.5) - mid) / R
		if maxf(absf(p.x), absf(p.y)) < 1.0 and (c.x + c.y) % 2 == 0:
			out.append(["stream", p])
	for c in w.road_cells:
		var p := (Vector2(c) + Vector2(0.5, 0.5) - mid) / R
		if maxf(absf(p.x), absf(p.y)) < 1.0 and c.x % 3 == 0 and c.y % 3 == 0:
			out.append(["road", p])
	for o in w.ruins + w.camps + w.caves + w.mines:
		var p := (Vector2(o.center) - mid) / R
		if maxf(absf(p.x), absf(p.y)) < 0.95:
			out.append(["mine" if o in w.mines else "ruin", p])
	out.append(["x", (Vector2(at.x, at.z) - mid) / R])
	return out


static func draw(c: Control, r: Rect2, marks: Array) -> void:
	var m := r.get_center()
	var h := r.size * 0.5
	c.draw_rect(r.grow(5), Color(INK, 0.5), false, 1.5)
	c.draw_rect(r, Color(INK, 0.8), false, 2.0)
	for e in marks:
		var p: Vector2 = m + e[1] * h * 0.96
		match e[0]:
			"tree":
				c.draw_line(p, p + Vector2(0, 7), Color(INK, 0.8), 1.6)
				c.draw_polyline(PackedVector2Array([p + Vector2(-5, 2), p + Vector2(0, -9), p + Vector2(5, 2), p + Vector2(-5, 2)]), Color(INK, 0.8), 1.4, true)
			"hill":
				c.draw_polyline(PackedVector2Array([p + Vector2(-8, 5), p + Vector2(0, -7), p + Vector2(8, 5)]), INK, 1.8, true)
				c.draw_line(p + Vector2(1, -5), p + Vector2(3, 4), Color(INK, 0.5), 1.2)
			"water", "sea":
				c.draw_polyline(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(-4, -3), p, p + Vector2(4, -3), p + Vector2(8, 0)]), Color(0.16, 0.3, 0.42, 0.85), 1.7, true)
			"stream":
				c.draw_circle(p, 2.3, Color(0.16, 0.3, 0.42, 0.6))
			"road":
				c.draw_circle(p, 1.7, Color(0.5, 0.32, 0.14, 0.8))
			"sand":
				for o in [Vector2(-4, 0), Vector2(1, -3), Vector2(4, 2)]:
					c.draw_circle(p + o, 0.9, Color(INK, 0.55))
			"snow":
				for a in 3:
					var d := Vector2.from_angle(a * PI / 3.0) * 4.0
					c.draw_line(p - d, p + d, Color(INK, 0.45), 1.1)
			"ruin":
				c.draw_polyline(PackedVector2Array([p + Vector2(-9, 8), p + Vector2(-9, -8), p + Vector2(-4, -8), p + Vector2(-4, -3), p + Vector2(2, -3), p + Vector2(2, -10), p + Vector2(9, -10), p + Vector2(9, 8), p + Vector2(-9, 8)]), INK, 2.2, true)
			"mine":
				c.draw_arc(p + Vector2(0, 5), 9.0, PI, TAU, 12, INK, 2.2, true)
				c.draw_circle(p + Vector2(0, 2), 4.0, INK)
			"x":
				for s in [-1.0, 1.0]:
					c.draw_line(p + Vector2(-10, -10 * s), p + Vector2(10, 10 * s), Color(0.66, 0.08, 0.05), 5.0, true)
	var n := r.position + Vector2(r.size.x - 24, 30)   # Nordpfeil
	c.draw_colored_polygon(PackedVector2Array([n + Vector2(-6, 6), n + Vector2(0, -16), n + Vector2(6, 6), n + Vector2(0, 2)]), INK)
	c.draw_string(preload("res://scripts/ui_style.gd").title_font(), n + Vector2(-8, 24), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 17, INK)
