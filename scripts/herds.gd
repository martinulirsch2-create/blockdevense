extends Node
## Alle Pferde der Welt: Wildherden auf den Wiesen und die gezähmten. Der Host führt sie, Mitspieler sehen seinen Stand ("horse"-Meldung).
## Zähmen: mit Futter in der Hand stillstehen, dreimal füttern, aufsitzen, beim Bocken das Gleichgewicht halten (player.gd _buck).

const Horse := preload("res://scripts/horse.gd")
const HERDS := 3
const NEAR := 120.0

var world: Node3D
var _tries := 0
var homes := []          # [Ort, letzter Tag mit Nachwuchs]
var all := {}            # Nummer -> Pferd
var _next := 1
var _t := 0.35
var _seen := {}          # Mensch -> [Ort, Tempo]
var _told := false


func _physics_process(delta: float) -> void:
	if world.player == null or world.game_over:
		return
	for p in world.players():
		if is_instance_valid(p):
			var o: Array = _seen.get(p, [p.global_position, 0.0])
			var d: Vector3 = p.global_position - o[0]
			d.y = 0.0
			_seen[p] = [p.global_position, lerpf(o[1], minf(d.length() / delta, 14.0), minf(1.0, delta * 5.0))]
	_t -= minf(delta, 0.1)
	if _t > 0.0:
		return
	_t = 0.2
	if Net.is_client():
		return
	if homes.is_empty() and _tries < 3:   # kein Platz in dieser Welt: nicht ewig weitersuchen
		_tries += 1
		_settle()
	for i in homes.size():
		if homes[i][1] < world.day_count:   # Nachwuchs: jeden Tag eins, bis die Herde wieder vier hat
			homes[i][1] = world.day_count
			if all.values().filter(func(h): return h.herd == i and not h.tame).size() < 4 and not close(homes[i][0], 60.0):
				_foal(i)
	if not _told and not all.values().all(func(h): return h.tame or h.global_position.distance_to(world.player.global_position) > 30.0):
		_told = true
		Game.notify("Wild horses! Hold food and stand still, then they come to you")
	if Net.active:
		for h in all.values():
			if h.rider == null and close(h.global_position):
				var now := [h.id, h.global_position, h.rotation.y, h.v, h.mood]
				if h.get_meta("sent", []) != now:
					h.set_meta("sent", now)
					Net.world_event("horse", ["s"] + now)


func _settle() -> void:
	for i in 80:
		if homes.size() >= HERDS:
			break
		var at: Vector3 = world.road.find_place(Vector3.ZERO, 85.0, world.HALF - 40.0, Vector3(12.0, 2.0, 12.0))
		if at == Vector3.INF or world.biome(at.x, at.z) != world.BIOME_MEADOW or world.veg_noise.get_noise_2d(at.x, at.z) > world.FOREST - 0.1:
			continue
		if homes.all(func(h): return h[0].distance_to(at) > 80.0) and world.wildlife._free(at, 45.0) and _open(at):
			homes.append([at, world.day_count])
			for k in randi_range(3, 4):
				_foal(homes.size() - 1)


## Freier Himmel über der ganzen Weide: kein Felsdach, keine Halle.
func _open(at: Vector3) -> bool:
	for k in 9:
		var p := at + (Vector3.ZERO if k == 0 else Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * 9.0)
		p.y = world.ground_y(p.x, p.z) + 1.5
		if not world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p, 1)).is_empty():
			return false
	return true


func _foal(i: int) -> void:
	var a := randf() * TAU
	var p: Vector3 = homes[i][0] + Vector3(cos(a), 0, sin(a)) * randf_range(2.5, 7.0)
	p.y = world.ground_y(p.x, p.z)
	var h := add([_next, p, randf() * TAU, false, 0, randi() % Horse.COATS.size(), i, null, homes[i][0]])
	Net.world_event("horse", ["n", row(h)])


## Zeile wie im Spielstand: [Nummer, Ort, Drehung, zahm, Vertrauen, Fell, Herde, Stall, Platz]
func row(h: Node3D) -> Array:
	return [h.id, h.global_position, h.rotation.y, h.tame, h.trust, h.coat, h.herd, h.stable, h.stay]


func add(r: Array) -> Node3D:
	var h := Horse.new()
	h.world = world
	h.id = r[0]
	h.tame = r[3]
	h.trust = r[4]
	h.coat = r[5]
	h.herd = r[6]
	h.stable = r[7]
	h.stay = r[8]
	_next = maxi(_next, h.id + 1)
	all[h.id] = h
	add_child(h)
	h.place(r[1], r[2])
	return h


func close(p: Vector3, r := NEAR) -> bool:
	return world.players().any(func(q): return is_instance_valid(q) and q.global_position.distance_to(p) < r)


## Nächster Mensch zu Fuß oder im Sattel: [er, Abstand, Tempo, hält Futter]
func nearest(p: Vector3) -> Array:
	var best := []
	for q in world.players():
		if is_instance_valid(q) and _seen.has(q):
			var d: float = q.global_position.distance_to(p)
			if best.is_empty() or d < best[1]:
				var rp = null if q == world.player else Net.remotes.get(q.peer_id)
				var item: String = Game.selected_item() if q == world.player else (rp.item if rp and is_instance_valid(rp) else "")
				best = [q, d, _seen[q][1], item in Horse.FOOD]
	return best


## Nur das nächste Pferd kommt zum Futter, die anderen schauen zu.
func first(h: Node3D, who: Node3D) -> bool:
	var d: float = h.global_position.distance_to(who.global_position)
	for o in all.values():
		if o != h and not o.tame and o.rider == null and (o.mood == "come" and o.foe == who or o.global_position.distance_to(who.global_position) < d - 0.5 and o.mood != "flee"):
			return false
	return true


## Eins erschrickt, die ganze Herde rennt.
func scare(h: Node3D, who: Node3D) -> void:
	for o in all.values():
		if o.herd == h.herd and not o.tame and o.rider == null and o.global_position.distance_to(h.global_position) < 30.0:
			o.flee(who.global_position, randf_range(4.0, 6.0))
	Sfx.play("step_dirt", h.global_position, -4.0)


## Der Ritt ist überstanden: es gehört jetzt den Spielern.
func tamed(h: Node3D) -> void:
	h.tame = true
	h.herd = -1
	h.gear()
	assign()
	Net.world_event("horse", ["t", h.id])


## Zahme Pferde ohne Zuhause bekommen einen freien Stall.
func assign() -> void:
	var used := []
	for h in all.values():
		if h.stable != null:
			var s = world.structures.get(h.stable)
			if s and is_instance_valid(s) and s.id == "stable" and not s.is_queued_for_deletion():
				used.append(h.stable)
			else:
				h.stable = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "stable" and not s.cells.is_empty() and not s.is_queued_for_deletion() and not s.cells[0] in used:
			for h in all.values():
				if h.tame and h.stable == null:
					h.stable = s.cells[0]
					break


func of(s: Node3D) -> Node3D:
	if s.cells.is_empty():
		return null
	assign()
	for h in all.values():
		if h.stable == s.cells[0]:
			return h
	return null


## Vor seinen Stall rufen.
func call_home(s: Node3D) -> void:
	var h := of(s)
	if h == null or h.rider:
		return
	var at: Vector3 = s.global_position + s.global_transform.basis.z.normalized() * 3.6
	at.y = world.ground_y(at.x, at.z)
	h.set_rider(0, at, s.rotation.y + PI / 2)
	h.tell()


func net(a: Array) -> void:
	if a[0] == "n":
		if not all.has(a[1][0]):
			add(a[1])
		return
	var h = all.get(a[1])
	if h == null:
		return
	match a[0]:
		"s":
			h._net = [a[2], a[3], a[4]]
			h.mood = a[5]
		"r":
			h.set_rider(a[2], a[3], a[4])
		"f":
			h.fed(a[2])
		"t":
			h.tame = true
			h.herd = -1
			h.gear()
		"x":   # abgeworfen
			h.trust = a[2]
			h.flee(a[3], 4.0)


func save() -> Dictionary:
	return {"homes": homes, "list": all.values().map(row)}


## old: Stallpferde aus Spielständen vor den Wildherden [Stall, Ort, Drehung]
func load_state(d: Dictionary, old: Array) -> void:
	homes = d.get("homes", [])
	for r in d.get("list", []):
		add(r)
	for o in old:
		add([_next, o[1], o[2], true, Horse.TRUST, 0, -1, o[0], o[1]])
