extends RefCounted
## Brennholz zum Anschauen: runde und gespaltene Scheite mit Rinde, hellen Spaltflächen und Jahresringen (shaders/pyre_log.gdshader).
## Benutzt vom Holzstoß des Signalfeuers (pyre.gd) und vom Stapel daneben (beacon_look.gd).
## Vertexfarbe: r = wie verkohlt, g = 0 Rinde / 0,5 Spaltfläche / 1 Schnittfläche, b = Zufall je Scheit.

static var _noise: NoiseTexture2D


static func mat() -> ShaderMaterial:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.frequency = 0.018
		fn.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.noise = fn
		_noise.seamless = true
		_noise.width = 256
		_noise.height = 256
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/pyre_log.gdshader")
	m.set_shader_parameter("bark", load("res://assets/textures/bark_ridge.png"))
	m.set_shader_parameter("noise", _noise)
	return m


## Ein Scheit von a nach b. part = Anteil des Stammes (1 = rund, 0,5 = halbiert, 0,25 = geviertelt), turn = Drehung um die eigene
## Achse, burn(Punkt) = wie verkohlt dort (0..1).
static func add(st: SurfaceTool, r: RandomNumberGenerator, a: Vector3, b: Vector3, rad: float, part := 1.0, turn := 0.0, burn := Callable()) -> void:
	const RINGS := 6
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	var n := maxi(4, roundi(14 * part))
	var tint := r.randf()
	var ln := a.distance_to(b)
	var bow := (u * r.randf_range(-1, 1) + v * r.randf_range(-1, 1)) * ln * 0.022
	var bump := []
	for s in n + 1:
		bump.append(r.randf_range(0.9, 1.1))
	if part >= 1.0:
		bump[n] = bump[0]
	var mid := Vector2.ZERO if part >= 1.0 else Vector2.from_angle(PI * part) * 0.45   # gespalten: um die Mitte des Keils
	var rows := []   # je Ring: Punkte am Umfang; gespalten kommt der Kern dazu
	var cores := []
	for i in RINGS + 1:
		var k := i / float(RINGS)
		var c := a.lerp(b, k) + bow * sin(k * PI)
		var thick := rad * (1.0 - 0.1 * k) * r.randf_range(0.97, 1.03)
		var ring := []
		for s in n + 1:
			var t := TAU * part * s / n
			var q: Vector2 = (Vector2.from_angle(t) * bump[s] - mid).rotated(turn)
			ring.append(c + (u * q.x + v * q.y) * thick)
		rows.append(ring)
		var o := (-mid).rotated(turn) + Vector2(r.randf_range(-0.05, 0.05), r.randf_range(-0.05, 0.05))
		cores.append(c + (u * o.x + v * o.y) * thick)
	var put := func(p: Vector3, uv: Vector2, kind: float) -> void:
		st.set_color(Color(burn.call(p) if burn.is_valid() else 0.0, kind, tint))
		st.set_uv(uv)
		st.add_vertex(p)
	st.set_smooth_group(0)
	for i in RINGS:
		for s in n:
			for e in [[i, s], [i + 1, s], [i + 1, s + 1], [i, s], [i + 1, s + 1], [i, s + 1]]:
				put.call(rows[e[0]][e[1]], Vector2(e[1] / float(n) * part * 1.6 + tint, e[0] / float(RINGS) * ln * 0.9 + tint), 0.0)
	st.set_smooth_group(-1)
	if part < 1.0:   # die beiden Spaltflächen
		for i in RINGS:
			for side in 2:
				var e: int = 0 if side == 0 else n
				var q := [cores[i], cores[i + 1], rows[i + 1][e], cores[i], rows[i + 1][e], rows[i][e]]
				var w := [[0.0, i], [0.0, i + 1], [1.0, i + 1], [0.0, i], [1.0, i + 1], [1.0, i]]
				var order := [0, 1, 2, 3, 4, 5] if side == 0 else [2, 1, 0, 5, 4, 3]
				for x in order:
					put.call(q[x], Vector2(w[x][0] * rad * 4.0 + side * 0.4, w[x][1] / float(RINGS) * ln), 0.5)
	for cap in 2:
		var i: int = 0 if cap == 0 else RINGS
		var hub: Vector3 = cores[i] if part < 1.0 else a if cap == 0 else b
		for s in n:
			var t0 := TAU * part * s / n
			var t1 := TAU * part * (s + 1) / n
			var tri := [[hub, Vector2(0.5, 0.5)], [rows[i][s], Vector2(0.5, 0.5) + Vector2.from_angle(t0) * 0.5], [rows[i][s + 1], Vector2(0.5, 0.5) + Vector2.from_angle(t1) * 0.5]]
			if cap == 1:
				tri.reverse()
			for q in tri:
				put.call(q[0], q[1], 1.0)
