extends SceneTree
## Erzeugt realistischere Baumtexturen (Laub-Büschel 1024², nahtlose Rinde 512²) für Eiche, Birke,
## Fichte, Buche und schreibt sie über die aus den Baummodellen gelösten Bilder (assets/models/tree_*).
## Aufruf: Godot --headless -s res://tools/make_tree_textures.gd   (danach --import)

const N := 1024
const B := 512
const OUT := "res://assets/models/tree_%s_%d_%s_%s.png"
var rng := RandomNumberGenerator.new()


func _init() -> void:
	for kind in ["oak", "birch", "spruce", "beech"]:
		rng.seed = hash(kind) + 7
		var leaf := _spruce_leaves() if kind == "spruce" else _broad_leaves(kind)
		var bark: Image = call("_bark_" + kind)
		leaf.generate_mipmaps()
		for v in 2:
			leaf.save_png(OUT % [kind, v, "leaf", kind])
			bark.save_png(OUT % [kind, v, "bark", kind])
		print("fertig ", kind)
	quit()


# ------------------------------------------------------------------ Laub
## Büschel aus einzelnen Blättern in einer runden Scheibe; hinten liegende Blätter dunkler.
func _broad_leaves(kind: String) -> Image:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var spec: Dictionary = {
		"oak": {"n": 340, "len": 118.0, "wid": 0.58, "col": Color(0.22, 0.36, 0.11), "jit": 0.07},
		"beech": {"n": 380, "len": 100.0, "wid": 0.56, "col": Color(0.27, 0.45, 0.13), "jit": 0.06},
		"birch": {"n": 520, "len": 72.0, "wid": 0.72, "col": Color(0.36, 0.52, 0.16), "jit": 0.08},
	}[kind]
	var c := Vector2(N / 2.0, N / 2.0)
	var r := N * 0.46
	# ein paar dünne Zweige ganz hinten
	for k in 14:
		var a := rng.randf() * TAU
		_twig(img, c + Vector2.from_angle(a) * r * 0.1, c + Vector2.from_angle(a + rng.randf_range(-0.3, 0.3)) * r * rng.randf_range(0.6, 0.95),
			3.5, Color(0.24, 0.18, 0.12))
	var leaves := []
	for i in spec.n:
		var p := c + Vector2.from_angle(rng.randf() * TAU) * r * sqrt(rng.randf()) * 0.93
		leaves.append([rng.randf(), p])
	leaves.sort_custom(func(a, b): return a[0] < b[0])
	for l in leaves:
		var depth: float = l[0]
		var p: Vector2 = l[1]
		# Blätter zeigen grob nach außen, mit Streuung
		var ang := (p - c).angle() + rng.randf_range(-1.1, 1.1)
		var length: float = spec.len * rng.randf_range(0.78, 1.18) * (0.85 + 0.15 * depth)
		var base: Color = spec.col
		base = Color.from_hsv(base.h + rng.randf_range(-spec.jit, spec.jit) * 0.5, clampf(base.s * rng.randf_range(0.85, 1.15), 0, 1),
			base.v * rng.randf_range(0.85, 1.12))
		if rng.randf() < 0.06:   # vereinzelt gelbliche Blätter
			base = base.lerp(Color(0.55, 0.52, 0.15), 0.4)
		var light := lerpf(0.5, 1.12, depth)
		_leaf(img, kind, p, ang, length, length * spec.wid * 0.5, base * light)
	return img


## Blattform: halbe Breite (0..1) an der Stelle u (0 = Stiel, 1 = Spitze).
func _profile(kind: String, u: float) -> float:
	match kind:
		"oak":   # gebuchtet: vier Lappen je Seite
			var w := pow(sin(PI * clampf(u, 0, 1)), 0.75)
			return w * (0.58 + 0.42 * absf(sin(u * PI * 4.5 + 0.3)))
		"birch":   # dreieckig-eiförmig, gesägt
			var w2 := sin(u / 0.38 * PI * 0.5) if u < 0.38 else pow((1.0 - u) / 0.62, 0.7)
			return maxf(w2, 0.0) * (1.0 - 0.08 * absf(sin(u * 46.0)))
		_:   # Buche: oval mit Spitze, leicht gewellt
			return pow(sin(PI * pow(clampf(u, 0, 1), 0.85)), 0.9) * (1.0 - 0.04 * absf(sin(u * 22.0)))


func _leaf(img: Image, kind: String, p: Vector2, ang: float, length: float, hw: float, col: Color) -> void:
	var ax := Vector2.from_angle(ang)
	var ay := ax.orthogonal()
	var stem := length * 0.12
	var ext := length + stem + 2.0
	var lo := (p - Vector2(ext, ext)).floor()
	var hi := (p + Vector2(ext, ext)).ceil()
	var fold := 0.86 if rng.randf() < 0.5 else 1.0   # eine Blatthälfte liegt etwas im Schatten
	for y in range(maxi(0, int(lo.y)), mini(N, int(hi.y))):
		for x in range(maxi(0, int(lo.x)), mini(N, int(hi.x))):
			var d := Vector2(x + 0.5, y + 0.5) - p
			var lu := d.dot(ax) + stem   # Abstand vom Stielansatz entlang der Mittelrippe
			var lv := d.dot(ay)
			var u := lu / length
			var a := 0.0
			var cc := col
			if u >= 0.0 and u <= 1.0:
				var w := _profile(kind, u) * hw
				a = clampf(w - absf(lv) + 0.5, 0.0, 1.0)
				if a <= 0.0:
					continue
				var t := absf(lv) / maxf(w, 0.01)
				var shade := 0.8 + 0.28 * sqrt(1.0 - minf(t, 1.0))
				if lv < 0.0:
					shade *= fold
				if absf(lv) < 1.1:
					shade *= 1.28   # helle Mittelrippe
				elif fposmod(u * (9.0 if kind != "birch" else 7.0) - t * 0.55, 1.0) < 0.06 and t < 0.85:
					shade *= 1.12   # Seitenadern
				if w - absf(lv) < 1.6:
					shade *= 0.72   # dunkler Rand
				cc = col * shade
			elif u < 0.0 and u > -stem / length and absf(lv) < 1.3:
				a = 1.0
				cc = Color(0.33, 0.3, 0.14) * (col.v * 2.0)   # Stiel
			else:
				continue
			cc.a = 1.0
			var old := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(old.r + (cc.r - old.r) * a, old.g + (cc.g - old.g) * a, old.b + (cc.b - old.b) * a, maxf(old.a, a)))


func _twig(img: Image, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var steps := int(a.distance_to(b))
	for i in steps:
		var t := float(i) / steps
		var p := a.lerp(b, t)
		var w := lerpf(width, 1.0, t)
		for y in range(int(p.y - w), int(p.y + w) + 1):
			for x in range(int(p.x - w), int(p.x + w) + 1):
				if x < 0 or y < 0 or x >= N or y >= N:
					continue
				var k := clampf(w - Vector2(x + 0.5, y + 0.5).distance_to(p) + 0.5, 0.0, 1.0)
				if k > 0.0:
					var old := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(lerpf(old.r, col.r, k), lerpf(old.g, col.g, k), lerpf(old.b, col.b, k), maxf(old.a, k)))


## Fichte: Zweige mit vielen kurzen Nadeln in einer hohen Ellipse.
func _spruce_leaves() -> Image:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(N / 2.0, N / 2.0)
	var sprays := []
	for i in 330:
		var q := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf())
		sprays.append([rng.randf(), c + Vector2(q.x * N * 0.34, q.y * N * 0.44)])
	sprays.sort_custom(func(a, b): return a[0] < b[0])
	for s in sprays:
		var depth: float = s[0]
		var p: Vector2 = s[1]
		var ang := (p - c).angle() * 0.4 + PI * 0.5 + rng.randf_range(-0.9, 0.9)   # eher hängend
		var length := rng.randf_range(90.0, 150.0)
		var light := lerpf(0.45, 1.1, depth)
		var base := Color(0.16, 0.34, 0.22).lerp(Color(0.24, 0.42, 0.2), rng.randf()) * light
		var dirv := Vector2.from_angle(ang)
		var a := p - dirv * length * 0.5
		_twig(img, a, a + dirv * length, 2.0, Color(0.3, 0.2, 0.13) * light)
		var step := 2.4
		var k := 0.0
		while k < length:
			var root := a + dirv * k
			for side in [-1.0, 1.0]:
				var na: float = ang + side * rng.randf_range(0.6, 1.1)
				var nl := rng.randf_range(16.0, 24.0) * (1.0 - 0.35 * k / length)
				var tip := root + Vector2.from_angle(na) * nl
				var nc := base * rng.randf_range(0.85, 1.15)
				_needle(img, root, tip, nc)
			k += step
	return img


func _needle(img: Image, a: Vector2, b: Vector2, col: Color) -> void:
	var steps := int(a.distance_to(b)) + 1
	for i in steps:
		var t := float(i) / steps
		var p := a.lerp(b, t)
		var x := int(p.x)
		var y := int(p.y)
		if x < 0 or y < 0 or x >= N - 1 or y >= N - 1:
			continue
		var cc := col * (0.85 + 0.35 * t)   # Spitzen heller
		cc.a = 1.0
		img.set_pixel(x, y, cc)
		var old := img.get_pixel(x + 1, y)
		img.set_pixel(x + 1, y, Color(lerpf(old.r, cc.r, 0.5), lerpf(old.g, cc.g, 0.5), lerpf(old.b, cc.b, 0.5), maxf(old.a, 0.5)))


# ------------------------------------------------------------------ Rinde (nahtlos)
func _noise(freq: float, oct: int, type := FastNoiseLite.TYPE_SIMPLEX_SMOOTH, w := B, h := B) -> Image:
	var n := FastNoiseLite.new()
	n.seed = rng.randi()
	n.noise_type = type
	n.frequency = freq
	n.fractal_octaves = oct
	var im := n.get_seamless_image(w, h)
	im.convert(Image.FORMAT_RGBA8)
	return im


## Längs gestreckt: Rauschen auf (B x B/k) erzeugen und hochziehen (bleibt nahtlos).
func _stretched(freq: float, oct: int, k: int, type := FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> Image:
	var im := _noise(freq, oct, type, B, B / k)
	im.resize(B, B, Image.INTERPOLATE_CUBIC)
	return im


func _bark_oak() -> Image:   # tiefe Längsfurchen, graubraun
	var furrow := _stretched(0.02, 4, 6, FastNoiseLite.TYPE_PERLIN)
	var fine := _noise(0.08, 3)
	var img := Image.create(B, B, false, Image.FORMAT_RGBA8)
	for y in B:
		for x in B:
			var f := furrow.get_pixel(x, y).r
			var ridge := 1.0 - absf(f * 2.0 - 1.0)   # schmale Grate
			ridge = pow(ridge, 2.2)
			var g := fine.get_pixel(x, y).r
			var col := Color(0.12, 0.1, 0.08).lerp(Color(0.44, 0.39, 0.33), ridge)
			col *= 0.85 + 0.3 * g
			col.a = 1.0
			img.set_pixel(x, y, col)
	return img


func _bark_beech() -> Image:   # glatt, silbergrau, fleckig
	var mott := _noise(0.012, 3)
	var fine := _noise(0.09, 2)
	var img := Image.create(B, B, false, Image.FORMAT_RGBA8)
	for y in B:
		for x in B:
			var m := mott.get_pixel(x, y).r
			var col := Color(0.46, 0.47, 0.44).lerp(Color(0.62, 0.62, 0.58), m)
			col *= 0.94 + 0.12 * fine.get_pixel(x, y).r
			col.a = 1.0
			img.set_pixel(x, y, col)
	return img


func _bark_birch() -> Image:   # weiß mit schwarzen Querstrichen (Lentizellen) und dunklen Flecken
	var mott := _noise(0.015, 3)
	var fine := _noise(0.1, 2)
	var img := Image.create(B, B, false, Image.FORMAT_RGBA8)
	for y in B:
		for x in B:
			var m := mott.get_pixel(x, y).r
			var col := Color(0.86, 0.85, 0.8).lerp(Color(0.74, 0.72, 0.68), m)
			col *= 0.95 + 0.08 * fine.get_pixel(x, y).r
			if m > 0.78:
				col = col.lerp(Color(0.12, 0.11, 0.1), clampf((m - 0.78) * 9.0, 0, 1))
			col.a = 1.0
			img.set_pixel(x, y, col)
	for i in 140:
		var cx := rng.randf() * B
		var cy := rng.randf() * B
		var w := rng.randf_range(10.0, 45.0)
		var h := rng.randf_range(1.2, 3.2)
		var dark := Color(0.1, 0.09, 0.08)
		for yy in range(int(cy - h - 1), int(cy + h + 2)):
			for xx in range(int(cx - w - 1), int(cx + w + 2)):
				var e := pow((xx - cx) / w, 2.0) + pow((yy - cy) / h, 2.0)
				if e < 1.0:
					var px := posmod(xx, B)
					var py := posmod(yy, B)
					img.set_pixel(px, py, img.get_pixel(px, py).lerp(dark, clampf((1.0 - e) * 3.0, 0, 0.9)))
	return img


func _bark_spruce() -> Image:   # rotbraune Schuppen mit dunklen Fugen
	var cell := FastNoiseLite.new()
	cell.seed = rng.randi()
	cell.noise_type = FastNoiseLite.TYPE_CELLULAR
	cell.frequency = 0.03
	cell.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var plates := cell.get_seamless_image(B, B / 2)
	plates.convert(Image.FORMAT_RGBA8)
	plates.resize(B, B, Image.INTERPOLATE_CUBIC)
	var tone := _noise(0.02, 2)
	var fine := _noise(0.11, 2)
	var img := Image.create(B, B, false, Image.FORMAT_RGBA8)
	for y in B:
		for x in B:
			var e := plates.get_pixel(x, y).r   # klein an den Fugen
			var col := Color(0.36, 0.22, 0.14).lerp(Color(0.5, 0.33, 0.22), tone.get_pixel(x, y).r)
			col *= lerpf(0.35, 1.0, smoothstep(0.02, 0.25, e))
			col *= 0.88 + 0.22 * fine.get_pixel(x, y).r
			col.a = 1.0
			img.set_pixel(x, y, col)
	return img
