extends RefCounted
## Bergbäche: entspringen am Hang, stürzen über Felsstufen als Wasserfall hinab und fließen in einen See.
## Eigener Zufall wird nicht gebraucht: alles folgt aus dem Gelände, die übrige Welt bleibt gleich.

const MAX := 6                 # so viele je Welt
const STEP := 3                # Raster der Wegsuche (m)
const REACH := 105.0           # so weit vom See darf die Quelle liegen
const RISE := 7                # Quelle mindestens so viele Blöcke über dem See
const FALL_MIN := 3
const FALL_MAX := 7            # höher wird ein einzelner Fall nicht, dann folgt der nächste
const LOOK := 27               # Schritte (je 0,3 m), über die eine Stufe das Gefälle zusammenfasst
const SIDE := 11               # so breit wird das Tal höchstens abgeböscht (Felder je Seite)
const HOLD := 13               # so lang ist das Quellbecken vor dem ersten Fall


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
## müsste sich der Bach eingraben. Ziel ist eine steile Stelle weit oben.
static func _search(w: Node, k: int) -> Dictionary:
	var l: Dictionary = w.lakes[k]
	var mid := Vector2i((Vector2(l.center) / STEP).round())
	var cost := {mid: 0}
	var from := {}
	var done := {}
	var queue := {0: [mid]}   # Kosten -> Felder
	var best := {}
	var feeds := 5.0 if w.streams.any(func(s): return s.hi == k) else 0.0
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
			if h >= l.h + RISE:
				var back := q
				for i in 3:
					back = from.get(back, back)
				var drop: int = h - w.h_at(back.x * STEP, back.y * STEP)
				var score := minf(drop, 8) * 3.0 + minf(h - l.h, 16) - at * 0.12 + feeds
				if drop >= FALL_MIN and score > best.get("score", -INF):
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
	if n < HOLD + LOOK:
		return false
	# höchster möglicher Wasserspiegel je Schritt: nie über dem Land, flussab nie steigend
	var s := PackedInt32Array()
	var run := 999
	for k in n:
		var c := Vector2i(line[k].floor())
		if w.stream_cells.has(c):
			return false   # ein vorher gebauter Bergbach
		var low := 999
		if w.lake_d(l, line[k].x, line[k].y) < l.r + 3.0:
			low = l.h
		else:
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					low = mini(low, w.h_at(c.x + dx, c.y + dz))
		run = maxi(l.h, mini(run, low))
		s.append(run)
	# Stufen: das Gefälle der nächsten Meter in einem Fall zusammenfassen, dazwischen fließt der Bach ruhig
	var lv := PackedInt32Array()
	var falls := []
	var now := s[HOLD]
	var last := -99
	for k in n:
		if k >= HOLD:
			var ahead: int = maxi(s[mini(k + LOOK, n - 1)], now - FALL_MAX)
			if now - ahead >= FALL_MIN and k - last > 20:
				falls.append({"k": k, "at": line[k], "top": now, "low": ahead})
				now = ahead
				last = k
			elif s[k] < now:
				now = s[k]
		lv.append(now)
	if falls.is_empty() or falls[0].k > HOLD + 20:
		return false
	for k in n:
		if w.h_at(floori(line[k].x), floori(line[k].y)) - lv[k] > FALL_MAX + 3:
			return false   # Schlucht würde zu tief
	# Bachfelder: Quelle und Becken unter den Fällen breiter
	var plan := {}
	var at := {}
	var pool := {}
	for k in n:
		var wide := 0.95
		var under := false
		for f in falls:
			if k >= f.k and k < f.k + 9:
				wide = 1.9
				under = true
		if k < 6:
			wide = 1.7
		var c0 := Vector2i(line[k].floor())
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var c := c0 + Vector2i(dx, dz)
				if plan.has(c) or Vector2(c.x + 0.5, c.y + 0.5).distance_to(line[k]) > wide or w.lake_d(l, c.x + 0.5, c.y + 0.5) < l.r - 0.4:
					continue
				if under and at.has(c):
					continue
				plan[c] = lv[k]
				at[c] = k
				if under:
					pool[c] = true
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
			var lip := false   # Ecke an der Fallkante: gehört zum oberen Becken, sonst steht dort ein kahles Feld
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					lip = lip or plan.get(m + Vector2i(dx, dz), 999) <= plan[high] - FALL_MIN
			if wet >= 3 or (wet == 2 and lip):
				plan[m] = plan[high]
				at[m] = at[high]
	# Ufer nach dem nächsten Bachfeld: sonst flach abgeböscht, neben den Fällen steiler Fels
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
		var k: int = at[near[m][1]]
		var rock := false
		for f in falls:
			rock = rock or (k >= f.k and k < f.k + 9 and Vector2(m.x + 0.5, m.y + 0.5).distance_to(f.at) < 4.0)
		if d < 2.3:
			h = maxi(h, sv)
			least[m] = sv
		if rock:
			least[m] = mini(h, sv + floori((d - 1.0) * 3.0))   # Felswand gleich neben dem Fall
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
		w._set_h(c, plan[c] - (2 if pool.has(c) else 1))
	var src := plan.keys().filter(func(c): return at[c] < 8)
	w.streams.append({"cells": plan, "hi": -1, "lo": e.lake, "src": src, "falls": falls})
	return true


## Rund um die Fälle: Eckpunkte, an denen das Gelände als geschlossener Hang gezeichnet wird (world.gd: _cliff_corner).
static func cliffs(w: Node) -> void:
	for st in w.streams:
		for f in st.get("falls", []):
			var c := Vector2i(f.at.floor())
			for z in range(-9, 10):
				for x in range(-9, 10):
					if x * x + z * z <= 81:
						w.cliff_pts[c + Vector2i(x, z)] = true


## Je Fall ein durchgehender, gewölbter Vorhang, der über die Kante rollt, dazu Gischt und Schaum im Becken. Eigene Knoten:
## im lebendigen Wasser verschwindet er, wenn oben nichts mehr kommt.
static func build_falls(w: Node, mat: Material) -> void:
	for st in w.streams:
		for f in st.get("falls", []):
			var nexts := {}   # Kante als Kette: Anfangspunkt -> Endpunkt, das Wasser fällt immer nach derselben Seite
			var ends := {}
			f.lip = []
			for c in st.cells:
				if st.cells[c] != f.top or Vector2(c).distance_to(f.at) > 6.0:
					continue
				for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if st.cells.get(c + nb, 999) != f.low:
						continue
					var a := Vector2(c) + Vector2(0.5, 0.5) + Vector2(nb) * 0.5 + Vector2(-nb.y, nb.x) * -0.5
					var b := a + Vector2(-nb.y, nb.x)
					nexts[a] = b
					ends[b] = true
					if not c in f.lip:
						f.lip.append(c)
			if nexts.is_empty():
				continue
			f.cell = f.lip[0]
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			var foot := Vector2.ZERO
			var cnt := 0
			var y1: float = f.top - w.WATER_DROP
			var y0: float = f.low - w.WATER_DROP - 0.1
			for a in nexts.keys():
				if ends.has(a) or not nexts.has(a):
					continue   # nur an den Anfängen der Ketten beginnen
				var line := PackedVector2Array([a])
				var q: Vector2 = a
				while nexts.has(q):
					var to: Vector2 = nexts[q]
					nexts.erase(q)
					for k in range(1, 5):
						line.append(q.lerp(to, k * 0.25))
					q = to
				for v in line:
					foot += v
				cnt += line.size()
				_curtain(tool, line, y1, y0)
			if cnt == 0:
				continue
			var mi := MeshInstance3D.new()
			tool.generate_normals()
			mi.mesh = tool.commit()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.name = "Bergfall"
			w.add_child(mi)
			var dir: Vector2 = w.stream_dir[f.cell]
			var p0: Vector2 = foot / cnt + dir * 0.9
			var at := Vector3(p0.x, y0 + 0.13, p0.y)
			mi.add_child(_foam(at))
			for k in 2:   # unten Gischt, darüber feiner Nebel
				var p: CPUParticles3D = w._spray(at)
				var m := (p.mesh as QuadMesh).material as StandardMaterial3D
				m.vertex_color_use_as_albedo = true
				m.proximity_fade_enabled = true
				m.proximity_fade_distance = 0.6
				m.albedo_color = Color(0.94, 0.97, 1.0, 1.0)
				p.visibility_range_end = 110.0
				if k == 0:
					p.amount = 60
					p.lifetime = 0.8
					p.emission_box_extents = Vector3(1.3, 0.05, 1.3)
					p.initial_velocity_max = 2.4
					p.gravity.y = -5.0
					p.scale_amount_min = 0.15
					p.scale_amount_max = 0.5
					p.color = Color(1, 1, 1, 0.4)
				else:
					p.amount = 16
					p.lifetime = 3.2
					p.emission_box_extents = Vector3(1.6, 0.4, 1.6)
					p.gravity = Vector3(0, 0.06, 0)
					p.scale_amount_min = 4.0
					p.scale_amount_max = 8.0
					p.color = Color(1, 1, 1, 0.1)
				mi.add_child(p)
			f.node = mi
			_rocks(w, st, f)


## Vorhang entlang der Kante. Reihen 0..2 rollen vom Becken über die Kante, dann fällt er im Bogen und wird dabei zur glatten Kurve.
static func _curtain(tool: SurfaceTool, line: PackedVector2Array, y1: float, y0: float) -> void:
	var n := line.size()
	var soft := line.duplicate()
	for r in 14:
		var o := soft.duplicate()
		for i in range(1, n - 1):
			o[i] = (soft[i - 1] + soft[i] * 2.0 + soft[i + 1]) * 0.25
		soft = o
	var out := PackedVector2Array()
	for i in n:
		var t := (soft[mini(i + 1, n - 1)] - soft[maxi(i - 1, 0)]).normalized()
		out.append(Vector2(t.y, -t.x))
	const ROWS := 14
	var grid := []
	for r in ROWS + 1:
		var row := []
		var t := maxf(0.0, (r - 2.0) / (ROWS - 2.0))
		for i in n:
			var p := line[i].lerp(soft[i], smoothstep(0.0, 0.3, t))
			var y := lerpf(y1 + 0.03, y0, t * 0.45 + t * t * 0.55)
			var off := 0.1 + 0.8 * sqrt(t)
			if r < 2:
				off = -0.55 + r * 0.35
				y = y1 + 0.035
			p += out[i] * off
			var side := minf(i, n - 1 - i) * 0.25   # Abstand zum Rand des Vorhangs
			row.append([Vector3(p.x, y, p.y), Vector2(i * 0.25, maxf(0.0, y1 - y)), Vector2(t if r > 0 else -0.2, side)])
		grid.append(row)
	for r in ROWS:
		for i in n - 1:
			for q in [[r, i], [r, i + 1], [r + 1, i + 1], [r, i], [r + 1, i + 1], [r + 1, i]]:
				var e: Array = grid[q[0]][q[1]]
				tool.set_smooth_group(0)
				tool.set_uv(e[1])
				tool.set_uv2(e[2])
				tool.add_vertex(e[0])


## Schaum, der vom Fuß des Falls in Ringen davontreibt.
static func _foam(at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.5, 6.5)
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/fallfoam.gdshader")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 110.0
	mi.position = at
	return mi


## Felsbrocken an den Flanken, oben an der Kante und am Becken.
static func _rocks(w: Node, st: Dictionary, f: Dictionary) -> void:
	var mesh: Mesh = w._glb_mesh("res://assets/models/stone_rock.glb")
	if mesh == null:
		return
	var ab := mesh.get_aabb()
	var unit := 1.0 / maxf(ab.size.x, maxf(ab.size.y, ab.size.z))
	var dir: Vector2 = w.stream_dir[f.cell]
	var side := Vector2(-dir.y, dir.x)
	var xf := []
	for sg in [-1.0, 1.0]:
		# [quer, längs, Größe]
		for r in [[2.6, -0.7, 1.3], [3.6, 0.2, 1.0], [2.5, 0.5, 2.0], [3.2, 1.3, 1.5], [2.6, 2.2, 1.7], [3.3, 3.4, 1.0], [2.5, 4.7, 0.7]]:
			var p: Vector2 = f.at + side * r[0] * sg + dir * r[1]
			var c := Vector2i(p.floor())
			var hv: float = w._hash01(c.x, int(r[2] * 10.0), c.y)
			if st.cells.has(c) and (r[1] < 1.0 or hv < 0.5):
				continue
			var size: float = r[2] * (0.8 + hv * 0.5)
			var bs := Basis.from_euler(Vector3(hv * 0.7 - 0.35, hv * 37.0, hv * 0.5 - 0.25)).scaled(Vector3.ONE * size * unit)
			xf.append(Transform3D(bs, Vector3(p.x, w.ground_y(p.x, p.y) + size * 0.08, p.y) - bs * ab.get_center()))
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
