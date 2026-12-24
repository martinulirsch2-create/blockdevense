extends MultiMeshInstance3D
## Ein Pulk Fledermäuse an der Höhlendecke: hängt still, stiebt auf, wenn jemand darunter durchgeht, kreist eine Weile und hängt sich
## wieder hin. Nur Zierde, jeder Spieler sieht seinen eigenen Pulk (cave_life.gd).

const WAKE := 5.5        # so nah (waagrecht) muss jemand kommen
var world: Node3D
var room := 2.0          # so weit reicht der freie Platz ringsum
var roost: Array[Transform3D] = []
var _way: Array = []     # je Tier [Takt, Halbmesser, Höhe, Drehsinn, Start, Dauer]
var _t := -1.0           # < 0: alle hängen
var _look := 0.0


func _process(delta: float) -> void:
	if _t < 0.0:
		_look -= delta
		if _look > 0.0:
			return
		_look = 0.25
		for p in world.players():
			if is_instance_valid(p):
				var d: Vector3 = p.global_position - global_position
				if Vector2(d.x, d.z).length() < WAKE and d.y > -14.0 and d.y < 2.0:
					_start()
		return
	_t += delta
	var busy := false
	for n in roost.size():
		var w: Array = _way[n]
		var k: float = (_t - w[4]) / w[5]
		if k <= 0.0 or k >= 1.0:
			multimesh.set_instance_transform(n, roost[n])
			multimesh.set_instance_custom_data(n, Color(w[0], 0, 0))
			busy = busy or k <= 0.0
			continue
		busy = true
		var far := smoothstep(0.0, 0.16, k) * (1.0 - smoothstep(0.86, 1.0, k))
		var at := _spot(w, _t, roost[n].origin, far)
		var ahead := _spot(w, _t + 0.05, roost[n].origin, far) - at
		var dir := ahead.normalized() if ahead.length() > 0.001 else Vector3.FORWARD
		var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		multimesh.set_instance_transform(n, Transform3D(b.rotated(dir, w[3] * -0.5 * far).scaled(Vector3.ONE * 1.5), at))
		multimesh.set_instance_custom_data(n, Color(w[0], 1.0, 0))
	if not busy:
		_t = -1.0


func _start() -> void:
	_t = 0.0
	_way.clear()
	for n in roost.size():
		_way.append([randf(), room * randf_range(0.45, 0.95), randf_range(0.7, 1.7), 1.0 if randf() < 0.6 else -1.0, randf() * 1.1, randf_range(9.0, 15.0)])
	Sfx.play("bats", global_position + Vector3.DOWN, -9.0)


## Bahn: unregelmäßiger Kreis unter der Decke, am Anfang und Ende zum Schlafplatz gezogen.
func _spot(w: Array, t: float, home: Vector3, far: float) -> Vector3:
	var a: float = w[0] * TAU + t * w[3] * (3.6 / maxf(w[1], 0.8))
	var r: float = w[1] * (0.85 + 0.15 * sin(t * 2.3 + w[0] * 9.0))
	return home.lerp(Vector3(cos(a) * r, -w[2] + 0.35 * sin(t * 3.1 + w[0] * 20.0), sin(a) * r), far)


## Leib mit Ohren und zwei gezackte Flügel, Kopf nach -z, Spannweite rund 0,5 m.
static func shape() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 7
	var rows := [[-0.12, 0.004], [-0.1, 0.022], [-0.07, 0.027], [-0.04, 0.022], [0.0, 0.029], [0.05, 0.025], [0.09, 0.004]]
	for i in rows.size() - 1:
		for q in N:
			for v in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var r: Array = rows[i + v[0]]
				var a: float = TAU * (q + v[1]) / N
				st.set_normal(Vector3(cos(a), sin(a), 0))
				st.add_vertex(Vector3(cos(a) * r[1], sin(a) * r[1], r[0]))
	for s in [-1.0, 1.0]:
		st.set_normal(Vector3.UP)
		for v in [Vector3(s * 0.006, 0.018, -0.09), Vector3(s * 0.024, 0.014, -0.088), Vector3(s * 0.02, 0.055, -0.085)]:
			st.add_vertex(v)
		var front := [Vector2(0.02, -0.03), Vector2(0.1, -0.075), Vector2(0.18, -0.06), Vector2(0.29, 0.02)]
		var back := [Vector2(0.02, 0.06), Vector2(0.09, 0.035), Vector2(0.16, 0.075), Vector2(0.29, 0.02)]
		var mid := [Vector2(0.02, 0.06), Vector2(0.055, 0.075), Vector2(0.12, 0.035), Vector2(0.21, 0.045)]   # Zipfel dazwischen
		for i in 3:
			for v: Vector2 in [front[i], front[i + 1], back[i + 1], front[i], back[i + 1], back[i], back[i], back[i + 1], mid[i + 1]]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(s * v.x, 0, v.y))
	return st.commit()
