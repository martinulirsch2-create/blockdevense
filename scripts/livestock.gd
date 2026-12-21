extends Node3D
## Viehstall am Bauernhof. Die Weide baut der Spieler selbst: ein geschlossener Ring aus Tierzäunen (Tore, Mauern
## und Gebäude dürfen mithelfen) in der Nähe des Hofs. Wie viele Tiere hineinpassen, ergibt ihre Fläche. Der Bestand steckt im Merkmal "herd" des
## Bauernhofs (gespeichert, beim Mitspieler gleich); nur der Host lässt die Zeit laufen. Die sichtbaren
## Tiere laufen bei jedem Spieler für sich.

const KINDS := {
	"chicken": {"name": "Chickens", "one": "Chicken", "room": 1.5, "price": 12, "feed": 0.04, "good": "egg", "rate": 0.07, "brood": 36.0, "meat": {"meat": 1, "feather": 3}},
	"sheep": {"name": "Sheep", "one": "Sheep", "room": 4.0, "price": 40, "feed": 0.1, "good": "wool", "rate": 0.045, "brood": 72.0, "meat": {"meat": 3, "hide": 1}},
}   # feed: Weizen je Spielstunde, rate: Eier/Wolle je Spielstunde, brood: Stunden bis zum Nachwuchs (ab zwei Tieren), room: m² Weide je Tier
const FEED_MAX := 30.0
const GOOD_MAX := 24         # so viel bleibt liegen, bis es jemand abholt
const AnimUtil := preload("res://scripts/anim_util.gd")
const Animal := preload("res://scripts/animal.gd")
## Auslauf in Hofkoordinaten (x, z): Schafe im Pferch neben dem Haus, Hühner im Hof davor
## (nur noch für Tiere aus alten Spielständen, solange keine Weide gebaut ist)
const YARD := {"sheep": Rect2(1.48, -1.45, 0.3, 3.0), "chicken": Rect2(-1.9, 1.75, 3.7, 0.75)}
const SIZE := {"sheep": 0.72, "chicken": 1.0}

const REACH := 14         # so weit vom Hof darf die Weide liegen (Felder)
const BIGGEST := 400      # größere Flächen gelten als offenes Land
const SHOWN := 40         # so viele Tiere je Art sind höchstens zu sehen
const OPEN := ["path", "torch", "brazier"]   # steht auf der Wiese, hält aber niemanden auf

var area := 0             # m² geschlossene Weide
var meadows := []         # je Weide ein Verzeichnis Vector2i -> true
var _rev := -1
var farm: Node3D
var gate: Node3D          # hier steht der Bauer beim Versorgen
var _last_h := -1.0
var _tick := 0.0
var _shown := {"chicken": [], "sheep": []}
var _first := true


func _ready() -> void:
	farm = get_parent()
	gate = Node3D.new()
	gate.position = Vector3(1.0, 0, 2.75)
	gate.add_to_group("pens")
	gate.set_meta("stock", self)
	add_child(gate)


func herd() -> Dictionary:
	return farm.get_meta("herd", {})


func count(k: String) -> int:
	return int(herd().get(k, 0))


func feed() -> float:
	return float(herd().get("feed", 0.0))


func store(h: Dictionary) -> void:
	farm.set_meta("herd", h)
	Net.send("meta", [farm.cells[0], "herd", h])
	var w := farm.get_parent()
	if w and w.get("player") and w.player.hud:   # offenes Fenster auffrischen
		w.player.hud.herd_changed.call_deferred(farm)


## Muss der Bauer her? Ware liegt bereit, oder der Trog wird leer und er hat Weizen dabei.
func needs_care(wheat: int) -> bool:
	return int(herd().get("egg", 0)) + int(herd().get("wool", 0)) >= 3 or wheat > 0 and hungry()


func hungry() -> bool:
	return count("chicken") + count("sheep") > 0 and feed() < 6.0


## Weizen in den Trog; gibt zurück, wie viel hineinging.
func add_feed(n: int) -> int:
	var m := mini(n, floori(FEED_MAX - feed()))
	if m > 0:
		var h := herd().duplicate()
		h.feed = feed() + m
		store(h)
	return maxi(0, m)


## Eier und Wolle einsammeln.
func collect() -> Dictionary:
	var h := herd().duplicate()
	var got := {}
	for k in KINDS:
		var g: String = KINDS[k].good
		if int(h.get(g, 0)) > 0:
			got[g] = int(h[g])
			h[g] = 0
	if not got.is_empty():
		store(h)
	return got


## m² Weide, die noch kein Tier braucht (unter 0: zu viele Tiere, z. B. nach einem zerstörten Zaun).
func free_area() -> float:
	var a := float(area)
	for k in KINDS:
		a -= count(k) * float(KINDS[k].room)
	return a


## So viele Tiere dieser Art passen noch auf die Weide.
func room_for(k: String) -> int:
	return maxi(0, floori(free_area() / float(KINDS[k].room) + 0.001))


## Weide neu vermessen: alle Flächen rund um den Hof, die ringsum zu sind und überwiegend Tierzaun als Rand haben.
func survey() -> void:
	var w := farm.get_parent()
	if w == null or not "build_rev" in w or w.build_rev == _rev:
		return
	var first := _rev < 0
	_rev = w.build_rev
	var o: Vector3i = farm.cells[0]
	var lo := Vector2i(o.x, o.z)
	var hi := lo
	for c in farm.cells:
		lo = lo.min(Vector2i(c.x, c.z))
		hi = hi.max(Vector2i(c.x, c.z))
	lo -= Vector2i.ONE * REACH
	hi += Vector2i.ONE * REACH
	var seen := {}
	var found := []
	for c in w.pasture.keys():
		if w.pasture[c] == farm or not is_instance_valid(w.pasture[c]):
			w.pasture.erase(c)
	for key in w.structures:   # nur neben Zäunen kann eine Weide anfangen
		var f = w.structures[key]
		if f == null or not is_instance_valid(f) or f.id != "fence":
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = Vector2i(key.x, key.z) + d
			if seen.has(q) or w.pasture.has(q) or q.x < lo.x or q.y < lo.y or q.x > hi.x or q.y > hi.y or _blocked(w, q) != 0:
				continue
			var m := _fill(w, q, lo, hi, seen)
			if not m.is_empty():
				found.append(m)
	var old := area
	area = 0
	for m in found:
		for c in m.keys():
			w.pasture[c] = farm
			if w.farmland.has(c):
				continue   # Acker zählt nicht als Weide
			area += 1
	if not found.is_empty():
		meadows = found
	else:   # Zaun offen: die Tiere bleiben, wo sie sind, bis er geflickt ist
		for m in meadows:
			for c in m.keys():
				if _blocked(w, c) != 0:
					m.erase(c)
		meadows = meadows.filter(func(m): return not m.is_empty())
	_place_gate(w)
	if area == old or first:
		return
	if area > 0:
		Game.notify("Pasture: %d m²" % area)
	elif old > 0:
		Game.notify("The pasture fence is open")
	if w.get("player") and w.player.hud:
		w.player.hud.herd_changed.call_deferred(farm)


## 0 = frei, 1 = Tierzaun oder Tor, 2 = anderes Bauwerk oder Wasser.
func _blocked(w: Node, c: Vector2i) -> int:
	var n = w.structures.get(Vector3i(c.x, w.h_at(c.x, c.y), c.y))
	if n != null and is_instance_valid(n) and not n.is_queued_for_deletion() and not n.id in OPEN:
		return 1 if n.id in ["fence", "gate", "stone_gate"] else 2
	return 2 if w.water_level(c.x + 0.5, c.y + 0.5) > -INF else 0


func _fill(w: Node, start: Vector2i, lo: Vector2i, hi: Vector2i, seen: Dictionary) -> Dictionary:
	var out := {start: true}
	var rim := {}
	var todo: Array[Vector2i] = [start]
	var shut := true
	seen[start] = true
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = c + d
			if out.has(q) or rim.has(q):
				continue
			if q.x < lo.x or q.y < lo.y or q.x > hi.x or q.y > hi.y:
				shut = false
				continue
			var b := _blocked(w, q)
			if b != 0:
				rim[q] = b
				continue
			out[q] = true
			seen[q] = true
			todo.append(q)
	var fences := rim.values().count(1)
	return out if shut and out.size() <= BIGGEST and fences * 3 >= rim.size() else {}


## Der Bauer versorgt die Tiere an der Stelle der Weide, die dem Hof am nächsten liegt.
func _place_gate(w: Node) -> void:
	var home: Vector3 = farm.to_global(Vector3(1.0, 0, 2.75))
	var best := INF
	for m in meadows:
		for c: Vector2i in m:
			var p := Vector3(c.x + 0.5, home.y, c.y + 0.5)
			var d := p.distance_squared_to(farm.global_position)
			if d < best:
				best = d
				home = p
	if best < INF:
		home.y = w.ground_y(home.x, home.z)
	gate.global_position = home


func _exit_tree() -> void:
	var w := farm.get_parent() if is_instance_valid(farm) else null
	if w and "pasture" in w:
		for c in w.pasture.keys():
			if w.pasture[c] == farm:
				w.pasture.erase(c)


## Bestand ändern (kaufen +1, schlachten -1).
func change(k: String, n: int) -> bool:
	var c := count(k) + n
	survey()
	if c < 0 or n > 0 and n > room_for(k):
		return false
	var h := herd().duplicate()
	h[k] = c
	store(h)
	return true


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		if farm.get("cells") == null or farm.cells.is_empty():
			return
		survey()
		if not Net.is_client():
			_grow()
		_show_herd()
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_squared_to(global_position) < 60.0 * 60.0
	for k in _shown:
		for a in _shown[k]:
			a.node.visible = near
			if near:
				_wander(a, k, delta)


## Host: Futter verbrauchen, Eier und Wolle wachsen lassen, Nachwuchs.
func _grow() -> void:
	var w := farm.get_parent()
	if w == null or not "day_count" in w:
		return
	var now: float = w.day_count * 24.0 + w.hour
	var dt := clampf(now - _last_h, 0.0, 12.0) if _last_h >= 0.0 else 0.0
	_last_h = now
	if dt <= 0.0 or count("chicken") + count("sheep") == 0:
		return
	var h := herd().duplicate()
	var need := 0.0
	for k in KINDS:
		need += count(k) * float(KINDS[k].feed) * dt
	if feed() <= 0.0:
		return   # hungrig: keine Eier, keine Wolle, kein Nachwuchs
	var sync := false
	h.feed = maxf(0.0, feed() - need)
	sync = floori(feed()) != floori(h.feed)
	for k in KINDS:
		var d: Dictionary = KINDS[k]
		var n := count(k)
		var p: float = h.get("p_" + k, 0.0) + n * float(d.rate) * dt
		while p >= 1.0:
			p -= 1.0
			h[d.good] = mini(GOOD_MAX, int(h.get(d.good, 0)) + 1)
			sync = true
		h["p_" + k] = p
		var b: float = h.get("b_" + k, 0.0) + (dt / float(d.brood) if n >= 2 and room_for(k) > 0 else 0.0)
		if b >= 1.0:
			b = 0.0
			h[k] = n + 1
			sync = true
			Game.notify_all("A %s was born at the farmhouse" % ("chick" if k == "chicken" else "lamb"))
		h["b_" + k] = b
	if sync:
		store(h)
	else:
		farm.set_meta("herd", h)


## Sichtbare Tiere an den Bestand angleichen.
func _show_herd() -> void:
	for k in KINDS:
		var l: Array = _shown[k]
		var want := mini(count(k), SHOWN)
		while l.size() > want:
			var a: Dictionary = l.pop_back()
			a.node.queue_free()
		while l.size() < want:
			var body: Node3D = load(Animal.MODELS[k]).instantiate()
			add_child(body)
			body.top_level = true
			var an := AnimUtil.setup(body, "animal")
			if k == "sheep":   # Kopf im Modell zur Seite gedreht: geradestellen (wie animal.gd)
				var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
				var fix := SkeletonModifier3D.new()
				fix.set_script(preload("res://scripts/head_fix.gd"))
				fix.turns = {"head": Animal.SHEEP_HEAD_TURN}
				sk.add_child(fix)
			body.position = _spot(k)
			body.rotation.y = randf() * TAU
			l.append({"node": body, "anim": an, "goal": body.position, "wait": randf() * 4.0, "home": not meadows.is_empty(), "young": 1.0 if _first or l.is_empty() else 0.5, "graze": false})
	_first = false


## Zufälliger Platz auf der Weide (Weltlage), ohne Weide auf dem alten Hofplatz.
func _spot(k: String, near := Vector3.INF) -> Vector3:
	if meadows.is_empty():
		var r: Rect2 = YARD[k]
		return farm.to_global(Vector3(randf_range(r.position.x, r.end.x), 0, randf_range(r.position.y, r.end.y)))
	var m: Dictionary = meadows.pick_random()
	var at := Vector2i(floori(near.x), floori(near.z)) if near != Vector3.INF else Vector2i.ZERO
	if near != Vector3.INF:
		for q in meadows:
			if q.has(at):
				m = q
	var c: Vector2i = m.keys().pick_random()
	if near != Vector3.INF and m.has(at):   # kurze Wege, und nur geradeaus über die eigene Weide
		for i in 8:
			var t: Vector2i = at + Vector2i(randi_range(-4, 4), randi_range(-4, 4))
			if m.has(t) and _straight(m, Vector2(near.x, near.z), Vector2(t) + Vector2(0.5, 0.5)):
				c = t
				break
			c = at
	var p := Vector2(c) + Vector2(randf_range(0.3, 0.7), randf_range(0.3, 0.7))
	return Vector3(p.x, farm.get_parent().ground_y(p.x, p.y), p.y)


func _straight(m: Dictionary, a: Vector2, b: Vector2) -> bool:
	var side := (b - a).normalized().orthogonal() * 0.3
	var n := ceili(a.distance_to(b) / 0.25)
	for i in n + 1:
		var p := a.lerp(b, i / float(maxi(1, n)))
		if not m.has(Vector2i((p + side).floor())) or not m.has(Vector2i((p - side).floor())):
			return false
	return true


func _on_meadow(p: Vector3) -> bool:
	var c := Vector2i(floori(p.x), floori(p.z))
	return meadows.is_empty() or meadows.any(func(m): return m.has(c))


func _wander(a: Dictionary, k: String, delta: float) -> void:
	var n: Node3D = a.node
	if a.home != not meadows.is_empty() or not _on_meadow(n.position):   # Weide neu gebaut oder verkleinert
		a.home = not meadows.is_empty()
		n.position = _spot(k)
		a.goal = n.position
	a.young = minf(1.0, a.young + delta / 600.0)
	n.scale = Vector3.ONE * (1.0 if a.home else float(SIZE[k])) * float(a.young)
	a.wait -= delta
	var to: Vector3 = a.goal - n.position
	to.y = 0.0
	if a.wait > 0.0:
		AnimUtil.loop(a.anim, "graze" if a.graze else "idle")
		return
	if to.length() < 0.08:
		a.wait = randf_range(3.0, 9.0)
		a.graze = randf() < 0.6
		if a.graze and a.home:   # abgeweidet: das hohe Gras verschwindet nach und nach
			farm.get_parent()._remove_grass(Vector2i(floori(n.position.x), floori(n.position.z)))
		if randf() < 0.12:
			Sfx.play("baa" if k == "sheep" else "cluck", n.global_position + Vector3.UP * 0.4, -9.0, 0.12, 0.0)
		var g := _spot(k, n.position)
		for o in _shown[k]:   # nicht ineinander stellen
			if o != a and o.goal.distance_to(g) < (0.8 if k == "sheep" else 0.3):
				return
		a.goal = g
		return
	var d := to.normalized()
	n.position += d * minf(delta * (0.45 if k == "sheep" else 0.6), to.length())
	if a.home:
		n.position.y = farm.get_parent().ground_y(n.position.x, n.position.z)
	n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), 6.0 * delta)
	AnimUtil.loop(a.anim, "walk", 0.7)
