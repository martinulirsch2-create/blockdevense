extends Node3D
## Ausgeschüttetes Pech: schwimmt auf dem Burggraben oder liegt am Boden, bis man es anzündet (Brandpfeil, Feuerzauber, Fackel).
## Feld -> {"y": Höhe, "burn": Restbrandzeit, -1 = noch kalt, "n": Bild}. Das Feuer frisst sich von Feld zu Feld weiter.
## Jeder rechnet die Ausbreitung selbst, Schaden an Gegnern gibt nur der Host.

const Pitch := preload("res://scripts/pitch.gd")
const FB := preload("res://scripts/fireball.gd")
const PER_BUCKET := 13    # so viele Felder deckt ein Eimer
const MAX := 220
const BURN := 26.0        # so lange brennt ein Feld
const CREEP := 0.35       # nach so vielen Sekunden springt das Feuer aufs Nachbarfeld
const DPS := 12.0

var world: Node
var cells := {}
var _t := 0.0
var _hurt := 0.0
static var _film: QuadMesh


## Eimer hier ausgießen; false = kein Platz mehr für Pech.
func pour(at: Vector3) -> bool:
	var c0 := Vector2i(floori(at.x), floori(at.z))
	var wet: bool = world.water_level(at.x, at.z) > -INF
	var out := []
	var seen := {c0: true}
	var open := [c0]
	while not open.is_empty() and out.size() < PER_BUCKET and cells.size() + out.size() < MAX:
		open.sort_custom(func(a, b): return Vector2(a - c0).length_squared() < Vector2(b - c0).length_squared())
		var c: Vector2i = open.pop_front()
		if not cells.has(c):
			out.append([c, _y(c)])
		if Vector2(c - c0).length() > 9.0:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n):
				continue
			seen[n] = true
			if (world.water_level(n.x + 0.5, n.y + 0.5) > -INF) != wet or absf(_y(n) - _y(c)) > 0.4 or world.structures.has(Vector3i(n.x, world.h_at(n.x, n.y), n.y)):
				continue
			open.append(n)
	if out.is_empty():
		return false
	add(out)
	world.net_send("film", ["add", out])
	return true


func _y(c: Vector2i) -> float:
	var wl: float = world.water_level(c.x + 0.5, c.y + 0.5)
	return wl if wl > -INF else world.ground_y(c.x + 0.5, c.y + 0.5)


func add(list: Array) -> void:
	for e in list:
		if not cells.has(e[0]):
			cells[e[0]] = {"y": e[1], "burn": -1.0, "n": _look(e[0], e[1])}


## Feuer kommt an diese Stelle: zündet Pech im Umkreis r an.
func light(at: Vector3, r := 1.6) -> bool:
	var hit := false
	for c in cells:
		if cells[c].burn < 0.0 and Vector2(c.x + 0.5 - at.x, c.y + 0.5 - at.z).length() < r and absf(cells[c].y - at.y) < 3.0:
			ignite(c)
			world.net_send("film", ["lit", c])
			hit = true
	return hit


func ignite(c: Vector2i) -> void:
	var e = cells.get(c)
	if e == null or e.burn >= 0.0:
		return
	e.burn = BURN
	var n: Node3D = e.n
	var fl := FB._particles(14, 1.0, 1.35, [Color(1, 0.75, 0.25, 0.9), Color(1, 0.35, 0.05, 0.8), Color(0.12, 0.07, 0.05, 0.0)], false)
	fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fl.emission_box_extents = Vector3(0.5, 0.05, 0.5)
	fl.gravity = Vector3(0, 3.6, 0)
	fl.initial_velocity_max = 0.5
	n.add_child(fl)
	if posmod(c.x + c.y * 2, 5) == 0:
		var l := OmniLight3D.new()
		l.light_color = Color(1, 0.5, 0.15)
		l.omni_range = 5.0
		l.light_energy = 1.7
		l.position.y = 0.7
		n.add_child(l)
	if posmod(c.x * 3 + c.y, 11) == 0:
		Sfx.loop(n, "fire_loop", -6.0, 4.0)
	if posmod(c.x + c.y, 4) == 0:
		Sfx.play("ignite", n.global_position, -8.0, 0.15, 0.1)


func net(a: Array) -> void:
	match a[0]:
		"add": add(a[1])
		"lit": ignite(a[1])


func burning(c: Vector2i) -> bool:
	return cells.has(c) and cells[c].burn >= 0.0


func _look(c: Vector2i, y: float) -> Node3D:
	if _film == null:
		_film = QuadMesh.new()
		_film.size = Vector2.ONE * 1.9
		_film.orientation = PlaneMesh.FACE_Y
		var g := GradientTexture2D.new()
		g.width = 64
		g.height = 64
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		g.gradient = Gradient.new()
		g.gradient.set_color(0, Color(0.03, 0.025, 0.02, 0.97))
		g.gradient.set_color(1, Color(0.03, 0.025, 0.02, 0.0))
		g.gradient.add_point(0.72, Color(0.03, 0.025, 0.02, 0.95))
		var m := StandardMaterial3D.new()
		m.albedo_texture = g
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.22
		m.metallic_specular = 0.6
		m.render_priority = 3   # über dem Wasser
		_film.material = m
	var n := Node3D.new()
	add_child(n)
	n.global_position = Vector3(c.x + 0.5, y + 0.03, c.y + 0.5)
	var mi := MeshInstance3D.new()
	mi.mesh = _film
	mi.position.y = (posmod(c.x * 7 + c.y * 3, 5)) * 0.003
	mi.rotation.y = posmod(c.x * 5 + c.y * 11, 7) * 0.9
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 120.0
	n.add_child(mi)
	return n


func _process(delta: float) -> void:
	if cells.is_empty():
		return
	_t += delta
	var slow := _t > 0.5
	if slow:
		_t = 0.0
	for c in cells.keys():
		var e: Dictionary = cells[c]
		if slow:   # Pech schwimmt mit dem Wasserspiegel
			e.y = _y(c)
			e.n.position.y = e.y + 0.03
		if e.burn < 0.0:
			continue
		var was: float = e.burn
		e.burn -= delta
		if was > BURN - CREEP and e.burn <= BURN - CREEP:
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					ignite(c + Vector2i(dx, dz))
		if e.burn < 1.5:
			e.n.scale = Vector3.ONE * maxf(e.burn / 1.5, 0.05)
		if e.burn <= 0.0:
			e.n.queue_free()
			cells.erase(c)
	_hurt -= delta
	if _hurt > 0.0:
		return
	_hurt = 0.25
	if not Net.is_client():
		for n in get_tree().get_nodes_in_group("enemies"):
			if n.hp > 0 and _in_fire(n.global_position):
				n.take_damage(DPS * 0.25)
				Pitch.ignite(n, 5.0, 3.0)
	var pl = world.player
	if is_instance_valid(pl) and pl.hp > 0 and _in_fire(pl.global_position):
		pl.take_damage(1.5, Vector3.INF)


func _in_fire(p: Vector3) -> bool:
	var c := Vector2i(floori(p.x), floori(p.z))
	return burning(c) and p.y > cells[c].y - 2.4 and p.y < cells[c].y + 0.8


func save() -> Array:
	return cells.keys().filter(func(c): return cells[c].burn < 0.0).map(func(c): return [c.x, c.y, cells[c].y])


func load_state(a: Array) -> void:
	add(a.map(func(e): return [Vector2i(e[0], e[1]), e[2]]))
