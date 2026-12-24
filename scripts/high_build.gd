extends RefCounted
## Bauten für oben auf Mauern und Balken (und der Rundturm): Geländer, Treppe, Hängebrücke, Hurde,
## Wandfackel, Wurfsteinhaufen. Lage und Form stecken in einer Zahl ("rot"), so laufen sie über dasselbe
## Netz-Ereignis und denselben Spielstand wie alle anderen Bauwerke.
##   snap()  -> wo es einrastet: {"cell", "rot"} ({} = passt hier nicht)
##   info()  -> aus Zelle und rot: {"pos", "yaw", "shapes": [[Shape3D, Transform3D]], "layer", "cells", ...}
##   visual()-> Modell dazu

const IDS := ["platform", "railing", "stairs", "rope_bridge", "hoarding", "round_tower"]
const WOOD := Color(1.0, 1.07, 1.14)   # Farbe kommt aus der Dielentextur, hier nur heller/dunkler
const TOWER_R := 1.6
const TOWER_H := 6      # Höhe der Turmplattform in Feldern
const TOWER_SEG := 12
const STAIR_MAX := 8
const ROPE_MIN := 1
const ROPE_MAX := 30
const ROPE_SHORT := 8     # ohne Forschung: reicht über einen Wassergraben
## Boden auf Balken steht im Raster weit über der Balkenzelle: so bleibt die Zelle über dem Balken für Bauten frei.
const DECK := Vector3i(0, 1000, 0)
const ROPE_SAG := 0.05  # Durchhang je Meter Länge
const STONES_MAX := 20
const STONES_TAKE := 10

var w   # world.gd


func _init(world) -> void:
	w = world


## Wird dieses Bauwerk hier geformt? (Fackeln nur, wenn sie an einer Wand hängen: rot ab 16)
func handles(id: String, rot: int) -> bool:
	return id in IDS or id == "torch" and rot >= 16


# ---------------------------------------------------------------- Bauteile
## Kantholz oder Brett von a nach b (Breite wd, Höhe ht) aus der Dielentextur, Maserung längs: gehört in wood_part().
func _bar(st: SurfaceTool, a: Vector3, b: Vector3, wd: float, ht: float, g: Color) -> void:
	var l := a.distance_to(b)
	if l < 0.001:
		return
	var x := (b - a) / l
	var z := x.cross(Vector3.UP) if absf(x.y) < 0.98 else Vector3(0, 0, 1)
	z = z.normalized()
	var y := z.cross(x).normalized()
	var hy := y * ht * 0.5
	var hz := z * wd * 0.5
	var k := 0
	for f in [[hy, hz, 1.0, wd], [-hy, -hz, 0.7, wd], [hz, -hy, 0.95, ht], [-hz, hy, 0.9, ht]]:
		var o: Vector3 = f[0]
		var s: Vector3 = f[1]
		_wood_quad(st, a + o - s, b + o - s, b + o + s, a + o + s, o.normalized(), g * float(f[2]), l, f[3], k)
		k += 1
	_wood_quad(st, b + hy + hz, b - hy + hz, b - hy - hz, b + hy - hz, x, g * 0.75, ht, wd, 4)
	_wood_quad(st, a + hy - hz, a - hy - hz, a - hy + hz, a + hy + hz, -x, g * 0.75, ht, wd, 5)


## Fläche a-b-c-d, Maserung von a nach b (Länge l, Breite wd): eine der acht Dielen der Textur, immer dieselbe am
## selben Ort. Kurze Stücke liegen zwischen den Stößen und Nägeln, lange nehmen die Diele ohne Stoß.
const PLANK_JOINT := [0.5, 0.0, 0.795, 0.25, 0.0, 0.285, 0.0, 0.795]
const PLANK_M := 1.6      # so lang ist die Textur in Metern

func _wood_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, l: float, wd: float, salt := 0) -> void:
	var r := fposmod(sin((a + b).dot(Vector3(12.9898, 78.233, 37.719)) + salt * 4.7) * 43758.5453, 1.0)
	var r2 := fposmod(r * 57.31, 1.0)
	var lv := l / PLANK_M
	var i := int(r * 7.999) if lv < 0.9 else 1
	var v0: float = PLANK_JOINT[i] + 0.045 + r2 * maxf(0.0, 0.91 - lv) if i != 1 else r2
	var full := 112.0 / 1024.0
	var wu := full * clampf(wd / 0.2, 0.15, 1.0)
	var u0 := (i * 128.0 + 8.0) / 1024.0 + (full - wu) * fposmod(r * 91.7, 1.0)
	var u1 := u0 + wu
	if r2 > 0.5:   # gespiegelt: doppelt so viele verschiedene Bretter
		var t := u0
		u0 = u1
		u1 = t
	st.set_normal(n)
	st.set_color(col)
	var p := [a, b, c, d]
	var uv := [Vector2(u0, v0), Vector2(u0, v0 + lv), Vector2(u1, v0 + lv), Vector2(u1, v0)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[k])
		st.add_vertex(p[k])


static var _wood_mat: ShaderMaterial


## Netz aus _bar-Hölzern als Teil von root (eigene Materialkopie, damit Schaden es abdunkeln kann).
func wood_part(root: Node3D, st: SurfaceTool, part_name: String) -> Node3D:
	if _wood_mat == null:
		_wood_mat = ShaderMaterial.new()
		_wood_mat.shader = preload("res://shaders/wood.gdshader")
		_wood_mat.set_shader_parameter("wood", preload("res://assets/textures/wood_planks.jpg"))
	w._block_part(root, st, part_name)
	root.get_child(-1).material_override = _wood_mat.duplicate()
	return root


## Wie _bar, aber mit der Blocktextur (Seile, Steinrahmen): in Stücke geteilt, damit nichts verzerrt.
func _bar_tex(st: SurfaceTool, a: Vector3, b: Vector3, wd: float, ht: float, g: Color) -> void:
	var l := a.distance_to(b)
	if l < 0.001:
		return
	var x := (b - a) / l
	var z := x.cross(Vector3.UP) if absf(x.y) < 0.98 else Vector3(0, 0, 1)
	z = z.normalized()
	var y := z.cross(x).normalized()
	var hy := y * ht * 0.5
	var hz := z * wd * 0.5
	var n := maxi(1, roundi(l))
	for i in n:
		var p := a.lerp(b, i / float(n))
		var q := a.lerp(b, (i + 1) / float(n))
		for f in [[hy, hz, 1.0], [-hy, -hz, 0.6], [hz, -hy, 0.9], [-hz, hy, 0.85]]:
			var o: Vector3 = f[0]
			var s: Vector3 = f[1]
			w._quad(st, p + o - s, q + o - s, q + o + s, p + o + s, o.normalized(), g * float(f[2]), w.Tex.PLANKS)
	w._quad(st, b + hy + hz, b + hy - hz, b - hy - hz, b - hy + hz, x, g, w.Tex.PLANKS)
	w._quad(st, a + hy - hz, a + hy + hz, a - hy + hz, a - hy - hz, -x, g, w.Tex.PLANKS)


func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _box(size: Vector3, pos: Vector3, basis := Basis()) -> Array:
	var b := BoxShape3D.new()
	b.size = size
	return [b, Transform3D(basis, pos)]


func _hull(points: Array) -> Array:
	var c := ConvexPolygonShape3D.new()
	c.points = PackedVector3Array(points)
	return [c, Transform3D.IDENTITY]


# ---------------------------------------------------------------- Ränder einer Plattform
## Bezugssystem der Fläche unter einer Zelle. Gerade: vier Ränder (PAL_DIRS), auf schrägen Balken und Mauern
## zwei (links/rechts der Laufrichtung).
func frame(cell: Vector3i) -> Dictionary:
	var under: Node = w._struct_at(cell + Vector3i.DOWN)
	var out := {"pos": Vector3(cell) + Vector3(0.5, w.top_lift(cell + Vector3i.DOWN), 0.5), "yaw": 0.0, "len": 1.0, "slant": false}
	if under == null:
		return out
	if under.has_meta("beam"):
		var bi: Dictionary = w.beam_info(under.cells[0], under.get_meta("beam"))
		var d: Vector3i = bi.b - bi.a
		if d.x != 0 and d.z != 0:
			var n := maxi(absi(d.x), absi(d.z))
			var k := absi(cell.x - bi.a.x) if absi(d.x) >= absi(d.z) else absi(cell.z - bi.a.z)
			out.pos = Vector3(bi.a).lerp(Vector3(bi.b), k / float(n)) + Vector3(0.5, 1.0 + bi.lift, 0.5)
			out.yaw = bi.yaw
			out.len = Vector3(d).length() / n
			out.slant = true
	elif under.has_meta("diag"):
		out.yaw = under.rotation.y
		out.len = 1.414
		out.slant = true
	return out


## Drehung, mit der die Außenseite (+z im Bauteil) zum Rand i zeigt.
func _side_yaw(f: Dictionary, i: int) -> float:
	if f.slant:
		return f.yaw + (0.0 if i == 0 else PI)
	var d: Vector3i = w.PAL_DIRS[i]
	return atan2(float(d.x), float(d.z))


func _sides(f: Dictionary) -> int:
	return 2 if f.slant else 4


## Rand, der dem Zielpunkt am nächsten liegt.
func _near_side(f: Dictionary, p: Vector3) -> int:
	var best := 0
	var bd := -INF
	for i in _sides(f):
		var k := Basis(Vector3.UP, _side_yaw(f, i)).z.dot(p - f.pos)
		if k > bd:
			bd = k
			best = i
	return best


func _platform(cell: Vector3i) -> bool:
	var n: Node = w._struct_at(cell + Vector3i.DOWN)
	return n != null and n.id in w.CARRY


# ---------------------------------------------------------------- Einrasten
## hit: {"point", "normal", "node"}; cell: Zelle vor der getroffenen Fläche; look: Blickrichtung.
func snap(id: String, cell: Vector3i, hit: Dictionary, look: Vector3) -> Dictionary:
	match id:
		"torch":
			return _snap_torch(hit)
		"platform":
			return _snap_deck(hit)
		"railing", "hoarding":
			if not _platform(cell):
				return {}
			var f := frame(cell)
			var i := _near_side(f, hit.point if id == "railing" else f.pos + look * 3.0)
			return {"cell": cell, "rot": 1 << i if id == "railing" else i}
		"stairs":
			return _snap_stairs(cell, hit, look)
		"round_tower":
			return {}
	return {}


## Passt es dort hin? Gibt "" oder den Grund zurück.
func block(id: String, cell: Vector3i, rot: int, player_pos: Vector3) -> String:
	if w._no_build(cell):
		return "You can't build there"
	var pc := Vector3i(floori(player_pos.x), floori(player_pos.y + 0.1), floori(player_pos.z))
	match id:
		"torch":
			return "" if torch_wall(cell, rot) != null and w._struct_at(cell) == null else "No wall to hang it on"
		"platform":
			return "" if w.bare_beam(cell - DECK) else "Platforms go on beams and brackets"
		"railing":
			if w.bare_beam(cell + Vector3i.DOWN):
				return NEED_DECK
			if not _platform(cell):
				return "Railings go on top of walls and beams"
			var old: Node = w._struct_at(cell)
			return "" if old == null or old.id == "railing" and int(old.get_meta("hb", 0)) & rot == 0 else "Something is in the way"
		"hoarding":
			if w.bare_beam(cell + Vector3i.DOWN):
				return NEED_DECK
			if not _platform(cell):
				return "The hoarding goes on top of walls and beams"
			for c in [cell, cell + Vector3i.UP]:
				if w._struct_at(c) != null or c == pc:
					return "Something is in the way"
			return ""
		"stairs":
			for c in info(id, cell, rot).cells:
				if w._struct_at(c) != null or c == pc or w._no_build(c) or w.farmland.has(Vector2i(c.x, c.z)):
					return "Something is in the way"
			return ""
	return ""


const NEED_DECK := "Put a wooden platform on it first"


# ---------------------------------------------------------------- Boden auf Balken
## Nächstes Balkenfeld ohne Boden am getroffenen Balken.
func _snap_deck(hit: Dictionary) -> Dictionary:
	var n: Node = hit.node
	if n == null or not n.is_in_group("structures") or not n.id in ["beam", "bracket"]:
		return {}
	var best := {}
	var bd := 2.2
	for c: Vector3i in n.cells:
		var d: float = (Vector3(c) + Vector3(0.5, 1.0, 0.5)).distance_to(hit.point)
		if d < bd and w.bare_beam(c):
			bd = d
			best = {"cell": c + DECK, "rot": 0}
	return best


func deck_visual(l := 1.0) -> Node3D:
	var st := _begin()
	var n := 5
	for i in n:   # Bretter quer über die beiden Balken
		var x := -l / 2.0 + l * (i + 0.5) / n
		_bar(st, Vector3(x, 0.018, -0.49), Vector3(x, 0.018, 0.49), l / n - 0.012, 0.05, WOOD * (1.0 if i % 2 == 0 else 0.88))
	return wood_part(Node3D.new(), st, "Deck")


# ---------------------------------------------------------------- Wandfackel
## rot: 16 | Himmelsrichtung zur Wand in 45° (3 Bit) << 5 | Abstand zur Wand in 5 cm << 8 | Höhe in 10 cm << 13
func _snap_torch(hit: Dictionary) -> Dictionary:
	var n: Node = hit.node
	if n == null or not n.is_in_group("structures") or absf(hit.normal.y) > 0.35 or n.id in ["railing", "rope_bridge", "fence", "torch", "spikes"]:
		return {}
	var wall: Vector3 = -(hit.normal * Vector3(1, 0, 1)).normalized()
	var i := posmod(roundi(atan2(-wall.z, wall.x) / (PI / 4)), 8)
	var dir := Basis(Vector3.UP, i * PI / 4).x
	var p: Vector3 = hit.point - dir * 0.12
	var top := -(1 << 20)
	for c in n.cells:
		top = maxi(top, c.y)
	var cell := Vector3i(floori(p.x), mini(floori(p.y - 0.35), top), floori(p.z))
	var mid := Vector3(cell) + Vector3(0.5, 0, 0.5)
	var dist := clampi(roundi(((hit.point - mid) * Vector3(1, 0, 1)).dot(dir) / 0.05), 0, 31)
	var high := clampi(roundi((p.y - 0.35 - cell.y) / 0.1), 0, 15)
	return {"cell": cell, "rot": 16 | i << 5 | dist << 8 | high << 13}


func _torch_at(cell: Vector3i, rot: int) -> Dictionary:
	var yaw := (rot >> 5 & 7) * PI / 4
	var dir := Basis(Vector3.UP, yaw).x
	return {"pos": Vector3(cell) + Vector3(0.5, (rot >> 13 & 15) * 0.1, 0.5) + dir * (rot >> 8 & 31) * 0.05, "yaw": yaw, "dir": dir}


func torch_wall(cell: Vector3i, rot: int) -> Node:
	var t := _torch_at(cell, rot)
	for y in [0.0, -0.6, 0.5]:
		var n: Node = w._struct_at(Vector3i((t.pos + t.dir * 0.2 + Vector3(0, y, 0)).floor()))
		if n != null and n.id != "torch":
			return n
	return null


## Schräge Wandfackel: Eisenplatte und Haltering an der Wand (+x), der Stab lehnt nach außen, die Flamme brennt senkrecht.
func torch_visual() -> Node3D:
	var root := Node3D.new()
	var iron := Color(0.2, 0.19, 0.19)
	var col: Color = Game.BLUEPRINTS.torch.color
	root.add_child(w._part_box(Vector3(0.035, 0.34, 0.13), iron, Vector3(-0.015, 0.17, 0)))
	for y in [0.06, 0.28]:   # Nägel
		root.add_child(w._part_box(Vector3(0.03, 0.035, 0.035), iron.lightened(0.15), Vector3(-0.045, y, 0)))
	var tilt := 0.6   # Neigung weg von der Wand
	var up := Vector3(-sin(tilt), cos(tilt), 0)
	var foot := Vector3(-0.06, 0.02, 0)
	for e in [[0.13, 0.035], [0.4, 0.04]]:   # zwei Arme halten je einen Ring
		var at: Vector3 = foot + up * float(e[0])
		root.add_child(w._part_box(Vector3(absf(at.x), 0.03, 0.04), iron, Vector3(at.x / 2.0, at.y, 0)))
		var ring: MeshInstance3D = w._part_cyl(0.055, 0.055, e[1], iron.lightened(0.05), at)
		ring.rotation.z = tilt
		root.add_child(ring)
	for e in [[0.028, 0.042, 0.72, 0.36, col.darkened(0.6)], [0.062, 0.062, 0.05, 0.64, Color(0.25, 0.24, 0.23)], [0.085, 0.058, 0.2, 0.75, Color(0.17, 0.11, 0.07)], [0.088, 0.088, 0.03, 0.71, Color(0.34, 0.24, 0.14)]]:
		var c: MeshInstance3D = w._part_cyl(e[0], e[1], e[2], e[4], foot + up * float(e[3]))
		c.rotation.z = tilt
		root.add_child(c)
	var fl := Node3D.new()
	fl.set_script(w.TorchFlame)
	fl.name = "Flame"
	fl.with_light = false
	fl.position = foot + up * 0.86
	root.add_child(fl)
	return root


# ---------------------------------------------------------------- Geländer
func _rail(st: SurfaceTool, l: float, b: Basis) -> void:
	var z := 0.44
	for x in [-l / 2.0 + 0.045, l / 2.0 - 0.045]:
		_bar(st, b * Vector3(x, -0.02, z), b * Vector3(x, 1.02, z), 0.085, 0.085, WOOD * 0.85)
	_bar(st, b * Vector3(-l / 2.0, 1.02, z), b * Vector3(l / 2.0, 1.02, z), 0.12, 0.07, WOOD)
	for y in [0.35, 0.68]:
		_bar(st, b * Vector3(-l / 2.0, y, z - 0.03), b * Vector3(l / 2.0, y, z - 0.03), 0.045, 0.09, WOOD * 0.92)


# ---------------------------------------------------------------- Hurde
## Holzerker auf dem Balkengang: Bretterwand mit Schießscharte nach außen (+z), vorn im Boden ein Spalt,
## durch den man Steine fallen lässt, darüber ein Pultdach. Nebeneinander bilden sie einen Gang.
const SLIT := Vector2(0.74, 1.92)   # Schießscharte: Unter- und Oberkante


func hoarding_visual(l := 1.0) -> Node3D:
	var st := _begin()
	var h := l / 2.0
	for z in [-0.36, -0.13, 0.08]:   # Boden, außen bleibt der Wurfspalt offen
		_bar(st, Vector3(-h, 0.0, z), Vector3(h, 0.0, z), 0.2, 0.05, WOOD * 0.95)
	for x in [-h + 0.05, h - 0.05]:
		_bar(st, Vector3(x, -0.4, 0.42), Vector3(x, 2.18, 0.42), 0.1, 0.1, WOOD * 0.8)
		_bar(st, Vector3(x, 0, -0.44), Vector3(x, 2.6, -0.44), 0.1, 0.1, WOOD * 0.8)
		_bar(st, Vector3(x, 2.62, -0.5), Vector3(x, 2.16, 0.55), 0.08, 0.1, WOOD * 0.75)
	_bar(st, Vector3(-h, 2.52, -0.44), Vector3(h, 2.52, -0.44), 0.08, 0.12, WOOD * 0.75)
	var n := 6
	for i in n:   # senkrechte Bretter, in der Mitte die Scharte
		var x := -h + l * (i + 0.5) / n
		var g := WOOD * (0.98 if i % 2 == 0 else 0.86)
		var bw := l / n - 0.012
		if i == 2 or i == 3:
			_plank(st, x, bw, -0.36, SLIT.x, g)
			_plank(st, x, bw, SLIT.y, 2.16, g)
		else:
			_plank(st, x, bw, -0.36 + 0.03 * (i % 2), 2.16, g)
	for y in [0.12, SLIT.x - 0.04, SLIT.y + 0.04]:
		_bar(st, Vector3(-h, y, 0.43), Vector3(h, y, 0.43), 0.05, 0.1, WOOD * 0.8)
	for i in 5:   # Schindeldach in überlappenden Reihen
		var a := Vector3(0, 2.74, -0.62).lerp(Vector3(0, 2.1, 0.82), i / 5.0)
		var b := Vector3(0, 2.74, -0.62).lerp(Vector3(0, 2.1, 0.82), (i + 1.25) / 5.0)
		_slab(st, a + Vector3(0, 0.02, 0), b + Vector3(0, 0.05, 0), h + 0.01, 0.03, WOOD * (0.84 if i % 2 == 0 else 0.74))
	return wood_part(Node3D.new(), st, "Hoarding")


func _plank(st: SurfaceTool, x: float, bw: float, y0: float, y1: float, g: Color) -> void:
	_bar(st, Vector3(x, y0, 0.485), Vector3(x, y1, 0.485), 0.035, bw, g)


## Schräges Brett quer über die ganze Breite (a hinten, b vorn).
func _slab(st: SurfaceTool, a: Vector3, b: Vector3, h: float, t: float, g: Color) -> void:
	var x := Vector3(h, 0, 0)
	var n := (b - a).cross(Vector3.RIGHT).normalized()
	if n.y < 0:
		n = -n
	var u := n * t
	var m := maxi(1, roundi(h * 2.0 / 0.17))
	var l := a.distance_to(b)
	for i in m:   # einzelne Schindeln nebeneinander
		var p := x * (i * 2.0 / m - 1.0)
		var q := x * ((i + 1) * 2.0 / m - 1.0) - Vector3(0.006, 0, 0)
		var c := g * (0.88 + 0.24 * fposmod(sin(i * 12.9 + a.y * 78.2) * 437.5, 1.0))
		_wood_quad(st, a + p, b + p, b + q, a + q, n, c, l, h * 2.0 / m, i)
		_wood_quad(st, b + p - u, a + p - u, a + q - u, b + q - u, -n, c * 0.7, l, h * 2.0 / m, i + 20)
		_wood_quad(st, b + p, b + p - u, b + q - u, b + q, (b - a).normalized(), c * 0.8, t, h * 2.0 / m, i + 40)


# ---------------------------------------------------------------- Treppe
## Boden in dieser Säule, von yref abwärts: [Zelle, Höhe der Oberfläche]
func _floor(x: int, z: int, yref: int) -> Array:
	var h: int = w.h_at(x, z)
	var c := Vector3i(x, maxi(yref, h), z)
	while c.y > h and not w.carried(c):
		c.y -= 1
	return [c, w.ground_y(x + 0.5, z + 0.5) if c.y == h else c.y + w.top_lift(c + Vector3i.DOWN)]


## Treppe lehnt an Mauer, Block, Balken oder Turm und reicht von dessen Oberkante bis auf den Boden, Länge je nach Höhe.
## rot: Richtung (2 Bit) | Felder << 2 (4 Bit) | oben << 6 | unten << 14 (je 8 Bit, 1/20 m, relativ zur Zelle + 4)
func _snap_stairs(cell: Vector3i, hit: Dictionary, look: Vector3) -> Dictionary:
	var best := {}
	var bk := -INF
	for i in 4:
		var d: Vector3i = w.PAL_DIRS[i]
		var k: float = Vector3(d).dot(look) - Vector3(d).dot(hit.normal) * 2.0   # zur getroffenen Wand, sonst in Blickrichtung
		if k <= maxf(bk, 0.0):
			continue
		var e := _stairs(cell, i)
		if not e.is_empty():
			best = e
			bk = k
	return best


func _stairs(front: Vector3i, i: int) -> Dictionary:
	var d: Vector3i = w.PAL_DIRS[i]
	var base := _floor(front.x, front.z, front.y)
	var cell: Vector3i = base[0]
	var top := INF
	for y in range(cell.y - 1, cell.y + STAIR_MAX):
		var c := Vector3i(front.x + d.x, y, front.z + d.z)
		var n: Node = w._struct_at(c)
		if n == null or not n.id in w.CARRY or n.id in ["palisade", "gate"] or w.bare_beam(c):
			continue
		var over: Node = w._struct_at(c + Vector3i.UP)
		if over != null and over.id in w.CARRY:
			continue
		top = c.y + 1 + w.top_lift(c)
		if top > base[1] + 0.3:
			break
		top = INF
	if top == INF:
		return {}
	for n in range(1, STAIR_MAX + 1):
		var fx: int = front.x - d.x * (n - 1)
		var fz: int = front.z - d.z * (n - 1)
		var fl := _floor(fx, fz, floori(top - (n - 1) + 0.2))
		var bot: float = fl[1]
		if top - bot > n * 0.95:   # flacher als 45°, sonst rutscht man ab
			continue
		if bot > top - 0.2:
			return {}
		return {"cell": cell, "rot": i | n << 2 | clampi(roundi((top - cell.y + 4.0) * 20.0), 0, 255) << 6 | clampi(roundi((bot - cell.y + 4.0) * 20.0), 0, 255) << 14}
	return {}


func _stairs_info(cell: Vector3i, rot: int) -> Dictionary:
	var d: Vector3i = w.PAL_DIRS[rot & 3]
	var n := maxi(1, rot >> 2 & 15)
	var t := (rot >> 6 & 255) / 20.0 - 4.0
	var b := (rot >> 14 & 255) / 20.0 - 4.0
	var cells: Array[Vector3i] = [cell]
	var feet := []
	for i in n:
		var x := cell.x - d.x * i
		var z := cell.z - d.z * i
		var y1 := floori(cell.y + lerpf(t, b, i / float(n)) - 0.05)
		var fl := _floor(x, z, y1)
		feet.append(fl[1] - cell.y)
		for y in range(fl[0].y, y1 + 1):
			var c := Vector3i(x, y, z)
			if c != cell:
				cells.append(c)
	var shapes := [_hull(_prism(n, b, t, -0.3, 0.0, -0.48, 0.48))]
	var ramp := []   # fällt das Gelände vor der Treppe ab, stünde die Unterkante sonst als Stufe im Weg
	for z in [-0.43, 0.43]:
		ramp.append_array([Vector3(-n, b, z), Vector3(-n, b - 0.8, z), Vector3(-n - 0.9, b - 0.8, z)])
	shapes.append(_hull(ramp))
	for s in [-1.0, 1.0]:
		shapes.append(_hull(_prism(n, b, t, 0.0, 0.95, s * 0.44, s * 0.5)))
	return {"pos": Vector3(cell) + Vector3(0.5, 0, 0.5) + Vector3(d) * 0.5, "yaw": w._dir_yaw(d), "shapes": shapes, "cells": cells, "n": n, "top": t, "bot": b, "feet": feet}


## Laufrichtung (zur Mauer hin) und Standhöhe in einer Säule, für die Wegsuche der Arbeiter.
func stairs_dir(s: Node) -> Vector2i:
	var d: Vector3i = w.PAL_DIRS[int(s.get_meta("hb")) & 3]
	return Vector2i(d.x, d.z)


func stairs_y(s: Node, c: Vector2i) -> int:
	var rot: int = s.get_meta("hb")
	var base: Vector3i = s.cells[0]
	var n := maxi(1, rot >> 2 & 15)
	var i := absi(c.x - base.x) + absi(c.y - base.z)
	return roundi(base.y + lerpf((rot >> 6 & 255) / 20.0 - 4.0, (rot >> 14 & 255) / 20.0 - 4.0, (i + 0.5) / n))


func _prism(n: int, b: float, t: float, lo: float, hi: float, z0: float, z1: float) -> Array:
	var out := []
	for z in [z0, z1]:
		out.append_array([Vector3(-n, b + lo, z), Vector3(-n, b + hi, z), Vector3(0, t + lo, z), Vector3(0, t + hi, z)])
	return out


func _stairs_visual(e: Dictionary) -> Node3D:
	var st := _begin()
	var n: int = e.n
	var t: float = e.top
	var b: float = e.bot
	var steps := maxi(2, roundi((t - b) / 0.21))
	for i in steps:   # Trittbretter, das oberste bündig mit der Mauerkrone
		var y := lerpf(b, t, (i + 1) / float(steps)) - 0.03
		var x := lerpf(-n, 0.0, (i + 0.5) / steps)
		var dp := n / float(steps)
		_bar(st, Vector3(x, y, -0.44), Vector3(x, y, 0.44), dp * 1.08, 0.055, WOOD * (1.0 if i % 2 == 0 else 0.9))
	for s in [-0.45, 0.45]:
		var dn := Vector3(0, -0.13, 0)
		_bar(st, Vector3(-n, b, s) + dn * 0.6, Vector3(0, t, s) + dn, 0.07, 0.24, WOOD * 0.78)   # Wange
		_bar(st, Vector3(-n, b + 1.0, s), Vector3(0, t + 1.0, s), 0.08, 0.07, WOOD)   # Handlauf
		_bar(st, Vector3(-n, b + 0.55, s), Vector3(0, t + 0.55, s), 0.04, 0.07, WOOD * 0.9)
		for i in n + 1:
			var x := -float(i) + (0.05 if i == n else -0.05 if i == 0 else 0.0)
			var y := lerpf(t, b, i / float(n))
			var foot: float = e.feet[mini(i, n - 1)]
			_bar(st, Vector3(x, minf(foot - 0.15, y - 0.3), s), Vector3(x, y + 1.02, s), 0.085, 0.085, WOOD * 0.82)
		for i in range(0, n - 1):   # Streben zwischen den Stützen
			var lo: float = e.feet[i + 1]
			var hi := lerpf(t, b, i / float(n)) - 0.25
			if hi - lo > 0.9:
				_bar(st, Vector3(-i - 1.0, lo + 0.05, s), Vector3(-float(i), hi, s), 0.05, 0.07, WOOD * 0.7)
	return wood_part(Node3D.new(), st, "Stairs")


# ---------------------------------------------------------------- Hängebrücke
## Vorschau vor dem ersten Klick: nur die beiden Pfosten am Anfang (die Länge ergibt erst das andere Ende).
func rope_start() -> Node3D:
	var st := _begin()
	for s in [-0.48, 0.48]:
		_bar(st, Vector3(0, -0.2, s), Vector3(0, 1.1, s), 0.11, 0.11, WOOD * 0.85)
	_bar(st, Vector3(0, 0.02, -0.48), Vector3(0, 0.02, 0.48), 0.2, 0.06, WOOD)
	return wood_part(Node3D.new(), st, "Posts")


func rope_cost(fields: int) -> Dictionary:
	return {"plank": fields * 2, "stick": fields * 2, "hide": fields / 3} if fields >= 3 else {"plank": fields * 2, "stick": fields * 2}


## Brücke von a nach b prüfen, gleiche Form wie world.beam_plan. Die Enden dürfen verschieden hoch liegen.
func rope_plan(a: Vector3i, b: Vector3i, player_pos: Vector3) -> Dictionary:
	var ea := tower_edge(a, Vector3(b) + Vector3(0.5, 0, 0.5))   # am Rundturm: oben an der Kante einrasten, die zum anderen Ende zeigt
	var eb := tower_edge(b, Vector3(a) + Vector3(0.5, 0, 0.5))
	a = ea[0]
	b = eb[0]
	var out := {"why": "", "cell": a, "rot": 0, "n": 0}
	var d := b - a
	var n := maxi(absi(d.x), absi(d.z))
	if not w.beam_anchor(a) or not w.beam_anchor(b):
		out.why = "A rope bridge needs a wall, a beam or the ground on both ends"
		return out
	if w.bare_beam(a) or w.bare_beam(b):
		out.why = NEED_DECK
		return out
	if n - 1 < ROPE_MIN:
		out.why = "Too short for a rope bridge (min. %d fields)" % ROPE_MIN
		return out
	if n - 1 > ROPE_SHORT and not w.rivals.building and not Game.has_research("rope_bridges"):
		out.why = "Longer than %d fields: research Rope Bridges first" % ROPE_SHORT
		return out
	if n - 1 > ROPE_MAX:
		out.why = "Too long for a rope bridge (max. %d fields)" % ROPE_MAX
		return out
	if absi(d.y) > 7 or absf(d.y + w.top_lift(b) - w.top_lift(a)) > Vector2(d.x, d.z).length() * 0.35:
		out.why = "Too steep – the ends must be closer in height"
		return out
	for c in [a, b]:
		if w._struct_at(c + Vector3i.UP) != null:
			out.why = "The end must be free on top"
			return out
	var pc := Vector3i(floori(player_pos.x), floori(player_pos.y + 0.1), floori(player_pos.z))
	var la: float = w.top_lift(a) if a.y >= w.h_at(a.x, a.z) else w.ground_y(a.x + 0.5, a.z + 0.5) - a.y - 1
	var lb: float = w.top_lift(b) if b.y >= w.h_at(b.x, b.z) else w.ground_y(b.x + 0.5, b.z + 0.5) - b.y - 1
	var rot := (d.y + 8) | clampi(roundi((la + 2.0) * 40.0), 0, 255) << 4 | clampi(roundi((lb + 2.0) * 40.0), 0, 255) << 12
	var path := _rope_path(a, b, la, lb)
	for i in path.size():
		var c: Vector3i = path[i][0]
		if c.y < w.h_at(c.x, c.z) or path[i][1] < w.ground_y(c.x + 0.5, c.z + 0.5) + 0.15:
			out.why = "The bridge would touch the ground"
			return out
		if w._struct_at(c) != null or w._struct_at(c + Vector3i.UP) != null or c == pc or c == pc + Vector3i.UP:
			out.why = "Something is in the way"
			return out
		if w._no_build(c):
			out.why = "You can't build there"
			return out
	var f: Vector3i = path[0][0]
	out.cell = f
	out.n = path.size()
	out.rot = rot | (a.x - f.x + 32) << 20 | (a.z - f.z + 32) << 26 | (b.x - f.x + 32) << 32 | (b.z - f.z + 32) << 38 | (a.y - f.y + 16) << 44 | int(ea[1]) << 49 | int(eb[1]) << 52
	if ea[1] or eb[1]:
		var ri := rope_info(f, out.rot)
		for e in [[ea[1], a, ri.rim_a], [eb[1], b, ri.rim_b]]:
			if e[0] and absf(_tower_angle(w._struct_at(e[1]), e[2])) < 0.5:
				out.why = "The tower's ladder is on this side"
	return out


## Trifft c einen Rundturm: [Feld oben an der Kante zu "to" hin, Richtung 1..4], sonst [c, 0].
func tower_edge(c: Vector3i, to: Vector3) -> Array:
	var t: Node = w._struct_at(c)
	if t == null or t.id != "round_tower":
		return [c, 0]
	var m: Vector3i = t.cells[0] + Vector3i(1, TOWER_H - 1, 1)
	var d := to - (Vector3(m) + Vector3(0.5, 0, 0.5))
	var best := 0
	for i in 4:
		if Vector3(w.PAL_DIRS[i]).dot(d) > Vector3(w.PAL_DIRS[best]).dot(d) + 0.001:
			best = i
	return [m + w.PAL_DIRS[best], best + 1]


## Vom Feld an der Turmkante in Richtung u: so weit ist es bis zum Rand der runden Mauer.
func _rim(code: int, u: Vector2) -> float:
	var d: Vector3i = w.PAL_DIRS[code - 1]
	var c := Vector2(d.x, d.z).dot(u)
	return -c + sqrt(c * c - 1.0 + TOWER_R * TOWER_R)


## Winkel eines Punkts um den Turm, 0 = Leiter.
func _tower_angle(t: Node3D, at: Vector3) -> float:
	var q := (at - t.position).rotated(Vector3.UP, -t.rotation.y)
	return atan2(q.x, q.z)


## Wo Hängebrücken ankommen, ist die Brüstung offen: Zinnen und ihre Hitboxen weg. without: wird gerade abgerissen.
func tower_update(t: Node3D, without: Node = null) -> void:
	var open := 0
	for b in w.get_tree().get_nodes_in_group("span"):
		if b.id != "rope_bridge" or b == without or b.is_queued_for_deletion() or b.hp <= 0:
			continue
		var rot: int = b.get_meta("hb")
		if rot >> 49 == 0:
			continue
		var ri := rope_info(b.cells[0], rot)
		for e in [[rot >> 49 & 7, ri.a, ri.rim_a], [rot >> 52 & 7, ri.b, ri.rim_b]]:
			if e[0] and w._struct_at(e[1]) == t:
				for s in range(1, TOWER_SEG):
					if absf(angle_difference(s * TAU / TOWER_SEG, _tower_angle(t, e[2]))) < 0.5:
						open |= 1 << s
	if int(t.get_meta("open", 0)) == open:
		return
	t.set_meta("open", open)
	var mi: MeshInstance3D = t.find_child("Stone", true, false)
	if mi:
		mi.mesh = _tower_mesh_for(open)
	for cs in t.get_children():
		if cs is CollisionShape3D and cs.shape is BoxShape3D:
			var s := posmod(roundi(atan2(cs.position.x, cs.position.z) / TAU * TOWER_SEG), TOWER_SEG)
			cs.set_deferred("disabled", open >> s & 1 == 1)
			# Hitboxen neben der Lücke ein Stück zur Seite: gerade ankommende Brücken öffnen nur ein Zwölftel, da bliebe man hängen
			var off := 0.13 * ((open >> posmod(s - 1, TOWER_SEG) & 1) - (open >> posmod(s + 1, TOWER_SEG) & 1))
			var bs := Basis(Vector3.UP, s * TAU / TOWER_SEG + off)
			cs.set_deferred("transform", Transform3D(bs, bs * Vector3(0, 0, TOWER_R - 0.16) + Vector3(0, cs.position.y, 0)))


## Nach Bau oder Abriss einer Hängebrücke: die Türme an ihren Enden.
func rope_towers(b: Node, gone := false) -> void:
	var ri := rope_info(b.cells[0], b.get_meta("hb"))
	for c in [ri.a, ri.b]:
		var t: Node = w._struct_at(c)
		if t and t.id == "round_tower":
			tower_update(t, b if gone else null)


## Zellen der Brücke mit der Höhe der Lauffläche: [[Zelle, y], ...]
func _rope_path(a: Vector3i, b: Vector3i, la: float, lb: float) -> Array:
	var d := b - a
	var n := maxi(absi(d.x), absi(d.z))
	var l := Vector2(d.x, d.z).length()
	var out := []
	for i in range(1, n):
		var t := i / float(n)
		var y := _rope_y(t, n, l, a.y + 1 + la, b.y + 1 + lb)
		out.append([Vector3i(a.x + roundi(d.x * t), floori(y - 0.1), a.z + roundi(d.z * t)), y])
	return out


## Höhe der Lauffläche bei t (0..1 von Mitte a bis Mitte b): an den Auflagern gerade, dazwischen durchhängend.
func _rope_y(t: float, n: int, l: float, ya: float, yb: float) -> float:
	var t0 := 0.5 / n
	var u := clampf((t - t0) / (1.0 - 2.0 * t0), 0.0, 1.0)
	return lerpf(ya, yb, u) - l * ROPE_SAG * 4.0 * u * (1.0 - u)


func rope_info(cell: Vector3i, rot: int) -> Dictionary:
	var ay := cell.y + (rot >> 44 & 31) - 16
	var a := Vector3i(cell.x + (rot >> 20 & 63) - 32, ay, cell.z + (rot >> 26 & 63) - 32)
	var b := Vector3i(cell.x + (rot >> 32 & 63) - 32, ay + (rot & 15) - 8, cell.z + (rot >> 38 & 63) - 32)
	var la := (rot >> 4 & 255) / 40.0 - 2.0
	var lb := (rot >> 12 & 255) / 40.0 - 2.0
	var d := b - a
	var n := maxi(absi(d.x), absi(d.z))
	var l := Vector2(d.x, d.z).length()
	var ya := a.y + 1 + la
	var yb := b.y + 1 + lb
	var pos := Vector3(a.x + 0.5, ya, a.z + 0.5)
	var pts := []   # Lauffläche entlang x ab der Mitte von a
	var u2 := Vector2(d.x, d.z) / maxf(l, 0.01)
	var rim := [0.42 * l / n, 0.42 * l / n]
	var tower := [rot >> 49 & 7, rot >> 52 & 7]
	for k in 2:   # am Rundturm: die Pfosten stehen auf der Mauer, die Bretter beginnen bündig an ihrer Oberkante
		if tower[k]:
			rim[k] = _rim(tower[k], u2 if k == 0 else -u2)
	var x0: float = rim[0] - (0.2 if tower[0] else 0.0)
	var x1: float = l - rim[1] + (0.2 if tower[1] else 0.0)
	var seg := maxi(4, n * 2)
	for i in seg + 1:
		var x := lerpf(x0, x1, i / float(seg))
		pts.append(Vector3(x, _rope_y(x / l, n, l, ya, yb) - ya, 0))
	var shapes := []
	for i in range(0, seg, 2):
		var p: Vector3 = pts[i]
		var q: Vector3 = pts[mini(i + 2, seg)]
		var yaw_b := Basis(Vector3(0, 0, 1), atan2(q.y - p.y, q.x - p.x))
		var ln := p.distance_to(q) + 0.04
		shapes.append(_box(Vector3(ln, 0.16, 0.95), (p + q) / 2.0 + Vector3(0, -0.08, 0), yaw_b))
		for s in [-0.5, 0.5]:
			shapes.append(_box(Vector3(ln, 1.0, 0.06), (p + q) / 2.0 + Vector3(0, 0.5, s), yaw_b))
	var cells: Array[Vector3i] = [cell]
	for e in _rope_path(a, b, la, lb):
		if e[0] != cell:
			cells.append(e[0])
	return {"a": a, "b": b, "pos": pos, "yaw": atan2(-float(d.z), float(d.x)), "shapes": shapes, "cells": cells, "pts": pts, "len": l,
		"rim_a": pos + Vector3(u2.x, 0, u2.y) * float(rim[0]), "rim_b": Vector3(b.x + 0.5, yb, b.z + 0.5) - Vector3(u2.x, 0, u2.y) * float(rim[1])}


func _rope_visual(pts: Array) -> Node3D:
	var st := _begin()
	var rs := _begin()
	var rope := Color(0.78, 0.66, 0.44)
	var n := pts.size() - 1
	for i in n:
		var p: Vector3 = pts[i]
		var q: Vector3 = pts[i + 1]
		var m := maxi(1, roundi(p.distance_to(q) / 0.2))
		for k in m:   # Bretter quer, jedes ein wenig anders
			var c := p.lerp(q, (k + 0.5) / m) + Vector3(0, -0.035, 0)
			var r := sin((i * m + k) * 12.9898) * 0.5
			_bar(st, c + Vector3(r * 0.02, 0, -0.46 + r * 0.03), c + Vector3(-r * 0.02, 0, 0.46 + r * 0.03), p.distance_to(q) / m * 0.82, 0.05, WOOD * (0.9 + r * 0.16))
		for s in [-0.4, 0.4]:
			_bar_tex(rs, p + Vector3(0, -0.085, s), q + Vector3(0, -0.085, s), 0.05, 0.05, rope * 0.8)
		for s in [-0.5, 0.5]:
			_bar_tex(rs, p + Vector3(0, 0.98 - _dip(i, n), s), q + Vector3(0, 0.98 - _dip(i + 1, n), s), 0.045, 0.045, rope)
			_bar_tex(rs, p + Vector3(0, -0.06, s * 0.88), p + Vector3(0, 0.98 - _dip(i, n), s), 0.022, 0.022, rope * 0.9)
	for p: Vector3 in [pts[0], pts[n]]:   # Pfosten an beiden Enden
		for s in [-0.5, 0.5]:
			_bar(st, p + Vector3(0, -0.2, s), p + Vector3(0, 1.2, s), 0.13, 0.13, WOOD * 0.8)
	return w._block_part(wood_part(Node3D.new(), st, "RopeBridge"), rs, "Ropes")


## Handseile hängen zur Mitte hin etwas tiefer über den Brettern.
func _dip(i: int, n: int) -> float:
	var u := i / float(n)
	return 0.5 * u * (1.0 - u)


# ---------------------------------------------------------------- Rundturm
static var _tower_meshes := {}   # offene Stücke der Brüstung (Bits) -> Mesh


## Turm aus dem Stein der Steinmauer: deren Stücke sind rund um den Zylinder gebogen, drei Lagen mit Gesims,
## oben ein Zinnenkranz mit Lücke über der Leiter (+z).
func _tower_stone() -> MeshInstance3D:
	var wall: Node3D = w.wall_model()
	var src: MeshInstance3D = wall.find_children("*", "MeshInstance3D", true, false)[0]
	var mi := MeshInstance3D.new()
	mi.name = "Stone"
	mi.mesh = _tower_mesh_for(0)
	mi.material_override = src.material_override.duplicate()
	mi.set_meta("base", Color.WHITE)
	wall.free()
	return mi


## Alle zwölf Stücke sind gleich, nur gedreht: gebogen wird nur eins mit und eins ohne Zinne, der Turm daraus zusammengesetzt.
func _tower_mesh_for(open: int) -> ArrayMesh:
	open |= 1   # Stück 0: über der Leiter immer offen
	if not _tower_meshes.has(open):
		var st := SurfaceTool.new()
		for s in TOWER_SEG:
			st.append_from(_tower_seg(open >> s & 1 == 1), 0, Transform3D(Basis(Vector3.UP, s * TAU / TOWER_SEG), Vector3.ZERO))
		var am: ArrayMesh = st.commit()
		am.surface_set_material(0, _tower_seg(true).surface_get_material(0))
		_tower_meshes[open] = am
	return _tower_meshes[open]


static var _tower_segs := {}   # offen? -> Mesh eines Zwölftels


func _tower_seg(open: bool) -> ArrayMesh:
	if not _tower_segs.has(open):
		var wall: Node3D = w.wall_model()
		var src: MeshInstance3D = wall.find_children("*", "MeshInstance3D", true, false)[0]
		var tr := Transform3D.IDENTITY
		var up: Node = src
		while up != wall:
			tr = up.transform * tr
			up = up.get_parent()
		var a: Array = src.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var st := _begin()
		for r in 3:
			_bend(st, v, nm, uv, idx, tr, 0, Vector2(0.0, 1.0), r * 2.0, 1.0, 2.0 if r == 2 and open else 9.0)
		if not open:   # Zinnen: je Stück eine, dazwischen Scharten
			_bend(st, v, nm, uv, idx, tr, 0, Vector2(0.24, 0.76), 6.2, 0.4, 9.0)
		st.generate_tangents()
		st.index()
		var am: ArrayMesh = st.commit()
		am.surface_set_material(0, src.mesh.surface_get_material(0))
		_tower_segs[open] = am
		wall.free()
	return _tower_segs[open]


func _bend(st: SurfaceTool, v: PackedVector3Array, nm: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array, tr: Transform3D, s: int, part: Vector2, y0: float, ky: float, ymax: float) -> void:
	for k in range(0, idx.size() - 2, 3):
		var face := tr.basis * (nm[idx[k]] + nm[idx[k + 1]] + nm[idx[k + 2]])
		if y0 < 6.0 and face.normalized().z < -0.5 and y0 < 3.9:
			continue   # Innenseite der unteren Lagen sieht niemand
		for j in 3:
			var i := idx[k + j]
			var q := tr * v[i]
			var ang := (s - 0.5 + lerpf(part.x, part.y, clampf(q.x + 0.5, 0.0, 1.0))) * TAU / TOWER_SEG
			var rad := TOWER_R - 0.3 * (0.5 - q.z)
			var n := (tr.basis * nm[i]).normalized()
			st.set_normal(Basis(Vector3.UP, ang) * n)
			st.set_uv(uv[i])
			st.add_vertex(Vector3(sin(ang) * rad, y0 + minf(q.y * ky, ymax), cos(ang) * rad))


func tower_visual(ghost := false) -> Node3D:
	var root := Node3D.new()
	root.add_child(_tower_stone())
	var st := _begin()
	for i in 9:   # Plattform aus Dielen
		var z := -1.2 + i * 0.3
		var h := sqrt(maxf(0.04, 1.42 * 1.42 - z * z))
		_bar(st, Vector3(-h, TOWER_H - 0.05, z), Vector3(h, TOWER_H - 0.05, z), 0.285, 0.1, WOOD * (0.95 if i % 2 == 0 else 0.85))
	wood_part(root, st, "Wood")
	st = _begin()
	for i in 6:   # Schießscharten, nicht hinter der Leiter
		var ang := TAU * (i + 1) / 7.0
		var b := Basis(Vector3.UP, ang)
		var y := 1.3 + 1.9 * (i % 2)
		var p := b * Vector3(0, 0, TOWER_R - 0.02) + Vector3(0, y, 0)
		var x := b.x * 0.07
		w._quad(st, p - x + Vector3(0, 0.7, 0) + b.z * 0.05, p + x + Vector3(0, 0.7, 0) + b.z * 0.05, p + x + b.z * 0.05, p - x + b.z * 0.05, b.z, Color(0.03, 0.03, 0.035), w.Tex.PLAIN)
		for e in [-0.13, 0.13]:
			_bar_tex(st, p + b.x * e + Vector3(0, -0.05, 0), p + b.x * e + Vector3(0, 0.75, 0), 0.1, 0.1, Color(0.6, 0.6, 0.62))
		_bar_tex(st, p - b.x * 0.2 + Vector3(0, 0.78, 0), p + b.x * 0.2 + Vector3(0, 0.78, 0), 0.12, 0.1, Color(0.62, 0.62, 0.64))
	w._block_part(root, st, "Slits")
	var lad := Node3D.new()
	w._ladder_parts(lad, TOWER_H, Color.WHITE)
	lad.position.z = TOWER_R + 0.5
	root.add_child(lad)
	if ghost:
		w.ghost_mats(root)
	return root


## Ecke des Turms, an der bei schräger Stellung die Leiter oben ankommt (sonst weit weg).
func tower_gap(t: Node) -> Vector2i:
	if not int(t.get_meta("hb", 0)) & 4:
		return Vector2i(-99999, 0)
	var f: Vector3 = t.basis.z
	return Vector2i(t.cells[0].x + 1 + int(signf(f.x)), t.cells[0].z + 1 + int(signf(f.z)))


func _tower_shapes() -> Array:
	var body := CylinderShape3D.new()
	body.radius = TOWER_R
	body.height = TOWER_H + 1.0
	var out := [[body, Transform3D(Basis(), Vector3(0, TOWER_H / 2.0 - 0.5, 0))]]   # reicht 1 m in den Boden
	for s in range(1, TOWER_SEG):
		var b := Basis(Vector3.UP, s * TAU / TOWER_SEG)
		out.append(_box(Vector3(0.85, 0.5, 0.3), b * Vector3(0, 0, TOWER_R - 0.16) + Vector3(0, TOWER_H + 0.05, 0), b))
		out.append(_box(Vector3(0.42, 1.0, 0.3), b * Vector3(0, 0, TOWER_R - 0.16) + Vector3(0, TOWER_H + 0.6, 0), b))
	return out


# ---------------------------------------------------------------- Wurfsteinhaufen
static var _rock: Mesh


func rock_mesh() -> Mesh:
	if _rock == null:
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 9
		sm.rings = 5
		var a := sm.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():   # kantig verbeulen (gleiche Punkte gleich weit)
			var p := v[i].snapped(Vector3.ONE * 0.01)
			v[i] *= 0.86 + 0.16 * sin(p.x * 17.0 + p.y * 9.0) * cos(p.z * 13.0 - p.y * 7.0)
		a[Mesh.ARRAY_VERTEX] = v
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var st := SurfaceTool.new()
		st.create_from(m, 0)
		st.deindex()
		st.set_smooth_group(-1)
		st.generate_normals()
		_rock = st.commit()
	return _rock


## Haufen mit n Steinen: unten breit, oben spitz, in einem niedrigen Brettrahmen.
func stones_visual(n := STONES_MAX) -> Node3D:
	var root := Node3D.new()
	var st := _begin()
	for s in [-0.42, 0.42]:
		_bar(st, Vector3(-0.46, 0.1, s), Vector3(0.46, 0.1, s), 0.05, 0.2, WOOD * 0.85)
		_bar(st, Vector3(s, 0.1, -0.42), Vector3(s, 0.1, 0.42), 0.05, 0.2, WOOD * 0.8)
	wood_part(root, st, "Frame")   # Dielentextur: mit der Blocktextur war der Rahmen bunt gestreift
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots := []
	for layer in [[4, 0.22, 0.1], [2, 0.22, 0.28]]:
		for x in layer[0]:
			for z in (3 if layer[0] == 4 else 3):
				spots.append(Vector3((x - (layer[0] - 1) / 2.0) * layer[1], layer[2], (z - 1) * 0.25))
	spots.append_array([Vector3(0, 0.44, -0.1), Vector3(0.02, 0.43, 0.13)])
	for i in STONES_MAX:
		var mi := MeshInstance3D.new()
		mi.name = "Rock%d" % i
		mi.mesh = rock_mesh()
		var g := rng.randf_range(0.36, 0.52)
		w._part_mat(mi, Color(g, g * 0.98, g * 0.95))
		mi.material_override.uv1_scale = Vector3.ONE * 0.4   # die Steine sind stark verkleinert
		mi.position = spots[i] + Vector3(rng.randf_range(-0.02, 0.02), 0, rng.randf_range(-0.02, 0.02))
		mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)
		mi.scale = Vector3(1.0, rng.randf_range(0.75, 0.95), 1.0) * rng.randf_range(0.23, 0.28)
		mi.visible = i < n
		root.add_child(mi)
	return root


func show_stones(s: Node) -> void:
	for i in STONES_MAX:
		var r := s.get_node_or_null("Rock%d" % i)
		if r:
			r.visible = i < int(s.get_meta("stones", STONES_MAX))


# ---------------------------------------------------------------- Gesamt
func info(id: String, cell: Vector3i, rot: int) -> Dictionary:
	match id:
		"torch":
			var t := _torch_at(cell, rot)
			return {"pos": t.pos, "yaw": t.yaw, "shapes": [_box(Vector3(0.6, 0.95, 0.3), Vector3(-0.3, 0.45, 0))], "layer": 2}
		"platform":
			var f := frame(cell - DECK + Vector3i.UP)
			var bm: Node = w._struct_at(cell - DECK)
			var yaw: float = w.beam_info(bm.cells[0], bm.get_meta("beam")).yaw if bm != null and bm.has_meta("beam") else 0.0
			return {"pos": f.pos, "yaw": yaw, "shapes": [_box(Vector3(f.len, 0.16, 0.98), Vector3(0, -0.037, 0))], "len": f.len}
		"railing":
			var f := frame(cell)
			var shapes := []
			for i in _sides(f):
				if rot >> i & 1:
					var b := Basis(Vector3.UP, _side_yaw(f, i) - f.yaw)
					shapes.append(_box(Vector3(f.len, 1.05, 0.08), b * Vector3(0, 0.525, 0.44), b))
			if shapes.is_empty():
				shapes = [_box(Vector3(1, 1.05, 0.08), Vector3(0, 0.525, 0.44))]
			return {"pos": f.pos, "yaw": f.yaw, "shapes": shapes, "frame": f}
		"hoarding":
			var f := frame(cell)
			var l: float = 1.414 if rot & 8 and not f.slant else f.len   # rot 8: um 45° gedreht, quer über das Feld
			var roof := Basis(Vector3.RIGHT, atan2(0.64, 1.44))
			var shapes := [_box(Vector3(l, SLIT.x + 0.36, 0.08), Vector3(0, SLIT.x / 2.0 - 0.18, 0.47)), _box(Vector3(l, 2.16 - SLIT.y, 0.08), Vector3(0, SLIT.y / 2.0 + 1.08, 0.47)), _box(Vector3(l, 0.08, 1.5), Vector3(0, 2.42, 0.1), roof)]
			for s in [-1.0, 1.0]:
				shapes.append(_box(Vector3(l / 3.0, SLIT.y - SLIT.x, 0.08), Vector3(s * l / 3.0, (SLIT.x + SLIT.y) / 2.0, 0.47)))
			return {"pos": f.pos, "yaw": _side_yaw(f, rot & 3) + (PI / 4 if rot & 8 else 0.0), "shapes": shapes, "len": l}
		"stairs":
			return _stairs_info(cell, rot)
		"rope_bridge":
			return rope_info(cell, rot)
		"round_tower":
			return {"pos": w.structure_center(id, cell), "yaw": (rot & 3) * PI / 2 + (PI / 4 if rot & 4 else 0.0), "shapes": _tower_shapes()}
	return {}


func visual(id: String, e: Dictionary, rot: int) -> Node3D:
	match id:
		"platform":
			return deck_visual(e.len)
		"torch":
			return torch_visual()
		"railing":
			var st := _begin()
			var f: Dictionary = e.frame
			for i in _sides(f):
				if rot >> i & 1:
					_rail(st, f.len, Basis(Vector3.UP, _side_yaw(f, i) - f.yaw))
			return wood_part(Node3D.new(), st, "Rail")
		"hoarding":
			return hoarding_visual(e.len)
		"stairs":
			return _stairs_visual(e)
		"rope_bridge":
			return _rope_visual(e.pts)
	return tower_visual()


## Ohne Ort: fürs Symbol und als Vorschau, solange nichts einrastet.
func sample(id: String) -> Node3D:
	match id:
		"platform":
			return deck_visual()
		"railing":
			var st := _begin()
			_rail(st, 1.0, Basis())
			return wood_part(Node3D.new(), st, "Rail")
		"hoarding":
			return hoarding_visual()
		"stairs":
			return _stairs_visual({"n": 2, "top": 1.9, "bot": 0.0, "feet": [0.0, 0.0]})
		"rope_bridge":
			var pts := []
			for i in 9:
				var u := i / 8.0
				pts.append(Vector3(u * 4.0 - 2.0, -0.9 * u * (1.0 - u) * 1.6, 0))
			return _rope_visual(pts)
		"stone_pile":
			return stones_visual()
	return tower_visual()


## Hält es noch?
func stands(s: Node) -> bool:
	var rot: int = s.get_meta("hb")
	match s.id:
		"platform":
			var bm: Node = w._struct_at(s.cells[0] - DECK)
			return bm != null and bm.id in ["beam", "bracket"]
		"torch":
			return torch_wall(s.cells[0], rot) != null
		"rope_bridge":
			var ri := rope_info(s.cells[0], rot)
			return w.beam_anchor(ri.a) and w.beam_anchor(ri.b)
		"stairs":
			for c in s.cells:
				if w.carried(c) and w._struct_at(c + Vector3i.DOWN) != s:
					return true
			return false
	return true if s.id == "round_tower" else w.carried(s.cells[0])
