extends Node3D
## Belagerungsgerät der Orks, hängt als Modell an einem Gegner (enemy.gd, STATS mit "engine"):
## Belagerungsturm – rollt an die höchste Mauer, klappt die Brücke auf die Krone, Orks steigen innen hinauf.
##   Angedockt gilt er für die Wegsuche wie eine Ork-Leiter (world.enemy_ladders).
## Katapult – bleibt auf Abstand stehen und schießt auf die unterste Mauer des höchsten Stapels.
## Vorn ist +z. Mitspieler sehen nur das Abbild: Andocken und Schuss kommen über act_anim (remote_act).

const AnimUtil := preload("res://scripts/anim_util.gd")
const FxLib := preload("res://scripts/fx.gd")
const Ballista := preload("res://scripts/ballista.gd")

const TOWER_H := 8.6        # Höhe der obersten Plattform
const TOWER_R := 1.2        # halbe Breite und Tiefe
const BRIDGE := 1.5         # Länge der Klappbrücke
const DOCK := 2.35          # Turmmitte bis Mauermitte
const TOWER_CREW := 5
const SHOT_RANGE := 33.0
const SHOT_CD := 8.0
const SHOT_SPEED := 30.0
const SHOT_G := 20.0

var host: Node3D                 # der Gegner, zu dem das Gerät gehört
var kind := "siege_tower"
var w: Node3D                    # Welt
var crew_left := 0
var crew: Array = []             # nur Modelle, die schieben
var wheels: Array = []
var front: Node3D
var bridge: Node3D
var head: Node3D                 # Katapult: Kopf mit Arm
# Belagerungsturm angedockt: so liest ihn die Wegsuche wie eine Ork-Leiter
var docked := false
var cell := Vector2i.ZERO        # Säule hinter dem Turm, dort steigt man ein
var dir := Vector2i.ZERO         # Richtung zur Mauer
var top := 0.0                   # Höhe der Mauerkrone (Welt-y)
var land := Vector2i.ZERO        # Säule hinter der Mauer
var hp: float:
	get:
		return host.hp if is_instance_valid(host) else 0.0

var spot := {}
var _scan := 0.0
var _path: Array = []
var _plan := 0.0
var _cd := 3.0
var _out := 0.0
var _speed := 0.0
var _bad := {}                   # Stellen, die er nicht erreicht hat
var _far := 0.0
var _still := 0.0


func build(the_host: Node3D, k: String, world: Node3D) -> void:
	host = the_host
	kind = k
	w = world
	crew_left = TOWER_CREW if k == "siege_tower" else 2
	if k == "siege_tower":
		_build_tower()
	else:
		_build_catapult()
	var at := [Vector3(-0.6, 0, -TOWER_R - 0.75), Vector3(0.6, 0, -TOWER_R - 0.75)] if k == "siege_tower" else [Vector3(-0.55, 0, -1.7), Vector3(0.55, 0, -1.7)]
	for p in at:   # zwei Orks schieben
		var o: Node3D = load("res://assets/models/orc_brawler.glb").instantiate()
		o.scale = Vector3.ONE * 1.1
		o.position = p
		add_child(o)
		var ap := AnimUtil.setup(o, "melee")
		crew.append([o, ap])


# ---------------------------------------------------------------- Modelle
func _build_tower() -> void:
	var hb = w.high
	var st: SurfaceTool = hb._begin()
	var post := Color(0.62, 0.52, 0.42)
	var r := TOWER_R
	var fl := [0.75, 3.3, 5.95, TOWER_H]   # Böden
	for x in [-r, r]:
		for z in [-r, r]:
			hb._bar(st, Vector3(x, 0.35, z), Vector3(x, TOWER_H + 1.0, z), 0.2, 0.2, post)
	for y in fl:
		for s in [-1.0, 1.0]:
			hb._bar(st, Vector3(-r, y, s * r), Vector3(r, y, s * r), 0.16, 0.2, post)
			hb._bar(st, Vector3(s * r, y, -r), Vector3(s * r, y, r), 0.16, 0.2, post)
	for i in 8:   # oberste Plattform
		var x := -r + (i + 0.5) * r * 2.0 / 8.0
		hb._bar(st, Vector3(x, TOWER_H + 0.1, -r), Vector3(x, TOWER_H + 0.1, r), r * 2.0 / 8.0 - 0.015, 0.06, Color(0.75, 0.66, 0.55))
	for k in 3:   # Streben hinten, damit man hineinsehen kann
		var a: float = fl[k]
		var b: float = fl[k + 1]
		hb._bar(st, Vector3(-r, a, -r - 0.05), Vector3(r, b, -r - 0.05), 0.1, 0.12, post)
		hb._bar(st, Vector3(r, a, -r - 0.05), Vector3(-r, b, -r - 0.05), 0.1, 0.12, post)
	for s in [-1.0, 1.0]:   # Seiten verbrettert, unten frei für die Räder
		var y := 1.25
		var n := 0
		while y < TOWER_H + 0.95:
			var g := 0.82 + 0.16 * fposmod(sin(n * 12.9 + s) * 437.5, 1.0)
			hb._bar(st, Vector3(s * (r + 0.08), y, -r), Vector3(s * (r + 0.08), y, r), 0.05, 0.27, Color(g, g * 0.9, g * 0.78))
			y += 0.285
			n += 1
	for i in 14:   # Leiter innen
		hb._bar(st, Vector3(-0.35, 0.9 + i * 0.55, -0.5), Vector3(0.35, 0.9 + i * 0.55, -0.5), 0.06, 0.06, post)
	for x in [-0.35, 0.35]:
		hb._bar(st, Vector3(x, 0.8, -0.5), Vector3(x, TOWER_H, -0.5), 0.08, 0.08, post)
	hb.wood_part(self, st, "TowerFrame")
	_build_front(-1.0)
	bridge = Node3D.new()
	add_child(bridge)
	var sb: SurfaceTool = hb._begin()
	for i in 6:
		var x := -0.8 + i * 0.32
		hb._bar(sb, Vector3(x, 0, 0), Vector3(x, 0, BRIDGE), 0.3, 0.06, Color(0.85, 0.74, 0.6))
	for z in [0.25, BRIDGE - 0.2]:
		hb._bar(sb, Vector3(-0.95, -0.06, z), Vector3(0.95, -0.06, z), 0.12, 0.08, post)
	hb.wood_part(bridge, sb, "Bridge")
	bridge.position = Vector3(0, 5.6, TOWER_R + 0.14)
	bridge.rotation.x = -PI / 2   # hochgeklappt
	for x in [-r - 0.22, r + 0.22]:
		for z in [-0.75, 0.75]:
			_wheel(Vector3(x, 0.55, z), 0.55)
	var cloth := MeshInstance3D.new()   # rotes Ork-Banner
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 1.7)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.06, 0.04)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = m
	cloth.mesh = qm
	cloth.position = Vector3(0, 3.0, TOWER_R + 0.17)
	add_child(cloth)


## Vorderseite verbrettert; open: ab dieser Höhe eine Öffnung für die Brücke (-1: zu).
func _build_front(open: float) -> void:
	if front:
		front.queue_free()
	front = Node3D.new()
	add_child(front)
	var hb = w.high
	var st: SurfaceTool = hb._begin()
	var y := 1.25
	var n := 0
	while y < TOWER_H + 0.95:
		var g := 0.82 + 0.16 * fposmod(sin(n * 7.3) * 437.5, 1.0)
		var c := Color(g, g * 0.9, g * 0.78)
		var z := TOWER_R + 0.08
		if open >= 0.0 and y > open - 0.05 and y < open + 2.1:
			hb._bar(st, Vector3(-TOWER_R, y, z), Vector3(-0.95, y, z), 0.05, 0.27, c)
			hb._bar(st, Vector3(0.95, y, z), Vector3(TOWER_R, y, z), 0.05, 0.27, c)
		else:
			hb._bar(st, Vector3(-TOWER_R, y, z), Vector3(TOWER_R, y, z), 0.05, 0.27, c)
		y += 0.285
		n += 1
	if open >= 0.0:
		for i in 6:   # Boden auf Brückenhöhe
			var x := -0.8 + i * 0.32
			hb._bar(st, Vector3(x, open - 0.04, -0.2), Vector3(x, open - 0.04, TOWER_R + 0.1), 0.3, 0.05, Color(0.75, 0.66, 0.55))
	hb.wood_part(front, st, "TowerFront")


func _wheel(p: Vector3, r: float) -> void:
	var hub := Node3D.new()
	hub.position = p
	add_child(hub)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.24, 0.13)
	wood.roughness = 0.95
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.2, 0.2, 0.22)
	iron.metallic = 0.6
	iron.roughness = 0.5
	for e in [[r, 0.14, wood], [r * 0.25, 0.22, iron]]:
		var cm := CylinderMesh.new()
		cm.top_radius = e[0]
		cm.bottom_radius = e[0]
		cm.height = e[1]
		cm.radial_segments = 20
		cm.material = e[2]
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.rotation.z = PI / 2
		hub.add_child(mi)
	var tm := TorusMesh.new()
	tm.inner_radius = r - 0.03
	tm.outer_radius = r + 0.04
	tm.material = iron
	var rim := MeshInstance3D.new()
	rim.mesh = tm
	rim.rotation.z = PI / 2
	hub.add_child(rim)
	var bm := BoxMesh.new()   # Speichenbrett: man sieht das Rad drehen
	bm.size = Vector3(0.18, r * 1.7, 0.12)
	bm.material = iron
	var bar := MeshInstance3D.new()
	bar.mesh = bm
	hub.add_child(bar)
	wheels.append([hub, r])


func _build_catapult() -> void:
	var v: Node3D = w.make_visual("catapult")
	v.scale = Vector3.ONE * 1.25
	v.rotation.y = PI   # Modell zeigt nach -z
	add_child(v)
	head = v.get_node_or_null("Head")


# ---------------------------------------------------------------- Host: fahren, andocken, schießen
func tick(delta: float) -> void:
	_speed = 0.0
	if docked:
		_unload(delta)
	else:
		_scan -= delta
		if _scan <= 0.0:
			_scan = 4.0
			spot = _tower_spot() if kind == "siege_tower" else _shot_spot()
		if not spot.is_empty():
			if kind == "siege_tower":
				_tower_tick(delta)
			else:
				_catapult_tick(delta)
	roll(_speed, delta)


## Räder drehen und die Schieber laufen lassen (auch beim Abbild).
func roll(sp: float, delta: float) -> void:
	for e in wheels:
		e[0].rotation.x += sp * delta / e[1]
	for c in crew:
		if c[0].visible:
			AnimUtil.loop(c[1], "walk" if sp > 0.2 else "idle", 0.7 if sp > 0.2 else 1.0)


## Auf goal zufahren (Wegsuche der Gegner, breit). true = da.
func _drive(goal: Vector3, reach: float, delta: float) -> bool:
	var hp2 := host.global_position
	var flat := Vector2(goal.x - hp2.x, goal.z - hp2.z)
	if flat.length() <= reach:
		return true
	_plan -= delta
	if _plan <= 0.0 and w.path_ready():
		_plan = randf_range(4.0, 6.0)
		var r: Dictionary = w.enemy_path(hp2, goal, maxf(reach - 0.3, 0.6), 1000.0, true)
		_path = r.pts
		if r.partial:
			_plan = 0.4
	while not _path.is_empty() and Vector2(_path[0].x - hp2.x, _path[0].z - hp2.z).length() < 0.5:
		_path.pop_front()
	var to := flat
	if not _path.is_empty():
		to = Vector2(_path[0].x - hp2.x, _path[0].z - hp2.z)
	elif flat.length() > 4.0:
		return false   # kein Weg (mehr): auf die nächste Suche warten
	to = to.normalized()
	_speed = host.speed * (0.3 if host.slowed > 0.0 else 1.0)
	_turn(atan2(to.x, to.y), delta)
	var face := Vector2(sin(host.rotation.y), cos(host.rotation.y))
	_speed *= clampf(face.dot(to), 0.15, 1.0)   # schweres Gerät: erst drehen, dann rollen
	host.global_position.x += to.x * _speed * delta
	host.global_position.z += to.y * _speed * delta
	_settle(delta)
	return false


func _turn(a: float, delta: float) -> void:
	host.rotation.y = rotate_toward(host.rotation.y, a, delta * 0.9)


func _settle(delta: float) -> void:
	var y: float = w.ground_y(host.global_position.x, host.global_position.z)
	host.global_position.y = move_toward(host.global_position.y, y, delta * 4.0)


func _col_free(c: Vector2i, h: float) -> bool:
	var e: Array = w._enemy_col(c)
	return e[0] != w.NAV_BLOCK and e[1] == null and absf(e[0] - h) <= 1.0


## Alle Mauersäulen mit Krone: {Säule: [unterstes Bauwerk, oberstes Bauwerk, Anzahl]}.
func _columns() -> Dictionary:
	var out := {}
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id in w.LADDER_WALLS and s.hp > 0 and not s.has_meta("rival"):
			for c in s.cells:
				var k := Vector2i(c.x, c.z)
				if not out.has(k):
					out[k] = [s, s, [s]]
					continue
				var e: Array = out[k]
				if s in e[2]:
					continue
				e[2].append(s)
				if s.global_position.y < e[0].global_position.y:
					e[0] = s
				if s.global_position.y > e[1].global_position.y:
					e[1] = s
	return out


## Beste Stelle zum Andocken: hohe Mauer, davor ebener freier Platz, dahinter Boden zum Landen.
func _tower_spot() -> Dictionary:
	if not spot.is_empty() and spot.has("wall") and is_instance_valid(spot.wall) and spot.wall.hp > 0 and not _bad.has(spot.cell):
		return spot
	w._nav_obstacles()
	var cols := _columns()
	var order := []
	var here := Vector2(host.global_position.x, host.global_position.z)
	for c in cols:
		var h: float = cols[c][1].global_position.y - cols[c][0].global_position.y
		order.append([here.distance_to(Vector2(c)) - minf(h, 5.0) * 6.0, c])
	order.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(order.size(), 120):
		var c: Vector2i = order[i][1]
		for d3 in w.PAL_DIRS:
			var d := Vector2i(d3.x, d3.z)
			if Vector2(d).dot(-Vector2(c).normalized()) < 0.35:   # nur von außen Richtung Lager
				continue
			var foot := c - d * 4
			if _bad.has(foot):
				continue
			var fh: Array = w._enemy_col(foot)
			if fh[0] == w.NAV_BLOCK or fh[1] != null:
				continue
			var side := Vector2i(d.y, d.x)
			var ok := true
			for k in range(1, 4):
				for s in [-1, 0, 1]:
					if not _col_free(c - d * k + side * s, fh[0]):
						ok = false
			if not ok:
				continue
			for k in range(1, 4):
				var lc: Array = w._enemy_col(c + d * k)
				if lc[0] != w.NAV_BLOCK and lc[1] == null:
					var at := Vector2(c) + Vector2(0.5, 0.5) - Vector2(d) * DOCK
					return {"wall": cols[c][1], "cell": foot, "d": d, "land": c + d * k, "at": Vector3(at.x, 0, at.y), "top": cols[c][1].global_position.y + w.WALL_TOP}
	return {"open": true}   # keine Mauer, an die er passt: bis vors Lager


func _tower_tick(delta: float) -> void:
	if spot.has("open"):
		if Vector2(host.global_position.x, host.global_position.z).length() < 24.0:
			dock_open()
		else:
			_drive(Vector3.ZERO, 22.0, delta)
		return
	var d := Vector2(spot.d)
	var at: Vector3 = spot.at
	var before := at - Vector3(d.x, 0, d.y) * 3.0   # erst davor ausrichten, dann geradeaus heran
	var rel := Vector2(host.global_position.x - at.x, host.global_position.z - at.z)
	var lined := absf(rel.dot(Vector2(d.y, d.x))) < 0.5 and rel.dot(d) < 0.3 and rel.length() < 4.5
	if not lined:
		_drive(before, 0.4, delta)
		_stuck_check(before, delta)
		return
	_turn(atan2(d.x, d.y), delta)
	if absf(angle_difference(host.rotation.y, atan2(d.x, d.y))) > 0.1:
		return
	_speed = host.speed * 0.6
	var p := Vector2(host.global_position.x, host.global_position.z).move_toward(Vector2(at.x, at.z), _speed * delta)
	host.global_position.x = p.x
	host.global_position.z = p.y
	_settle(delta)
	if p.distance_to(Vector2(at.x, at.z)) < 0.03:
		_dock()


## Kommt er einer Stelle 25 s lang nicht näher, nimmt er eine andere.
func _stuck_check(goal: Vector3, delta: float) -> void:
	var d := Vector2(goal.x - host.global_position.x, goal.z - host.global_position.z).length()
	if d < _far - 1.0 or d > _far + 12.0:
		_far = d
		_still = 0.0
		return
	_still += delta
	if _still > 25.0:
		_still = 0.0
		_bad[spot.cell] = true
		_scan = 0.0


func _dock() -> void:
	docked = true
	cell = spot.cell
	dir = spot.d
	top = spot.top
	land = spot.land
	host.rotation.y = atan2(float(dir.x), float(dir.y))
	host.global_position.y = w.ground_y(host.global_position.x, host.global_position.z)
	w.enemy_ladders[cell] = self
	add_to_group("enemy_ladders")
	host.add_to_group("siege_towers")
	_wake_paths()
	host.act_n += 1
	host.act_anim = "dock:%.2f" % (top - host.global_position.y)
	remote_act(host.act_anim, false)
	Game.notify_all("Siege tower at the wall!")
	_out = 2.0


## Ohne passende Mauer: vor dem Lager stehen bleiben, die Orks kommen hinten heraus.
func dock_open() -> void:
	docked = true
	dir = Vector2i.ZERO
	_out = 0.5
	host.act_n += 1
	host.act_anim = "unload"   # beim Mitspieler verschwinden die Schieber


func _wake_paths() -> void:
	w.nav_obst_t = -100.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.path_t = minf(e.path_t, randf_range(0.0, 1.5))


## Die Besatzung steigt nacheinander aus.
func _unload(delta: float) -> void:
	if crew_left <= 0:
		return
	_out -= delta
	if _out > 0.0:
		return
	_out = 1.6
	_crew_orc(foot() if dir != Vector2i.ZERO else host.global_position - host.global_basis.z * (TOWER_R + 1.0), dir != Vector2i.ZERO)


func _crew_orc(at: Vector3, up: bool) -> void:
	crew_left -= 1
	if crew_left < crew.size():
		crew[crew_left][0].hide()
	var o = w._spawn_enemy("orc", at + Vector3.UP * 0.1)
	if o:
		o.set_level(host.level)
		o.add_to_group("wave_foes")
		if up:
			o._start_climb(self)


## Einstieg hinten am Turm.
func foot() -> Vector3:
	return Vector3(cell.x + 0.5, host.global_position.y, cell.y + 0.5)


## Innen hinauf (nicht außen an der Rückwand).
func shaft() -> Vector3:
	return host.global_position - Vector3(dir.x, 0, dir.y) * 0.5


# ---------------------------------------------------------------- Katapult
## Ziel: unterste Mauer des höchsten Stapels in der Nähe; ohne Mauern das nächste Bauwerk.
func _shot_spot() -> Dictionary:
	var here := Vector2(host.global_position.x, host.global_position.z)
	var cols := _columns()
	var best := {}
	var bd := INF
	for c in cols:
		var e: Array = cols[c]
		var d: float = here.distance_to(Vector2(c)) - (e[2].size() - 1) * 14.0 - (1.0 - e[0].hp / maxf(e[0].max_hp, 1.0)) * 12.0   # angeschlagene Mauer: dranbleiben
		if d < bd:
			bd = d
			best = {"wall": e[0]}
	if best.is_empty():
		for s in get_tree().get_nodes_in_group("structures"):
			if s.hp > 0 and not s.id in ["path", "torch", "spikes"] and not s.has_meta("rival"):
				var d: float = here.distance_to(Vector2(s.global_position.x, s.global_position.z))
				if d < bd:
					bd = d
					best = {"wall": s}
	if best.is_empty():   # nichts gebaut: aufs Signalfeuer selbst
		best = {"wall": w.get_node("Camp/Totem")}
	return best


func _catapult_tick(delta: float) -> void:
	if not is_instance_valid(spot.wall) or spot.wall.hp <= 0:
		_scan = 0.0
		return
	var t: Vector3 = spot.wall.global_position + Vector3.UP * 0.9
	if not _drive(t, SHOT_RANGE, delta):
		return
	_settle(delta)
	var to := t - host.global_position
	_turn(atan2(to.x, to.z), delta)
	_cd -= delta
	if _cd <= 0.0 and absf(angle_difference(host.rotation.y, atan2(to.x, to.z))) < 0.05:
		_cd = SHOT_CD * randf_range(0.9, 1.15)
		_shoot(t)


var _lob := false        # hoher Bogen, wenn der flache irgendwo hängen bleibt (Bäume)
var _aim_hp := -1.0


func _shoot(t: Vector3) -> void:
	var now_hp: float = spot.wall.hp
	if _aim_hp == now_hp:   # letzter Schuss hat nichts bewirkt
		_lob = not _lob
	_aim_hp = now_hp
	var from: Vector3 = Ballista.catapult_release(head)
	if from == Vector3.INF:
		from = host.global_position + Vector3.UP * 2.0
	var to := t - from
	var flat := Vector3(to.x, 0, to.z)
	var x := flat.length()
	var s2 := SHOT_SPEED * SHOT_SPEED
	var disc := s2 * s2 - SHOT_G * (SHOT_G * x * x + 2.0 * to.y * s2)
	var ang := atan2(s2 + sqrt(maxf(disc, 0.0)) * (1.0 if _lob else -1.0), SHOT_G * x)
	var v := (flat.normalized() * cos(ang) + Vector3.UP * sin(ang)).normalized()
	v = v.rotated(Vector3.UP, deg_to_rad(randf_range(-1.2, 1.2)))
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = false
	p.source = host
	p.fall = SHOT_G
	p.life = 8.0
	p.splash = 2.4
	p.siege = host.damage * 8.0
	get_tree().current_scene.add_child(p)
	p.setup(from, from + v * 60.0, SHOT_SPEED, host.damage, Color(0.5, 0.48, 0.45), 0.32, false, true)
	host.act_n += 1
	host.act_anim = "fire"
	remote_act("fire", false)


# ---------------------------------------------------------------- Bild (Host und Mitspieler)
## late: das Abbild entsteht erst jetzt, der Turm steht schon an der Mauer.
func remote_act(a: String, late: bool) -> void:
	if a.begins_with("dock:") and bridge:
		var y := a.trim_prefix("dock:").to_float()
		_build_front(y)
		bridge.position.y = y
		for c in crew:
			c[0].hide()
		if late:
			bridge.rotation.x = 0.06
			return
		var tw := create_tween()
		tw.tween_property(bridge, "rotation:x", 0.06, 0.9).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		Sfx.play("ram", global_position + Vector3.UP * y, 0.0, 0.05, 0.2)
		FxLib.burst(w, global_position + Vector3.UP * y, Color(0.6, 0.5, 0.36), 14, 3.0, 0.07)
	elif a == "unload":
		for c in crew:
			c[0].hide()
	elif a == "fire" and head and not late:
		var arm := head.get_node_or_null("Arm")
		if arm:
			var tw := create_tween()
			tw.tween_property(arm, "rotation:x", -1.6, 0.12)
			tw.tween_property(arm, "rotation:x", 0.0, 2.5)
		Sfx.play("catapult", global_position + Vector3.UP, 0.0, 0.06, 0.0)


## Zerstört: bricht in Balken auseinander. Wer noch drin ist, kommt heraus und kämpft weiter.
func collapse() -> void:
	if w.enemy_ladders.get(cell) == self:
		w.enemy_ladders.erase(cell)
		w.nav_obst_t = -100.0
	host.remove_from_group("siege_towers")
	Sfx.play("break", global_position + Vector3.UP, 3.0)
	var tall := TOWER_H if kind == "siege_tower" else 1.6
	for i in (22 if kind == "siege_tower" else 10):
		var piece := RigidBody3D.new()
		piece.collision_layer = 0
		piece.collision_mask = 1
		var size := Vector3(0.16, 0.16, randf_range(0.7, 2.0)) if i % 2 == 0 else Vector3(0.3, 0.06, randf_range(0.6, 1.4))
		var mi := MeshInstance3D.new()
		mi.mesh = preload("res://scripts/parts.gd").splinter(size)
		piece.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		piece.add_child(cs)
		w.add_child(piece)
		piece.global_position = global_position + Vector3(randf_range(-1, 1), randf_range(0.4, tall), randf_range(-1, 1))
		piece.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		piece.apply_central_impulse(Vector3(randf_range(-2, 2), randf_range(0.5, 2.5), randf_range(-2, 2)))
		get_tree().create_timer(9.0 + randf() * 2.0, false).timeout.connect(piece.queue_free)
	for i in 3:
		FxLib.burst(w, global_position + Vector3.UP * tall * (0.2 + 0.3 * i), Color(0.55, 0.45, 0.32), 22, 4.5, 0.1)
	if not host.puppet:
		while crew_left > 0:
			var a := randf() * TAU
			_crew_orc(global_position + Vector3(cos(a), 0, sin(a)) * 1.2, false)
	hide()
