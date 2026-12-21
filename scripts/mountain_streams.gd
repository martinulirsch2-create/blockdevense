extends RefCounted
## Quellen: ein kleiner Quelltopf am Hang, von dem ein ruhiger Bach in einen See fließt (höchstens eine Stufe auf einmal, keine Fälle).
## Eigener Zufall wird nicht gebraucht: alles folgt aus dem Gelände, die übrige Welt bleibt gleich.

const MAX := 6                 # so viele je Welt
const STEP := 3                # Raster der Wegsuche (m)
const REACH := 80.0            # so weit vom See darf die Quelle liegen
const RISE := 2                # Quelle mindestens so viele Blöcke über dem See …
const RISE_MAX := 7            # … und höchstens so viele
const FLAT := 9                # Schritte (je 0,3 m) zwischen zwei Stufen
const CUT := 4                 # so tief darf sich der Bach höchstens eingraben
const SHORT := 60              # kürzer (Schritte) ist kein Bach
const SIDE := 11               # so breit wird das Tal höchstens abgeböscht (Felder je Seite)


static func carve(w: Node) -> void:
	var found := []
	for k in w.lakes.size():
		if not w.lakes[k].get("frozen", false):
			var e := _search(w, k)
			if not e.is_empty():
				found.append(e)
	found.sort_custom(func(a, b): return a.score > b.score)
	var n := 0
	for e in found:
		if n < MAX and _build(w, e):
			n += 1


## Vom Seeufer bergauf suchen (Dijkstra auf grobem Raster): bergauf ist frei, jeder Block bergab kostet viel, denn dort
## müsste sich der Bach eingraben. Ziel ist eine Stelle etwas höher am Hang. Der See am Dorf (k = 0) kommt zuerst dran.
static func _search(w: Node, k: int) -> Dictionary:
	var l: Dictionary = w.lakes[k]
	var mid := Vector2i((Vector2(l.center) / STEP).round())
	var cost := {mid: 0}
	var from := {}
	var done := {}
	var queue := {0: [mid]}   # Kosten -> Felder
	var best := {}
	var feeds := 100.0 if k == 0 else 5.0 if w.streams.any(func(s): return s.hi == k) else 0.0
	var at := 0
	while at < 190:
		if not queue.has(at):
			at += 1
			continue
		var q: Vector2i = queue[at].pop_back()
		if queue[at].is_empty():
			queue.erase(at)
		if done.has(q):
			continue
		done[q] = true
		var p := q * STEP
		var pv := Vector2(p.x + 0.5, p.y + 0.5)
		var ld: float = w.lake_d(l, pv.x, pv.y)
		if ld > l.r + 1.0:
			if not w._wild_free(p, 2.0) or w.biome(pv.x, pv.y) == w.BIOME_SNOW or not _clear(w, p, k):
				continue
			var h: int = w.h_at(p.x, p.y)
			if h >= l.h + RISE and ld > l.r + 18.0 and pv.length() > 40.0:
				var score := minf(h - l.h, RISE_MAX - 1) * 3.0 - absf(at - 45.0) * 0.12 + feeds
				if score > best.get("score", -INF):
					best = {"score": score, "lake": k, "top": q}
		elif at > 0 and ld > l.r - 4.0 and not _clear(w, p, k):
			continue   # hier mündet schon ein Bach
		var hq: int = maxi(l.h, w.h_at(p.x, p.y)) if ld > l.r else int(l.h)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var t: Vector2i = q + d
			if done.has(t) or Vector2(t * STEP).distance_to(Vector2(l.center)) > REACH:
				continue
			var c: int = at + (3 if d.x == 0 or d.y == 0 else 4) + 7 * maxi(0, hq - w.h_at(t.x * STEP, t.y * STEP))
			if c < cost.get(t, 9999):
				cost[t] = c
				from[t] = q
				if not queue.has(c):
					queue[c] = []
				queue[c].append(t)
	if best.is_empty():
		return {}
	var pts := PackedVector2Array()
	var q: Vector2i = best.top
	while true:
		pts.append(Vector2(q * STEP) + Vector2(0.5, 0.5))
		if not from.has(q):
			break
		q = from[q]
	best.pts = pts
	return best


## Kein anderer Bach und kein anderer See in der Nähe?
static func _clear(w: Node, p: Vector2i, k: int) -> bool:
	for dz in [-6, -3, 0, 3, 6]:
		for dx in [-6, -3, 0, 3, 6]:
			if w.stream_cells.has(p + Vector2i(dx, dz)):
				return false
	for j in w.lakes.size():
		if j != k and w.lake_d(w.lakes[j], p.x, p.y) < w.lakes[j].r + 7.0:
			return false
	return true


static func _build(w: Node, e: Dictionary) -> bool:
	var l: Dictionary = w.lakes[e.lake]
	var pts: PackedVector2Array = e.pts
	for r in 3:   # Ecken abrunden
		var o := PackedVector2Array([pts[0]])
		for i in pts.size() - 1:
			o.append(pts[i].lerp(pts[i + 1], 0.25))
			o.append(pts[i].lerp(pts[i + 1], 0.75))
		o.append(pts[-1])
		pts = o
	# in gleich langen Schritten bis in den See
	var line := PackedVector2Array()
	var rest := 0.0
	for i in pts.size() - 1:
		var len := pts[i].distance_to(pts[i + 1])
		while rest < len:
			line.append(pts[i].lerp(pts[i + 1], rest / len))
			rest += 0.3
		rest -= len
	var n := 0
	while n < line.size() and w.lake_d(l, line[n].x, line[n].y) > l.r - 1.0:
		n += 1
	if n < SHORT:
		return false
	# höchster möglicher Wasserspiegel je Schritt: nie über dem Land, flussab nie steigend
	var s := PackedInt32Array()
	var run := 999
	for k in n:
		var c := Vector2i(line[k].floor())
		if w.stream_cells.has(c):
			return false   # ein vorher gebauter Quellbach
		var low := 999
		if w.lake_d(l, line[k].x, line[k].y) < l.r + 3.0:
			low = l.h
		else:
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					low = mini(low, w.h_at(c.x + dx, c.y + dz))
		run = maxi(l.h, mini(run, low))
		s.append(run)
	# von der Mündung hinauf: immer nur eine Stufe, dann ein ruhiges Stück. Wird der Einschnitt zu tief, liegt die Quelle hier
	var lv := s.duplicate()
	var top := n - 1
	var flat := 0
	for k in range(n - 2, -1, -1):
		flat += 1
		lv[k] = mini(s[k], lv[k + 1] + (1 if flat >= FLAT else 0))
		if lv[k] > lv[k + 1]:
			flat = 0
		if lv[k] > l.h + RISE_MAX or w.h_at(floori(line[k].x), floori(line[k].y)) - lv[k] > CUT:
			break
		top = k
	if n - top < SHORT or lv[top] < l.h + 1:
		return false
	while lv[top + 8] < lv[top]:   # der Quelltopf selbst ist eben
		top += 1
	line = line.slice(top)
	lv = lv.slice(top)
	n -= top
	# Bachfelder, an der Quelle breiter
	var plan := {}
	var at := {}
	for k in n:
		var wide := 1.9 if k < 5 else 0.95
		var c0 := Vector2i(line[k].floor())
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var c := c0 + Vector2i(dx, dz)
				if plan.has(c) or Vector2(c.x + 0.5, c.y + 0.5).distance_to(line[k]) > wide or w.lake_d(l, c.x + 0.5, c.y + 0.5) < l.r - 0.4:
					continue
				plan[c] = lv[k]
				at[c] = k
	# trockene Einzelfelder mitten im Wasser gehören zum Bach
	for c in plan.keys():
		for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m: Vector2i = c + nb
			if plan.has(m) or w._in_lake(m, 0.0):
				continue
			var wet := 0
			var high: Vector2i = c
			for n2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if plan.has(m + n2):
					wet += 1
					if plan[m + n2] > plan[high]:
						high = m + n2
			if wet >= 3:
				plan[m] = plan[high]
				at[m] = at[high]
	# Ufer nach dem nächsten Bachfeld: flach abgeböscht
	var near := {}
	for c in plan:
		for dz in range(-SIDE, SIDE + 1):
			for dx in range(-SIDE, SIDE + 1):
				var m: Vector2i = c + Vector2i(dx, dz)
				var dd := dx * dx + dz * dz
				if plan.has(m) or dd > SIDE * SIDE:
					continue
				if not near.has(m) or dd < near[m][0] or (dd == near[m][0] and plan[c] > plan[near[m][1]]):
					near[m] = [dd, c]
	var hh := {}      # neue Höhe
	var least := {}   # tiefer darf das Feld nicht werden (Ufer hält das Wasser)
	for m in near.keys():
		if w._in_lake(m, 0.0) or w.stream_cells.has(m):
			near.erase(m)
			continue
		var sv: int = plan[near[m][1]]
		var d: float = sqrt(near[m][0])
		var h: int = w.h_at(m.x, m.y)
		if sv == l.h and w.lake_d(l, m.x + 0.5, m.y + 0.5) < l.r + 4.0 and d <= 3.5:
			hh[m] = mini(h, sv)
			continue
		if d < 2.3:
			h = maxi(h, sv)
			least[m] = sv
		hh[m] = mini(h, maxi(sv + floori(d - 1.0), least.get(m, 0)))
	for r in SIDE:   # Übergang zum Berg: höchstens eine Stufe je Feld, sonst stehen dort spitze Zacken
		var same := true
		for m in hh:
			var h: int = hh[m]
			for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				h = mini(h, hh.get(m + nb, 999) + 1)
			h = maxi(h, least.get(m, 0))
			if h < hh[m]:
				hh[m] = h
				same = false
		if same:
			break
	# weiter draußen auslaufen lassen, bis der Hang das Gelände trifft (sonst endet das Tal an einer Wand)
	var todo := hh.keys()
	var i := 0
	var walls := 0   # Burg, Ruine … im Weg: dort bliebe eine Wand stehen
	while i < todo.size() and i < 20000:
		var m: Vector2i = todo[i]
		i += 1
		for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var q: Vector2i = m + nb
			if near.has(q) or plan.has(q) or hh.get(q, w.h_at(q.x, q.y)) <= hh[m] + 1:
				continue
			if not hh.has(q) and (w.stream_cells.has(q) or not w._wild_free(q, -4.0)):
				if w.h_at(q.x, q.y) > hh[m] + 2:
					walls += 1
				continue
			hh[q] = hh[m] + 1
			todo.append(q)
	if walls > 6:
		return false
	for m in hh:
		w._set_h(m, hh[m])
	for c in plan:
		w.stream_cells[c] = plan[c]
		var k: int = at[c]
		w.stream_dir[c] = (line[mini(k + 3, n - 1)] - line[maxi(k - 3, 0)]).normalized()
		w._set_h(c, plan[c] - 1)
	var src := plan.keys().filter(func(c): return at[c] < 8)
	w.streams.append({"cells": plan, "hi": -1, "lo": e.lake, "src": src, "spring": line[0]})
	return true


## Quelltopf: ein lockerer Kranz aus Steinen, dazwischen quillt das Wasser leise auf.
static func dress(w: Node) -> void:
	var mesh: Mesh = w._glb_mesh("res://assets/models/stone_rock.glb")
	for st in w.streams:
		if not st.has("spring"):
			continue
		var mid: Vector2 = st.spring
		var bub: CPUParticles3D = w._spray(Vector3(mid.x, w.stream_cells[st.src[0]] - w.WATER_DROP + 0.03, mid.y))
		bub.amount = 8
		bub.initial_velocity_min = 0.1
		bub.initial_velocity_max = 0.35
		bub.scale_amount_min = 0.15
		bub.scale_amount_max = 0.35
		bub.visibility_range_end = 60.0
		bub.name = "Quelle"
		w.add_child(bub)
		if mesh == null:
			continue
		var ab := mesh.get_aabb()
		var unit := 1.0 / maxf(ab.size.x, maxf(ab.size.y, ab.size.z))
		var xf := []
		for i in 11:
			var hv: float = w._hash01(roundi(mid.x) + i, 31, roundi(mid.y))
			var p := mid + Vector2.from_angle(i * TAU / 11.0 + hv * 0.4) * (2.3 + hv * 0.7)
			if st.cells.has(Vector2i(p.floor())) and w.stream_dir[st.src[0]].dot(p - mid) > 0.0:
				continue   # hier fließt der Bach heraus
			var size := 0.5 + hv * 0.8
			var bs := Basis.from_euler(Vector3(hv * 0.6 - 0.3, hv * 37.0, hv * 0.5 - 0.25)).scaled(Vector3.ONE * size * unit)
			xf.append(Transform3D(bs, Vector3(p.x, w.ground_y(p.x, p.y) + size * 0.12, p.y) - bs * ab.get_center()))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xf.size()
		for i in xf.size():
			mm.set_instance_transform(i, xf[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = 160.0
		w.add_child(mi)
