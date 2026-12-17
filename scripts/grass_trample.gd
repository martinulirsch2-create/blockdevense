extends Node
## Gras niedertrampeln mit Zurückfedern (shaders/grass.gdshader).
## Ein 128 x 128-Raster (0,25 m je Feld = 32 x 32 m) folgt dem eigenen Spieler. Jedes Feld merkt sich,
## WANN dort zuletzt jemand stand (R), in welche Richtung er ging (G, B) und auf welcher Höhe (A).
## Das Altern rechnet der Shader aus der Uhrzeit (trample_area.w): erst flach, dann federt der Halm
## nach etwa einer Sekunde mit leichtem Überschwingen zurück. Das Bild ändert sich also nur, wo jemand läuft.

const N := 128
const CELL := 0.25          # Meter je Feld
const RADIUS := 0.5         # so breit drückt ein Fuß das Gras nieder
const RECENTER := 8.0       # Raster wandert mit, sobald der Spieler so weit von der Mitte weg ist
const NEVER := -10000.0

var world: Node3D
var img: Image
var tex: ImageTexture
var origin := Vector2.ZERO  # Weltkoordinate (x, z) der Ecke (0, 0)
var now := 0.0
var _dirty := false
var _last := {}             # Läufer -> letzte Position (für die Gehrichtung)
var _foe_t := 0.0
var _foes: Array = []


func _ready() -> void:
	img = Image.create_empty(N, N, false, Image.FORMAT_RGBAF)
	img.fill(Color(NEVER, 0, 0, -1000.0))
	tex = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set("trample_tex", tex)
	_recenter(Vector2.ZERO, true)


func _process(delta: float) -> void:
	now += delta
	var p = world.player if world else null
	if p and is_instance_valid(p):
		var c := origin + Vector2.ONE * N * CELL * 0.5
		var pp := Vector2(p.global_position.x, p.global_position.z)
		if pp.distance_to(c) > RECENTER:
			_recenter(pp)
	for w in _walkers(delta):
		_stamp(w)
	if _dirty:
		tex.update(img)
		_dirty = false
	RenderingServer.global_shader_parameter_set("trample_area", Vector4(origin.x, origin.y, N * CELL, now))


## Wer Gras niederdrückt: eigener Spieler, Mitspieler und Gegner in der Nähe.
func _walkers(delta: float) -> Array:
	var out: Array = []
	if world.player and is_instance_valid(world.player) and world.player.is_on_floor():
		out.append(world.player)
	for r in Net.remotes.values():
		if is_instance_valid(r) and r.get("hitbox") and is_instance_valid(r.hitbox):
			out.append(r.hitbox)
	_foe_t -= delta
	if _foe_t <= 0.0:   # Gegner nur alle 0,2 s neu sammeln (es können Hunderte sein)
		_foe_t = 0.2
		_foes.clear()
		var c := origin + Vector2.ONE * N * CELL * 0.5
		for e in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e) and e.hp > 0 and Vector2(e.global_position.x, e.global_position.z).distance_squared_to(c) < 256.0:
				_foes.append(e)
	for e in _foes:
		if is_instance_valid(e):
			out.append(e)
	return out


func _stamp(w: Node3D) -> void:
	var pos := w.global_position
	var last: Vector3 = _last.get(w, pos)
	_last[w] = pos
	var mv := Vector2(pos.x - last.x, pos.z - last.z)
	var dir := mv.normalized() if mv.length() > 0.001 else Vector2.ZERO
	var r := RADIUS * (1.6 if w.get("kind") in ["troll", "king", "chief", "dark_knight"] else 1.0)
	var cx := (pos.x - origin.x) / CELL
	var cz := (pos.z - origin.y) / CELL
	var rc := ceili(r / CELL)
	for z in range(floori(cz) - rc, floori(cz) + rc + 1):
		for x in range(floori(cx) - rc, floori(cx) + rc + 1):
			if x < 0 or z < 0 or x >= N or z >= N:
				continue
			var d := Vector2(x + 0.5 - cx, z + 0.5 - cz).length() * CELL
			if d > r:
				continue
			var dd := dir
			if dd == Vector2.ZERO:   # im Stehen: Halme fallen vom Fuß weg nach außen
				dd = Vector2(x + 0.5 - cx, z + 0.5 - cz).normalized()
			img.set_pixel(x, z, Color(now, dd.x, dd.y, pos.y))
			_dirty = true


## Raster unter den Spieler legen; schon Niedergetretenes wandert mit (Bild verschieben).
func _recenter(center: Vector2, first := false) -> void:
	var o := (center - Vector2.ONE * N * CELL * 0.5).snapped(Vector2.ONE * CELL)
	if not first:
		var shift := Vector2i(roundi((o.x - origin.x) / CELL), roundi((o.y - origin.y) / CELL))
		var moved := Image.create_empty(N, N, false, Image.FORMAT_RGBAF)
		moved.fill(Color(NEVER, 0, 0, -1000.0))
		moved.blit_rect(img, Rect2i(shift, Vector2i(N, N)).intersection(Rect2i(0, 0, N, N)), Vector2i(maxi(0, -shift.x), maxi(0, -shift.y)))
		img = moved
		_dirty = true
	origin = o
