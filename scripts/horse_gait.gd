extends RefCounted
## Bewegungen des Pferds direkt am Skelett: Stehen (Gewicht verlagern, umsehen, Schweif), Grasen, Schritt, Trab, Galopp, Aufbäumen.
## Knochen ohne eigene Drehung (tools/rig_horse.py): + um X kippt nach vorn unten.

## Gelenke je Bein als (Höhe, Tiefe): Schulter/Hüfte, Knie, Fessel, Huf – dieselben Zahlen wie in tools/rig_horse.py
const LEG := {"f": [Vector2(0.965, 0.357), Vector2(0.533, 0.400), Vector2(0.19, 0.395), Vector2(0.008, 0.485)],
	"b": [Vector2(1.095, -0.65), Vector2(0.587, -0.790), Vector2(0.18, -0.795), Vector2(0.008, -0.69)]}
const LEGS := ["fl", "fr", "bl", "br"]
const BODY := Vector2(1.2, -0.1)
## Gangarten: Tempo, Weg je Takt, Anteil am Boden, Ausschlag, Beugung, Hub und Nicken des Rumpfs, Takt je Bein
const GAITS := [
	{"v": 1.6, "len": 1.75, "st": 0.62, "amp": 21.0, "bend": 0.75, "up": 0.0, "nod": 0.0, "off": {"bl": 0.0, "fl": 0.25, "br": 0.5, "fr": 0.75}},
	{"v": 5.0, "len": 2.8, "st": 0.44, "amp": 25.0, "bend": 1.1, "up": 0.06, "nod": 0.8, "off": {"bl": 0.0, "fr": 0.02, "br": 0.5, "fl": 0.52}},
	{"v": 11.0, "len": 5.4, "st": 0.30, "amp": 36.0, "bend": 1.3, "up": 0.10, "nod": 6.0, "off": {"br": 0.0, "bl": 0.12, "fr": 0.40, "fl": 0.54}},
]

var sk: Skeleton3D
var bone := {}
var rest := Vector3.ZERO
var phase := randf()
var clock := randf() * 60.0
var graze := 0.0          # 0 Kopf oben, 1 im Gras
var rear := 0.0           # 0..1 aufgebäumt, -1..0 schlägt hinten aus
var look := 0.0           # Kopf zur Seite (Bogenmaß)
var alert := 0.0          # wachsam: Hals höher
var paw := 0.0            # scharrt mit dem Vorderhuf
var lean := 0.0           # legt sich in die Kurve (Bogenmaß)


func _init(s: Skeleton3D) -> void:
	sk = s
	for i in sk.get_bone_count():
		bone[sk.get_bone_name(i)] = i
	rest = sk.get_bone_rest(bone.body).origin


## speed: m/s nach vorn (negativ = rückwärts)
func tick(delta: float, speed: float) -> void:
	clock += delta
	var v := absf(speed)
	var move := smoothstep(0.1, 0.7, v)
	var g := 0 if v < GAITS[1].v else 1
	var a: Dictionary = GAITS[g]
	var b: Dictionary = GAITS[g + 1]
	var k := smoothstep(a.v + (b.v - a.v) * 0.3, a.v + (b.v - a.v) * 0.7, v)   # kurz ineinander, nicht dauernd dazwischen
	phase = fposmod(phase + speed / lerpf(a.len, b.len, k) * delta, 1.0)
	var legs := {}
	for n in LEGS:
		legs[n] = (_leg(n, phase + a.off[n], a).lerp(_leg(n, phase + b.off[n], b), k)) * move
	# Gewicht verlagern: abwechselnd ruht ein Hinterhuf auf der Spitze; Scharren vorn
	var still := (1.0 - move) * (1.0 - absf(rear))
	var shift := sin(clock * 0.23)
	legs["bl" if shift > 0.0 else "br"] += Vector3(14, -12, -30) * smoothstep(0.55, 0.8, absf(shift)) * still
	legs["fl"] += Vector3(30, -30, -45) * paw * maxf(0.0, sin(clock * 7.0)) * still
	legs["fl"] += Vector3(22, 22, 14) * graze * still   # beim Grasen ein Bein vor, eins zurück
	legs["fr"] += Vector3(-22, -22, -8) * graze * still
	var wave := sin(phase * TAU + 0.6)
	var tilt: float = lerpf(a.nod, b.nod, k) * wave * move - 36.0 * maxf(rear, 0.0) + 22.0 * maxf(-rear, 0.0) + 6.0 * graze
	var lift: float = lerpf(a.up, b.up, k) * (0.5 + 0.5 * sin(phase * TAU * (2.0 if v < 7.0 else 1.0))) * move
	var pivot := BODY if absf(rear) < 0.01 else (Vector2(0.95, -0.7) if rear > 0.0 else Vector2(0.9, 0.38))   # um die Beine, die stehen bleiben
	var t := deg_to_rad(tilt)
	var off := BODY - pivot   # + Kippen: vorn (+z) sinkt
	var moved := Vector2(off.x * cos(t) - off.y * sin(t), off.x * sin(t) + off.y * cos(t)) - off
	var low := INF
	for n in LEGS:
		var q: Vector3 = legs[n]
		if rear > 0.0 and n[0] == "f":
			q += (Vector3(78, -20, -40) if n == "fl" else Vector3(60, -34, -60)) * rear + Vector3(0, 16, 22) * sin(clock * 9.0 + (0.0 if n == "fl" else 2.0)) * rear
		elif rear < 0.0 and n[0] == "b":
			q += Vector3(-70, -44, -34) * -rear * (0.75 + 0.25 * sin(clock * 11.0 + (0.0 if n == "bl" else 1.0)))
		legs[n] = q
		# so tief reicht der Huf, wenn sich der Rumpf um den Drehpunkt neigt
		var hip: Vector2 = LEG[n[0]][0] - pivot
		low = minf(low, pivot.x + hip.x * cos(t) - hip.y * sin(t) - _length(n[0], q))
	for n in LEGS:
		var q: Vector3 = legs[n]
		_turn(n + "_up", -q.x - tilt)
		_turn(n + "_low", q.x - q.y)
		_turn(n + "_hoof", q.y - q.z)
	sk.set_bone_pose_position(bone.body, rest + Vector3(0.0, moved.x + lift - low + 0.004 * sin(clock * 1.7) * still, moved.y))
	sk.set_bone_pose_rotation(bone.body, Quaternion(Vector3.BACK, lean) * Quaternion(Vector3.RIGHT, t))
	# Hals und Kopf: tragen beim Laufen vor, nicken im Takt, gehen beim Grasen bis ins Gras
	var nod := (3.0 * sin(phase * TAU * 2.0) if v < 3.3 else 4.0 * wave * smoothstep(5.0, 9.0, v)) * move
	var fast := smoothstep(5.0, 11.0, v)
	var calm := (1.0 - graze) * still
	var chew := sin(clock * 5.0) * 1.5 * graze
	_turn("neck", 108.0 * graze + 14.0 * fast + nod - 9.0 * alert - tilt * 0.6 * (1.0 - graze) + 2.5 * sin(clock * 0.9) * calm)
	_turn("neck2", 20.0 * graze + 7.0 * fast - 5.0 * alert, look * 0.45)
	_turn("head", -88.0 * graze - 14.0 * fast - nod * 0.6 + 6.0 * alert + 2.0 * sin(clock * 1.3) * calm + chew, look * 0.55)
	var flick := pow(maxf(0.0, sin(clock * 0.61)), 6.0) * sin(clock * 8.0) * 24.0 * (1.0 - fast)   # ab und zu gegen Fliegen
	var sway := 4.0 * sin(clock * 1.4) + flick
	var stream := 34.0 * smoothstep(3.0, 11.0, v) + 18.0 * absf(rear)
	_turn("tail", stream, deg_to_rad(0.0), deg_to_rad(sway))
	_turn("tail2", stream * 0.4 + 4.0 * wave * fast, 0.0, deg_to_rad(sway * 1.1))
	_turn("tail3", stream * 0.2 + 7.0 * sin(phase * TAU - 0.8) * fast, 0.0, deg_to_rad(sway * 1.3))


## Winkel eines Beins gegenüber dem Stand (+ = nach vorn): Oberbein, Unterbein, Fessel
func _leg(n: String, p: float, g: Dictionary) -> Vector3:
	p = fposmod(p, 1.0)
	var up: float
	var bend := 0.0
	if p < g.st:
		up = g.amp * (1.0 - 2.0 * p / g.st)
	else:
		var t: float = (p - g.st) / (1.0 - g.st)
		up = g.amp * (-1.0 + 2.0 * smoothstep(0.0, 1.0, t))
		bend = pow(sin(PI * minf(1.0, t * 1.12)), 1.3) * g.bend if t < 0.893 else 0.0
	if n[0] == "f":
		return Vector3(up + bend * 10.0, up - bend * 52.0, up - bend * 85.0)
	return Vector3(up + bend * 16.0, up - bend * 34.0, up - bend * 66.0)


## Höhe von der Hüfte bis unter den Huf
func _length(l: String, q: Vector3) -> float:
	var y := 0.0
	for i in 3:
		var a: Vector2 = LEG[l][i]
		var b: Vector2 = LEG[l][i + 1]
		y += a.distance_to(b) * cos(atan2(b.y - a.y, a.x - b.x) + deg_to_rad(q[i]))
	return y + LEG[l][3].x


func _turn(b: String, pitch: float, yaw := 0.0, roll := 0.0) -> void:
	sk.set_bone_pose_rotation(bone[b], Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, roll) * Quaternion(Vector3.RIGHT, deg_to_rad(pitch)))
