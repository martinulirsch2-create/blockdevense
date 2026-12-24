extends Node3D
## Wache des Königs an den großen Flussbrücken: Hauptmann, Fußsoldaten und Schützen auf festen Posten. Sie lassen jeden
## durch, der Frieden hält. Wer einen angreift, hat alle am Hals; erschlagene Soldaten kosten Osrics Gunst, eine ganze
## erschlagene Wache bringt am nächsten Tag seinen Straftrupp (tax.gd), und die neue Wache greift eine Weile von selbst an.
## Nur der Host denkt; der Stand liegt in tax.d.posts (je Brücke) und tax.d.wrath.

const NEAR := 115.0
const FAR := 160.0
const RELIEF := 5         # Tage, bis Gefallene ersetzt sind
const WRATH := 8          # so lange lässt er nach einer erschlagenen Wache niemanden durch
const SCORN := 4.0        # Gunst je gefallenem Soldaten
## Posten: Art, Ufer (-1 = Dorfseite), Abstand vom Brückenkopf (negativ = auf der Brücke), seitlich
const POSTS := [["royal_captain", -1, 6.0, 4.6], ["royal_man", -1, 3.4, -3.6], ["royal_man", -1, 3.4, 3.6], ["royal_archer", -1, -7.0, 2.3],
	["royal_man", 1, 3.4, -3.6], ["royal_man", 1, 3.4, 3.6], ["royal_man", 1, 6.0, -4.6], ["royal_archer", 1, -7.0, -2.3]]

var w: Node
var bridges: Array = []
var men: Array = []       # je Brücke {Posten: Soldat}
var _angry: Array = []    # je Brücke: kämpft gerade
var _told := {}
var _t := 0.0


func setup(world: Node) -> void:
	w = world
	bridges = w.road_bridges.filter(func(b): return b.has("w"))
	for b in bridges:
		men.append({})
		_angry.append(false)
		var n: Vector2 = (b.b - b.a).normalized()
		for e in [[b.a, -n], [b.b, n]]:   # Osrics Banner an beiden Köpfen
			for s in [-1.0, 1.0]:
				var p: Vector2 = e[0] + e[1] * 3.0 + n.orthogonal() * 5.2 * s
				var at := Vector3(p.x, w.ground_y(p.x, p.y) - 0.1, p.y)
				w._banner_pole(at)
				add_child(w._flag(Vector2(2.4, 1.3), w.tax.CLOTH, at + Vector3(0, 3.2, 0)))


func _post(i: int, k: int) -> Array:   # [Ort, Blickrichtung]
	var b: Dictionary = bridges[i]
	var q: Array = POSTS[k]
	var n: Vector2 = (b.b - b.a).normalized() * float(q[1])
	var p: Vector2 = (b.a if q[1] < 0 else b.b) + n * (q[2] + w.BRIDGE_OVER) + n.orthogonal() * q[3]
	return [Vector3(p.x, maxf(w.ground_y(p.x, p.y), w.bridge_y(p.x, p.y)), p.y), atan2(n.x, n.y)]


func _state(i: int) -> Dictionary:
	if not w.tax.d.posts.has(i):
		w.tax.d.posts[i] = {"dead": [], "back": -1}
	return w.tax.d.posts[i]


func wrath() -> bool:
	return w.day_count < w.tax.d.wrath


func _process(delta: float) -> void:
	_t -= delta
	if w == null or w.player == null or Net.is_client() or _t > 0.0:
		return
	_t = 0.25
	for i in bridges.size():
		var mid: Vector2 = (bridges[i].a + bridges[i].b) * 0.5
		var d := INF
		for p in w.players():
			d = minf(d, Vector2(p.global_position.x, p.global_position.z).distance_to(mid))
		if d < NEAR:
			_raise(i)
		elif d > FAR:
			for k in men[i]:
				if is_instance_valid(men[i][k]):
					men[i][k].remove_from_group("enemies")
					men[i][k].queue_free()
			men[i] = {}
			_angry[i] = false
		_watch(i, d)


func _raise(i: int) -> void:
	var st := _state(i)
	if not st.dead.is_empty() and w.day_count >= st.back:
		st.dead = []
	for k in POSTS.size():
		if st.dead.has(k) or men[i].has(k) and is_instance_valid(men[i][k]) and men[i][k].hp > 0:
			continue
		var at: Array = _post(i, k)
		var e = w._spawn_enemy(POSTS[k][0], at[0] + Vector3.UP * 0.3)
		e.guard = true
		e.home = at[0]
		e.sentry = POSTS[k][0] == "royal_archer"
		e.aggro_range = 0.0
		e.rotation.y = at[1]
		e.set_level(3 + w.day_count / 5)
		e.set_meta("royal", true)
		e.set_meta("post", at)
		e.killed.connect(func(_e): _slain(i, k))
		men[i][k] = e


func _watch(i: int, d: float) -> void:
	var up: Array = men[i].values().filter(func(e): return is_instance_valid(e) and e.hp > 0)
	if up.is_empty():
		return
	var hit := up.any(func(e): return e.alerted)
	for e in up:
		e.aggro_range = 26.0 if hit or wrath() else 0.0   # einer wird angegriffen: alle greifen zu den Waffen
		if hit and not _angry[i]:
			e.alerted = true
			e.provoked = 12.0
		if not e.alerted and Vector2(e.global_position.x - e.home.x, e.global_position.z - e.home.z).length() < 0.9:
			e.rotation.y = lerp_angle(e.rotation.y, e.get_meta("post")[1], 0.35)
	if hit and not _angry[i]:
		Game.alert_all("The bridge guard takes up arms!")
	_angry[i] = hit
	if d < 30.0 and not hit and not _told.has(i):
		_told[i] = true
		if wrath():
			Game.alert_all("The bridge guard has orders to let nobody from your village cross!")
		else:
			Game.notify_all("The king's soldiers guard this bridge. They let you pass as long as you keep the peace.")


func _slain(i: int, k: int) -> void:
	var tax: Node = w.tax
	var st := _state(i)
	if st.dead.is_empty():
		Game.alert_all("A soldier of the king is dead. Osric will hear of it!")
		w.diplo._note(w.diplo.CROWN, "You killed his bridge guards")
	st.dead.append(k)
	st.back = w.day_count + RELIEF
	tax.d.favour = maxf(0.0, tax.d.favour - SCORN)
	tax.d.streak = 0
	if st.dead.size() == POSTS.size():
		tax.d.wrath = w.day_count + WRATH
		_told = {}
		var rides: bool = Game.rule("tax") > 0.0 and tax.d.army < 0
		if rides:
			tax.d.strikes += 1
			tax.d.army = w.day_count + 1
			tax.d.sent = false
			tax.d.debt = tax.d.owed.duplicate()
		Game.letter_all("Blood on my bridge", "I put my soldiers on that bridge so that everyone may cross the river in peace. You killed them to the last man.\n\nYou have lost my favour. %s" % (
			"Tomorrow %d of my soldiers march on your village, and the new guard has orders to let none of you pass." % tax.army_size() if rides else "The new guard has orders to let none of you pass."), tax.KING, tax.SEAL)
	tax._share()
