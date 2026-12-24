extends StaticBody3D
## Ein Pferd (Kind von herds.gd): wild in der Herde, gezähmt mit Sattel. Lenkt immer im Bogen (steer), nie seitwärts.
## Wild oder abgestellt führt es der Host (herds.gd), im Sattel der Reiter (player.gd _ride_drive); beim Mitspieler folgt es der Figur des Reiters.

const Gait := preload("res://scripts/horse_gait.gd")
const SEAT := 0.86       # so viel höher sitzt der Reiter
const BACK := 0.12       # Sattel liegt so weit hinter der Mitte
const TRUST := 3         # so oft fressen, bis es jemanden aufsitzen lässt
const COATS := [[Color(0.62, 0.56, 0.58), 0.0], [Color(0.32, 0.29, 0.33), 0.15], [Color(1.05, 0.95, 0.82), 0.72], [Color(0.3, 0.29, 0.3), 0.9], [Color(1.0, 0.95, 0.8), 0.3]]
const FOOD := ["carrot", "wheat", "potato"]

var world: Node3D
var id := 0
var herd := -1
var coat := 0
var tame := false
var trust := 0
var stable = null        # Zelle des Stalls, der sein Zuhause ist
var stay := Vector3.ZERO # hier bleibt es, wenn niemand reitet

var rider: Node3D        # player oder remote_player, null = steht herum
var peer := 0
var gait: Gait
var shape: CollisionShape3D
var model: Node3D
var v := 0.0             # Tempo nach vorn
var turn := 0.0          # Drehung (rad/s)
var mood := "graze"      # graze, look, walk, come, flee, eat
var t := 0.0
var goal := Vector3.ZERO
var fear := 0.0
var foe: Node3D          # wen es ansieht
var bob := 0.0           # Auf und Ab des Rückens (für die Kamera)
var _last := Vector3.ZERO
var _net := []           # [Ort, Drehung, Tempo] vom Host
var _beat := 0
var _pitch := 0.0
var _parts := {}
var _probe := 0.0
var _side := 1.0
static var _mats := {}


func _ready() -> void:
	add_to_group("horses")
	model = load("res://assets/models/horse.glb").instantiate()
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		_parts[str(mi.name)] = mi
	gait = Gait.new(model.find_children("*", "Skeleton3D", true, false)[0])
	_parts.Horses.material_override = paint(_parts.Horses, coat)
	shape = CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.62, 1.55, 2.0)
	shape.shape = b
	shape.position.y = 0.8
	add_child(shape)
	_last = global_position
	t = randf_range(2.0, 9.0)
	gear()


## Fell in einer der fünf Farben (auch für die Pferde der Gegner, mount.gd).
static func paint(mi: MeshInstance3D, c: int) -> Material:
	if not _mats.has(c):
		var src: BaseMaterial3D = mi.mesh.surface_get_material(0)
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/horse_coat.gdshader")
		m.set_shader_parameter("tex", src.albedo_texture)
		m.set_shader_parameter("nor", src.normal_texture)
		m.set_shader_parameter("tint", Vector3(COATS[c][0].r, COATS[c][0].g, COATS[c][0].b))
		m.set_shader_parameter("grey", COATS[c][1])
		_mats[c] = m
	return _mats[c]


## Sattel und Zaum trägt nur ein gezähmtes Pferd, die Zügel liegen nur beim Reiten straff.
func gear() -> void:
	for n in _parts:
		if n != "Horses":
			_parts[n].visible = tame and (n != "Zuegel" or rider != null)


func get_prompt() -> String:
	if rider:
		return ""
	if tame:
		return "[E] Ride"
	if mood == "eat":
		return "It is eating"
	if trust >= TRUST:
		return "[E] Climb on – it will buck"
	return "[E] Feed the horse" if Game.selected_item() in FOOD and Game.count(Game.selected_item()) > 0 else "Wild horse – hold carrots, wheat or potatoes"


func interact(p: Node) -> void:
	if rider or not p.has_method("mount"):
		return
	if tame or trust >= TRUST and mood != "eat":
		p.mount(self)
	elif mood != "eat" and Game.selected_item() in FOOD and Game.count(Game.selected_item()) > 0:
		Game.remove_items({Game.selected_item(): 1})
		p.offer()
		fed(trust + 1)
		Net.world_event("horse", ["f", id, trust])


## Hat jemandem aus der Hand gefressen.
func fed(n: int) -> void:
	trust = n
	mood = "eat"
	t = 3.5
	v = 0.0
	fear = 0.0
	Sfx.play("eat", global_position + Vector3.UP, -10.0)


func place(at: Vector3, yaw: float) -> void:
	global_position = at
	rotation = Vector3(0, yaw, 0)
	_last = at
	v = 0.0
	turn = 0.0
	_net = []


## Reiter wechseln (who 0 = abgesessen). Der eigene Spieler hängt sich selbst an (player.gd mount).
func set_rider(who: int, at: Vector3, yaw: float) -> void:
	if rider and is_instance_valid(rider) and "riding" in rider:
		rider.riding = false
	peer = who
	rider = null
	if who == 0:
		place(at, yaw)
		stay = at
		mood = "look"
		t = 2.0
	elif who == multiplayer.get_unique_id():
		rider = world.player
	else:
		rider = Net.remotes.get(who)
		if rider:
			rider.riding = true
	gait.graze = 0.0
	gear()


func tell() -> void:
	Net.world_event("horse", ["r", id, peer, global_position, rotation.y])


## So schnell kann es bei diesem Tempo wenden: im Galopp nur in weitem Bogen (Radius 13 m), im Schritt fast auf der Stelle.
static func max_turn(speed: float) -> float:
	return minf(1.7, 9.0 / maxf(absf(speed), 0.1))


## Einen Schritt lenken: Zieltempo und gewünschte Drehung (rad/s). Anlauf und Bremsweg wie beim echten Pferd.
func steer(want_v: float, want_turn: float, delta: float) -> void:
	var rate := 2.4 if want_v > v and v >= 0.0 else (7.5 if want_v < 0.0 and v > 0.0 or mood == "flee" else 3.2)
	v = move_toward(v, want_v, rate * delta)
	var m := max_turn(v)
	turn = move_toward(turn, clampf(want_turn, -m, m), 5.0 * delta)
	rotation.y += turn * delta


func _physics_process(delta: float) -> void:
	if peer != 0 and not is_instance_valid(rider):   # Reiter hat das Spiel verlassen
		rider = Net.remotes.get(peer)   # neue Kleidung: seine Figur wurde neu gebaut
		if rider:
			rider.riding = true
		elif not (Net.active and Net.names.has(peer)):
			peer = 0
			stay = global_position
			gear()
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(global_position) if cam else 0.0
	model.visible = d < 170.0
	shape.disabled = rider != null or _in_me()
	if rider:
		var own: bool = rider == world.player
		if not own:
			var yaw: float = rider.rotation.y
			turn = lerpf(turn, wrapf(yaw - rotation.y, -PI, PI) / delta, minf(1.0, delta * 6.0))
			rotation.y = yaw
		global_position = rider.global_position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * BACK
		var go := global_position - _last
		if not own:
			v = lerpf(v, go.dot(global_transform.basis.z) / delta, minf(1.0, delta * 8.0))
	elif not Net.is_client():
		if world.herds.close(global_position):
			_live(delta)
		else:
			v = 0.0
	elif not _net.is_empty():
		global_position = global_position.lerp(_net[0], minf(1.0, delta * 6.0)) if global_position.distance_to(_net[0]) < 12.0 else _net[0]
		rotation.y = lerp_angle(rotation.y, _net[1], minf(1.0, delta * 6.0))
		v = lerpf(v, _net[2], minf(1.0, delta * 6.0))
	_last = global_position
	if model.visible:
		_look(delta, d)


## Am Hang kippen, ohne dass der Sattel unter dem Reiter wegwandert: das Pferd rückt entlang des Hangs nach.
static func tilt(n: Node3D, a: float) -> void:
	n.rotation.x = a
	var z := -BACK - (1.4 * sin(a) - BACK * cos(a))
	n.position = Vector3(0, -z * tan(a), z)


## Haltung: Hang, Kurvenlage, Kopf, Hufschlag
func _look(delta: float, d: float) -> void:
	var f := global_transform.basis.z
	var p := global_position
	var a: float = world.ground_y(p.x + f.x * 0.8, p.z + f.z * 0.8) - world.ground_y(p.x - f.x * 0.8, p.z - f.z * 0.8)
	if absf(world.ground_y(p.x, p.z) - p.y) > 0.8 or absf(a) > 1.6:
		a = 0.0   # auf einer Brücke, im Sprung, an einer Stufe
	_pitch = lerp_angle(_pitch, -atan2(a, 1.6), minf(1.0, delta * 6.0))
	tilt(model, _pitch)
	var wild_ride := rider != null and not tame
	if wild_ride:   # bockt: abwechselnd steigen und hinten ausschlagen
		gait.rear = sin(gait.clock * 4.6) * (0.55 if gait.clock - floorf(gait.clock / 3.0) * 3.0 < 2.0 else 1.0)
	else:
		gait.rear = move_toward(gait.rear, 1.0 if mood == "rear" else 0.0, delta * 2.5)
	bob = lerpf(bob, maxf(0.0, absf(gait.rear) - 0.2) * 0.35 if wild_ride else 0.05 * sin(gait.phase * TAU * (2.0 if v < 7.0 else 1.0)) * smoothstep(1.0, 6.0, absf(v)), minf(1.0, delta * 14.0))
	var down := mood in ["graze", "eat"] and rider == null and absf(v) < 0.3
	gait.graze = move_toward(gait.graze, (1.0 if mood == "graze" else 0.75) if down else 0.0, delta * (0.8 if down else 1.8))
	var see := 0.0
	if rider == null and foe and is_instance_valid(foe) and mood in ["look", "come"]:
		see = clampf(wrapf(atan2(foe.global_position.x - p.x, foe.global_position.z - p.z) - rotation.y, -PI, PI), -1.1, 1.1)
	elif rider == null and mood == "look":
		see = sin(gait.clock * 0.5) * 0.7
	else:
		see = clampf(turn * 0.3, -0.35, 0.35)
	gait.look = lerpf(gait.look, see, minf(1.0, delta * 3.0))
	gait.alert = move_toward(gait.alert, 1.0 if mood == "look" and foe or mood == "flee" else 0.0, delta * 2.0)
	gait.paw = move_toward(gait.paw, 1.0 if fear > 0.45 and mood == "look" else 0.0, delta * 2.0)
	gait.lean = lerpf(gait.lean, clampf(-turn * v * 0.016, -0.16, 0.16), minf(1.0, delta * 5.0))
	gait.tick(delta, v)
	var beats := 4 if v < 3.3 else (2 if v < 8.0 else 3)
	var b := floori(gait.phase * beats)
	if b != _beat and absf(v) > 0.5:
		_beat = b
		if d < 34.0:
			var k: String = world.player._ground_kind() if d < 5.0 else "grass"
			Sfx.play("step_" + k, p, -15.0 if v < 3.3 else -9.0, 0.12, 0.0)
			if v > 6.0:
				Fx.puff(world, p + Vector3.UP * 0.05 - f * 0.7, Color(0.52, 0.45, 0.32), 5, 1.3, 0.12)


# ------------------------------------------------------------ Ohne Reiter (nur beim Host)
func _live(delta: float) -> void:
	t -= delta
	_probe -= delta
	fear = maxf(0.0, fear - delta * 0.22)
	if not tame:
		_watch(delta)
	var want := 0.0
	var where := goal
	match mood:
		"graze":
			if t <= 0.0:
				mood = "look" if randf() < 0.35 else "walk"
				t = randf_range(2.0, 5.0) if mood == "look" else 9.0
				foe = null
				goal = _spot()
		"look":
			if foe and is_instance_valid(foe):   # dreht sich langsam zu ihm
				var a := wrapf(atan2(foe.global_position.x - global_position.x, foe.global_position.z - global_position.z) - rotation.y, -PI, PI)
				if absf(a) > 1.0:
					want = 0.5
					where = foe.global_position
			if t <= 0.0:
				mood = "graze"
				t = randf_range(6.0, 16.0)
		"walk":
			want = 1.5
			if t <= 0.0 or _flat(goal) < 1.2:
				mood = "graze"
				t = randf_range(6.0, 18.0)
		"come":
			if foe == null or not is_instance_valid(foe) or t <= 0.0:
				mood = "look"
				t = 3.0
			else:
				where = foe.global_position
				want = 1.5 if _flat(where) > 1.9 else 0.0
		"flee":
			want = 10.0
			if t <= 0.0:
				mood = "walk"
				goal = _spot()
				t = 12.0
		"eat":
			if t <= 0.0:
				mood = "look"
				t = 4.0
	if want > 0.0:
		_go(where, want, delta)
	else:
		steer(0.0, 0.0, delta)
	if absf(v) > 0.02:
		var p := global_position + global_transform.basis.z * v * delta
		p.y = lerpf(global_position.y, world.ground_y(p.x, p.z), minf(1.0, delta * 10.0))
		global_position = p


func _flat(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Zum Ziel laufen; steht etwas im Weg oder kommt Wasser, weicht es im Bogen aus.
func _go(p: Vector3, speed: float, delta: float) -> void:
	var a := wrapf(atan2(p.x - global_position.x, p.z - global_position.z) - rotation.y, -PI, PI)
	var w := a * 2.0
	if _probe <= 0.0:
		_probe = 0.2
		_side = 0.0
		if not _free(0.0):
			_side = 1.0 if _free(0.8) else (-1.0 if _free(-0.8) else 2.0)
	if _side != 0.0:
		w = 1.7 * (1.0 if _side > 0.0 else -1.0)
		speed = minf(speed, 4.0 if absf(_side) < 1.5 else 0.6)
	elif absf(a) > 1.2:
		speed = minf(speed, 2.5)   # erst wenden, dann Tempo
	steer(speed, w, delta)


func _free(off: float) -> bool:
	var f := Vector3(sin(rotation.y + off), 0, cos(rotation.y + off))
	var r := 2.4 + absf(v) * 0.55
	var from := global_position + Vector3.UP * 1.0
	var far := global_position + f * r
	if maxf(absf(far.x), absf(far.z)) > world.HALF - 10.0:
		return false
	for k in [0.5, 1.0]:
		var q: Vector3 = global_position + f * r * k
		var y: float = world.ground_y(q.x, q.z)
		if absf(y - global_position.y) > 0.5 + r * k * 0.55 or world.water_level(q.x, q.z) > y + 0.35:
			return false
	far.y = world.ground_y(far.x, far.z) + 1.0
	var ray := PhysicsRayQueryParameters3D.create(from, far, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _spot() -> Vector3:
	var r := 5.0 if tame else 16.0
	var a := randf() * TAU
	return stay + Vector3(cos(a), 0, sin(a)) * r * sqrt(randf())


## Wildes Pferd achtet auf Menschen: schnelle Schritte machen Angst, Futter in ruhiger Hand lockt.
func _watch(delta: float) -> void:
	if mood in ["flee", "eat"]:
		return
	var who: Array = world.herds.nearest(global_position)   # [Mensch, Abstand, Tempo, Futter]
	if who.is_empty() or who[1] > 26.0:
		if mood == "come":
			mood = "graze"
		return
	var calm: float = 0.5 if who[3] else 1.0
	var r: float = (4.0 + who[2] * 2.4) * calm * (1.0 - 0.2 * trust)
	if who[2] > 0.6 and who[1] < r:
		fear += delta * (0.35 + 0.9 * (1.0 - who[1] / r))
	if fear > 1.0:
		world.herds.scare(self, who[0])
		return
	if who[3] and who[2] < 0.6 and who[1] < 18.0:
		if mood != "come" and (mood != "look" or t <= 0.0 or foe == null) and world.herds.first(self, who[0]):
			mood = "come"
			foe = who[0]
			t = 25.0
	elif who[1] < maxf(r + 7.0, 11.0) and mood != "look" or who[2] > 0.6 and mood == "come":
		mood = "look"
		foe = who[0]
		t = 3.0


## Losrennen, weg von dieser Stelle.
func flee(from: Vector3, secs: float) -> void:
	mood = "flee"
	t = secs
	fear = 0.0
	foe = null
	var o := global_position - from
	o.y = 0.0
	goal = global_position + o.normalized().rotated(Vector3.UP, randf_range(-0.35, 0.35)) * 90.0


## Steht der Spieler noch im Pferd (gerade abgesessen)? Dann hält es ihn nicht fest.
func _in_me() -> bool:
	var p: Node3D = world.player
	if p == null:
		return false
	var l := to_local(p.global_position)
	return absf(l.x) < 0.72 and absf(l.z) < 1.4 and l.y > -1.0 and l.y < 1.5
