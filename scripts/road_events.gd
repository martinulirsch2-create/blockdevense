extends Node
## Kleine Ereignisse unterwegs: Wer weit genug vom Lager weg ist, trifft tagsüber alle paar Minuten auf einen verletzten
## Reisenden oder einen überfallenen Wagen; beide können eine Schatzkarte bringen. Der Host erzeugt, "road" meldet es allen.

const Spot := preload("res://scripts/road_spot.gd")
const NAMES := {"wounded": "Wounded traveller", "wagon": "Ambushed wagon", "treasure": "Buried treasure"}
const FROM_CAMP := 70.0
var world: Node
var events := []         # {id, kind, pos, rot, day, node}
var wait := 200.0        # Sekunden unterwegs bis zum nächsten Ereignis
var _t := 0.0
var _next_id := 1


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or Net.is_client() or world.player == null or world.game_over:
		return
	_t = 2.0
	for e in events.duplicate():   # Erledigtes und Verpasstes verschwindet, wenn keiner hinsieht
		if (e.node.done or e.kind != "treasure" and world.day_count > e.day) and not _seen(e.pos):
			drop(e.id)
			Net.world_event("road", ["drop", e.id])
	if world.hour < 7.0 or world.hour > 18.0 or world.wave_near:
		return
	var who: Array = ([world.player] + Net.remotes.values()).filter(func(p): return is_instance_valid(p) and p.hp > 0 and Vector2(p.global_position.x, p.global_position.z).length() > FROM_CAMP)
	if who.is_empty():
		return
	wait -= 2.0
	if wait > 0.0 or events.filter(func(e): return e.kind != "treasure").size() >= 2:
		return
	var at := find_place(who.pick_random().global_position, 38.0, 60.0)
	if at == Vector3.INF:
		return
	wait = randf_range(260.0, 480.0)
	start(["wounded", "wagon"].pick_random(), at)


func _seen(at: Vector3) -> bool:
	return ([world.player] + Net.remotes.values()).any(func(p): return is_instance_valid(p) and p.global_position.distance_to(at) < 70.0)


## Ebener, trockener, freier Platz im Ring um p (INF = keiner gefunden).
func find_place(p: Vector3, r0: float, r1: float) -> Vector3:
	for i in 40:
		var a := randf() * TAU
		var r := randf_range(r0, r1)
		var x := p.x + cos(a) * r
		var z := p.z + sin(a) * r
		if maxf(absf(x), absf(z)) > world.HALF - 20.0 or Vector2(x, z).length() < FROM_CAMP - 10.0:
			continue
		var y: float = world.ground_y(x, z)
		var ok := true
		for o in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			var h: float = world.ground_y(x + o.x, z + o.y)
			if absf(h - y) > 0.7 or world.water_level(x + o.x, z + o.y) > h:
				ok = false
		if not ok:
			continue
		var q := PhysicsShapeQueryParameters3D.new()   # keine Bäume, Felsen, Mauern im Weg
		var b := BoxShape3D.new()
		b.size = Vector3(4.5, 2.0, 5.5)
		q.shape = b
		q.transform.origin = Vector3(x, y + 1.9, z)
		if world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return Vector3(x, y, z)
	return Vector3.INF


func start(kind: String, at: Vector3) -> void:
	var e := [_next_id, kind, at, randf() * TAU, world.day_count]
	add(e)
	Net.world_event("road", ["add", e])
	if kind == "wagon":
		guards(at)
	Game.notify_all({"wounded": "Someone nearby calls for help", "wagon": "You hear fighting nearby", "treasure": "The map shows a buried treasure"}[kind])


func guards(at: Vector3) -> void:
	for i in randi_range(3, 4):
		var a := TAU * i / 4.0 + 0.4
		var p := at + Vector3(cos(a) * 4.2, 0, sin(a) * 4.2)
		p.y = world.ground_y(p.x, p.z) + 0.3
		world._guard_at(["orc", "orc", "orc_archer", "dwarf"][i], p)


func add(e: Array) -> void:
	_next_id = maxi(_next_id, e[0] + 1)
	var s = Spot.new()
	s.setup(e[1], e[0])
	s.position = e[2]
	s.rotation.y = e[3]
	world.add_child(s)
	events.append({"id": e[0], "kind": e[1], "pos": e[2], "rot": e[3], "day": e[4], "node": s})


func drop(id: int) -> void:
	for e in events.filter(func(x): return x.id == id):
		e.node.queue_free()
		events.erase(e)


func finish(id: int) -> void:
	for e in events:
		if e.id == id:
			e.node.finish()


## Ein Spieler hat das Ereignis abgeschlossen; map: er bekommt eine Schatzkarte dazu.
func solved(id: int, map: bool) -> void:
	finish(id)
	Net.world_event("road", ["done", id, map])
	if map and not Net.is_client():
		new_treasure()


func new_treasure() -> void:
	var at := find_place(Vector3.ZERO, 90.0, 230.0)
	if at != Vector3.INF:
		start("treasure", at)


func net(a: Array) -> void:
	match a[0]:
		"add": add(a[1])
		"drop": drop(a[1])
		"done":
			finish(a[1])
			if a[2] and Net.hosting:
				new_treasure()


## Offene Ereignisse für Karte und Kompass (Form wie world.dungeons).
func marks() -> Array:
	return events.filter(func(e): return not e.node.done).map(func(e): return {"origin": Vector2i(floori(e.pos.x), floori(e.pos.z)), "fwd": Vector2i.ZERO, "kind": "road", "name": NAMES[e.kind]})


func save() -> Array:
	return events.filter(func(e): return not e.node.done).map(func(e): return [e.id, e.kind, e.pos, e.rot, e.day])


func load_events(l: Array) -> void:
	for e in l:
		add(e)
		if e[1] == "wagon" and not Net.is_client():
			guards(e[2])
