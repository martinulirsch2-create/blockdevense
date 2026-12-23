extends RefCounted
## Bauplan eines fremden Lagers aus den Bauwerken des Spielers, Tag für Tag wie ein Spieler bauen würde:
##   Tag 1 ein paar Palisaden und Spieße zum Spieler hin, Tag 2 fast der ganze Palisadenring und mehr Hütten,
##   Tag 3 Tor und erste Steinmauern vorn, Tag 4 Flanken, Tag 5 Tortürme und Rückseite, Tag 6 Hängebrücke und Hurden,
##   Tag 7 Ecktürme und Geschütze, Tag 8 Wehrgang hinten und der Rest.
## Lage in Feldern: a = nach vorn (zum Spielerlager), b = seitlich. Die Verteidigung ist vorn am stärksten, die
## Türme decken das Tor, Werkstätten und Häuser stehen geschützt innen und lassen den Weg zum Feuer frei.
## Stück: {"id", "c" (Feld), "up" (Felder über dem Boden), "rot", "d" (Tag, an dem es steht), "cells" (belegt am Boden),
##   "to" (anderes Ende von Balken und Hängebrücke), "until" (dann ersetzt es etwas Besseres), "over" (ersetzt diese)}

const R := 14        # Ring: gerade Seiten in diesem Abstand
const S := 8         # so weit laufen die geraden Seiten, dazwischen schräge Ecken
const GUNS := ["ballista", "catapult", "cannon", "archer_tower", "crossbow_tower", "wall_crossbow"]
const FREE := ["path", "torch", "spikes", "fence", "ladder", "brazier"]   # stehen nicht im Weg

var w
var at: Vector2i
var f: Vector2i
var out := []
var taken := {}      # Häuser und Freiflächen innen
var built := {}


static func make(world, center: Vector2i, fwd: Vector2i) -> Array:
	var p = new()
	p.w = world
	p.at = center
	p.f = fwd
	p._ring()
	p._defence()
	p._inside()
	return p._finish()


func _c(a: int, b: int) -> Vector2i:
	return at + f * a + Vector2i(-f.y, f.x) * b


func _dir(a: int, b: int) -> Vector2i:
	return f * a + Vector2i(-f.y, f.x) * b


## Drehung, mit der die Vorderseite (+z) in diese Richtung zeigt.
func _face(a: int, b: int) -> int:
	var v := _dir(a, b)
	return posmod(roundi(atan2(v.x, v.y) / (PI / 2)), 4)


## Nummer der Richtung in world.PAL_DIRS.
func _side(a: int, b: int) -> int:
	var v := _dir(a, b)
	return w.PAL_DIRS.find(Vector3i(v.x, 0, v.y))


func _add(id: String, a: int, b: int, d: float, rot := 0, up := 0, more := {}) -> void:
	var p := {"id": id, "c": _c(a, b), "up": up, "rot": rot, "d": d, "cells": []}
	if up == 0 and not id in FREE and not more.has("to"):
		p.cells = [p.c]
	p.merge(more, true)
	out.append(p)


# ---------------------------------------------------------------- Ring
## Drehung eines Ringstücks: gerade nach der Innenseite, schräg 4-7 wie beim Spieler.
func _ring_rot(a: int, b: int) -> int:
	if absi(a) == R and absi(b) <= S:
		return _in_rot(_dir(-signi(a), 0))
	if absi(b) == R and absi(a) <= S:
		return _in_rot(_dir(0, -signi(b)))
	var along := _dir(-signi(a), signi(b))
	var inn := _dir(-signi(a), -signi(b))
	if along.x == along.y:
		return 4 if Vector2i(-1, 1).x * inn.x + inn.y > 0 else 6
	return 5 if inn.x + inn.y > 0 else 7


func _in_rot(v: Vector2i) -> int:
	if v.y != 0:
		return 0 if v.y > 0 else 2
	return 1 if v.x > 0 else 3


## Felder des Rings, von der Mitte der Vorderseite nach hinten: [a, b]
func _ring_cells() -> Array:
	var c := []
	for k in range(-S, S + 1):
		c.append([R, k])
		c.append([-R, k])
		c.append([k, R])
		c.append([k, -R])
	for k in range(1, R - S):
		for s in [-1, 1]:
			c.append([R - k, s * (S + k)])
			c.append([-(R - k), s * (S + k)])
	c.sort_custom(func(p, q):
		var x := absf(atan2(p[1], p[0]))
		var y := absf(atan2(q[1], q[0]))
		return x < y if not is_equal_approx(x, y) else p[1] < q[1])
	return c


func _ring() -> void:
	var cells := _ring_cells()
	var second := cells.filter(func(q): return not (q[0] == R and absi(q[1]) <= 5) and not (q[0] == -R and absi(q[1]) <= 2))
	for q in cells:
		var a: int = q[0]
		var b: int = q[1]
		if a == R and absi(b) <= 1:
			_add("gate", a, b, 2.12 + absi(b) * 0.02, _face(1, 0))
			continue
		var d := 1.02 + 0.55 * second.find(q) / second.size()
		if a == R and absi(b) <= 5:
			d = 0.12 + (absi(b) - 2) * 0.1 + (0.05 if b > 0 else 0.0)
		elif a == -R and absi(b) <= 2:
			d = 2.02 + absi(b) * 0.02
		_add("palisade", a, b, d, _ring_rot(a, b))
		# Stein: erst die Vorderseite, dann Ecken und Flanken, zuletzt hinten
		var k := absf(atan2(b, a)) / PI
		var wall := "rampart"
		var sd := 3.02 + (k - 0.16) * 1.05
		if a == R:
			sd = 2.2 + absi(b) * 0.045
			if absi(b) == 2 or absi(b) >= 6:
				wall = "stone_wall"      # hier kommen Pechnasen und Hurden darauf
		elif k > 0.72:
			sd = 4.05 + (k - 0.72) * 1.6
			if a == -R and absi(b) <= 5:
				wall = "stone_wall"      # trägt später den Wehrgang
		_add(wall, a, b, sd, _ring_rot(a, b))


# ---------------------------------------------------------------- Verteidigung
func _defence() -> void:
	var front := _side(1, 0)
	var back := _side(-1, 0)
	for s in [-1, 1]:
		var e: float = 0.04 if s > 0 else 0.0
		# Spieße vor den Mauern, der Weg zum Tor bleibt frei
		for k in range(3, 9):
			_add("spikes", 17, s * k, (0.3 if k < 6 else 2.35) + (k - 3) * 0.04 + e, _face(1, 0))
		for k in range(0, 7):
			_add("spikes", 16 - k, s * (10 + k), 4.3 + k * 0.03 + e, _face(1, 0))
		for k in range(3, 10, 2):
			_add("spikes", 19, s * k, 6.35 + k * 0.02 + e, _face(1, 0))
		_wall_torch(15, s * 2, 2.45 + e)
		# Tortürme mit Hängebrücke darüber, Ecktürme mit Brücke zum Torturm
		_tower(14, s * 4, 4.2 + s * 0.06)
		_tower(11, s * 11, 6.12 + s * 0.06)
		_add("rope_bridge", R, s * 4, 6.3 + e, 0, 5, {"to": _c(11, s * 11)})
		_add("cannon", R, s * 4, 7.35 + e, _face(-1, 0), 6)
		_add("ballista", 11, s * 11, 6.45 + e, _face(-1, 0), 6)
		# zweite Mauerreihe innen: darauf steht man hinter den Hurden
		for b in [2, 6, 7, 8]:
			_add("stone_wall", 13, s * b, 4.32 + b * 0.01 + e, _in_rot(_dir(-1, 0)))
		for b in [6, 7, 8]:
			_add("hoarding", R, s * b, 5.2 + b * 0.02 + e, front, 2)
		_add("stone_pile", 13, s * 6, 5.45 + e, 0, 2)
		_add("brazier", 13, s * 8, 5.4 + e, 0, 2)
		_add("pitch_nose", R, s * 2, 6.4 + e, _face(1, 0), 2)
		_add("wall_crossbow", 4, s * R, 4.05 + e, _face(0, -s), 2)
		_add("wall_crossbow", 0, s * R, 5.0 + e, _face(0, -s), 2)
		_add("wall_crossbow", -7, s * R, 7.5 + e, _face(0, -s), 2)
	_add("rope_bridge", R, -4, 5.12, 0, 5, {"to": _c(R, 4)})
	_add("stairs", 12, 7, 4.5, front)
	_add("ladder", 12, -7, 4.52, 0)
	# Laufsteg innen über dem Tor
	_add("beam", 13, -2, 5.3, 0, 1, {"to": _c(13, 2)})
	for b in [-1, 0, 1]:
		_add("platform", 13, b, 5.34, 0, 1)
		_add("railing", 13, b, 5.38, 1 << back, 2)
	# Wehrgang an der Rückseite: Träger, Boden, Geländer, Treppe
	for b in range(-5, 5):
		_add("bracket", -13, b, 7.05 + (b + 5) * 0.012, back, 1)
		_add("platform", -13, b, 7.2 + (b + 5) * 0.012, 0, 1)
		if b > -5:
			_add("railing", -13, b, 7.33 + (b + 5) * 0.012, 1 << front, 2)
	_add("stairs", -12, -5, 7.5, back)


func _tower(a: int, b: int, d: float) -> void:
	var m := _c(a, b)
	var cells := []
	for x in range(-1, 2):
		for z in range(-1, 2):
			cells.append(m + Vector2i(x, z))
	_add("round_tower", a, b, d, _face(-1, 0), 0, {"c": m - Vector2i.ONE, "cells": cells})


## Wandfackel außen neben dem Tor (rot wie high_build._snap_torch).
func _wall_torch(a: int, b: int, d: float) -> void:
	var v := _dir(-1, 0)
	var i := posmod(roundi(atan2(-v.y, v.x) / (PI / 4)), 8)
	_add("torch", a, b, d, 16 | i << 5 | 10 << 8 | 10 << 13)


# ---------------------------------------------------------------- Innen
func _inside() -> void:
	for x in range(-12, 13):   # Platz ums Feuer, Weg zum Tor, Treppen
		for z in range(-12, 13):
			var q := Vector2i(x, z)
			var a := q.x * f.x + q.y * f.y
			var b := -q.x * f.y + q.y * f.x
			if absi(a) + absi(b) > 19 or q.length() < 4.7 or a > 0 and absi(b) <= 1 or a >= 9 and absi(b) in [6, 7, 8] or a <= -9 and b in [-6, -5, -4]:
				taken[at + q] = true
	# große zuerst: [Bauwerk, Wunschplatz a, b, Tag]
	for e in [["sawmill", 3, -9, 2.3], ["farmhouse", -9, 6, 4.25], ["foundry", 2, 9, 6.2], ["arrow_workshop", -4, -9, 7.2], ["stonemason", 7, 5, 3.2],
			["charcoal_kiln", -4, 9, 5.3], ["big_house", -8, -2, 6.6], ["big_house", -8, 2, 7.6]]:
		_put(e[0], e[1], e[2], e[3])
	_put("storage", 1, -6, 0.0)
	var n := 0
	for e in [[-5, -5, 0.0, 3.6], [-5, 5, 1.05, 3.9], [-7, 0, 1.2, 4.6], [5, -5, 1.4, 5.5], [-10, -2, 2.4, 5.7], [0, 6, 3.4, 6.7]]:
		var c := _put("hut", e[0], e[1], e[2])
		if c != Vector2i.MAX:   # später an derselben Stelle zum Haus ausgebaut
			var old: Dictionary = out.back()
			out.append({"id": "house", "c": old.c, "up": 0, "rot": old.rot, "d": e[3], "cells": old.cells})
		n += 1
	for e in [["food_storage", 2, -8, 3.3], ["ammo_depot", 6, -4, 4.4], ["well", 4, 4, 1.5], ["workbench", 1, 6, 0.45], ["oven", 3, -5, 2.42], ["forge", 0, 6, 2.5],
			["anvil", -1, 6, 3.1], ["archer_tower", 10, 3, 3.15], ["archer_tower", 10, -3, 3.2], ["crossbow_tower", 1, 12, 4.2], ["crossbow_tower", 1, -12, 4.3], ["archer_tower", 7, 9, 5.1], ["archer_tower", 7, -9, 5.15],
			["research_table", -5, 1, 5.25], ["altar", -5, -1, 6.55], ["catapult", 7, 3, 6.25], ["catapult", 7, -3, 7.3], ["archer_tower", -11, 0, 7.4],
			["torch", 4, -3, 0.5], ["torch", 4, 3, 1.55], ["torch", -5, 3, 2.55], ["torch", 9, 2, 3.05], ["torch", -9, 0, 3.5], ["brazier", 11, 2, 4.0], ["brazier", 11, -2, 4.02]]:
		_put(e[0], e[1], e[2], e[3])
	for a in range(3, 14):
		_add("path", a, 0, 1.58 + a * 0.03)
	_pen()


## Freien Platz suchen, der dem Wunsch am nächsten kommt; um jedes Haus bleibt ein Feld frei.
func _put(id: String, a: int, b: int, d: float, size := Vector2i.ZERO) -> Vector2i:
	if size == Vector2i.ZERO:
		size = w.RECT[id] if w.RECT.has(id) else Vector2i.ONE * int(w.HouseYard.SMALL_SIDE.get(id, w.BIG.get(id, 1)))   # Häuser im fremden Lager: kleines Grundstück ohne Garten
	var want := Vector2(_dir(a, b)) + Vector2(0.5, 0.5)
	var best := Vector2i.MAX
	var bd := INF
	for x in range(-12, 14 - size.x):
		for z in range(-12, 14 - size.y):
			var o := Vector2i(x, z)
			var dist := (Vector2(o) + Vector2(size) / 2.0).distance_to(want)
			if dist < bd and _fits(at + o, size):
				bd = dist
				best = o
	if best == Vector2i.MAX:
		return best
	var cells := []
	for x in size.x:
		for z in size.y:
			var c := at + best + Vector2i(x, z)
			built[c] = true
			cells.append(c)
	var to := -(Vector2(best) + Vector2(size) / 2.0 - Vector2(0.5, 0.5))   # Vorderseite zum Feuer
	var rot := posmod(roundi(atan2(to.x, to.y) / (PI / 2)), 4)
	if w.RECT.has(id):
		rot = 0 if to.y >= 0.0 else 1
	elif id in GUNS:
		rot = _face(-1, 0)
	if w.HouseYard.SMALL_SIDE.has(id):
		rot += 4
	if id != "pen":
		out.append({"id": id, "c": at + best, "up": 0, "rot": rot, "d": d, "cells": [] if id in FREE else cells})
	return at + best


func _fits(o: Vector2i, size: Vector2i) -> bool:
	for x in range(-1, size.x + 1):
		for z in range(-1, size.y + 1):
			var c := o + Vector2i(x, z)
			var own := x >= 0 and z >= 0 and x < size.x and z < size.y
			if built.has(c) or own and (taken.has(c) or maxi(absi(c.x - at.x), absi(c.y - at.y)) > 12):
				return false
	return true


## Kleine Tierkoppel.
func _pen() -> void:
	for size in [Vector2i(5, 4), Vector2i(4, 4), Vector2i(4, 3), Vector2i(3, 3)]:
		var o := _put("pen", -10, -6, 0.0, size)
		if o == Vector2i.MAX:
			continue
		var k := 0
		for x in size.x:
			for z in size.y:
				if x == 0 or z == 0 or x == size.x - 1 or z == size.y - 1:
					out.append({"id": "fence", "c": o + Vector2i(x, z), "up": 0, "rot": 0, "d": 4.6 + k * 0.01, "cells": []})
					k += 1
		return


# ---------------------------------------------------------------- Reihenfolge
func _finish() -> Array:
	for i in out.size():
		out[i].n = i
	out.sort_custom(func(p, q): return p.d < q.d if not is_equal_approx(p.d, q.d) else p.n < q.n)
	var last := {}
	for i in out.size():
		var p: Dictionary = out[i]
		p.until = INF
		p.over = []
		for c in p.cells:
			if last.has(c) and not last[c] in p.over:
				out[last[c]].until = minf(out[last[c]].until, p.d)
				p.over.append(last[c])
			last[c] = i
	return out
