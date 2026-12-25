extends Node
## Kleine Ereignisse unterwegs: Wer weit genug vom Lager weg ist, trifft tagsüber alle paar Minuten auf einen verletzten
## Reisenden oder einen überfallenen Wagen; beide können eine Schatzkarte bringen. Der Host erzeugt, "road" meldet es allen.

const Spot := preload("res://scripts/road_spot.gd")
const NAMES := {"wounded": "Wounded traveller", "wagon": "Ambushed wagon", "treasure": "Buried treasure"}
const FROM_CAMP := 70.0
const FROM_DAY := 6      # vorher trifft man niemanden
const DEEP := 3          # so viele Erdschichten liegen über der Schatztruhe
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
	if world.day_count < FROM_DAY or world.hour < 7.0 or world.hour > 18.0 or world.wave_near:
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
func find_place(p: Vector3, r0: float, r1: float, room := Vector3(4.5, 2.0, 5.5)) -> Vector3:
	for i in 40:
		var a := randf() * TAU
		var r := randf_range(r0, r1)
		var x := p.x + cos(a) * r
		var z := p.z + sin(a) * r
		if maxf(absf(x), absf(z)) > world.HALF - 20.0 or Vector2(x, z).length() < FROM_CAMP - 10.0:
			continue
		var y: float = world.ground_y(x, z)
		var ok := true
		var w := maxf(3.0, room.x * 0.5)
		for o in [Vector2(w, 0), Vector2(-w, 0), Vector2(0, w), Vector2(0, -w)]:
			var h: float = world.ground_y(x + o.x, z + o.y)
			if absf(h - y) > 0.7 or world.water_level(x + o.x, z + o.y) > h:
				ok = false
		if not ok:
			continue
		var q := PhysicsShapeQueryParameters3D.new()   # keine Bäume, Felsen, Mauern im Weg
		var b := BoxShape3D.new()
		b.size = room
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
		guards(at, randi_range(3, 4))
	Game.notify_all({"wounded": "Someone nearby calls for help", "wagon": "You hear fighting nearby", "treasure": "There is a treasure map among the things – take it in hand to read it"}[kind])


func guards(at: Vector3, n: int) -> void:
	var g := []
	events[-1].guards = g
	for i in n:
		var a := TAU * i / 4.0 + 0.4
		var p := at + Vector3(cos(a) * 4.2, 0, sin(a) * 4.2)
		p.y = world.ground_y(p.x, p.z) + 0.3
		g.append(world._guard_at(["orc", "orc", "orc_archer", "orc"][i], p))


func add(e: Array) -> void:
	_next_id = maxi(_next_id, e[0] + 1)
	if e[1] == "treasure":
		var c := Vector2i(floori(e[2].x), floori(e[2].z))
		if e[2].y > world.h_at(c.x, c.y) - DEEP + 0.5 and not world.dug.has(c):   # am Hang liegt der Boden tiefer als die Zelle: immer von ihr aus messen
			e[2] = Vector3(c.x + 0.5, world.h_at(c.x, c.y) - DEEP, c.y + 0.5)
	var s = Spot.new()
	s.setup(e[1], e[0])
	s.position = e[2]
	s.rotation.y = e[3]
	world.add_child(s)
	events.append({"id": e[0], "kind": e[1], "pos": e[2], "rot": e[3], "day": e[4], "node": s})


## Noch nicht gehobene Schätze (map_sheet.gd zeichnet sie).
func treasures() -> Array:
	return events.filter(func(e): return e.kind == "treasure" and not e.node.done)


## Hier wurde gegraben (world.gd _dig_apply): in der Nähe eines Schatzes verrät der Boden etwas, tief genug liegt die Truhe frei.
func dug(c: Vector2i, h: int) -> void:
	var p: Node3D = world.player
	if p == null or Vector2(p.global_position.x - c.x, p.global_position.z - c.y).length() > 7.0:
		return
	for e in events:
		if e.kind != "treasure" or e.node.done:
			continue
		var o := (Vector2i(floori(e.pos.x), floori(e.pos.z)) - c).abs()
		var d := maxi(o.x, o.y)
		if d == 0 and h <= roundi(e.pos.y):
			Sfx.play("hit_wood", e.pos + Vector3.UP * 0.5, -4.0)
			Game.notify("Your shovel hits wood – a chest!")
		elif d == 0:
			Sfx.play("hit_wood", e.pos + Vector3.UP * 0.5, -14.0)
			Game.notify("Something hollow is down there – dig deeper")
		elif d <= 2:
			Game.notify("The soil here is loose, someone has dug here before")


func drop(id: int) -> void:
	for e in events.filter(func(x): return x.id == id):
		for o in e.get("guards", []):   # sonst bleiben die Wachen für immer in der Wildnis stehen
			if is_instance_valid(o) and o.hp > 0 and not _seen(o.global_position):
				o.remove_from_group("enemies")
				o.queue_free()
		e.node.queue_free()
		events.erase(e)


func finish(id: int) -> void:
	for e in events:
		if e.id == id:
			e.node.finish()
			if e.kind == "treasure" and Game.count("treasure_map") > treasures().size():   # diese Karte ist erledigt
				Game.remove_items({"treasure_map": 1})


## Ein Spieler hat das Ereignis abgeschlossen; map: er bekommt eine Schatzkarte dazu.
func solved(id: int, map: bool) -> void:
	finish(id)
	Net.world_event("road", ["done", id, map])
	if map and not Net.is_client():
		new_treasure(id)


## Schatz vergraben; die Karte liegt dort, wo Ereignis from war.
func new_treasure(from: int) -> void:
	var best := Vector3.INF
	var most := -1
	var good := 0
	for i in 80:   # die Stelle nehmen, um die es am meisten wiederzuerkennen gibt
		var at := find_place(Vector3.ZERO, 90.0, 230.0)
		if at != Vector3.INF and _wild(at) and world.h_at(floori(at.x), floori(at.z)) > DEEP + 1:
			good += 1
			if good > 8:
				break
			var kinds := {}
			for m in preload("res://scripts/treasure_map.gd").sketch(world, at, _next_id):
				kinds[m[0]] = true
			if kinds.size() > most:
				most = kinds.size()
				best = at
	if best != Vector3.INF:
		start("treasure", best)
		for e in events:
			if e.id == from:
				world.drop_items(e.pos + Vector3.UP * 1.2, {"treasure_map": 1})


## Freies Land: kein Lager, Dorf, Bau, keine Ruine, Höhle oder Straße in der Nähe.
func _wild(at: Vector3) -> bool:
	for o in [Vector2.ZERO, Vector2(7, 0), Vector2(-7, 0), Vector2(0, 7), Vector2(0, -7)]:
		var x := floori(at.x + o.x)
		var z := floori(at.z + o.y)
		if world.terrain_locked(x, z) != "" or world.rivals != null and world.rivals.holds(Vector3i(x, 0, z)):
			return false
	return world.bigcave.site_at(at) < 0 and not get_tree().get_nodes_in_group("structures").any(func(s): return s.global_position.distance_squared_to(at) < 144.0)


func net(a: Array) -> void:
	match a[0]:
		"add": add(a[1])
		"drop": drop(a[1])
		"done":
			finish(a[1])
			if a[2] and Net.hosting:
				new_treasure(a[1])


## Offene Ereignisse für Karte und Kompass (Form wie world.dungeons).
func marks() -> Array:
	return events.filter(func(e): return not e.node.done and e.kind != "treasure").map(func(e): return {"origin": Vector2i(floori(e.pos.x), floori(e.pos.z)), "fwd": Vector2i.ZERO, "kind": "road", "name": NAMES[e.kind]})


func save() -> Array:
	return events.filter(func(e): return not e.node.done).map(func(e): return [e.id, e.kind, e.pos, e.rot, e.day, e.get("guards", []).filter(func(o): return is_instance_valid(o) and o.hp > 0).size()])


func load_events(l: Array) -> void:
	var old := Game.letters.filter(func(q): return q.has("map")).size()   # früher war die Karte ein Brief
	Game.letters = Game.letters.filter(func(q): return not q.has("map"))
	if old > 0:
		Game.add_item("treasure_map", old)
	for e in l:
		add(e)
		if e[1] == "wagon" and not Net.is_client():
			guards(e[2], e[5] if e.size() > 5 else 4)
