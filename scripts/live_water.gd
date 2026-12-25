extends Node3D
## Lebendiges Wasser (Prototyp): Bäche lassen sich umleiten und stauen, Seen laufen voll oder trocknen aus.
## Solange niemand am Ufer gräbt, bleibt das alte, feste Wasser. Mit dem ersten Spatenstich an einem Bach oder See werden
## dieser Bach und seine Seen "lebendig": je Feld eine Wassertiefe, dazwischen Strömung (flache Wasserwellen in Rohren).
## Gerechnet wird in einem eigenen Thread, gezeichnet als glatte Fläche je Kachel (shaders/live_water.gdshader).
## Im Mehrspieler rechnet nur der Host, die anderen bekommen die geänderten Kacheln.

const Shade := preload("res://shaders/live_water.gdshader")
const DT := 0.1                # Sekunden je Rechenschritt
const G := 9.0
const DRAG := 0.012            # Reibung am Grund
const FLOW := 0.9              # so viel führt ein Bach zwischen zwei Seen (m³ je Sekunde)
const SPRING := 2.7            # so viel gibt eine Quelle her, am Hang oder im See am Dorf (3x FLOW)
const BED_SPRING := 1.0        # dasselbe für den Bach einer Quelle
const BED_MAX := 0.31          # höchster Durchfluss je Meter im alten Bachbett: ein steiler Bach leert den See darüber nicht
const SILL := 0.3              # Steinschwelle vor jeder Stufe im Bachbett: davor staut sich das Wasser wie gewohnt
const VMAX := 3.5
const WET := 0.02              # darunter gilt ein Feld als trocken
const WASH := 0.05             # so tief muss Wasser über einer Wiese stehen/fließen, damit es das Gras wegschwemmt
const DEEP := 0.12             # ab hier ist es Wasser fürs Spiel (Schwimmen, Eimer, Felder)
const SEEP := 0.0025           # so viel versickert in gegrabenen Gräben je Sekunde
const SEEP_LAND := 0.02        # auf Wiese und Wald: übergelaufenes Wasser steht nicht lange
const SEEP_BED := 0.0012       # und im alten Bachbett
const DRY_TIME := 420.0        # so lange (s) braucht ein See ohne Zufluss etwa, bis er leer ist
const SETTLE := 160            # Schritte, bis die Strömung eingelaufen ist (im Hintergrund, bevor man sie sieht)
const TILE := 32
const FALL_ROWS := 6           # Abschnitte, in denen sich ein Wasserfall wölbt
const DRAW_EVERY := 2          # nach so vielen Schritten werden Kacheln neu gemalt
const MAX_ACT := 90000         # höchstens so viele Felder rechnen; darüber breitet sich Wasser nicht auf neues Land aus
const REACH := 6.0             # so nah am Wasser weckt ein Spatenstich

var w: Node
var S := 0
var H := 0
var g := PackedFloat32Array()      # sichtbarer Boden je Feld (NAN = noch nicht geholt)
var d := PackedFloat32Array()      # Wassertiefe
var fx := PackedFloat32Array()     # Durchfluss zum rechten Nachbarn
var fz := PackedFloat32Array()     # Durchfluss zum hinteren Nachbarn
var rush := PackedByteArray()      # 1 = Bachbett einer Quelle (führt mehr Wasser)
var turf := PackedByteArray()      # 1 = nie gegrabenes Land
var kind := PackedByteArray()      # 0 frei, 1 alter Seegrund, 2 fester See (Spiegel bleibt), 3 Abfluss (Rand, Lager), 4 altes Bachbett
var on := PackedByteArray()        # wird gerechnet
var wet_age := PackedByteArray()   # 255 = nass, trocknet dann langsam (dunkler Boden)
var act := PackedInt32Array()
var live_lakes := {}               # Seenummer -> {"cells", "net", "vol", "in": [Bachnummern]}
var live_streams := {}             # Bachnummer -> true
var running := false                 # eingelaufen und sichtbar
var asleep := false
var steps := 0
var _task := -1
var _todo: Array = []              # Aufgaben für zwischen zwei Rechengängen (Callable)
var _t := 0.0
var _still := 0
var _beds := PackedInt32Array()     # Felder der alten Seen und Bäche (Karte)
var _beds_n := 0
var _moved := 0.0
var _settle_left := 0
var _shown := {}                   # Kachel -> {"mi", "mat", "a", "b", "k"}
var _drawn := {}                   # Kachel -> Bildpunkte zuletzt
var _fresh := {}                   # Kachel -> Bildpunkte neu aus dem Thread
var _force := {}                   # Kacheln, die neu gemalt werden müssen
var _mask: Image
var _mask_tex: ImageTexture
var _mud: Image
var _mud_tex: ImageTexture
var _mud_t := 0.0
var _mesh: ArrayMesh
var _net_t := 0.0
var _net_tiles := {}
var _sent := {}                    # Host: Kachel -> zuletzt gesendete Bytes (nur spürbare Änderungen gehen raus)
var net_bytes := 0                 # Host: so viele Wasser-Bytes gesendet (für Tests)
var _slow := 0
var ms := 0.0                      # Dauer des letzten Rechengangs (für Tests)


func setup(world: Node) -> void:
	w = world
	S = w.SIZE
	H = w.HALF


func _idx(c: Vector2i) -> int:
	return (c.x + H) + (c.y + H) * S


func _cell(i: int) -> Vector2i:
	return Vector2i(i % S - H, i / S - H)


# ---------------------------------------------------------------- fürs Spiel
## Wasserspiegel an dieser Stelle; NAN = hier gilt noch das feste Wasser.
func level(c: Vector2i) -> float:
	if not running or c.x < -H or c.x >= H or c.y < -H or c.y >= H:
		return NAN
	var i := _idx(c)
	if kind[i] == 2:
		return NAN
	if d[i] > DEEP:
		return g[i] + d[i]
	return -INF if kind[i] == 1 or kind[i] == 4 else NAN


## Für die Karte, wo das Wasser vom ersten Tag abweichen kann: Feld -> true nass, false trockenes altes Bett.
func map_cells() -> Dictionary:
	var out := {}
	if not running:
		return out
	hold()
	for i in act:
		if d[i] > DEEP:
			out[_cell(i)] = true
	if _beds_n != live_lakes.size():   # neue Seen dazugekommen
		_beds_n = live_lakes.size()
		_beds.clear()
		for i in kind.size():
			if kind[i] == 1 or kind[i] == 4:
				_beds.append(i)
	for i in _beds:
		if d[i] <= DEEP and (kind[i] == 1 or kind[i] == 4):
			out[_cell(i)] = false
	return out


func depth(c: Vector2i) -> float:
	return d[_idx(c)] if running else 0.0


func owns_lake(k: int) -> bool:
	return running and live_lakes.has(k)


## Füllstand eines lebendigen Sees, 1 = wie früher, 0 = leer.
func lake_full(k: int) -> float:
	if not owns_lake(k):
		return 1.0
	var v := 0.0
	for i in live_lakes[k].cells:
		v += d[i]
	return clampf(v / live_lakes[k].vol, 0.0, 2.0)


## Vor Änderungen an Gelände-Listen: der Rechengang im Thread liest sie.
func hold() -> void:
	_wait()


## An dieser Stelle hat sich der Boden geändert.
func ground_changed(c: Vector2i) -> void:
	if not Net.is_client() and _near(c, REACH):
		wake(c)
	if g.is_empty():
		return
	_todo.append(func() -> void:
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q := c + Vector2i(dx, dz)
				var i := _idx(q)
				if g[i] == g[i]:
					g[i] = _ground(i)
					_force[_tile_of(i)] = true
				if on[i] == 0 and _has_wet_neighbour(i):
					on[i] = 1
					act.append(i)
		asleep = false
		_still = 0)


func _near(c: Vector2i, r: float) -> bool:
	return not _bodies(c, r).is_empty()


## Bäche und Seen in der Nähe: [["s", Nummer], ["l", Nummer]]
func _bodies(c: Vector2i, r: float) -> Array:
	var out := []
	var p := Vector2(c) + Vector2(0.5, 0.5)
	for k in w.lakes.size():
		var l: Dictionary = w.lakes[k]
		if w._lake_near(l, p.x, p.y, r) and w.lake_d(l, p.x, p.y) < l.r + r and not l.get("frozen", false):
			out.append(["l", k])
	var q := ceili(r)
	for k in w.streams.size():
		var bed: Dictionary = w.streams[k].cells
		var hit := false
		for dz in range(-q, q + 1):
			for dx in range(-q, q + 1):
				if bed.has(c + Vector2i(dx, dz)):
					hit = true
					break
			if hit:
				break
		if hit:
			out.append(["s", k])
	return out


# ---------------------------------------------------------------- lebendig machen
func wake(c: Vector2i) -> void:
	var lk := {}
	for b in _bodies(c, REACH):
		if b[0] == "l":
			lk[b[1]] = true
		else:
			for k in [w.streams[b[1]].hi, w.streams[b[1]].lo]:
				if k >= 0 and not w.lakes[k].get("frozen", false):   # -1: Quelle am Berg
					lk[k] = true
	var fresh := lk.keys().filter(func(k): return not live_lakes.has(k))
	if not fresh.is_empty():
		join(fresh)


## Diese Seen und alle ihre Bäche übernehmen.
func join(list: Array, settle := true) -> void:
	_wait()
	if g.is_empty():
		for a in ["g", "d", "fx", "fz"]:
			var arr := PackedFloat32Array()
			arr.resize(S * S)
			set(a, arr)
		g.fill(NAN)
		for a in ["kind", "on", "wet_age", "rush", "turf"]:
			var arr := PackedByteArray()
			arr.resize(S * S)
			set(a, arr)
	for k in list:
		if live_lakes.has(k):
			continue
		var l: Dictionary = w.lakes[k]
		var e := {"cells": PackedInt32Array(), "net": 0.0, "vol": 0.01, "in": []}
		live_lakes[k] = e
		var rr := ceili(l.r * w.LAKE_WOB) + 1
		for z in range(floori(l.center.y) - rr, floori(l.center.y) + rr + 1):
			for x in range(floori(l.center.x) - rr, floori(l.center.x) + rr + 1):
				var c := Vector2i(x, z)
				if w.lake_d(l, x + 0.5, z + 0.5) >= l.r or w.stream_cells.has(c):
					continue
				var i := _idx(c)
				kind[i] = 1
				g[i] = _ground(i)
				d[i] = maxf(0.0, l.h - w.WATER_DROP - g[i])
				e.vol += d[i]
				e.cells.append(i)
				_start(i)
	for s in w.streams.size():
		var st: Dictionary = w.streams[s]
		if not (live_lakes.has(st.hi) or live_lakes.has(st.lo)):
			continue
		if live_lakes.has(st.lo) and not s in live_lakes[st.lo].in:
			live_lakes[st.lo].in.append(s)
		for k in [st.hi, st.lo]:   # der See am anderen Ende bleibt fest: sein Spiegel ändert sich nicht
			if k >= 0 and not live_lakes.has(k):
				_fix_shore(w.lakes[k], st.cells)
		if live_streams.has(s):
			continue
		live_streams[s] = true
		for c in st.cells:
			var i := _idx(c)
			kind[i] = 4
			rush[i] = 1 if st.hi < 0 else 0
			g[i] = _ground(i)
			d[i] = maxf(0.0, st.cells[c] - w.WATER_DROP - g[i])
			var v: Vector2 = w.stream_dir.get(c, Vector2.ZERO) * (SPRING if st.hi < 0 else FLOW) / 3.0
			fx[i] = v.x
			fz[i] = v.y
			_start(i)
	for k in live_lakes:   # Haushalt: so viele Bäche entspringen hier mehr, als münden
		var bal := 0.0
		for st in w.streams:
			bal += (FLOW if st.hi == k else 0.0) - ((SPRING if st.hi < 0 else FLOW) if st.lo == k else 0.0)
		live_lakes[k].net = bal
		if k == 0 and w.high_lake:   # der See am Dorf hat unten noch eine eigene Quelle
			live_lakes[k].own = FLOW if w.streams.any(func(st): return st.hi < 0 and st.lo == k) else SPRING
	for i in act.duplicate():   # trockener Rand gehört dazu
		_ring(i)
	if settle:
		_settle_left = SETTLE
	asleep = false
	_still = 0


func _start(i: int) -> void:
	wet_age[i] = 255
	if on[i] == 0:
		on[i] = 1
		act.append(i)


func _fix_shore(l: Dictionary, cells: Dictionary) -> void:
	for c in cells:
		if w.lake_d(l, c.x + 0.5, c.y + 0.5) > l.r + 3.0:
			continue
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var q: Vector2i = c + Vector2i(dx, dz)
				if cells.has(q) or w.lake_d(l, q.x + 0.5, q.y + 0.5) >= l.r:
					continue
				var i := _idx(q)
				if kind[i] == 1 or kind[i] == 4:
					continue
				g[i] = _ground(i)
				kind[i] = 2
				d[i] = maxf(0.05, l.h - w.WATER_DROP - g[i])
				if on[i] == 0:
					on[i] = 1
					act.append(i)


func _ring(i: int) -> void:
	for j in [i - 1, i + 1, i - S, i + S]:
		if j >= 0 and j < on.size() and on[j] == 0:
			on[j] = 1
			act.append(j)


func _has_wet_neighbour(i: int) -> bool:
	for j in [i, i - 1, i + 1, i - S, i + S]:
		if j >= 0 and j < d.size() and d[j] > WET * 0.5:
			return true
	return false


## Boden wie gezeichnet: Bachbett und Gegrabenes nach Blockhöhe, wildes Land nach den geglätteten Ecken.
func _ground(i: int) -> float:
	var h: float = w.heights[i]
	var c := _cell(i)
	if c.x <= -H + 2 or c.x >= H - 3 or c.y <= -H + 2 or c.y >= H - 3 or w.in_safe_zone(Vector3i(c.x, 0, c.y)):
		kind[i] = 3
	turf[i] = 0 if w.dug.has(c) else 1
	if w.dug.has(c):
		if kind[i] == 4:
			kind[i] = 1
		return h
	if w.stream_cells.has(c):
		for q in [c + Vector2i(1, 0), c + Vector2i(-1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1)]:
			if w.stream_cells.get(q, 999) < w.stream_cells[c]:
				return h + SILL
		return h
	var out := h
	if not w._corner_cache.is_empty() and not is_nan(w._corner_cache[i * 4]):
		out = (w._corner_cache[i * 4] + w._corner_cache[i * 4 + 1] + w._corner_cache[i * 4 + 2] + w._corner_cache[i * 4 + 3]) * 0.25
	if kind[i] == 1:
		return out
	var by_stream := false
	var by_lake := false
	for q in [c + Vector2i(1, 0), c + Vector2i(-1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1)]:
		by_stream = by_stream or w.stream_cells.has(q)
		by_lake = by_lake or (not w.stream_cells.has(q) and kind[_idx(q)] == 1)
	if by_stream and by_lake:   # Lücke zwischen Bach und See an der Mündung: offen, sonst staut ein einzelnes Feld den Bach
		return minf(out, h - 1.0)
	if w.bank_cells.has(c):   # unberührtes Ufer hält den Bach, auch wo das geglättete Land etwas tiefer liegt
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				out = maxf(out, w.stream_cells.get(c + Vector2i(dx, dz), -99))
	for l in w.lakes:   # auch am festen See: sonst liefe sein Spiegel endlos über das geglättete Ufer
		if w._lake_near(l, c.x + 0.5, c.y + 0.5, 2.0):
			var ld: float = w.lake_d(l, c.x + 0.5, c.y + 0.5)
			if ld >= l.r and ld < l.r + 2.0:
				out = maxf(out, l.h)
			elif ld < l.r and kind[i] == 0 and not l.get("frozen", false):   # mitten im festen See: auch sein Wasser bleibt, wie es ist
				kind[i] = 2
				d[i] = maxf(0.05, l.h - w.WATER_DROP - out)
	return out


# ---------------------------------------------------------------- Takt
func _process(delta: float) -> void:
	if g.is_empty():
		return
	for key in _shown:   # zwischen zwei Bildern gleitet die Fläche weich weiter
		var s: Dictionary = _shown[key]
		if s.k < 1.0:
			s.k = minf(1.0, s.k + delta / (DT * DRAW_EVERY * (1.6 if not Net.is_client() else 5.5)))
			s.mat.set_shader_parameter("glide", s.k)
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_wait()
	if not _todo.is_empty():
		for f in _todo:
			f.call()
		_todo.clear()
	if running:
		_dry_ground(delta)
	_mud_t -= delta
	if _mud_t <= 0.0 and running:
		_mud_t = 0.6
		for k in live_lakes:
			w._lake_live(k)
		for key in _shown:
			for p in ["night", "rain", "mirror", "sky_color"]:
				_shown[key].mat.set_shader_parameter(p, w.water_mat.get_shader_parameter(p))
	if Net.is_client():
		return
	if Net.active and running:
		_net_t -= delta
		if _net_t <= 0.0:
			_net_t = 1.0   # Wasser schwappt ständig: öfter senden kostet nur Leitung, der Gast gleitet weich nach
			_send_tiles()
	if asleep:
		return
	_t = minf(_t + delta, DT * 3.0)
	var n := 0
	if _settle_left > 0:
		n = mini(_settle_left, 20)
		_settle_left -= n
	elif _t >= DT:
		n = mini(2, int(_t / DT))
		_t -= n * DT
	if n == 0:
		return
	var settling := _settle_left > 0 or not running and n > 2
	_task = WorkerThreadPool.add_task(_work.bind(n, settling, _settle_left == 0 and settling), false, "Wasser")


## Auf den Rechengang warten und sein Ergebnis zeigen.
func _wait() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _fresh.is_empty():
		return
	for key in _fresh:
		_drawn[key] = _fresh[key]
		_net_tiles[key] = true
		_show(key, _fresh[key])
	_fresh = {}
	if not running:
		_go_live()


func _go_live() -> void:
	running = true
	_paint_mask()
	for k in live_lakes:
		w._lake_live(k)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# ---------------------------------------------------------------- Rechnen (im Thread)
func _work(n: int, settling: bool, last: bool) -> void:
	var t0 := Time.get_ticks_usec()
	for k in n:
		_springs()
		_step()
		steps += 1
		if steps % 30 == 0:
			_trim()
	if not settling or last:
		if steps % DRAW_EVERY == 0 or last or n > 1:
			_paint_tiles()
	ms = (Time.get_ticks_usec() - t0) / 1000.0


## Quellen und Versickern je See: ein See, aus dem mehr Bäche entspringen als münden, hat eine Quelle; einer, in den mehr
## münden, einen Abfluss. Beide regeln sich nach dem Füllstand, sonst liefe der See hinter einem langen flachen Bach leer. Bleibt der Zufluss aus, läuft er darum langsam leer.
func _springs() -> void:
	for s in live_streams:   # Quelle am Hang: füllt ihren Topf immer wieder bis zum alten Spiegel
		var st: Dictionary = w.streams[s]
		if st.hi < 0:
			for c in st.src:
				var i := _idx(c)
				if g[i] + d[i] < st.cells[c] - w.WATER_DROP + 0.05:
					d[i] += SPRING * 1.4 * DT / st.src.size()
	for k in live_lakes:
		var e: Dictionary = live_lakes[k]
		var cells: PackedInt32Array = e.cells
		if cells.is_empty():
			continue
		var have := 0.0
		var wetn := 0
		for i in cells:
			have += d[i]
			if d[i] > 0.0:
				wetn += 1
		var full: float = have / e.vol
		var add := 0.0
		if e.has("own"):   # hält seinen Spiegel; zu viel läuft unterirdisch ab
			add = clampf((1.05 - full) * 8.0 * SPRING, -SPRING * 1.6, e.own)
		elif e.net > 0.0:
			add = e.net * clampf((1.2 - full) * 5.0, 0.0, 1.15)
		elif e.net < 0.0:
			add = e.net * clampf((full - 0.9) * 10.0, 0.0, 1.25)
		if not e.in.is_empty() and _settle_left == 0:
			var cut := 0.0   # Anteil der Zuflüsse, die trocken liegen
			for s in e.in:
				if not _flows(s, w.lakes[k]):
					cut += 1.0 / e.in.size()
			add -= e.vol / DRY_TIME * cut
		if full > 1.35:   # übervoll: der Überschuss versickert im Ufer
			add -= (full - 1.35) * e.vol * 0.02
		if absf(add) < 1e-5 or (add < 0.0 and wetn == 0):
			continue
		var per := add * DT / (cells.size() if add > 0.0 else wetn)
		for i in cells:
			if add > 0.0 or d[i] > 0.0:
				d[i] = maxf(0.0, d[i] + per)


## Kommt an der Mündung dieses Bachs noch Wasser an?
func _flows(s: int, l: Dictionary) -> bool:
	var st: Dictionary = w.streams[s]
	if not st.has("mouth"):   # die 12 Bachfelder, die dem See am nächsten sind
		var by := []
		for c in st.cells:
			by.append([Vector2(c).distance_squared_to(Vector2(l.center)), _idx(c)])
		by.sort_custom(func(a, b): return a[0] < b[0])
		st.mouth = by.slice(6, 18).map(func(a): return a[1])
	var flow := 0.0
	for i in st.mouth:
		flow += absf(fx[i]) + absf(fz[i])
	return flow > (0.15 if st.hi < 0 else 0.06) * st.mouth.size()


func _step() -> void:
	var gg := g
	var dd := d
	var ax := fx
	var az := fz
	var s := S
	var keep := 1.0
	var moved := 0.0
	# 1. Strömung aus dem Gefälle der Wasserspiegel
	for i in act:
		var gi := gg[i]
		if gi != gi:
			gi = _ground(i)
			gg[i] = gi
		var hi := gi + dd[i]
		var ki := kind[i]
		for side in 2:
			var j: int = i + (1 if side == 0 else s)
			var gj := gg[j]
			if gj != gj:
				if dd[i] < WET * 0.5:
					continue
				gj = _ground(j)
				gg[j] = gj
			var hj := gj + dd[j]
			var deep := maxf(hi, hj) - maxf(gi, gj)
			var f: float = ax[i] if side == 0 else az[i]
			if deep <= 0.004:
				if f != 0.0:
					if side == 0:
						ax[i] = 0.0
					else:
						az[i] = 0.0
				continue
			f += DT * G * deep * (hi - hj)
			f /= 1.0 + DT * (DRAG * absf(f) / (deep * deep) + 0.008)
			var top := deep * VMAX
			if (ki == 4 and kind[j] != 0) or (ki == 1 and kind[j] == 4):
				top = minf(top, BED_SPRING if rush[i] == 1 or rush[j] == 1 else BED_MAX)
			f = clampf(f, -top, top)
			if side == 0:
				ax[i] = f
			else:
				az[i] = f
	# 2. kein Feld gibt mehr her, als es hat
	for i in act:
		var di := dd[i]
		var o := 0.0
		var a := ax[i]
		if a > 0.0:
			o += a
		var b := az[i]
		if b > 0.0:
			o += b
		var c := ax[i - 1]
		if c < 0.0:
			o -= c
		var e := az[i - s]
		if e < 0.0:
			o -= e
		if o * DT > di and o > 0.0:
			keep = di / (o * DT)
			if a > 0.0:
				ax[i] = a * keep
			if b > 0.0:
				az[i] = b * keep
			if c < 0.0:
				ax[i - 1] = c * keep
			if e < 0.0:
				az[i - s] = e * keep
	# 3. Wasser verschieben
	var more := PackedInt32Array()
	for i in act:
		var kk := kind[i]
		if kk == 2:
			continue
		var di := dd[i]
		var nd := di + (ax[i - 1] - ax[i] + az[i - s] - az[i]) * DT
		if kk == 1 or kk == 4:
			nd -= SEEP_BED * DT
		elif kk == 0:
			nd -= ((SEEP_LAND if turf[i] == 1 else SEEP) + (0.004 if nd < 0.04 else 0.0)) * DT
		elif kk == 3:
			nd = 0.0
		if nd < 0.0005:
			nd = 0.0
		dd[i] = nd
		moved = maxf(moved, absf(nd - di))
		if nd > WET * 0.5 and kk != 3:
			if on[i - 1] == 0 or on[i + 1] == 0 or on[i - s] == 0 or on[i + s] == 0:
				more.append(i)
	if act.size() < MAX_ACT:   # Obergrenze: der Host-PC soll nicht ins Stocken kommen
		for i in more:
			_ring(i)
	_moved = maxf(_moved, moved)


## Trockene Felder ohne nassen Nachbarn nicht mehr rechnen; steht alles still, schläft das Wasser.
func _trim() -> void:
	var out := PackedInt32Array()
	for i in act:
		if d[i] > 0.0 or _has_wet_neighbour(i):
			out.append(i)
		else:
			on[i] = 0
			fx[i] = 0.0
			fz[i] = 0.0
	act = out
	_still = _still + 1 if _moved < 0.0004 else 0
	_moved = 0.0
	asleep = _still > 4 and _settle_left == 0


# ---------------------------------------------------------------- Zeichnen
func _tile_of(i: int) -> Vector2i:
	return Vector2i(i % S / TILE, i / S / TILE)


## Bildpunkte je Kachel: R = Höhe der Fläche, G = Tiefe, B/A = Strömung. Ein Rand von einem Feld ringsum für weiche Übergänge.
func _paint_tiles() -> void:
	var keys := _force.duplicate()
	_force.clear()
	for i in act:
		if d[i] > 0.0:
			var x := i % S
			var z := i / S
			keys[Vector2i(x / TILE, z / TILE)] = true
			if x % TILE == 0:
				keys[Vector2i(x / TILE - 1, z / TILE)] = true
			elif x % TILE == TILE - 1:
				keys[Vector2i(x / TILE + 1, z / TILE)] = true
			if z % TILE == 0:
				keys[Vector2i(x / TILE, z / TILE - 1)] = true
			elif z % TILE == TILE - 1:
				keys[Vector2i(x / TILE, z / TILE + 1)] = true
	for key in _drawn:   # eben noch nass gewesen
		keys[key] = true
	for key in keys:
		if key.x < 0 or key.y < 0 or key.x >= S / TILE or key.y >= S / TILE:
			continue
		var px := _paint(key)
		var old = _drawn.get(key)
		if old == null or _differs(old, px):
			_fresh[key] = px


func _differs(a: PackedFloat32Array, b: PackedFloat32Array) -> bool:
	for i in range(0, a.size(), 4):
		if absf(a[i] - b[i]) > 0.003 or absf(a[i + 2] - b[i + 2]) > 0.05 or absf(a[i + 3] - b[i + 3]) > 0.05:
			return true
	return false


func _paint(key: Vector2i) -> PackedFloat32Array:
	var n := TILE + 2
	var out := PackedFloat32Array()
	out.resize(n * n * 4)
	var gg := g
	var dd := d
	var hh: PackedInt32Array = w.heights
	var o := 0
	for z in range(key.y * TILE - 1, key.y * TILE + TILE + 1):
		for x in range(key.x * TILE - 1, key.x * TILE + TILE + 1):
			if x < 1 or z < 1 or x >= S - 1 or z >= S - 1:
				out[o] = -9.0
				o += 4
				continue
			var i := x + z * S
			var di := dd[i]
			var gi := gg[i]
			if di > WET:
				out[o] = gi + di
				out[o + 1] = di
				var k := 0.5 / maxf(di, 0.12)
				out[o + 2] = clampf((fx[i] + fx[i - 1]) * k, -VMAX, VMAX)
				out[o + 3] = clampf((fz[i] + fz[i - S]) * k, -VMAX, VMAX)
			else:
				if gi != gi:
					gi = hh[i]
				var sum := 0.0
				var c := 0
				var lo := 1e9
				var hi := -1e9
				var edge := false
				var under := -1e9   # höchster Spiegel, der nicht über diesem Boden steht
				for j in [i - 1, i + 1, i - S, i + S, i - S - 1, i - S + 1, i + S - 1, i + S + 1]:
					if dd[j] > WET:
						var hj := gg[j] + dd[j]
						sum += hj
						c += 1
						lo = minf(lo, hj)
						hi = maxf(hi, hj)
						if hj <= gi + 0.06:
							under = maxf(under, hj)
				if c == 0:
					out[o] = gi - 0.8
				else:
					sum = sum / c if hi - lo < 1.2 else (under if under > -1e8 else lo)   # am Wasserfall nicht mitteln
					for j in [i - 1, i + 1, i - S, i + S, i - S - 1, i - S + 1, i + S - 1, i + S + 1]:
						if hh[j] < sum - 0.9 and dd[j] <= WET or dd[j] > WET and gg[j] + dd[j] < sum - 1.2:
							edge = true
					var ci := i * 4
					var cc: PackedFloat32Array = w._corner_cache
					for q in 4:   # Ufer fällt hier steil ab? Ecken, die ins Wasser hinabreichen, zählen nicht: das ist nur die Böschung
						var sx := 1 if q == 1 or q == 2 else -1
						var sz := S if q >= 2 else -S
						if cc[ci + q] < sum - 0.7 and dd[i + sx] <= WET and dd[i + sz] <= WET and dd[i + sx + sz] <= WET:
							edge = true
					if edge:
						sum = gi - 3.0   # Rand über einer Felswand: hier ragte sonst eine Wasserplatte ins Freie
					out[o] = sum if gi >= sum - 0.06 else gi - 0.06   # Ufer: Fläche läuft in den Hang; tiefer gelegen: Wasserkante dünn auslaufen lassen
			o += 4
	return out


func _show(key: Vector2i, px: PackedFloat32Array) -> void:
	var tex := ImageTexture.create_from_image(Image.create_from_data(TILE + 2, TILE + 2, false, Image.FORMAT_RGBAF, px.to_byte_array()))
	if not _shown.has(key):
		var mi := MeshInstance3D.new()
		mi.mesh = _grid()
		var mat := ShaderMaterial.new()
		mat.shader = Shade
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(key.x * TILE - H, 0, key.y * TILE - H)
		mi.custom_aabb = AABB(Vector3(0, -8, 0), Vector3(TILE, 80, TILE))
		add_child(mi)
		mat.set_shader_parameter("state_new", tex)
		_shown[key] = {"mi": mi, "mat": mat, "b": tex, "k": 1.0}
	var s: Dictionary = _shown[key]
	s.mat.set_shader_parameter("state_old", s.b)
	s.mat.set_shader_parameter("state_new", tex)
	s.mat.set_shader_parameter("glide", 0.0)
	s.b = tex
	s.k = 0.0
	s.mi.visible = true
	_mist(s, px)


## Gischt am Fuß hoher Stufen: höchstens vier Wolken je Kachel, nur neu gesetzt, wenn sich die Stufen verschieben.
func _mist(s: Dictionary, px: PackedFloat32Array) -> void:
	var now := Time.get_ticks_msec()
	if now < s.get("mist_at", 0):   # Leistung: Stufen verschieben sich langsam
		return
	s.mist_at = now + 2000
	var n := TILE + 2
	var at := []
	for z in range(1, TILE + 1):
		for x in range(1, TILE + 1):
			var i := (x + z * n) * 4
			if px[i + 1] <= WET:
				continue
			for nb in [1, -1, n, -n]:
				var j: int = i + nb * 4
				if px[j + 1] > WET and px[j] - px[i] > 1.4:
					var p := Vector3(x - 0.5, px[i] + 0.05, z - 0.5)
					if at.size() < 4 and at.all(func(q): return q.distance_to(p) > 2.5):
						at.append(p)
					break
	var old: Array = s.get("mist", [])
	if old.size() == at.size() and range(at.size()).all(func(k): return old[k].position.distance_to(at[k]) < 0.7):
		return
	for q in old:
		q.queue_free()
	s.mist = at.map(func(p):
		var sp: CPUParticles3D = w._spray(p)
		s.mi.add_child(sp)
		return sp)


## Gitter einer Kachel: je Feld ein eigenes Viereck (Höhe kommt aus dem Bild, siehe Shader), dazu senkrechte Stücke zu den
## Nachbarn rechts und hinten. Die haben keine Höhe, solange das Wasser eben ist, und werden an Stufen zum Wasserfall.
func _grid() -> ArrayMesh:
	if _mesh:
		return _mesh
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var own := PackedVector2Array()
	var other := PackedVector2Array()
	var way := PackedColorArray()   # r = Fallzeit 0 (Kante) bis 1 (Fuß)
	var ix := PackedInt32Array()
	for z in TILE:
		for x in TILE:
			var c := Vector2(x, z)
			var o := v.size()
			for q in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				v.append(Vector3(x + q.x, 0, z + q.y))
				nm.append(Vector3.UP)
				own.append(c)
				other.append(c)
				way.append(Color.BLACK)
			ix.append_array([o, o + 1, o + 2, o, o + 2, o + 3])   # gleiche Diagonale wie das Gelände
			for side in [Vector2(1, 0), Vector2(0, 1)]:
				o = v.size()
				for r in FALL_ROWS + 1:
					for k in 2:
						var e: Vector2 = side + Vector2(side.y, side.x) * k
						v.append(Vector3(x + e.x, 0, z + e.y))
						nm.append(Vector3(side.x, 0, side.y))
						own.append(c)
						other.append(c + side)
						way.append(Color(float(r) / FALL_ROWS, 0, 0))
					if r > 0:
						var p := o + r * 2
						ix.append_array([p - 2, p - 1, p + 1, p - 2, p + 1, p])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_TEX_UV] = own
	arr[Mesh.ARRAY_COLOR] = way
	arr[Mesh.ARRAY_TEX_UV2] = other
	arr[Mesh.ARRAY_INDEX] = ix
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _mesh


## Maske: hier zeichnen die festen Seen und Bäche nicht mehr (shaders/water.gdshader, waterfall.gdshader).
func _paint_mask() -> void:
	if _mask == null:
		_mask = Image.create(S, S, false, Image.FORMAT_R8)
		_mud = Image.create(S, S, false, Image.FORMAT_RG8)   # R = Nässe, G = hier liegt Schlamm (alter Grund, überflutetes Land)
	var fixed := []
	for k in w.lakes.size():
		if not live_lakes.has(k):
			fixed.append(w.lakes[k])
	for i in act:
		if kind[i] != 1 and kind[i] != 4:
			continue
		var c := _cell(i)
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var q := c + Vector2i(dx, dz)
				if q.x < -H or q.x >= H or q.y < -H or q.y >= H or _mask.get_pixel(q.x + H, q.y + H).r > 0.5:
					continue
				if w.stream_cells.has(q) and kind[_idx(q)] not in [1, 4]:
					continue
				if fixed.any(func(l): return w._lake_near(l, q.x + 0.5, q.y + 0.5, 0.0) and w.lake_d(l, q.x + 0.5, q.y + 0.5) < l.r):
					continue
				_mask.set_pixel(q.x + H, q.y + H, Color(1, 0, 0))
	if _mask_tex == null:
		_mask_tex = ImageTexture.create_from_image(_mask)
		_mud_tex = ImageTexture.create_from_image(_mud)
	else:
		_mask_tex.update(_mask)
	w._water_mask(_mask_tex, _mud_tex)


var _mud_keys: Array = []
var _mud_fade := 1
var _mud_age := 0.0
var _mud_new := false


## Wo eben noch Wasser stand, ist der Boden dunkel und nass und trocknet langsam. Je Bild nur eine Kachel, das ruckelt nicht.
func _dry_ground(delta: float) -> void:
	_mud_age += delta
	if _mud_keys.is_empty():
		if _mud_new:
			_mud_tex.update(_mud)
			_mud_new = false
		if _mud_age < 0.6:
			return
		_mud_keys = _drawn.keys()
		_mud_fade = maxi(1, roundi(_mud_age * 255.0 / 150.0))
		_mud_age = 0.0
	if _mud_keys.is_empty():
		return
	var key: Vector2i = _mud_keys.pop_back()
	var wash: Array[Vector2i] = []   # Wiese unter Wasser: das Gras schwemmt weg
	for z in range(key.y * TILE, key.y * TILE + TILE):
		for x in range(key.x * TILE, key.x * TILE + TILE):
			var i: int = x + z * S
			var v := wet_age[i]
			if v == 0 and d[i] <= WET:
				continue
			if d[i] > WASH and kind[i] == 0:   # nur Land (kein Bachbett, kein Seegrund)
				wash.append(Vector2i(x - H, z - H))
			var to := 255 if d[i] > WET else maxi(0, v - _mud_fade)
			var bed := 255 if kind[i] == 1 and not w.dug.has(Vector2i(x - H, z - H)) else 0   # Bachbett bleibt Kies, Gegrabenes Erde
			if to != v or _mud.get_pixel(x, z).g8 != bed or _mud.get_pixel(x, z).r8 != to:
				wet_age[i] = to
				_mud.set_pixel(x, z, Color8(to, bed, 0))
				_mud_new = true
	if not wash.is_empty():
		w.wash_grass(wash)


# ---------------------------------------------------------------- Speichern und Mehrspieler
func save() -> Dictionary:
	if not running:
		return {}
	_wait()
	var cells := PackedInt32Array()
	var deep := PackedFloat32Array()
	for i in act:
		if d[i] > 0.0 and kind[i] != 2:
			cells.append(i)
			deep.append(d[i])
	var nets := {}
	for k in live_lakes:
		nets[k] = live_lakes[k].net
	var cb := cells.to_byte_array()
	var db := deep.to_byte_array()
	return {"lakes": nets, "zc": cb.compress(FileAccess.COMPRESSION_ZSTD), "zcn": cb.size(),
		"zd": db.compress(FileAccess.COMPRESSION_ZSTD), "zdn": db.size()}   # gepackt: große Fluten machen den Spielstand nicht dick


func load_state(s: Dictionary) -> void:
	if s.is_empty():
		return
	join(s.lakes.keys(), false)
	for i in act:
		if kind[i] != 2:
			d[i] = 0.0
	for k in s.lakes:
		live_lakes[k].net = s.lakes[k]
	var cells: PackedInt32Array = s.cells if s.has("cells") else s.zc.decompress(s.zcn, FileAccess.COMPRESSION_ZSTD).to_int32_array()
	var deep: PackedFloat32Array = s.deep if s.has("deep") else s.zd.decompress(s.zdn, FileAccess.COMPRESSION_ZSTD).to_float32_array()
	for n in cells.size():
		var i: int = cells[n]
		if is_nan(g[i]):
			g[i] = _ground(i)
		d[i] = deep[n]
		_start(i)
	for i in act.duplicate():
		_ring(i)
	_paint_tiles()
	for key in _fresh:
		_drawn[key] = _fresh[key]
		_show(key, _fresh[key])
	_fresh = {}
	_go_live()


## Host: geänderte Kacheln an die Mitspieler (Tiefe in Zentimetern, Strömung grob).
func _send_tiles() -> void:
	if _net_tiles.is_empty():
		return
	var out := []
	for key in _net_tiles:
		var b := PackedByteArray()
		b.resize(TILE * TILE * 4)
		var o := 0
		for z in range(key.y * TILE, key.y * TILE + TILE):
			for x in range(key.x * TILE, key.x * TILE + TILE):
				var i: int = x + z * S
				b.encode_u16(o, clampi(roundi(d[i] * 200.0), 0, 65535))
				b.encode_s8(o + 2, clampi(roundi((fx[i]) * 30.0), -127, 127))
				b.encode_s8(o + 3, clampi(roundi((fz[i]) * 30.0), -127, 127))
				o += 4
		if not _changed(_sent.get(key, PackedByteArray()), b):
			continue
		_sent[key] = b
		var z := b.compress(FileAccess.COMPRESSION_ZSTD)
		net_bytes += z.size() + 8
		out.append([key, z])
	_net_tiles.clear()
	if not out.is_empty():
		w.net_send("water", [live_lakes.keys(), out])


## Spürbar anders als zuletzt gesendet? (Tiefe ab 1 cm, Strömung ab einer groben Stufe; kleines Zittern bleibt beim Host)
static func _changed(old: PackedByteArray, b: PackedByteArray) -> bool:
	if old.size() != b.size():
		return true
	for o in range(0, b.size(), 4):
		if absi(b.decode_u16(o) - old.decode_u16(o)) >= 2:
			return true
		if absi(b.decode_s8(o + 2) - old.decode_s8(o + 2)) >= 4 or absi(b.decode_s8(o + 3) - old.decode_s8(o + 3)) >= 4:
			return true
		if (b.decode_u16(o) == 0) != (old.decode_u16(o) == 0):
			return true
	return false


## Neuer Mitspieler: beim nächsten Mal alle Kacheln neu schicken (Strömung steht nicht im Spielstand).
func resend_all() -> void:
	_sent.clear()
	for key in _drawn:
		_net_tiles[key] = true


func net_tiles(lk: Array, list: Array) -> void:
	var fresh := lk.filter(func(k): return not live_lakes.has(k))
	if not fresh.is_empty():
		join(fresh, false)
	for t in list:
		var key: Vector2i = t[0]
		var b: PackedByteArray = t[1].decompress(TILE * TILE * 4, FileAccess.COMPRESSION_ZSTD)
		var o := 0
		for z in range(key.y * TILE, key.y * TILE + TILE):
			for x in range(key.x * TILE, key.x * TILE + TILE):
				var i: int = x + z * S
				var v := b.decode_u16(o) / 200.0
				if v > 0.0 and is_nan(g[i]):
					g[i] = _ground(i)
				if kind[i] != 2:
					d[i] = v
				fx[i] = b.decode_s8(o + 2) / 30.0
				fz[i] = b.decode_s8(o + 3) / 30.0
				o += 4
	for t in list:
		_drawn[t[0]] = _paint(t[0])
		_show(t[0], _drawn[t[0]])
	if not running or not fresh.is_empty():
		_go_live()
