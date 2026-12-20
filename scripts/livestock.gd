extends Node3D
## Viehstall am Bauernhof: Hühner auf dem Hof, Schafe im Pferch. Der Bestand steckt im Merkmal "herd" des
## Bauernhofs (gespeichert, beim Mitspieler gleich); nur der Host lässt die Zeit laufen. Die sichtbaren
## Tiere laufen bei jedem Spieler für sich.

const KINDS := {
	"chicken": {"name": "Chickens", "one": "Chicken", "max": 6, "price": 12, "feed": 0.04, "good": "egg", "rate": 0.07, "brood": 36.0, "meat": {"meat": 1, "feather": 3}},
	"sheep": {"name": "Sheep", "one": "Sheep", "max": 3, "price": 40, "feed": 0.1, "good": "wool", "rate": 0.045, "brood": 72.0, "meat": {"meat": 3, "hide": 1}},
}   # feed: Weizen je Spielstunde, rate: Eier/Wolle je Spielstunde, brood: Stunden bis zum Nachwuchs (ab zwei Tieren)
const FEED_MAX := 30.0
const GOOD_MAX := 24         # so viel bleibt liegen, bis es jemand abholt
const AnimUtil := preload("res://scripts/anim_util.gd")
const Animal := preload("res://scripts/animal.gd")
## Auslauf in Hofkoordinaten (x, z): Schafe im Pferch neben dem Haus, Hühner im Hof davor
const YARD := {"sheep": Rect2(1.48, -1.45, 0.3, 3.0), "chicken": Rect2(-1.9, 1.75, 3.7, 0.75)}
const SIZE := {"sheep": 0.72, "chicken": 1.0}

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


## Bestand ändern (kaufen +1, schlachten -1).
func change(k: String, n: int) -> bool:
	var c := count(k) + n
	if c < 0 or c > KINDS[k].max:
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
		var b: float = h.get("b_" + k, 0.0) + (dt / float(d.brood) if n >= 2 and n < d.max else 0.0)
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
		while l.size() > count(k):
			var a: Dictionary = l.pop_back()
			a.node.queue_free()
		while l.size() < count(k):
			var body: Node3D = load(Animal.MODELS[k]).instantiate()
			add_child(body)
			var an := AnimUtil.setup(body, "animal")
			if k == "sheep":   # Kopf im Modell zur Seite gedreht: geradestellen (wie animal.gd)
				var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
				var fix := SkeletonModifier3D.new()
				fix.set_script(preload("res://scripts/head_fix.gd"))
				fix.turns = {"head": Animal.SHEEP_HEAD_TURN}
				sk.add_child(fix)
			var r: Rect2 = YARD[k]
			body.position = Vector3(randf_range(r.position.x, r.end.x), 0.0, r.position.y + r.size.y * (l.size() + 0.5) / float(KINDS[k].max))
			body.rotation.y = randf() * TAU
			l.append({"node": body, "anim": an, "goal": body.position, "wait": randf() * 4.0, "young": 1.0 if _first or l.is_empty() else 0.5, "graze": false})
	_first = false


func _wander(a: Dictionary, k: String, delta: float) -> void:
	var n: Node3D = a.node
	a.young = minf(1.0, a.young + delta / 600.0)
	n.scale = Vector3.ONE * float(SIZE[k]) * float(a.young)
	a.wait -= delta
	var to: Vector3 = a.goal - n.position
	to.y = 0.0
	if a.wait > 0.0:
		AnimUtil.loop(a.anim, "graze" if a.graze else "idle")
		return
	if to.length() < 0.08:
		a.wait = randf_range(3.0, 9.0)
		a.graze = randf() < 0.6
		if randf() < 0.12:
			Sfx.play("baa" if k == "sheep" else "cluck", n.global_position + Vector3.UP * 0.4, -9.0, 0.12, 0.0)
		var r: Rect2 = YARD[k]
		var g := Vector3(randf_range(r.position.x, r.end.x), 0, randf_range(r.position.y, r.end.y))
		for o in _shown[k]:   # nicht ineinander stellen
			if o != a and o.goal.distance_to(g) < (0.8 if k == "sheep" else 0.3):
				return
		a.goal = g
		return
	var d := to.normalized()
	n.position += d * minf(delta * (0.45 if k == "sheep" else 0.6), to.length())
	n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), 6.0 * delta)
	AnimUtil.loop(a.anim, "walk", 0.7)
