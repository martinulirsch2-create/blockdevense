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
const HOLD := {}   # die neuen Figuren bekommen ihre Waffen in die Faust (enemy.gd ARMS)
## Diese Figuren passen schon genau so, wie sie sind: keine Bodenkorrektur
const AS_IS := ["orc"]
## Neue Figuren (tools/rig_figure.py): bringen Gehen, Rennen, Hieb und Sterben im Modell mit, nur der Rest wird berechnet.
const OWN := ["player", "golem", "dwarf", "orc_brawler", "orc_archer", "orc_chief", "troll", "cultist", "witch", "skeleton", "skeleton_small", "dark_knight",
	"worker_lumber", "worker_stone", "worker_farmer", "worker_idle", "worker_mason", "worker_chef", "worker_angler", "worker_warrior", "worker_hunter", "worker_sawyer", "worker_fletcher", "worker_archer", "worker_coal", "worker_knight", "worker_healer", "worker_tax", "black_market", "trader", "king"]
## Zauberer: so lange dauert ihr Zauber (Sekunden)
const CASTS := {"cultist": 1.25, "witch": 1.25, "orc_chief": 1.3}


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
	r["cast"] = CASTS.get(key, 0.0)
	r["staff"] = key in ["cultist", "witch"]
	r["key"] = key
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
				if p.has("wrist." + sd) and r.b.has("hand." + sd):   # Handgelenk gleicht aus: Stab bleibt aufrecht
					tot[r.b["hand." + sd]] = _rx(p["wrist." + sd]) * tot[r.b["fore." + sd]]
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
	if kind == "king":   # fremder König: sitzt breitbeinig auf dem Baumstumpf, links der Bogen, rechte Hand auf dem Knie
		_bake(lib, r, "idle", 4.0, func(t: float) -> Dictionary:
			var b := sin(t * TAU)
			return {"hips": [0, 0, 0], "hip_pos": Vector3.ZERO, "chest": [5.0 + 1.2 * b, 0, 0], "head": [-3.0 - b, 7.0 * sin(t * TAU), 0],
				"leg.L": [82, 16, 84, 0], "leg.R": [80, -16, 82, 0], "arm.L": [58 + b, 4, 14], "arm.R": [34 + b, 12, 42]}, true)
		return
	var idle := func(t: float) -> Dictionary:
		var b := sin(t * TAU)
		var sway := sin(t * TAU + 0.6)
		# Becken und Beine stehen fest (sonst rutschen die Füße seitlich, die Figur wirkt schwebend);
		# geschaukelt wird nur der Oberkörper samt Kopf und Armen
		var p := {"hips": [0, 0, 0], "hip_pos": Vector3.ZERO,
			"chest": [2.0 + 1.5 * b, 0, 2.2 * sway], "head": [-1.0 * b, 4.0 * sin(t * TAU), -0.8 * sway],
			"leg.L": [2, 3, 6, 0], "leg.R": [-2, -2, 4, 0],
			"arm.L": [4 + 2 * b, 10, 14 + 3 * b], "arm.R": [4 + 2 * b, 10, 14 + 3 * b]}
		if r.staff:   # auf den Stab gestützt
			p["arm.R"] = [12, 14, 34 + 2 * b]
			p["wrist.R"] = 46.0 + 2 * b
		return p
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
	if r.staff:   # Kultist und Hexe fuchteln mit dem Stab und stoßen ihn bei 0,62 s zum Ziel: da löst sich der Zauber (enemy.gd _cast)
		for v in [["cast", 1.0], ["cast2", -1.0]]:
			_bake(lib, r, v[0], r.cast, func(t: float) -> Dictionary: return _wave(t, v[1]), false)
	elif r.cast > 0.0:   # Häuptling: Feuerkeule heben und nach vorn stoßen
		_bake(lib, r, "cast", r.cast, func(t: float) -> Dictionary:
			var up := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.62, 1.0, t))
			var push := smoothstep(0.26, 0.4, t) * (1.0 - smoothstep(0.55, 0.9, t))
			var arm := 4.0 + 100.0 * up - 14.0 * push
			var bend := 14.0 + 50.0 * up - 44.0 * push
			return {"hips": [3.0 * push, 0, 0], "hip_pos": Vector3(0, 0, 0.05 * push - 0.03 * up), "chest": [2.0 - 10.0 * up + 14.0 * push, -8.0 * up + 16.0 * push, 0], "head": [-6.0 * push, -4.0 * push, 0],
				"leg.L": [2 + 14 * push, 3, 6 + 14 * push, 0], "leg.R": [-2 - 12 * push, -2, 4 + 6 * up, 0],
				"arm.L": [4 + 80 * up, 12 + 10 * up, 14 + 40 * up - 30 * push], "arm.R": [arm, 12, bend],
				"wrist.R": (arm + bend) * 0.55 * up}, false)
	if STYLES.has(r.key):   # eigene Angriffe dieser Figur
		var n := 0
		for keys in STYLES[r.key]:
			n += 1
			var clip := "attack" if n == 1 else "attack%d" % n
			if lib.has_animation(clip):
				lib.remove_animation(clip)
			var length: float = keys[-1][0]
			_bake(lib, r, clip, length, func(t: float) -> Dictionary: return _style_pose(keys, t * length), false)
	for clip: String in SPECIAL_FOR.get(r.key, []):
		var ks: Array = SPECIALS[clip]
		_bake(lib, r, clip, ks[-1][0], func(t: float) -> Dictionary: return _style_pose(ks, t * float(ks[-1][0])), false)
	# Seitwärtsgehen (Blick zum Ziel): links = +X, rechts = -X
	_bake(lib, r, "strafe_l", 0.9, gait.call(22.0, 0.0, 6.0, 0.03, 0.6, 40.0, Vector2(1, 0)), true)
	_bake(lib, r, "strafe_r", 0.9, gait.call(22.0, 0.0, 6.0, 0.03, 0.6, 40.0, Vector2(-1, 0)), true)
	if kind == "archer":
		# Bogenschuss: seitlich hinstellen, Bogenarm zum Ziel, Sehne bis ans Kinn ziehen, bei 0,72 s loslassen (enemy.gd _shoot_arrow)
		_bake(lib, r, "attack", 1.3, func(t: float) -> Dictionary:
			var aim := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.75, 1.0, t))
			var draw := smoothstep(0.2, 0.5, t) * (1.0 - smoothstep(0.553, 0.575, t))
			var let := smoothstep(0.553, 0.6, t) * (1.0 - smoothstep(0.75, 1.0, t))
			return {"hips": [0, -30.0 * aim, 0], "hip_pos": Vector3(0, -0.02 * aim, 0), "chest": [2.0, -42.0 * aim, 0], "head": [0, 68.0 * aim, 0],
				"leg.L": [2 + 12 * aim, 26 * aim, 6 + 4 * aim, 0], "leg.R": [-2 - 12 * aim, -20 * aim, 4 + 4 * aim, 0],
				"arm.L": [4 + 82 * aim, 10 + 76 * aim, 14 - 10 * aim], "arm.R": [4 + 76 * aim - 74 * draw - 80 * let, 10 + 6 * aim + 66 * draw + 70 * let, 14 + 20 * aim + 106 * draw + 40 * let]}, false)
		if lib.has_animation("attack"):   # schießen und dabei seitlich weitergehen
			var shot: Animation = lib.get_animation("attack")
			var steps := maxf(1.0, round(shot.length / 0.9))
			for sd in [["shoot_l", Vector2(1, 0)], ["shoot_r", Vector2(-1, 0)]]:
				var legs: Callable = gait.call(22.0, 0.0, 6.0, 0.03, 0.6, 40.0, sd[1])
				_bake(lib, r, "_tmp", shot.length, func(t: float) -> Dictionary: return legs.call(fposmod(t * steps, 1.0)), false)
				lib.add_animation(sd[0], _merge(shot, lib.get_animation("_tmp")))
				lib.remove_animation("_tmp")
	if kind.begins_with("melee") and arms and not STYLES.has(r.key):   # "melee_old" = alter, weiter Hieb (Skelette)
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


## Angriffe je Figur: [Sekunde, Pose], Treffer immer bei 0,47 s (enemy.gd _attack). Arm: [vor/hoch, seitlich, Ellbogen], wR = Handgelenk (Waffe nach vorn kippen).
const _STAND := {"hips": [0, 0, 0], "hp": Vector3.ZERO, "chest": [3, 0, 0], "head": [0, 0, 0], "lL": [6, 0, 12, 0], "lR": [-6, 0, 10, 0], "aL": [10, 12, 20], "aR": [12, 12, 25], "wR": 0}
const _SLAM := [[0.0, _STAND],   # Keule über den Kopf und mit dem ganzen Gewicht auf den Boden
	[0.32, {"hips": [-6, -6, 0], "hp": Vector3(0, 0, -0.08), "chest": [-16, -14, 0], "head": [12, 10, 0], "lL": [22, 0, 30, 6], "lR": [-12, 0, 14, 0], "aL": [95, 25, 40], "aR": [168, 14, 50], "wR": 0}],
	[0.47, {"hips": [22, 6, 0], "hp": Vector3(0, -0.2, 0.18), "chest": [30, 10, 0], "head": [-26, -8, 0], "lL": [46, 0, 62, 0], "lR": [-16, 0, 40, -14], "aL": [20, 40, 40], "aR": [72, 2, 8], "wR": 62}],
	[0.72, {"hips": [24, 6, 0], "hp": Vector3(0, -0.22, 0.18), "chest": [32, 10, 0], "head": [-26, -8, 0], "lL": [46, 0, 64, 0], "lR": [-16, 0, 42, -14], "aL": [14, 42, 40], "aR": [66, 2, 8], "wR": 62}],
	[1.3, _STAND]]
const _THRUST := [[0.0, _STAND],   # Stich: Klinge an die Hüfte ziehen, mit Ausfallschritt gerade nach vorn
	[0.3, {"hips": [0, -22, 0], "hp": Vector3(0, -0.06, -0.12), "chest": [2, -34, 0], "head": [0, 50, 0], "lL": [18, 0, 26, 0], "lR": [-10, -10, 26, 0], "aL": [62, 14, 55], "aR": [-38, 16, 112], "wR": 58}],
	[0.47, {"hips": [6, 12, 0], "hp": Vector3(0, -0.14, 0.3), "chest": [12, 34, 0], "head": [-8, -38, 0], "lL": [48, 0, 56, 0], "lR": [-34, 0, 10, -20], "aL": [-10, 30, 40], "aR": [84, 2, 4], "wR": 74}],
	[0.62, {"hips": [6, 12, 0], "hp": Vector3(0, -0.14, 0.3), "chest": [12, 32, 0], "head": [-8, -36, 0], "lL": [48, 0, 56, 0], "lR": [-34, 0, 10, -20], "aL": [-10, 30, 40], "aR": [82, 2, 6], "wR": 74}],
	[1.05, _STAND]]
const _STAFF := [[0.0, {"hips": [0, 0, 0], "hp": Vector3.ZERO, "chest": [3, 0, 0], "head": [0, 0, 0], "lL": [2, 3, 6, 0], "lR": [-2, -2, 4, 0], "aL": [4, 10, 14], "aR": [12, 14, 34], "wR": 46}],   # Stab hochreißen und den Kopf des Stabs nach vorn schlagen
	[0.3, {"hips": [-2, -14, 0], "hp": Vector3(0, -0.02, -0.06), "chest": [-10, -24, 0], "head": [6, 32, 0], "lL": [18, 0, 22, 0], "lR": [-10, 0, 14, 0], "aL": [60, 24, 50], "aR": [112, 16, 56], "wR": 140}],
	[0.47, {"hips": [6, 8, 0], "hp": Vector3(0, -0.1, 0.16), "chest": [16, 18, 0], "head": [-12, -20, 0], "lL": [36, 0, 42, 0], "lR": [-24, 0, 12, -12], "aL": [10, 40, 40], "aR": [70, 6, 14], "wR": 166}],
	[0.62, {"hips": [6, 8, 0], "hp": Vector3(0, -0.1, 0.16), "chest": [16, 20, 0], "head": [-12, -20, 0], "lL": [36, 0, 42, 0], "lR": [-24, 0, 12, -12], "aL": [10, 40, 40], "aR": [64, 6, 16], "wR": 166}],
	[1.1, {"hips": [0, 0, 0], "hp": Vector3.ZERO, "chest": [3, 0, 0], "head": [0, 0, 0], "lL": [2, 3, 6, 0], "lR": [-2, -2, 4, 0], "aL": [4, 10, 14], "aR": [12, 14, 34], "wR": 46}]]
const STYLES := {
	"cultist": [_STAFF],
	"witch": [_STAFF],
	"skeleton": [
		[[0.0, _STAND],   # Schnitt von rechts oben nach links unten, Schild voran
			[0.3, {"hips": [0, -16, 0], "hp": Vector3(0, -0.03, -0.06), "chest": [-6, -30, -4], "head": [2, 40, 0], "lL": [18, 0, 22, 0], "lR": [-12, 0, 16, 0], "aL": [58, 8, 62], "aR": [140, 58, 60], "wR": 0}],
			[0.47, {"hips": [4, 10, 0], "hp": Vector3(0, -0.09, 0.14), "chest": [14, 22, 6], "head": [-6, -22, 0], "lL": [34, 0, 38, 0], "lR": [-24, 0, 10, -10], "aL": [30, 20, 70], "aR": [62, 4, 6], "wR": 48}],
			[0.62, {"hips": [4, 18, 0], "hp": Vector3(0, -0.09, 0.14), "chest": [16, 40, 8], "head": [-8, -44, 0], "lL": [34, 0, 38, 0], "lR": [-24, 0, 10, -10], "aL": [16, 26, 70], "aR": [22, -34, 24], "wR": 40}],
			[1.1, _STAND]],
		_THRUST],
	"skeleton_small": [
		[[0.0, _STAND],   # geduckt, zwei schnelle Hiebe hin und her
			[0.2, {"hips": [12, -14, 0], "hp": Vector3(0, -0.12, 0), "chest": [16, -36, 0], "head": [-16, 44, 0], "lL": [30, 0, 50, 0], "lR": [0, 0, 50, 0], "aL": [40, 40, 60], "aR": [70, 80, 40], "wR": 40}],
			[0.33, {"hips": [14, 10, 0], "hp": Vector3(0, -0.14, 0.12), "chest": [18, 40, 0], "head": [-18, -46, 0], "lL": [40, 0, 56, 0], "lR": [-10, 0, 40, -8], "aL": [0, 60, 50], "aR": [62, -30, 24], "wR": 60}],
			[0.47, {"hips": [14, -4, 0], "hp": Vector3(0, -0.14, 0.2), "chest": [18, -8, 0], "head": [-18, 8, 0], "lL": [44, 0, 56, 0], "lR": [-14, 0, 40, -8], "aL": [20, 60, 50], "aR": [70, 30, 4], "wR": 64}],
			[0.58, {"hips": [12, -14, 0], "hp": Vector3(0, -0.12, 0.16), "chest": [14, -36, 0], "head": [-14, 40, 0], "lL": [40, 0, 50, 0], "lR": [-12, 0, 40, -8], "aL": [40, 40, 60], "aR": [66, 78, 14], "wR": 60}],
			[0.95, _STAND]],
		[[0.0, _STAND],   # springt an und reißt mit beiden Krallen nach unten
			[0.26, {"hips": [-4, 0, 0], "hp": Vector3(0, -0.2, -0.08), "chest": [-10, 0, 0], "head": [10, 0, 0], "lL": [36, 0, 70, 0], "lR": [30, 0, 66, 0], "aL": [150, 40, 60], "aR": [150, 40, 60], "wR": 0}],
			[0.47, {"hips": [20, 0, 0], "hp": Vector3(0, 0.0, 0.3), "chest": [26, 0, 0], "head": [-30, 0, 0], "lL": [44, 0, 40, 0], "lR": [-30, 0, 24, -20], "aL": [66, 6, 14], "aR": [66, 6, 14], "wR": 50}],
			[0.6, {"hips": [24, 0, 0], "hp": Vector3(0, -0.12, 0.26), "chest": [30, 0, 0], "head": [-34, 0, 0], "lL": [44, 0, 56, 0], "lR": [-26, 0, 34, -14], "aL": [14, 10, 20], "aR": [14, 10, 20], "wR": 40}],
			[1.0, _STAND]]],
	"troll": [
		[[0.0, _STAND],   # Rundschlag: Keule weit nach rechts hinten, dann waagrecht durch alles hindurch
			[0.3, {"hips": [2, -26, 0], "hp": Vector3(0, -0.06, -0.04), "chest": [6, -52, 6], "head": [-4, 60, 0], "lL": [16, 10, 24, 0], "lR": [-12, -14, 26, 0], "aL": [30, 40, 50], "aR": [58, 84, 16], "wR": 58}],
			[0.47, {"hips": [6, 6, 0], "hp": Vector3(0, -0.1, 0.12), "chest": [16, 8, -4], "head": [-14, -8, 0], "lL": [30, 6, 36, 0], "lR": [-20, -8, 18, -8], "aL": [0, 60, 40], "aR": [72, 26, 2], "wR": 74}],
			[0.66, {"hips": [6, 30, 0], "hp": Vector3(0, -0.1, 0.12), "chest": [16, 62, -8], "head": [-12, -60, 0], "lL": [30, 0, 36, 0], "lR": [-22, 0, 20, -12], "aL": [-20, 50, 40], "aR": [66, -30, 20], "wR": 70}],
			[1.3, _STAND]],
		_SLAM],
	"golem": [_SLAM,
		[[0.0, _STAND],   # Schwinger: die rechte Faust holt weit aus und fegt waagrecht nach links
			[0.3, {"hips": [2, -30, 0], "hp": Vector3(0, -0.06, -0.06), "chest": [6, -44, 4], "head": [-4, 60, 0], "lL": [18, 8, 26, 0], "lR": [-12, -8, 24, 0], "aL": [40, 20, 60], "aR": [70, 80, 40], "wR": 0}],
			[0.47, {"hips": [8, 10, 0], "hp": Vector3(0, -0.12, 0.14), "chest": [16, 20, -4], "head": [-12, -24, 0], "lL": [36, 4, 44, 0], "lR": [-20, -4, 18, -10], "aL": [10, 40, 50], "aR": [82, 20, 10], "wR": 0}],
			[0.68, {"hips": [8, 26, 0], "hp": Vector3(0, -0.12, 0.14), "chest": [16, 48, -6], "head": [-10, -50, 0], "lL": [36, 0, 44, 0], "lR": [-20, 0, 20, -12], "aL": [0, 44, 50], "aR": [66, -30, 30], "wR": 0}],
			[1.3, _STAND]]],
	"orc_chief": [
		[[0.0, _STAND],   # Aufwärtsschlag von rechts unten nach links oben
			[0.3, {"hips": [10, -26, 0], "hp": Vector3(0, -0.16, -0.06), "chest": [22, -44, 10], "head": [-20, 54, 0], "lL": [34, 0, 52, 0], "lR": [-6, -10, 46, 0], "aL": [40, 30, 60], "aR": [-46, 34, 10], "wR": 36}],
			[0.47, {"hips": [2, 10, 0], "hp": Vector3(0, -0.06, 0.14), "chest": [6, 20, -4], "head": [-4, -20, 0], "lL": [30, 0, 34, 0], "lR": [-24, 0, 12, -12], "aL": [-6, 44, 40], "aR": [74, 14, 6], "wR": 66}],
			[0.64, {"hips": [-6, 22, 0], "hp": Vector3(0, 0, 0.12), "chest": [-14, 44, -10], "head": [8, -44, 0], "lL": [22, 0, 20, 0], "lR": [-24, 0, 8, -16], "aL": [-24, 40, 30], "aR": [146, -26, 24], "wR": 30}],
			[1.25, _STAND]],
		_SLAM],
	"dark_knight": [
		[[0.0, _STAND],   # beidhändiger Hieb von links oben nach rechts unten
			[0.3, {"hips": [0, 18, 0], "hp": Vector3(0, -0.03, -0.06), "chest": [-8, 40, 4], "head": [2, -48, 0], "lL": [14, 0, 18, 0], "lR": [-10, 0, 16, 0], "aL": [120, 20, 70], "aR": [128, -38, 74], "wR": 0}],
			[0.47, {"hips": [6, -4, 0], "hp": Vector3(0, -0.12, 0.18), "chest": [18, -8, 0], "head": [-12, 10, 0], "lL": [40, 0, 46, 0], "lR": [-28, 0, 10, -14], "aL": [66, -26, 14], "aR": [70, 8, 4], "wR": 56}],
			[0.64, {"hips": [8, -24, 0], "hp": Vector3(0, -0.13, 0.18), "chest": [20, -44, 0], "head": [-14, 52, 0], "lL": [40, 0, 48, 0], "lR": [-28, 0, 12, -14], "aL": [40, -20, 30], "aR": [24, 46, 8], "wR": 44}],
			[1.15, _STAND]],
		_THRUST,
		[[0.0, _STAND],   # Wirbel: einmal um die eigene Achse, die Klinge waagrecht ausgestreckt
			[0.28, {"hips": [4, -50, 0], "hp": Vector3(0, -0.14, 0), "chest": [8, -44, 0], "head": [-6, 84, 0], "lL": [20, 10, 40, 0], "lR": [-8, -10, 42, 0], "aL": [40, 60, 40], "aR": [70, 70, 10], "wR": 72}],
			[0.47, {"hips": [4, 20, 0], "hp": Vector3(0, -0.12, 0.1), "chest": [10, 10, 0], "head": [-6, -20, 0], "lL": [26, 8, 34, 0], "lR": [-18, -8, 24, 0], "aL": [30, 76, 20], "aR": [76, 48, 2], "wR": 76}],
			[0.8, {"hips": [4, 330, 0], "hp": Vector3(0, -0.12, 0.1), "chest": [10, 26, 0], "head": [-6, 0, 0], "lL": [24, 8, 34, 0], "lR": [-16, -8, 24, 0], "aL": [30, 80, 20], "aR": [74, 40, 2], "wR": 74}],
			[1.2, {"hips": [0, 360, 0], "hp": Vector3.ZERO, "chest": [3, 0, 0], "head": [0, 0, 0], "lL": [6, 0, 12, 0], "lR": [-6, 0, 10, 0], "aL": [10, 12, 20], "aR": [12, 12, 25], "wR": 0}]]],
	"dwarf": [
		[[0.0, _STAND],   # wie beim Bäumefällen: Axt waagrecht von rechts
			[0.3, {"hips": [4, -22, 0], "hp": Vector3(0, -0.08, 0), "chest": [8, -52, 0], "head": [-6, 62, 0], "lL": [18, 8, 30, 0], "lR": [-10, -12, 28, 0], "aL": [72, -40, 50], "aR": [62, 74, 30], "wR": 44}],
			[0.47, {"hips": [8, 8, 0], "hp": Vector3(0, -0.12, 0.12), "chest": [16, 16, 0], "head": [-14, -16, 0], "lL": [34, 4, 42, 0], "lR": [-20, -6, 16, -8], "aL": [70, 0, 20], "aR": [70, 12, 4], "wR": 66}],
			[0.6, {"hips": [8, 22, 0], "hp": Vector3(0, -0.12, 0.12), "chest": [16, 50, 0], "head": [-12, -52, 0], "lL": [34, 0, 42, 0], "lR": [-20, 0, 18, -10], "aL": [30, 40, 30], "aR": [60, -30, 22], "wR": 60}],
			[1.05, _STAND]],
		_SLAM],
}


## Sonderangriffe der Bosse und des Trolls (enemy.gd _special): Name -> Schlüsselbilder.
const SPECIALS := {
	"sp_leap": [[0.0, _STAND],   # tief in die Hocke, abspringen, in der Luft über den Kopf ausholen, mit der Waffe in den Boden krachen
		[0.4, {"hips": [18, 0, 0], "hp": Vector3(0, -0.34, -0.06), "chest": [26, 0, 0], "head": [-22, 0, 0], "lL": [50, 4, 96, 0], "lR": [34, -4, 96, 0], "aL": [-30, 30, 40], "aR": [-30, 30, 40], "wR": 0}],
		[0.55, {"hips": [-6, 0, 0], "hp": Vector3(0, 0.04, 0.04), "chest": [-8, 0, 0], "head": [4, 0, 0], "lL": [10, 0, 10, 20], "lR": [-16, 0, 14, 30], "aL": [120, 24, 40], "aR": [140, 20, 50], "wR": 0}],
		[1.0, {"hips": [-4, 0, 0], "hp": Vector3(0, 0.0, 0), "chest": [-18, 0, 0], "head": [14, 0, 0], "lL": [62, 6, 84, 10], "lR": [-6, 0, 70, 30], "aL": [150, 20, 60], "aR": [170, 12, 60], "wR": 0}],
		[1.2, {"hips": [26, 0, 0], "hp": Vector3(0, -0.36, 0.1), "chest": [36, 0, 0], "head": [-34, 0, 0], "lL": [62, 6, 98, 0], "lR": [10, -4, 104, -20], "aL": [40, 30, 30], "aR": [70, 4, 8], "wR": 62}],
		[1.55, {"hips": [26, 0, 0], "hp": Vector3(0, -0.38, 0.1), "chest": [38, 0, 0], "head": [-34, 0, 0], "lL": [62, 6, 100, 0], "lR": [10, -4, 106, -20], "aL": [34, 32, 30], "aR": [66, 4, 8], "wR": 62}],
		[2.0, _STAND]],
	"sp_quake": [[0.0, _STAND],   # langsam aufrichten, beide Fäuste mit der Waffe hoch über den Kopf, dann alles in die Erde rammen
		[0.7, {"hips": [-8, 0, 0], "hp": Vector3(0, 0.02, -0.06), "chest": [-20, 0, 0], "head": [18, 0, 0], "lL": [16, 6, 16, 0], "lR": [-10, -6, 14, 0], "aL": [172, -8, 40], "aR": [172, -8, 40], "wR": 0}],
		[0.85, {"hips": [-9, 0, 0], "hp": Vector3(0, 0.03, -0.07), "chest": [-22, 0, 0], "head": [20, 0, 0], "lL": [16, 6, 16, 0], "lR": [-10, -6, 14, 0], "aL": [176, -8, 44], "aR": [176, -8, 44], "wR": 0}],
		[1.0, {"hips": [26, 0, 0], "hp": Vector3(0, -0.3, 0.14), "chest": [36, 0, 0], "head": [-30, 0, 0], "lL": [54, 8, 84, 0], "lR": [-6, -8, 74, -16], "aL": [66, -10, 8], "aR": [70, -8, 6], "wR": 64}],
		[1.5, {"hips": [27, 0, 0], "hp": Vector3(0, -0.32, 0.14), "chest": [38, 0, 0], "head": [-26, 0, 0], "lL": [54, 8, 86, 0], "lR": [-6, -8, 76, -16], "aL": [62, -10, 8], "aR": [66, -8, 6], "wR": 64}],
		[2.1, _STAND]],
	"sp_rain": [[0.0, _STAND],   # Waffe zum Himmel recken und brüllen, dann den Arm nach unten reißen: das Feuer fällt
		[0.45, {"hips": [-6, 0, 0], "hp": Vector3(0, 0.02, -0.04), "chest": [-22, 0, 0], "head": [-20, 0, 0], "lL": [14, 8, 14, 0], "lR": [-8, -8, 12, 0], "aL": [130, 50, 30], "aR": [172, 10, 10], "wR": 10}],
		[1.05, {"hips": [-7, 4, 0], "hp": Vector3(0, 0.02, -0.04), "chest": [-26, 6, 0], "head": [-24, -6, 0], "lL": [14, 8, 14, 0], "lR": [-8, -8, 12, 0], "aL": [136, 56, 26], "aR": [176, 6, 6], "wR": 10}],
		[1.3, {"hips": [10, 0, 0], "hp": Vector3(0, -0.1, 0.1), "chest": [18, 8, 0], "head": [-12, -8, 0], "lL": [34, 4, 40, 0], "lR": [-20, -4, 16, -8], "aL": [20, 60, 30], "aR": [60, 10, 10], "wR": 60}],
		[1.5, {"hips": [10, 0, 0], "hp": Vector3(0, -0.1, 0.1), "chest": [18, 8, 0], "head": [-12, -8, 0], "lL": [34, 4, 40, 0], "lR": [-20, -4, 16, -8], "aL": [20, 60, 30], "aR": [56, 10, 10], "wR": 60}],
		[1.9, _STAND]],
	"sp_dash": [[0.0, _STAND],   # Klinge an die Schulter, tief geduckt lauern, dann mit gestrecktem Arm durch den Gegner stoßen
		[0.5, {"hips": [16, -30, 0], "hp": Vector3(0, -0.26, -0.14), "chest": [18, -36, 0], "head": [-22, 62, 0], "lL": [52, 6, 84, 0], "lR": [-14, -10, 70, -20], "aL": [70, 6, 40], "aR": [-20, 40, 120], "wR": 60}],
		[0.62, {"hips": [24, 10, 0], "hp": Vector3(0, -0.2, 0.2), "chest": [22, 26, 0], "head": [-34, -34, 0], "lL": [66, 0, 60, 0], "lR": [-46, 0, 20, -30], "aL": [-40, 24, 20], "aR": [86, 0, 2], "wR": 78}],
		[0.95, {"hips": [24, 14, 0], "hp": Vector3(0, -0.22, 0.2), "chest": [22, 30, 0], "head": [-34, -40, 0], "lL": [66, 0, 62, 0], "lR": [-46, 0, 22, -30], "aL": [-44, 24, 20], "aR": [86, -4, 2], "wR": 78}],
		[1.15, {"hips": [10, 20, 0], "hp": Vector3(0, -0.16, 0.1), "chest": [14, 30, 0], "head": [-14, -40, 0], "lL": [40, 0, 50, 0], "lR": [-26, 0, 22, -14], "aL": [-10, 30, 30], "aR": [40, -20, 20], "wR": 40}],
		[1.5, _STAND]],
	"sp_whirl": [[0.0, _STAND],   # drei volle Drehungen mit ausgestreckter Klinge
		[0.4, {"hips": [4, -60, 0], "hp": Vector3(0, -0.12, 0), "chest": [10, -40, 0], "head": [-6, 80, 0], "lL": [22, 10, 34, 0], "lR": [-14, -10, 28, 0], "aL": [30, 84, 14], "aR": [74, 60, 2], "wR": 76}],
		[1.6, {"hips": [4, 1040, 0], "hp": Vector3(0, -0.12, 0), "chest": [8, 20, 0], "head": [-6, -10, 0], "lL": [22, 10, 34, 0], "lR": [-14, -10, 28, 0], "aL": [30, 84, 14], "aR": [74, 60, 2], "wR": 76}],
		[2.0, {"hips": [0, 1080, 0], "hp": Vector3.ZERO, "chest": [3, 0, 0], "head": [0, 0, 0], "lL": [6, 0, 12, 0], "lR": [-6, 0, 10, 0], "aL": [10, 12, 20], "aR": [12, 12, 25], "wR": 0}]],
	"sp_boulder": [[0.0, _STAND],   # mit der freien Hand einen Felsbrocken aus dem Boden reißen, über den Kopf stemmen und schleudern
		[0.4, {"hips": [34, 20, 0], "hp": Vector3(0, -0.36, 0), "chest": [44, 30, 0], "head": [-40, -20, 0], "lL": [56, 8, 100, 0], "lR": [20, -8, 100, -16], "aL": [66, 10, 6], "aR": [-20, 40, 40], "wR": 30}],
		[0.6, {"hips": [34, 20, 0], "hp": Vector3(0, -0.36, 0), "chest": [44, 30, 0], "head": [-40, -20, 0], "lL": [56, 8, 100, 0], "lR": [20, -8, 100, -16], "aL": [66, 10, 6], "aR": [-20, 40, 40], "wR": 30}],
		[0.95, {"hips": [-6, 20, 0], "hp": Vector3(0, 0, -0.1), "chest": [-20, 36, 0], "head": [14, -48, 0], "lL": [18, 6, 24, 0], "lR": [-14, -6, 20, 0], "aL": [178, 14, 30], "aR": [20, 40, 40], "wR": 20}],
		[1.1, {"hips": [14, -14, 0], "hp": Vector3(0, -0.1, 0.18), "chest": [26, -34, 0], "head": [-22, 40, 0], "lL": [40, 0, 46, 0], "lR": [-26, 0, 12, -14], "aL": [76, -6, 4], "aR": [-10, 40, 40], "wR": 30}],
		[1.3, {"hips": [16, -18, 0], "hp": Vector3(0, -0.12, 0.18), "chest": [28, -40, 0], "head": [-22, 44, 0], "lL": [40, 0, 48, 0], "lR": [-26, 0, 14, -14], "aL": [20, -20, 10], "aR": [-10, 40, 40], "wR": 30}],
		[1.8, _STAND]],
}
const SPECIAL_FOR := {"orc_chief": ["sp_leap", "sp_quake", "sp_rain"], "dark_knight": ["sp_dash", "sp_whirl"], "troll": ["sp_boulder"], "golem": ["sp_boulder", "sp_quake"]}


static func _style_pose(keys: Array, s: float) -> Dictionary:
	var i := 0
	while i < keys.size() - 2 and s > keys[i + 1][0]:
		i += 1
	var a: Dictionary = keys[i][1]
	var b: Dictionary = keys[i + 1][1]
	var w := clampf((s - keys[i][0]) / (keys[i + 1][0] - keys[i][0]), 0.0, 1.0)
	w = w * w if is_equal_approx(keys[i + 1][0], 0.47) else (1.0 - (1.0 - w) * (1.0 - w) if is_equal_approx(keys[i][0], 0.47) else w * w * (3.0 - 2.0 * w))   # der Schlag beschleunigt und läuft aus
	var o := {}
	for k in a:
		if a[k] is Array:
			o[k] = []
			for j in a[k].size():
				o[k].append(lerpf(a[k][j], b[k][j], w))
		else:
			o[k] = lerp(a[k], b[k], w)
	return {"hips": o.hips, "hip_pos": o.hp, "chest": o.chest, "head": o.head, "leg.L": o.lL, "leg.R": o.lR, "arm.L": o.aL, "arm.R": o.aR, "wrist.R": float(o.wR)}


## Stab über dem Kopf kreisen lassen (dir: Richtung), dabei wiegt der ganze Körper mit, dann zum Ziel stoßen.
static func _wave(t: float, dir: float) -> Dictionary:
	var up := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.7, 1.0, t))
	var push := smoothstep(0.4, 0.49, t) * (1.0 - smoothstep(0.62, 0.92, t))
	var stir := smoothstep(0.04, 0.16, t) * (1.0 - smoothstep(0.38, 0.48, t))
	var a := t * TAU * 4.2 * dir
	var arm := 12.0 + 100.0 * up - 24.0 * push + 26.0 * stir * cos(a)
	var bend := 34.0 + 8.0 * up - 36.0 * push + 14.0 * stir * sin(a)
	return {"hips": [4.0 * push, 8.0 * stir * sin(a), 0], "hip_pos": Vector3(0.03 * stir * sin(a), -0.03 * up, 0.08 * push - 0.04 * stir),
		"chest": [2.0 - 8.0 * up + 18.0 * push + 6.0 * stir * cos(a), 16.0 * stir * sin(a) - 10.0 * up + 24.0 * push, 5.0 * stir * cos(a)], "head": [-8.0 * push + 6.0 * stir, -10.0 * stir * sin(a) - 12.0 * push, 0],
		"leg.L": [2 + 24 * push, 3, 6 + 26 * push, 0], "leg.R": [-2 - 18 * push, -2, 4 + 8 * up, 0],
		"arm.L": [4 + 70 * up - 20 * push, 12 + 34 * up, 14 + 50 * up - 30 * push + 16 * stir * sin(a)],
		"arm.R": [arm, 14.0 + 10.0 * up + 30.0 * stir * sin(a), bend], "wrist.R": (arm + bend) + (30.0 * stir * cos(a) + 34.0 * push) * up}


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
		for sd in ["L", "R"]:   # Hase: andere Knochennamen
			for n in [["fl_up.", "fl."], ["hl_up.", "thigh."]]:
				if not r.b.has(n[0] + sd) and sk.find_bone(n[1] + sd) >= 0:
					r.b[n[0] + sd] = sk.find_bone(n[1] + sd)
			r.b.erase("thigh." + sd)
			r.b.erase("foot." + sd)
		_side_data(ap, r)
		for n in ["dead", "death"]:
			if lib.has_animation(n):
				lib.remove_animation(n)
		_bake(lib, r, "dead", 1.1, func(t: float) -> Dictionary: return _fall_side(t, r), false)
		_bake(lib, r, "dead2", 1.5, func(t: float) -> Dictionary: return _fall_quad(t, r), false)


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


## Für das Liegen auf der Seite: halbe Breite des Rumpfs und wie weit jedes Bein kippen muss, bis der Fuß am Boden liegt.
static func _side_data(ap: AnimationPlayer, r: Dictionary) -> void:
	var hip: Vector3 = r.sk.get_bone_global_rest(r.b.hips).origin
	var w := 0.0
	for mi in ap.get_node(ap.root_node).find_children("*", "MeshInstance3D", true, false):
		for v in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if v.y > hip.y * 0.8 and v.y < hip.y * 1.15 and absf(v.z - hip.z) < hip.y * 0.5:
				w = maxf(w, absf(v.x))
	r["lie"] = 1.0 - (hip.y - w * 0.92) / r.leg
	r["tilt"] = {}
	for leg in ["fl_up.L", "fl_up.R", "hl_up.L", "hl_up.R"]:
		if r.b.has(leg):
			var at: Vector3 = r.sk.get_bone_global_rest(r.b[leg]).origin
			r.tilt[leg] = -rad_to_deg(asin(clampf((w * 0.92 + at.x - 0.02) / at.y, -0.2, 0.9)))


## Vierbeiner: knickt vorn ein und fällt auf die rechte Seite; Kopf und alle vier Beine liegen am Boden.
static func _fall_side(t: float, r: Dictionary) -> Dictionary:
	var knee := smoothstep(0.0, 0.3, t)
	var over := clampf((t - 0.2) / 0.4, 0.0, 1.0)
	over *= over
	var limp := smoothstep(0.55, 0.9, t)
	var p := {"hips": [8.0 * knee * (1.0 - over), 0, 90.0 * over], "hip_pos": Vector3(-0.7 * over, -0.25 * knee, 0), "lie": lerpf(0.8, r.lie, over), "chest": [0, 0, 0],
		"neck": [14.0 * knee - 6.0 * limp, -24.0 * limp, 0], "head": [10.0 * knee, -8.0 * limp, 0], "tail": [0, 24.0 * limp, 0]}
	for leg in r.tilt:
		var front: bool = leg.begins_with("fl")
		p[leg] = [(-14.0 if front else 12.0) * knee * (1.0 - over) + (10.0 if front else -8.0) * limp, r.tilt[leg] * limp, (50.0 if front else -40.0) * knee * (1.0 - 0.6 * limp), 0.0]
	return p


## Vierbeiner, zweite Art: bäumt sich auf, kippt nach hinten auf den Rücken und rollt auf die Seite, die Beine sinken zu Boden.
static func _fall_quad(t: float, r: Dictionary) -> Dictionary:
	var up := smoothstep(0.0, 0.3, t)
	var over := clampf((t - 0.24) / 0.3, 0.0, 1.0)
	over *= over
	var roll := smoothstep(0.55, 0.85, t)
	var limp := smoothstep(0.65, 0.95, t)
	var p := {"hips": [-60.0 * up - 118.0 * over, 0, 90.0 * roll], "hip_pos": Vector3(-0.3 * roll, 0, -0.5 * over), "lie": lerpf(lerpf(0.5, 0.16, over), r.lie, roll), "chest": [0, 0, 0],
		"head": [-20.0 * up * (1.0 - roll), 6.0 * limp, 0], "neck": [-12.0 * up * (1.0 - roll), 16.0 * limp, 0], "tail": [0, 24.0 * limp, 0]}
	for leg in r.tilt:
		var front: bool = leg.begins_with("fl")
		var other: String = leg.left(-1) + ("R" if leg.ends_with("L") else "L")   # liegt gespiegelt zu _fall_side
		var bent := up if front else over   # die Hinterbeine tragen, bis das Tier kippt
		p[leg] = [(35.0 if front else lerpf(-58.0, 20.0, over)) * up * (1.0 - 0.7 * limp), -0.75 * r.tilt[other] * limp, (50.0 if front else -45.0) * bent * (1.0 - 0.5 * limp), 0.0]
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
	if r.key == "bear":
		_bear(lib, r)
	elif lib.has_animation("attack"):   # ducken, dann nach vorn schnappen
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


## Bär: richtet sich brüllend auf, schlägt mit der Tatze von oben und schläft zusammengerollt.
static func _bear(lib: AnimationLibrary, r: Dictionary) -> void:
	var up_pose := func(up: float) -> Dictionary:
		return {"hips": [-64.0 * up, 0, 0], "hip_pos": Vector3(0, 0, -0.25 * up), "chest": [-8.0 * up, 0, 0], "neck": [28.0 * up, 0, 0], "head": [22.0 * up, 0, 0],
			"hl_up.L": [-60.0 * up, 4.0 * up, 0], "hl_up.R": [-60.0 * up, 4.0 * up, 0], "fl_up.L": [-22.0 * up, 8.0 * up, 46.0 * up], "fl_up.R": [-22.0 * up, 8.0 * up, 46.0 * up]}
	_bake(lib, r, "rear", 3.0, func(t: float) -> Dictionary:
		var up := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.82, 1.0, t))
		var p: Dictionary = up_pose.call(up)
		p.head = [22.0 * up - 16.0 * sin(PI * clampf((t - 0.24) / 0.4, 0.0, 1.0)), 10.0 * up * sin(t * TAU * 2.0), 0]
		return p, false)
	for side in ["R", "L"]:
		var o := "L" if side == "R" else "R"
		_bake(lib, r, "attack" if side == "R" else "attack2", 1.05, func(t: float) -> Dictionary:
			var up := smoothstep(0.0, 0.32, t) * (1.0 - smoothstep(0.36, 0.52, t))
			var hit := smoothstep(0.36, 0.46, t) * (1.0 - smoothstep(0.55, 1.0, t))
			var p: Dictionary = up_pose.call(up * 0.5)
			p["fl_up." + side] = [70.0 * up + 34.0 * hit, 26.0 * up - 8.0 * hit, 40.0 * up]
			p["fl_up." + o] = [-8.0 * up - 6.0 * hit, 0, 24.0 * up]
			p.hip_pos = Vector3(0, -0.06 * hit, -0.12 * up + 0.2 * hit)
			p.head = [10.0 * up - 8.0 * hit, (14.0 if side == "R" else -14.0) * (up - hit), 0]
			return p, false)
	_bake(lib, r, "sleep", 2.0, func(t: float) -> Dictionary:
		return {"hips": [4, 0, 0], "hip_pos": Vector3(0, -0.52, 0), "lie": 0.48, "chest": [4, 8, 0], "neck": [26, 26, 0], "head": [6, 20, 0], "tail": [10, 0, 0],
			"fl_up.L": [62, 0, 74], "fl_up.R": [62, 0, 74], "hl_up.L": [58, 16, -96], "hl_up.R": [58, 16, -96]}, true)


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
