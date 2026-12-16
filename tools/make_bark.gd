extends SceneTree
## Erzeugt kachelbare Rindentexturen: assets/textures/bark_birch.png, bark_spruce.png
## Aufruf: godot --headless --path . -s tools/make_bark.gd
const N := 512

func _noise(seed: int, w: int, h: int, freq: float, kind := FastNoiseLite.TYPE_SIMPLEX_SMOOTH, oct := 4) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = kind
	n.frequency = freq
	n.fractal_octaves = oct
	var img := n.get_seamless_image(w, h, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	img.resize(N, N, Image.INTERPOLATE_CUBIC)
	return img

func _init() -> void:
	# Fichte: braune Borke mit senkrechten Furchen und Schuppen
	var fur := _noise(3, 96, 12, 0.08)      # gestreckt: lange senkrechte Furchen
	var plate := _noise(5, 48, 24, 0.12, FastNoiseLite.TYPE_CELLULAR, 1)
	var fine := _noise(7, 256, 256, 0.06)
	var sp := Image.create(N, N, false, Image.FORMAT_RGB8)
	for y in N:
		for x in N:
			var f := fur.get_pixel(x, y).r
			var p := plate.get_pixel(x, y).r
			var d := fine.get_pixel(x, y).r
			var v := clampf(0.35 + 0.65 * smoothstep(0.25, 0.75, f) * (0.6 + 0.4 * p) + (d - 0.5) * 0.25, 0.0, 1.0)
			var c := Color(0.16, 0.10, 0.07).lerp(Color(0.50, 0.36, 0.25), v)
			if f < 0.3:   # tiefe Furchen
				c = c.darkened(0.45 * (0.3 - f) / 0.3)
			sp.set_pixel(x, y, c)
	sp.save_png("res://assets/textures/bark_spruce.png")
	# Birke: weiß, waagrechte dunkle Striche (Lentizellen), schwarze Flecken
	var len_ := _noise(11, 12, 160, 0.15)   # gestreckt: waagrechte Striche
	var blot := _noise(13, 64, 64, 0.05, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3)
	var fine2 := _noise(17, 256, 256, 0.08)
	var bi := Image.create(N, N, false, Image.FORMAT_RGB8)
	for y in N:
		for x in N:
			var l := len_.get_pixel(x, y).r
			var b := blot.get_pixel(x, y).r
			var d := fine2.get_pixel(x, y).r
			var c := Color(0.86, 0.85, 0.80).lerp(Color(0.74, 0.72, 0.66), d)
			if l < 0.22:
				c = c.lerp(Color(0.18, 0.16, 0.15), smoothstep(0.22, 0.12, l))
			if b > 0.78:
				c = c.lerp(Color(0.08, 0.07, 0.07), smoothstep(0.78, 0.86, b) * 0.9)
			bi.set_pixel(x, y, c)
	bi.save_png("res://assets/textures/bark_birch.png")
	print("BARK OK")
	quit()
