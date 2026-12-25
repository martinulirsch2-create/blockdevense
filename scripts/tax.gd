extends Node3D
## Die Abgaben an den König jenseits der Karte. Ab der Stufe "Village" kommt ein Brief, dann alle paar Tage der Steuereintreiber
## mit zwei Wachen (collector.gd) und verlangt Gold und Rohstoffe. Der Host entscheidet, alle sehen denselben Stand (d).
##  - Zahlen ohne Aufschub bringt Gunst (unsichtbar). Ab genug Gunst bietet der König Truppen oder Waren an; annehmen kostet
##    Gunst, höflich ablehnen lässt sie weiter wachsen und das nächste Angebot wird größer.
##  - Weigern oder wegbleiben: am nächsten Tag marschiert eine Strafexpedition, jedes Mal größer. Hält sie sich bis zum Abend,
##    holt sie sich das Geschuldete aus den Lagern. Drei abgewehrte Züge: der König gibt auf, das Dorf ist frei.

const LEVEL := 3                 # Lagerstufe, ab der der König schreibt
const EVERY := 4                 # Tage zwischen zwei Besuchen
const ARRIVE := 9.0              # erscheint am Rand
const LEAVE := 17.0              # geht, ob bezahlt oder nicht
const HOME := 18.0               # Soldaten ziehen ab
const MARCH := 9.5               # Strafexpedition bricht auf
const KING := "King Osric of Eldmoor"
const SEAL := Color(0.36, 0.1, 0.4)
const CLOTH := Color(0.3, 0.08, 0.36)   # Farbe des Königs: Purpur
const LATE := 0.2                # Aufschlag für einen Tag Aufschub
const ARMIES := [0.8, 1.1, 1.4]  # Größe der Strafexpedition, gemessen am üblichen Überfall eines fremden Königs (rival.band)
const FREE_AFTER := 3            # so viele abgewehrte Züge bis zur Freiheit
## Was der König außer Gold verlangt: [Ware, Grundmenge, immer möglich]. Sonst nur, was in den Lagern vorkommt.
const GOODS := [["wood", 40, true], ["stone", 40, true], ["plank", 24, false], ["stone_brick", 20, false], ["bread", 8, true], ["wheat", 20, false],
	["hide", 8, false], ["iron", 6, false], ["cooked_meat", 8, false], ["coal", 16, false], ["wool", 6, false], ["flour", 10, false]]
## Angebote nach Gunst: ab so viel Gunst, Preis in Gunst, Soldaten, Tage, Waren
const OFFERS := [
	{"from": 4.0, "price": 4.0, "men": 4, "days": 3, "goods": {"wood": 80, "stone": 80, "iron": 10}},
	{"from": 9.0, "price": 8.0, "men": 6, "days": 4, "goods": {"plank": 60, "stone_brick": 60, "iron": 25}},
	{"from": 15.0, "price": 12.0, "men": 10, "days": 5, "goods": {"iron": 50, "silver_bar": 10, "copper_bar": 20}, "gold": 800},
]
const DECLINE := 3.0             # Gunst für ein höflich abgelehntes Angebot
const NAMES := ["Alaric", "Bertram", "Cedric", "Edmund", "Godfrey", "Hugo", "Leofric", "Osbert", "Roland", "Wystan"]

var w: Node
## on = Brief ist da, next = Tag des nächsten Besuchs, owed = Forderung, state = "" | "here" | "paid" | "late" | "refused",
## streak = pünktliche Zahlungen in Folge, strikes = Weigerungen, beaten = abgewehrte Züge, army = Tag des Zugs (-1 = keiner)
var d := {"on": false, "next": 0, "visits": 0, "owed": {}, "told": false, "state": "", "late": false, "favour": 0.0, "streak": 0, "strikes": 0,
	"beaten": 0, "raid": -9, "free": false, "army": -1, "sent": false, "debt": {}, "offer": -1, "path": PackedVector2Array(), "leave": LEAVE,
	"posts": {}, "wrath": -1}   # Brückenwachen (bridge_guard.gd)
var men := []                    # die Soldaten der laufenden Strafexpedition (nur Host)
var _t := 0.0
var _busy := false


func save() -> Dictionary:
	return d.duplicate(true)


func load_state(s: Dictionary) -> void:
	d.merge(s, true)
	if d.sent and d.debt.is_empty():   # sie hatten ihr Teil schon und waren auf dem Heimweg: nicht noch einmal
		d.army = -1
		d.sent = false
	d.sent = false if d.army >= w.day_count else d.sent
	Game.quest_changed.emit()


func _share() -> void:
	w.net_send("tax", [d.duplicate(true)])
	Game.quest_changed.emit()


func waiting() -> bool:
	return d.state == "here" and w.day_count == d.next and w.hour >= ARRIVE and w.hour < LEAVE


## Heute kommt der Eintreiber oder der Straftrupp: dann bleiben die fremden Könige daheim (rival.gd).
func busy() -> bool:
	return d.on and Game.rule("tax") > 0.0 and w.day_count == d.next or d.army == w.day_count or not men.is_empty()


## Wer zweimal in Folge pünktlich zahlt, steht unter dem Schutz des Königs: die fremden Könige greifen seltener an.
func protects() -> bool:
	return d.on and d.streak >= 2


## Host: ein fremder König ist gefallen. Er war dem König abtrünnig, das bringt Gunst und halbiert die nächste Forderung.
func rival_fell(who: String, dear := false) -> void:
	if not d.on or Net.is_client() or Game.rule("tax") <= 0.0:
		return
	if dear:   # sein Liebling: das rächt er sofort
		d.favour = 0.0
		d.streak = 0
		d.strikes += 1
		d.army = w.day_count + 1
		d.sent = false
		d.debt = d.owed.duplicate()
		Game.letter_all("You killed my friend", "The %s held my stirrup when I was crowned. Now I hear that his fire is cold, and that it was you.\n\nTomorrow %d of my soldiers come to thank you." % [who, army_size()], KING, SEAL)
		_share()
		return
	d.favour += 3.0
	d.strikes = maxi(0, d.strikes - 1)
	for k in d.owed:
		d.owed[k] = maxi(1, d.owed[k] / 2)
	Game.letter_all("One traitor less", "The %s swore me an oath once and broke it. I hear his fire is cold now, and that it was you.\n\nI do not forget such things. This time my collector asks only half." % who, KING, SEAL)
	_share()


## Host: der König wird auf das Dorf aufmerksam (erster Brief, Eintreiber in zwei Tagen).
func begin() -> void:
	if d.on or d.free or Game.rule("tax") <= 0.0:
		return
	d.on = true
	d.next = w.day_count + 2
	d.told = false
	_demand()
	Game.letter_all("By order of the king", "To the keeper of the ninth fire,\n\nyour village has walls, wells and a market, and it stands on my land. From this day on you owe the crown its due.\n\nMy collector comes in two days, at nine in the morning. He will ask for gold and goods. Pay him, and you stand under my protection. Refuse, and you will meet my soldiers.",
		KING, SEAL)
	_share()


func _process(delta: float) -> void:
	if w == null or w.player == null:
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	_figure()
	if Net.is_client() or w.game_over:
		return
	_army()
	_guests()
	if d.free or Game.rule("tax") <= 0.0:
		return
	if not d.on:
		if Game.camp_level >= LEVEL and w.hour >= 8.0 and w.hour < 19.0 and Game.intro_done():
			begin()
		return
	if w.day_count > d.next:   # Besuch verschlafen (Zeitsprung, alter Stand): neu ansetzen
		d.next = w.day_count + 1
		d.state = ""
		_share()
	if w.day_count == d.next - 1 and w.hour >= 8.0 and not d.told:
		d.told = true
		Game.letter_all("What you owe the crown", "The collector arrives tomorrow at nine and waits by your fire until five in the afternoon.\n\nHave this ready:\n%s\n\nHe takes it from your storages and your own pack." % Game.cost_text(d.owed), KING, SEAL)
		_share()
	if w.day_count != d.next:
		return
	if w.hour >= ARRIVE - 0.5 and w.hour < LEAVE and d.state == "" and not _busy:
		_arrive()
	elif d.state == "here" and w.hour >= LEAVE:
		_refused(true)
	elif d.state in ["paid", "refused", "late"] and w.hour >= HOME:
		_after()


# ------------------------------------------------------------ Forderung
func _rng(salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([w.world_seed, "tax", d.visits, salt])
	return r


## Gold und zwei bis drei Waren, wächst mit Lagerstufe und Besuchen; treue Zahler zahlen etwas weniger.
func _demand() -> void:
	var r := _rng(1)
	var k: float = Game.rule("tax") * (1.0 + 0.12 * mini(d.visits, 12)) * (1.0 + 0.35 * maxi(0, Game.camp_level - LEVEL)) * (0.9 if d.streak >= 3 else 1.0)
	d.owed = {"gold": _round(90.0 * k)}
	var cold: bool = w.season_index() >= 2   # Herbst und Winter: Holz und Kohle braucht das Dorf selbst zum Heizen
	var pool := GOODS.filter(func(g): return (g[2] or stock(g[0]) > 0) and not (cold and g[0] in ["wood", "coal"]))
	for i in 2 if Game.camp_level <= LEVEL else 3:
		if pool.is_empty():
			break
		var g: Array = pool.pop_at(r.randi() % pool.size())
		d.owed[g[0]] = _round(g[1] * k * r.randf_range(0.85, 1.15))


static func _round(x: float) -> int:
	return maxi(1, roundi(x / 5.0) * 5 if x >= 20.0 else roundi(x))


## So viel liegt in allen Lagern (Kasse bei Gold).
func stock(id: String) -> int:
	if id == "gold":
		return Game.money
	var n := 0
	for s in _stores():
		n += s.inv.count(id)
	return n


func _stores() -> Array:
	return (get_tree().get_nodes_in_group("storages") + get_tree().get_nodes_in_group("food_storages")).filter(func(s): return s.hp > 0 and s.inv != null and not s.has_meta("rival"))


## Lager und eigener Rucksack zusammen.
func have(id: String) -> int:
	return Game.money if id == "gold" else stock(id) + Game.count(id)


func can_pay() -> bool:
	return d.owed.keys().all(func(k): return have(k) >= d.owed[k])


## Nimmt die Waren: erst aus den Lagern, dann aus dem Rucksack dieses Spielers. Fehlt etwas, bleibt es offen.
func _take(what: Dictionary, own := true) -> void:
	var used := {}
	for k in what:
		if k == "gold":
			Game.add_money(-mini(Game.money, what[k]))
			continue
		var left: int = what[k]
		for s in _stores():
			var got: int = s.inv.take(k, mini(left, s.inv.count(k)))
			if got > 0:
				used[s] = true
				left -= got
		if own and left > 0:
			Game.remove_items({k: mini(left, Game.count(k))})
	for s in used:
		w.refresh_store(s)
		w.net_store(s)


# ------------------------------------------------------------ Besuch
## Der Weg führt vom Handelsweg ans Feuer; der Host sucht ihn einmal und teilt ihn mit.
func _arrive() -> void:
	_busy = true
	var a := _gate()
	var start := Vector3(a.x, w.ground_y(a.x, a.y) + 0.1, a.y)
	var side := a.normalized() * 4.6
	var way: Array = await w.find_path_sliced(start, Vector3(side.x, w.CAMP_H, side.y), 1.2)
	_busy = false
	var pts := PackedVector2Array([a])
	for p in way:
		pts.append(Vector2(p.x, p.z))
	if pts.size() < 3:   # kein Weg (eingemauert): er wartet draußen
		pts.append(a * 0.97)
	d.path = smooth(pts)
	d.state = "here"
	d.leave = LEAVE
	d.offer = -1
	Game.alert_all("The king's tax collector is on his way to your fire")
	_share()


## Punkt am Rand, von dem die Leute des Königs kommen: der Handelsweg, der dem Lager am nächsten liegt.
func _gate() -> Vector2:
	var best := Vector2(80, 0)
	var bd := INF
	for rt in w.caravan_routes:
		for p: Vector2 in rt.p1 + rt.p2:
			var q := absf(p.length() - 82.0)
			if q < bd:
				bd = q
				best = p
	return best if best.length() < 105.0 else best.normalized() * 95.0


static func smooth(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var s := Vector2.ZERO
		var n := 0
		for k in range(maxi(0, i - 2), mini(pts.size(), i + 3)):
			s += pts[k]
			n += 1
		out.append(s / n)
	out.append(pts[-1])
	return out


func _figure() -> void:
	var c := get_node_or_null("Collector")
	var want: bool = d.state != "" and w.day_count == d.next and d.path.size() >= 2 and w.hour >= ARRIVE and w.hour < d.leave + 3.0
	if want and c == null:
		c = preload("res://scripts/collector.gd").new()
		c.name = "Collector"
		c.tax = self
		add_child(c)
	elif c and (not want or c.gone()):
		if c.gone() and want:
			return   # steht unsichtbar am Rand, bis der Tag vorbei ist
		c.queue_free()


## Ein Spieler hat sich entschieden: "pay", "late", "refuse", "troops", "goods", "decline". Bezahlt wird beim Spieler selbst.
func choose(what: String) -> void:
	if what == "pay":
		if not waiting() or not can_pay():
			return
		_take(d.owed)
	if Net.is_client():
		d.state = {"pay": "paid", "late": "late", "refuse": "refused"}.get(what, d.state)   # nicht zweimal zahlen, bis der Host antwortet
		w.net_send("taxdo", [what])
		return
	act(what, w.player.global_position)


## Host: die Entscheidung gilt. (shortcut: zahlen zwei Mitspieler im selben Augenblick, zahlt das Dorf doppelt)
func act(what: String, at := Vector3.INF) -> void:
	match what:
		"pay":
			if waiting():
				_paid()
		"late":
			if waiting() and not d.late:
				d.state = "late"
				d.streak = 0
				d.favour = maxf(0.0, d.favour - 1.0)
				d.leave = w.hour + 0.15
				Game.notify_all("The collector will be back tomorrow and wants a fifth more")
				_share()
		"refuse":
			if waiting():
				_refused(false)
		"troops", "goods", "decline":
			if d.offer >= 0:
				_offer(what, at)


func _paid() -> void:
	d.state = "paid"
	d.wrath = -1
	d.strikes = maxi(0, d.strikes - 1)
	if d.late:
		d.streak = 0
	else:
		d.streak += 1
		d.favour += minf(d.streak, 3.0)
	var tier := -1
	for i in OFFERS.size():
		if d.favour >= OFFERS[i].from:
			tier = i
	d.offer = tier if not d.late else -1
	d.leave = LEAVE if d.offer >= 0 else w.hour + 0.15
	Game.notify_all("The taxes are paid" if d.streak < 2 else ("The taxes are paid. You stand under the king's protection, his enemies come less often" if d.streak == 2 else "The taxes are paid. The king hears good things about you"))
	_share()


func _offer(what: String, at: Vector3) -> void:
	var o: Dictionary = OFFERS[d.offer]
	d.offer = -1
	d.leave = w.hour + 0.15
	if what == "decline":
		d.favour += DECLINE
		Game.notify_all("The king is impressed by your pride")
	else:
		d.favour = maxf(0.0, d.favour - o.price)
		if what == "troops":
			for i in o.men:
				_guest(i, w.day_count + o.days)
			Game.announce_all("The king's men\n%d soldiers of the king guard your village for %d days." % [o.men, o.days])
		else:
			var c := get_node_or_null("Collector")
			w.drop_items((c.global_position if c else at) + Vector3.UP * 0.6, o.goods)
			if o.has("gold"):
				Game.add_money(o.gold)
			Game.notify_all("The king sends: %s" % Game.cost_text(o.goods.merged({"gold": o.gold}) if o.has("gold") else o.goods))
	_share()


## Nach dem Besuch: der nächste Termin.
func _after() -> void:
	if d.state == "late":
		d.next = w.day_count + 1
		d.late = true
		for k in d.owed:
			d.owed[k] = ceili(d.owed[k] * (1.0 + LATE))
	else:
		d.visits += 1
		d.late = false
		d.next = w.day_count + EVERY
		_demand()
	d.told = d.state == "late"
	d.state = ""
	d.offer = -1
	_share()


# ------------------------------------------------------------ Strafe
## Größe des Zugs nach der nächsten Weigerung (Warnung im Fenster).
func army_next() -> int:
	return army_size(1)


func army_size(more := 0) -> int:
	return maxi(4, roundi(ARMIES[clampi(d.strikes - 1 + more, 0, ARMIES.size() - 1)] * w.rivals.band()))


func _refused(slept: bool) -> void:
	d.state = "refused"
	d.streak = 0
	d.favour = 0.0
	d.strikes += 1
	d.army = w.day_count + 1
	d.sent = false
	d.debt = d.owed.duplicate()
	d.leave = LEAVE if slept else w.hour + 0.15
	if not guests().is_empty():   # seine Soldaten nimmt er gleich wieder mit
		Game.notify_all("The king calls his soldiers home!")
	for g in guests():
		g.leave_camp()
	Game.letter_all("You will regret this", "%s\n\nTomorrow morning %d of my soldiers march on your village from %s. If they still stand by evening, they take what is mine from your storages." % [
		"My collector waited until five and went home with an empty purse." if slept else "My collector returned with an empty purse and your insolent words.", army_size(), side()], KING, SEAL)
	Game.alert_all("The king sends soldiers! They arrive tomorrow morning")
	_share()


## Himmelsrichtung, aus der sie kommen.
func side() -> String:
	var t: String = w.dir_text(_gate())
	return "the " + t.get_slice(" m ", 1).get_slice(" of ", 0)


func _army() -> void:
	men = men.filter(func(e): return is_instance_valid(e) and e.hp > 0 and not e.is_queued_for_deletion())
	if d.army < 0:
		return
	if not d.sent:
		if w.day_count > d.army:   # verpasst (Welle, alter Stand): dann am nächsten Tag
			d.army = w.day_count
		if w.day_count == d.army and w.hour >= MARCH and w.hour < HOME - 3.0 and not w.wave_near and not w.rivals.marching() and w.story.finale == "":
			_send()
		elif w.day_count == d.army and w.hour >= HOME - 3.0:
			d.army += 1
		return
	if men.is_empty():
		d.army = -1
		_beaten()
		return
	var fire: Node = w.get_node("Camp/Totem")   # sie wollen ihr Gold, nicht das Dorf auslöschen: brennt das Feuer nur noch schwach, ist es genug
	if w.hour < HOME and w.day_count == d.army and fire.hp > fire.max_hp * 0.35 and not men[0].has_meta("back"):
		return
	if not men[0].has_meta("back"):
		_seize()
		for e in men:
			e.set_meta("back", true)
	for e in men:
		if Vector2(e.global_position.x, e.global_position.z).length() > 78.0 or w.hour >= 22.5 or w.day_count > d.army:
			e.remove_from_group("enemies")
			e.queue_free()
	if men.all(func(e): return e.is_queued_for_deletion()):
		men = []
		d.army = -1
		d.sent = false
		_share()


func _send() -> void:
	d.sent = true
	d.raid = w.day_count
	var a := _gate()
	var fwd := a.normalized()
	var n := army_size()
	for i in n:
		var kind := "royal_captain" if i == 0 and n >= 5 else ("royal_archer" if i % 4 == 3 else "royal_man")
		var p := a + fwd * (i / 5 * 1.8) + fwd.orthogonal() * (i % 5 - 2) * 1.7
		var e = w._spawn_enemy(kind, Vector3(p.x, w.ground_y(p.x, p.y) + 0.5, p.y))
		e.set_level(d.strikes + w.day_count / 6)
		e.set_meta("royal", true)
		if kind == "royal_captain" or kind == "royal_man" and i % 5 == 2 and n >= 5:   # Hauptmann und Flügelleute zu Pferd
			e.set_mount(3)
		men.append(e)
	Game.announce_all("The king's soldiers are here!\nThey come from %s to collect what you owe." % side())
	_share()


## Ziel der Soldaten ohne Gegner (enemy.gd): am Abend heim zur Straße.
func goal(e: Node, _delta: float) -> Vector3:
	if e.has_meta("post"):   # Brückenwache: zurück auf den Posten
		return e.home
	var h := _gate()
	return Vector3(h.x, w.ground_y(h.x, h.y), h.y)


func _seize() -> void:
	var got := {}
	for k in d.debt:
		got[k] = mini(d.debt[k], stock(k))
	d.debt = {}
	_take(got, false)
	var full: Dictionary = {}
	for k in got:
		if got[k] > 0:
			full[k] = got[k]
	Game.letter_all("The debt is settled", "My soldiers took what was owed:\n%s\n\nIt would have been cheaper to pay. My collector will come again." % (Game.cost_text(full) if not full.is_empty() else "nothing, for there was nothing left"), KING, SEAL)
	Game.alert_all("The king's soldiers plunder your storages!")


func _beaten() -> void:
	d.beaten += 1
	d.sent = false
	if d.beaten >= FREE_AFTER:
		d.free = true
		d.on = false
		Game.letter_all("Keep your village", "Three times I sent my soldiers, and three times nobody came back.\n\nI will not lose a kingdom over wood and wool. Keep your fire, your walls and your gold. You owe the crown nothing any more.", KING, SEAL)
		Game.announce_all("Free!\nThe king gives up his claim. No collector will ever come again.")
		Game.unlock_achievement("taxfree")
		w.net_send("ach", ["taxfree"])
	else:
		Game.letter_all("This is not over", "You have slain my soldiers. I have more of them than you have arrows.\n\nMy collector keeps coming. Next time, think of your people before you answer him.", KING, SEAL)
		Game.announce_all("The king's soldiers are defeated!")
	_share()


# ------------------------------------------------------------ Geliehene Soldaten
## house: 0 = Osrics Soldaten, 1 und 2 = Krieger der verbündeten Könige (diplomacy.gd)
func guests(house := 0) -> Array:
	return get_tree().get_nodes_in_group("workers").filter(func(x): return x.guest() > 0 and int(x.stats.get("house", 0)) == house)


func _guest(i: int, until: int, house := 0) -> Node:
	var g: Node = w.spawn_worker("Sir %s" % NAMES[i % NAMES.size()] if house == 0 else w.diplo.KNIGHTS[house - 1][i], {"guest": until, "fight": 8, "house": house}, true)
	g.set_job("warrior", true)
	g.gear.weapon = "iron_sword"
	g._refresh_gear()
	var c := get_node_or_null("Collector")
	if c and house == 0:
		var a := TAU * i / 8.0
		g.global_position = c.global_position + Vector3(cos(a), 0.3, sin(a)) * 1.8
	return g


func _guests() -> void:
	for house in 5:
		var due := guests(house).filter(func(g): return w.day_count > g.guest() or w.day_count == g.guest() and w.hour >= 12.0)
		for g in due:
			g.leave_camp()
		if not due.is_empty():
			Game.announce_all("The king's men march home\nTheir service in your village is over." if house == 0 else "Your allies march home\nTheir service in your village is over.")
