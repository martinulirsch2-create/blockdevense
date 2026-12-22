extends RefCounted
## Bewegungs-Baukasten: rechnet Gang-, Steh- und Angriffsanimationen in Godot neu aus
## (statt der starren Blender-Animationen). Funktioniert für alle Figuren mit unseren
## Knochennamen (Gegner, Arbeiter, Spieler, Vierbeiner, Huhn).
##
## Posen werden im Modellraum beschrieben (vorne = +Z, oben = +Y, links = +X):
##   Beine:  Winkel nach vorn (Grad), seitlich, Knie-Beugung, Fuß-Neigung
##   Arme:   erst hängend ausgerichtet (egal ob T- oder A-Pose im Modell), dann geschwungen
##   Rumpf:  Kippen (x), Drehen (y), Neigen (z) relativ zum Elternknochen
## Die Animationen werden einmal pro Modell gebaut und in dessen Bibliothek gelegt
## (alle Figuren desselben Modells teilen sie).

const FPS := 30.0

const ROLES := {
	"hips": ["hips"], "back1": ["back01"], "back2": ["back02"], "chest": ["chest", "spine03", "spine"], "head": ["head"], "neck": ["neck"], "tail": ["tail"],
	"upper.L": ["upperarm.L", "upperarm01.L"], "fore.L": ["forearm.L", "lowerarm01.L"],
	"upper.R": ["upperarm.R", "upperarm01.R"], "fore.R": ["forearm.R", "lowerarm01.R"],
	"thigh.L": ["thigh.L", "upperleg01.L", "thigh_L"], "shin.L": ["shin.L", "lowerleg01.L", "shin_L"], "foot.L": ["foot.L"],
	"thigh.R": ["thigh.R", "upperleg01.R", "thigh_R"], "shin.R": ["shin.R", "lowerleg01.R", "shin_R"], "foot.R": ["foot.R"],
	"fl_up.L": ["fl_up.L"], "fl_low.L": ["fl_low.L"], "fl_up.R": ["fl_up.R"], "fl_low.R": ["fl_low.R"],
	"hl_up.L": ["hl_up.L"], "hl_low.L": ["hl_low.L"], "hl_up.R": ["hl_up.R"], "hl_low.R": ["hl_low.R"],
	"hand.R": ["hand.R"], "fl_paw.L": ["fl_paw.L"], "fl_paw.R": ["fl_paw.R"], "hl_paw.L": ["hl_paw.L"], "hl_paw.R": ["hl_paw.R"],
}
## Arme, die im Modell schon etwas halten (Stab, Keule, Schild): behalten ihre Haltung und wippen nur leicht mit.
const HOLD := {"cultist": ["L", "R"], "orc_chief": ["L"], "skeleton": ["L"], "troll": ["R"]}
## Diese Figuren passen schon genau so, wie sie sind: keine Bodenkorrektur
const AS_IS := ["worker_lumber", "worker_stone", "orc"]
## Neue Figuren (tools/rig_figure.py): bringen Gehen, Rennen, Hieb und Sterben im Modell mit, nur der Rest wird berechnet.
const OWN := ["player", "dwarf"]


## Baut die neuen Animationen für das Modell (einmal pro Bibliothek) und gibt "humanoid",
## "quad", "bird" oder "" zurück. kind: "melee", "archer", "worker", "animal".
static func apply(ap: AnimationPlayer, kind := "melee") -> String:
	if ap == null:
		return ""
	var lib := ap.get_animation_library("")
	if lib == null:
		return ""
	if lib.has_meta("motion"):
		return lib.get_meta("motion")
	var sk := _skeleton(ap)
	if sk == null:
		lib.set_meta("motion", "")
		return ""
	var r := _rig(ap, sk)
	var body := ""
	if r.b.has("thigh.L") and r.b.has("thigh.R"):
		body = "humanoid"
	elif r.b.has("fl_up.L") and r.b.has("hl_up.L"):
		body = "quad"
	elif r.b.has("hl_up.L") and r.b.has("neck"):
		body = "bird"
	match body:
		"humanoid":
			_humanoid(lib, r, kind)
		"quad":
			_quad(lib, r)
		"bird":
			_bird(lib, r)
	lib.set_meta("motion", body)
	return body


# ------------------------------------------------------------------ Rig-Daten
static func _skeleton(ap: AnimationPlayer) -> Skeleton3D:
	var root := ap.get_node(ap.root_node)
	var s := root.find_children("*", "Skeleton3D", true, false)
	return s[0] if s.size() else null


static func _rig(ap: AnimationPlayer, sk: Skeleton3D) -> Dictionary:
	var r := {"sk": sk, "b": {}, "path": String(ap.get_node(ap.root_node).get_path_to(sk))}
	for role in ROLES:
		for n in ROLES[role]:
			var i := sk.find_bone(n)
			if i >= 0:
				r.b[role] = i
				break
	# Beinlänge: Hüfthöhe über dem tiefsten Knochen (für Wippen und Ausfallschritt)
	var lo := INF
	var hip_y := 0.0
	for i in sk.get_bone_count():
		lo = minf(lo, sk.get_bone_global_rest(i).origin.y)
	if r.b.has("hips"):
		hip_y = sk.get_bone_global_rest(r.b.hips).origin.y
	r["leg"] = maxf(hip_y - lo, 0.2)
	var key: String = ap.get_node(ap.root_node).scene_file_path.get_file().get_basename()
	r["hold"] = HOLD.get(key, [])
	r["own"] = key in OWN
	r["soles"] = [] if key in AS_IS else _soles(r)
	return r


## Punkte unter den Füßen (Ferse und Zehen bzw. Huf) in der Ruhehaltung: [Knochen, Punkt]
static func _soles(r: Dictionary) -> Array:
	var out := []
	for sd in ["L", "R"]:
		for leg in [["foot.", "shin."], ["fl_paw.", "fl_low."], ["hl_paw.", "hl_low."]]:
			for part in leg:
				if not r.b.has(part + sd):
					continue
				var i: int = r.b[part + sd]
				var at: Vector3 = r.sk.get_bone_global_rest(i).origin
				if part == "foot.":
					out.append([i, Vector3(at.x, 0, at.z - 0.05 * r.leg)])
					out.append([i, Vector3(at.x, 0, at.z + 0.15 * r.leg)])
				else:
					var d := _dir(r, part + sd)
					out.append([i, at + d * (at.y / -d.y) if d.y < -0.3 else Vector3(at.x, 0, at.z)])
				break
	return out


## Wie weit die Hüfte nach oben muss, damit der tiefste Fuß genau auf dem Boden steht.
static func _ground(r: Dictionary, tot: Dictionary) -> float:
	var low := INF
	for s in r.soles:
		var i: int = s[0]
		var p: Vector3 = s[1]
		while i >= 0:   # die Kette hinauf: jeder Knochen dreht den Punkt um sein eigenes Gelenk
			if tot.has(i):
				var at: Vector3 = r.sk.get_bone_global_rest(i).origin
				var par: int = r.sk.get_bone_parent(i)
				while par >= 0 and not tot.has(par):
					par = r.sk.get_bone_parent(par)
				p = at + (tot.get(par, Basis()) as Basis).inverse() * (tot[i] as Basis) * (p - at)
				i = par
			else:
				i = r.sk.get_bone_parent(i)
		low = minf(low, p.y)
	return -low if low < INF else 0.0


static func _g(r: Dictionary, role: String) -> Basis:
	return r.sk.get_bone_global_rest(r.b[role]).basis.orthonormalized()


## Lokale Knochendrehung aus der Gesamtdrehung des Knochens und seines Elternknochens
## (beide im Ruhe-Modellraum, um den jeweiligen Gelenkpunkt).
static func _local(r: Dictionary, role: String, rel: Basis) -> Quaternion:
	var i: int = r.b[role]
	var g := _g(r, role)
	var rest_q: Quaternion = r.sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion()
	return (rest_q * Quaternion((g.inverse() * rel * g).orthonormalized())).normalized()


static func _e(x: float, y := 0.0, z := 0.0) -> Basis:   # Grad -> Drehung (erst y, dann x, dann z)
	return Basis.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z)), EULER_ORDER_YXZ)


static func _rx(a: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(a))


static func _rz(a: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(a))


static func _arc(from: Vector3, to: Vector3) -> Basis:
	from = from.normalized()
	to = to.normalized()
	if from.dot(to) > 0.9999:
		return Basis()
	if from.dot(to) < -0.9999:
		return Basis(Vector3.FORWARD, PI)
	return Basis(Quaternion(from, to))


static func _dir(r: Dictionary, role: String) -> Vector3:
	return _g(r, role).y.normalized()


# ------------------------------------------------------------------ Posen -> Knochendrehungen
## pose: {"hips": [x,y,z], "hip_pos": Vector3 (in Beinlängen), "chest": [..], "head": [..],
##        "leg.L": [vor, seitlich, knie, fuß], "arm.L": [vor, abspreizen, ellbogen]}
static func _solve(r: Dictionary, p: Dictionary) -> Dictionary:
	var tot := {}   # Knochen-Index -> Gesamtdrehung im Modellraum
	var h: Array = p.get("hips", [0, 0, 0])
	var hips := _e(h[0], h[1], h[2])
	if r.b.has("hips"):
		tot[r.b.hips] = hips
	var chest := hips
	if r.b.has("chest"):
		var c: Array = p.get("chest", [0, 0, 0])
		chest = hips * _e(c[0], c[1], c[2])
		tot[r.b.chest] = chest
		for k in [["back1", 0.3], ["back2", 0.65]]:   # neues Rig: der Rumpf biegt sich über alle Wirbel
			if r.b.has(k[0]):
				tot[r.b[k[0]]] = hips * _e(c[0] * k[1], c[1] * k[1], c[2] * k[1])
	var top := chest
	if r.b.has("neck") and p.has("neck"):
		var c: Array = p.neck
		top = chest * _e(c[0], c[1], c[2])
		tot[r.b.neck] = top
	if r.b.has("head"):
		var c: Array = p.get("head", [0, 0, 0])
		tot[r.b.head] = top * _e(c[0], c[1], c[2])
	if r.b.has("tail") and p.has("tail"):
		var c: Array = p.tail
		tot[r.b.tail] = hips * _e(c[0], c[1], c[2])
	for sd in ["L", "R"]:
		var sx := 1.0 if sd == "L" else -1.0
		if r.b.has("thigh." + sd):   # Bein gerade nach unten richten, dann bewegen
			var lg: Array = p.get("leg." + sd, [0, 0, 0, 0])
			var d_th := _dir(r, "thigh." + sd)
			var hang := _arc(d_th, Vector3(0.1 * sx, -1, 0.0))
			var th := hips * _rx(-lg[0]) * _rz(lg[1]) * hang
			tot[r.b["thigh." + sd]] = th
			var sh := th
			if r.b.has("shin." + sd):
				var straight := _arc(_dir(r, "shin." + sd), d_th)
				var axis := (hang.inverse() * Vector3.RIGHT).normalized()
				sh = th * Basis(axis, deg_to_rad(lg[2])) * straight
				tot[r.b["shin." + sd]] = sh
			if r.b.has("foot." + sd):   # Fuß bleibt wie in der Ruhe zum Boden (+ Neigung: positiv = Zehen hoch)
				tot[r.b["foot." + sd]] = hips * _rx(-lg[3])
		if r.b.has("upper." + sd):   # Arm hängen lassen (egal ob T- oder A-Pose), dann bewegen
			var am: Array = p.get("arm." + sd, [0, 8, 12])
			var d_up := _dir(r, "upper." + sd)
			var hang := _arc(d_up, Vector3(0.12 * sx, -1, 0.0))
			var up := chest * _rx(-am[0]) * _rz(sx * am[1]) * hang
			if sd in r.hold and (not p.has("strike." + sd) or r.hold.size() == 2):
				up = chest * _rx(-clampf((am[0] - 4.0) * 0.25, -10.0, 35.0))
				tot[r.b["upper." + sd]] = up
				if r.b.has("fore." + sd):
					tot[r.b["fore." + sd]] = up
				continue
			tot[r.b["upper." + sd]] = up
			if r.b.has("fore." + sd):
				var straight := _arc(_dir(r, "fore." + sd), d_up)
				var axis := (hang.inverse() * Vector3.RIGHT).normalized()
				tot[r.b["fore." + sd]] = up * Basis(axis, deg_to_rad(-am[2])) * straight
				if sd in r.hold and p.has("strike." + sd) and r.b.has("hand." + sd):   # Keule steht quer in der Faust: Handgelenk schlägt mit durch
					tot[r.b["hand." + sd]] = _rx(p["strike." + sd]) * tot[r.b["fore." + sd]]
	for leg in ["fl_up.L", "fl_up.R", "hl_up.L", "hl_up.R"]:
		if r.b.has(leg) and p.has(leg):
			var q: Array = p[leg]
			var parent := chest if leg.begins_with("fl") and r.b.has("chest") else hips
			var d_up := _dir(r, leg)
			var hang := _arc(d_up, Vector3(0, -1, 0))
			var up := parent * _rx(-q[0]) * _rz(q[1] if q.size() > 1 else 0.0) * hang
			tot[r.b[leg]] = up
			var low: String = leg.replace("_up", "_low")
			if r.b.has(low):
				var straight := _arc(_dir(r, low), d_up)
				var axis := (hang.inverse() * Vector3.RIGHT).normalized()
				tot[r.b[low]] = up * Basis(axis, deg_to_rad(q[2] if q.size() > 2 else 0.0)) * straight
				var paw: String = leg.replace("_up", "_paw")
				if r.b.has(paw):   # Pfote: am Boden flach, in der Luft hängt sie nach hinten
					tot[r.b[paw]] = _rx(q[3] if q.size() > 3 else 0.0)
	p["_up"] = _ground(r, tot) / r.leg
	var out := {}
	for role in r.b:
		var i: int = r.b[role]
		if not tot.has(i):
			continue
		var par: int = r.sk.get_bone_parent(i)
		while par >= 0 and not tot.has(par):   # Zwischenknochen ohne eigene Bewegung: mitgedreht
			par = r.sk.get_bone_parent(par)
		var pt: Basis = tot.get(par, Basis())
		out[role] = _local(r, role, pt.inverse() * tot[i])
	return out


## Erzeugt eine Animation aus einer Posen-Funktion f(t in 0..1) -> Pose.
static func _bake(lib: AnimationLibrary, r: Dictionary, name: String, length: float, f: Callable, looped: bool) -> void:
	if r.own and lib.has_animation(name):
		return
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
	var n := maxi(2, int(round(length * FPS)))
	var fly := name == "run"   # beim Rennen sind beide Füße kurz in der Luft: Höhe fest, nur nie im Boden
	var rise := -INF
	if fly:
		for k in n:
			var p: Dictionary = f.call(float(k) / n)
			_solve(r, p)
			rise = maxf(rise, p._up - p.get("hip_pos", Vector3.ZERO).y)
	var tracks := {}
	var pos_t := -1
	for k in n + 1:
		var t := float(k) / n
		var p: Dictionary = f.call(t)
		var rots := _solve(r, p)
		for role in rots:
			if not tracks.has(role):
				var ti := a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(ti, NodePath("%s:%s" % [r.path, r.sk.get_bone_name(r.b[role])]))
				tracks[role] = ti
			a.rotation_track_insert_key(tracks[role], t * length, rots[role])
		if r.b.has("hips"):
			if pos_t < 0:
				pos_t = a.add_track(Animation.TYPE_POSITION_3D)
				a.track_set_path(pos_t, NodePath("%s:%s" % [r.path, r.sk.get_bone_name(r.b.hips)]))
			var off: Vector3 = p.get("hip_pos", Vector3.ZERO)
			if not r.soles.is_empty():
				off.y = off.y + rise if fly else p._up
			if p.has("lie"):   # im Liegen trägt der Rücken, nicht die Füße
				off.y = maxf(off.y, p.lie - 1.0)
			off *= r.leg
			var hi: int = r.b.hips
			var par: int = r.sk.get_bone_parent(hi)
			if par >= 0:
				off = r.sk.get_bone_global_rest(par).basis.orthonormalized().inverse() * off
			a.position_track_insert_key(pos_t, t * length, r.sk.get_bone_rest(hi).origin + off)
	if r.own:   # übrige Knochen in die Ruhe: sonst bliebe z. B. der Hals so stehen, wie ihn der letzte Hieb ließ
		for i in r.sk.get_bone_count():
			var path := NodePath("%s:%s" % [r.path, r.sk.get_bone_name(i)])
			if a.find_track(path, Animation.TYPE_ROTATION_3D) < 0:
				var ti := a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(ti, path)
				a.rotation_track_insert_key(ti, 0.0, r.sk.get_bone_rest(i).basis.get_rotation_quaternion())
	if lib.has_animation(name):
		lib.remove_animation(name)
	lib.add_animation(name, a)


## Neue Animation: alle Spuren von top, dazu die Spuren von base, die top nicht hat.
static func _merge(top: Animation, base: Animation) -> Animation:
	var a: Animation = top.duplicate(true)
	var have := {}
	for t in a.get_track_count():
		have[String(a.track_get_path(t))] = true
	for t in base.get_track_count():
		if have.has(String(base.track_get_path(t))):
			continue
		var n := a.add_track(base.track_get_type(t))
		a.track_set_path(n, base.track_get_path(t))
		for k in base.track_get_key_count(t):
			a.track_insert_key(n, base.track_get_key_time(t, k), base.track_get_key_value(t, k))
	a.loop_mode = Animation.LOOP_NONE
	return a


# ------------------------------------------------------------------ Gangzyklus
## Ein Bein: p = Phase 0..1, stance = Anteil am Boden. Gibt [vor, knie, fuß, heben] zurück.
static func _leg(p: float, amp: float, stance := 0.6, lift := 55.0) -> Array:
	p = fposmod(p, 1.0)
	if p < stance:   # am Boden: Fuß wandert gleichmäßig nach hinten
		var q := p / stance
		var fwd := amp * (1.0 - 2.0 * q)
		var knee := 10.0 * sin(PI * minf(q * 2.0, 1.0)) + 4.0   # federt beim Aufsetzen
		var foot := lerpf(12.0, 0.0, minf(q * 5.0, 1.0)) - 22.0 * maxf(0.0, (q - 0.75) / 0.25)   # Ferse, dann abrollen
		return [fwd, knee, foot, 0.0]
	var s := (p - stance) / (1.0 - stance)   # in der Luft: nach vorn schwingen, Knie hoch
	var e := s * s * (3.0 - 2.0 * s)
	return [amp * (-1.0 + 2.0 * e), lift * sin(PI * minf(s * 1.25, 1.0)), lerpf(-20.0, 12.0, e), sin(PI * s)]


# ------------------------------------------------------------------ Menschen und Orks
static func _humanoid(lib: AnimationLibrary, r: Dictionary, kind: String) -> void:
	var arms: bool = r.b.has("upper.L") and r.b.has("upper.R")
	var idle := func(t: float) -> Dictionary:
		var b := sin(t * TAU)
		var sway := sin(t * TAU + 0.6)
		# Becken und Beine stehen fest (sonst rutschen die Füße seitlich, die Figur wirkt schwebend);
		# geschaukelt wird nur der Oberkörper samt Kopf und Armen
		return {"hips": [0, 0, 0], "hip_pos": Vector3.ZERO,
			"chest": [2.0 + 1.5 * b, 0, 2.2 * sway], "head": [-1.0 * b, 4.0 * sin(t * TAU), -0.8 * sway],
			"leg.L": [2, 3, 6, 0], "leg.R": [-2, -2, 4, 0],
			"arm.L": [4 + 2 * b, 10, 14 + 3 * b], "arm.R": [4 + 2 * b, 10, 14 + 3 * b]}
	_bake(lib, r, "idle", 3.2, idle, true)
	var gait := func(amp: float, arm_amp: float, lean: float, bob: float, stance: float, lift: float, dir: Vector2) -> Callable:
		return func(t: float) -> Dictionary:
			var l := _leg(t, amp, stance, lift)
			var rr := _leg(t + 0.5, amp, stance, lift)
			var s := sin(t * TAU)
			var fz := dir.y
			var fx := dir.x
			var p := {
				"hips": [lean * 0.3, 6.0 * s * fz, 3.0 * sin(t * TAU) * (1.0 if fz != 0 else 0.4)],
				"hip_pos": Vector3(0.02 * s * fz, -bob * (0.5 + 0.5 * cos(t * TAU * 2.0)), 0),
				"chest": [lean, -9.0 * s * fz, -2.0 * s],
				"head": [-lean * 0.6, 4.0 * s * fz, 1.5 * s],
				"leg.L": [l[0] * fz, -l[0] * fx * 1.2 + 4.0 * absf(fx), l[1], l[2] * absf(fz)],
				"leg.R": [rr[0] * fz, -rr[0] * fx * 1.2 - 4.0 * absf(fx), rr[1], rr[2] * absf(fz)],
			}
			if arms:
				var swing := arm_amp * s * fz
				p["arm.L"] = [swing + 4, 10 + 4 * absf(fx), 18 + maxf(0.0, swing) * 0.7]
				p["arm.R"] = [-swing + 4, 10 + 4 * absf(fx), 18 + maxf(0.0, -swing) * 0.7]
			return p
	_bake(lib, r, "walk", 1.05, gait.call(26.0, 24.0, 5.0, 0.035, 0.6, 50.0, Vector2(0, 1)), true)
	_bake(lib, r, "run", 0.68, gait.call(40.0, 45.0, 14.0, 0.06, 0.42, 85.0, Vector2(0, 1)), true)
	if not r.hold.is_empty() and lib.has_animation("cast"):   # zaubern: Stab heben, kurz halten, senken
		_bake(lib, r, "cast", lib.get_animation("cast").length, func(t: float) -> Dictionary:
			var k := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(0.7, 1.0, t))
			return {"hip_pos": Vector3.ZERO, "chest": [2.0 - 8.0 * k, -6.0 * k, 0], "head": [-6.0 * k, 0, 0],
				"leg.L": [2 + 6 * k, 3, 6 + 6 * k, 0], "leg.R": [-2 - 4 * k, -2, 4 + 4 * k, 0],
				"arm.L": [4 + 140 * k, 10, 14], "arm.R": [4 + 60 * k, 12 + 8 * k, 14 + 20 * k]}, false)
	if kind == "archer":
		# Seitwärtsgehen (Blick zum Ziel): links = +X, rechts = -X
		_bake(lib, r, "strafe_l", 0.9, gait.call(22.0, 0.0, 6.0, 0.03, 0.6, 40.0, Vector2(1, 0)), true)
		_bake(lib, r, "strafe_r", 0.9, gait.call(22.0, 0.0, 6.0, 0.03, 0.6, 40.0, Vector2(-1, 0)), true)
		if lib.has_animation("attack"):   # schießen und dabei seitlich weitergehen
			var shot: Animation = lib.get_animation("attack")
			var steps := maxf(1.0, round(shot.length / 0.9))
			for sd in [["shoot_l", Vector2(1, 0)], ["shoot_r", Vector2(-1, 0)]]:
				var legs: Callable = gait.call(22.0, 0.0, 6.0, 0.03, 0.6, 40.0, sd[1])
				_bake(lib, r, "_tmp", shot.length, func(t: float) -> Dictionary: return legs.call(fposmod(t * steps, 1.0)), false)
				lib.add_animation(sd[0], _merge(shot, lib.get_animation("_tmp")))
				lib.remove_animation("_tmp")
	if kind.begins_with("melee") and arms:   # "melee_old" = alter, weiter Hieb (Skelette)
		var old := kind == "melee_old"
		_bake(lib, r, "attack2" if r.own else "attack", 1.0, func(t: float) -> Dictionary: return _swing_pose(t, old), false)


## Keulen-/Schwerthieb mit der rechten Hand: Gewicht zurück und weit ausholen (0,0–0,38 s),
## Ausfallschritt und Schlag (0,38–0,5 s, Treffer bei 0,48 s), durchziehen, zurück in den Stand.
const _SWING_OLD := [
	[0.38, {"hips": [-3, -8, 0], "hp": Vector3(0, -0.04, -0.06), "chest": [-10, -18, 3], "head": [6, 18, 0],
		"lL": [16, 0, 18, 6], "lR": [-14, 0, 14, 0], "aL": [45, 20, 25], "aR": [165, 25, 70]}],
	[0.47, {"hips": [4, 8, 0], "hp": Vector3(0, -0.08, 0.14), "chest": [14, 15, -3], "head": [-10, -10, 0],
		"lL": [32, 0, 38, 0], "lR": [-26, 0, 8, -8], "aL": [-10, 25, 30], "aR": [45, 10, 10]}],
	[0.6, {"hips": [5, 10, 0], "hp": Vector3(0, -0.08, 0.15), "chest": [16, 18, -4], "head": [-10, -14, 0],
		"lL": [32, 0, 40, 0], "lR": [-26, 0, 8, -8], "aL": [-15, 25, 30], "aR": [-15, 10, 12]}],
]


static func _swing_pose(t: float, old := false) -> Dictionary:
	var keys := [
		[0.0, {"hips": [0, 0, 0], "hp": Vector3(0, -0.02, 0), "chest": [4, 0, 0], "head": [0, 0, 0],
			"lL": [6, 0, 12, 0], "lR": [-6, 0, 10, 0], "aL": [10, 14, 20], "aR": [20, 12, 40]}],
		[0.38, {"hips": [-2, -5, 0], "hp": Vector3(0, -0.04, -0.03), "chest": [-6, -12, 2], "head": [4, 10, 0],
			"lL": [12, 0, 16, 4], "lR": [-10, 0, 12, 0], "aL": [35, 18, 30], "aR": [135, 30, 85]}],
		[0.47, {"hips": [3, 5, 0], "hp": Vector3(0, -0.07, 0.09), "chest": [10, 10, -2], "head": [-6, -6, 0],
			"lL": [26, 0, 32, 0], "lR": [-20, 0, 10, -6], "aL": [5, 20, 30], "aR": [70, 15, 25]}],
		[0.6, {"hips": [4, 7, 0], "hp": Vector3(0, -0.07, 0.10), "chest": [12, 12, -3], "head": [-6, -8, 0],
			"lL": [26, 0, 34, 0], "lR": [-20, 0, 10, -6], "aL": [0, 20, 30], "aR": [0, 12, 18]}],
		[1.0, {"hips": [0, 0, 0], "hp": Vector3(0, -0.02, 0), "chest": [4, 0, 0], "head": [0, 0, 0],
			"lL": [6, 0, 12, 0], "lR": [-6, 0, 10, 0], "aL": [10, 14, 20], "aR": [20, 12, 40]}],
	]
	if old:
		keys = [keys[0]] + _SWING_OLD + [keys[4]]
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var a: Dictionary = keys[i][1]
	var b: Dictionary = keys[i + 1][1]
	var w := clampf((t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]), 0.0, 1.0)
	w = w * w * (3.0 - 2.0 * w) if i != 1 else w * w   # der Schlag beschleunigt
	var m := func(k: String):
		if a[k] is Vector3:
			return a[k].lerp(b[k], w)
		var o := []
		for j in a[k].size():
			o.append(lerpf(a[k][j], b[k][j], w))
		return o
	return {"strike.R": 60.0 * smoothstep(0.38, 0.47, t) * (1.0 - smoothstep(0.6, 1.0, t)),
		"hips": m.call("hips"), "hip_pos": m.call("hp"), "chest": m.call("chest"), "head": m.call("head"),
		"leg.L": m.call("lL"), "leg.R": m.call("lR"), "arm.L": m.call("aL"), "arm.R": m.call("aR")}


# ------------------------------------------------------------------ Zweite Todesart
## Knochennamen aus Mixamo (Ork): nur für den Sturz, seine übrigen Bewegungen bringt er selbst mit.
const MIXAMO := {"hips": "Hips", "back1": "Spine", "back2": "Spine1", "chest": "Spine2", "neck": "Neck", "head": "Head",
	"upper.L": "LeftArm", "fore.L": "LeftForeArm", "upper.R": "RightArm", "fore.R": "RightForeArm",
	"thigh.L": "LeftUpLeg", "shin.L": "LeftLeg", "foot.L": "LeftFoot", "thigh.R": "RightUpLeg", "shin.R": "RightLeg", "foot.R": "RightFoot"}


## Gibt jedem Modell mit Becken die Bewegung "dead2": nach hinten umfallen (einmal je Modell).
static func add_fall(ap: AnimationPlayer) -> void:
	var lib := ap.get_animation_library("") if ap.has_animation_library("") else null
	var sk := _skeleton(ap)
	if lib == null or sk == null or lib.has_animation("dead2"):
		return
	var r := _rig(ap, sk)
	if not r.b.has("hips"):
		for role in MIXAMO:
			var i := sk.find_bone("mixamorig_" + MIXAMO[role])
			if i >= 0:
				r.b[role] = i
		if not r.b.has("hips"):
			return
		r.leg = maxf(sk.get_bone_global_rest(r.b.hips).origin.y, 0.01)
		r.soles = _soles(r)
	r.own = true   # alle übrigen Knochen in die Ruhe
	var top: int = r.b.get("head", r.b.hips)
	var spine := sk.get_bone_global_rest(top).origin - sk.get_bone_global_rest(r.b.hips).origin
	if spine.normalized().y > 0.6:
		_bake(lib, r, "dead2", 1.5, _fall_back, false)
	else:
		_bake(lib, r, "dead2", 1.4, _fall_quad, false)


## Zweibeiner: getroffen, Arme fliegen hoch, stürzt nach hinten auf den Rücken und bleibt liegen.
static func _fall_back(t: float) -> Dictionary:
	var jolt := sin(PI * clampf(t / 0.22, 0.0, 1.0))
	var f := clampf((t - 0.12) / 0.43, 0.0, 1.0)
	f = f * f   # fällt immer schneller
	var hit := sin(PI * clampf((t - 0.55) / 0.2, 0.0, 1.0))   # prallt kurz auf
	var rest := smoothstep(0.55, 0.9, t)
	var a := deg_to_rad(88.0 * f - 5.0 * hit)
	var fling := smoothstep(0.05, 0.4, t)
	var knee := 26.0 * sin(PI * clampf((t - 0.08) / 0.5, 0.0, 1.0))
	return {"hips": [-rad_to_deg(a), 0, 0], "hip_pos": Vector3(0, cos(a) - 1.0, -sin(a)), "lie": 0.15,
		"chest": [-10.0 * jolt + 12.0 * hit, 6.0 * fling, 0], "head": [-14.0 * jolt + 20.0 * hit, 22.0 * rest, 0], "neck": [0, 0, 0],
		"leg.L": [18.0 * hit + 8.0 * rest, 8.0 * fling, knee + 14.0 * rest, 0], "leg.R": [10.0 * hit, -10.0 * fling, knee, 0],
		"arm.L": [70.0 * fling * (1.0 - rest) - 6.0 * rest, 20.0 + 50.0 * fling, 30.0], "arm.R": [60.0 * fling * (1.0 - rest) - 6.0 * rest, 20.0 + 35.0 * fling, 24.0]}


## Vierbeiner: bäumt sich auf und kippt nach hinten auf den Rücken, die Beine werden schlaff.
static func _fall_quad(t: float) -> Dictionary:
	var up := smoothstep(0.0, 0.32, t)
	var over := clampf((t - 0.28) / 0.34, 0.0, 1.0)
	over *= over
	var limp := smoothstep(0.6, 1.0, t)
	var p := {"hips": [-60.0 * up - 115.0 * over, 0, 24.0 * limp], "hip_pos": Vector3(0, 0, -0.5 * over), "lie": 0.95 - 0.6 * over, "chest": [0, 0, 0],
		"head": [-20.0 * up + 30.0 * limp, 18.0 * limp, 0], "neck": [-12.0 * up, 10.0 * limp, 0], "tail": [0, 0, 0]}
	for leg in ["fl_up.L", "fl_up.R", "hl_up.L", "hl_up.R"]:
		var front: bool = leg.begins_with("fl")
		p[leg] = [(35.0 if front else 20.0) * up * (1.0 - 0.6 * limp), 0.0, (50.0 if front else -45.0) * up, 0.0]
	return p


# ------------------------------------------------------------------ Vierbeiner
static func _quad(lib: AnimationLibrary, r: Dictionary) -> void:
	var neck: bool = r.b.has("neck")
	var idle := func(t: float) -> Dictionary:
		var b := sin(t * TAU)
		var look := sin(t * TAU * 0.5)
		var p := {"hip_pos": Vector3(0, 0.008 * b, 0), "fl_up.L": [0, 0, 0], "fl_up.R": [0, 0, 0], "hl_up.L": [0, 0, 0], "hl_up.R": [0, 0, 0]}
		p["head"] = [3.0 * b, 14.0 * look, 0]
		if neck:
			p["neck"] = [-2.0 * b, 6.0 * look, 0]
		if r.b.has("tail"):
			p["tail"] = [0, 18.0 * sin(t * TAU * 2.0), 0]
		return p
	_bake(lib, r, "idle", 4.0, idle, true)
	# Schritt: hinten links, vorn links, hinten rechts, vorn rechts (wie echte Vierbeiner)
	var walk := func(amp: float, stance: float, lift: float, ph: Array, bob: float, nod: float) -> Callable:
		return func(t: float) -> Dictionary:
			var p := {}
			var legs := ["hl_up.L", "fl_up.L", "hl_up.R", "fl_up.R"]
			for i in 4:
				var g := _leg(t + ph[i], amp, stance, lift)
				var front: bool = legs[i].begins_with("fl")
				p[legs[i]] = [g[0], 0.0, g[1] * (1.0 if front else -0.5), 45.0 * g[3] * (1.0 if front else 0.8)]
			var s := sin(t * TAU)
			p["hips"] = [0, 4.0 * s, 2.5 * s]
			p["hip_pos"] = Vector3(0, -bob * (0.5 + 0.5 * cos(t * TAU * 2.0)), 0)
			if r.b.has("spine"):
				p["chest"] = [0, -5.0 * s, -2.0 * s]
			if neck:
				p["neck"] = [nod * cos(t * TAU * 2.0), -3.0 * s, 0]
			p["head"] = [-nod * 0.6 * cos(t * TAU * 2.0), 2.0 * s, 0]
			if r.b.has("tail"):
				p["tail"] = [5, 14.0 * sin(t * TAU + 1.0), 0]
			return p
	_bake(lib, r, "walk", 1.0, walk.call(20.0, 0.66, 35.0, [0.0, 0.25, 0.5, 0.75], 0.025, 5.0), true)
	# Rennen: Trab (diagonale Paare) mit etwas Sprung
	_bake(lib, r, "run", 0.55, walk.call(32.0, 0.45, 55.0, [0.0, 0.5, 0.5, 0.0], 0.06, 8.0), true)
	if lib.has_animation("graze"):
		var graze := func(t: float) -> Dictionary:
			var chew := sin(t * TAU * 3.0)
			var p := {"hips": [0, 0, 0], "fl_up.L": [-6, 0, 4], "fl_up.R": [8, 0, 6], "hl_up.L": [0, 0, 0], "hl_up.R": [0, 0, 0]}
			p["chest"] = [6, 0, 0]
			if neck:
				p["neck"] = [55 + 3.0 * chew, 6.0 * sin(t * TAU), 0]
			p["head"] = [20 + 4.0 * chew, 0, 0]
			if r.b.has("tail"):
				p["tail"] = [0, 20.0 * sin(t * TAU * 2.0), 0]
			return p
		_bake(lib, r, "graze", 3.0, graze, true)
	if lib.has_animation("attack"):   # ducken, dann nach vorn schnappen
		var bite := func(t: float) -> Dictionary:
			var dip := sin(PI * minf(t / 0.4, 1.0)) if t < 0.4 else 0.0
			var lunge := sin(PI * clampf((t - 0.35) / 0.4, 0.0, 1.0))
			var p := {"hips": [-8 * dip + 6 * lunge, 0, 0], "hip_pos": Vector3(0, -0.12 * dip + 0.05 * lunge, -0.1 * dip + 0.3 * lunge),
				"fl_up.L": [-10 * dip + 35 * lunge, 0, 30 * dip], "fl_up.R": [-10 * dip + 30 * lunge, 0, 30 * dip],
				"hl_up.L": [10 * dip - 25 * lunge, 0, -30 * dip], "hl_up.R": [10 * dip - 25 * lunge, 0, -30 * dip]}
			if neck:
				p["neck"] = [12 * dip - 25 * lunge, 0, 0]
			p["head"] = [-10 * dip + 20 * lunge, 0, 0]
			return p
		_bake(lib, r, "attack", 0.75, bite, false)


# ------------------------------------------------------------------ Huhn (zwei Beine)
static func _bird(lib: AnimationLibrary, r: Dictionary) -> void:
	var walk := func(amp: float, stance: float, nod: float) -> Callable:
		return func(t: float) -> Dictionary:
			var l := _leg(t, amp, stance, 60.0)
			var rr := _leg(t + 0.5, amp, stance, 60.0)
			var s := sin(t * TAU)
			# Huhn: Kopf bleibt stehen und ruckt dann vor (doppelt so schnell wie der Schritt)
			var jerk := fposmod(t * 2.0, 1.0)
			var head_push := -nod + 2.0 * nod * (jerk * jerk if jerk < 0.7 else 1.0 - (jerk - 0.7) / 0.3)
			var p := {"hips": [0, 6.0 * s, 4.0 * s], "hip_pos": Vector3(0, -0.04 * (0.5 + 0.5 * cos(t * TAU * 2.0)), 0),
				"hl_up.L": [l[0], 0.0, -l[1]], "hl_up.R": [rr[0], 0.0, -rr[1]],
				"neck": [head_push, -5.0 * s, 0], "head": [-head_push * 0.8, 0, 0]}
			if r.b.has("tail"):
				p["tail"] = [0, 8.0 * s, 0]
			return p
	_bake(lib, r, "walk", 0.6, walk.call(28.0, 0.6, 14.0), true)
	_bake(lib, r, "run", 0.36, walk.call(40.0, 0.45, 8.0), true)
	var idle := func(t: float) -> Dictionary:
		var look := 1.0 if fposmod(t, 0.5) < 0.25 else -1.0
		return {"hip_pos": Vector3(0, 0.01 * sin(t * TAU), 0), "hl_up.L": [0, 0, 0], "hl_up.R": [0, 0, 0],
			"neck": [0, 0, 0], "head": [0, 25.0 * look * minf(t * 10.0, 1.0), 8.0 * look]}
	_bake(lib, r, "idle", 3.0, idle, true)
