extends RefCounted
## Was die Trupps einer Nacht wollen und von wo sie kommen: Ratten zieht es zu den Vorräten, Wölfe zum Vieh, Orks zu den Häusern,
## den Bergclan zu den Mauern, den Kriegstrupp zu den Geschützen. Der stärkste Trupp sucht sich die schwächste Seite des Dorfs.
## Der Host entscheidet; der Wachturm zeigt den Plan ab dem Nachmittag auf der Karte (hud.gd _draw_wave_plan).

const WANTS := {"rats": "food", "wolves": "herd", "frost": "herd", "orcs": "homes", "warband": "guns", "mountain": "walls"}
const TEXT := {"food": "after your food", "herd": "after your animals", "homes": "after your houses", "guns": "after your towers and guns",
	"walls": "wants to break your walls", "": "marches on the beacon"}
const DULL := ["skeleton", "skeleton_small", "spider", "scorpion"]   # ohne Verstand: laufen auch dorthin, wo schon viele gefallen sind
const IDS := {"stores": ["storage"], "food": ["food_storage"], "homes": ["hut", "house", "big_house"], "guns": ["ballista", "wall_crossbow", "catapult", "cannon", "archer_tower"],
	"walls": ["stone_wall", "rampart", "palisade", "gate", "stone_gate", "drawbridge"]}
const HITS := {"stores": 4, "food": 3, "herd": 3, "homes": 6, "guns": 8, "walls": 8}   # so oft schlägt jeder dort zu, dann zieht er zum Signalfeuer weiter
const FROM := 2           # ab dieser Nacht haben sie eigene Ziele
const WEAK_FROM := 4      # ab dieser Nacht kennen sie die schwächste Seite
const SPY_HOUR := 15.0    # ab hier sieht der Wachturm sie kommen
const PAIR := 2           # so viele Tiere bleiben immer übrig: ein Rudel löscht keinen Hof aus
const REACH := 75.0       # was weiter vom Signalfeuer weg steht, gehört nicht zum Dorf

var w: Node
var shown := []           # Plan der kommenden Nacht, sobald ein Wachturm ihn gesehen hat: [{name, want, a, tier}] (auch bei Mitspielern)
var lost := {}            # Verluste dieser Nacht: Bauwerk-id -> Anzahl, "food", "animals"
var gaps := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])   # zerstörte Bauwerke je Himmelsrichtung
var _plan := []
var _plan_n := -1


## Trupps der Nacht n in der Reihenfolge, in der sie kommen, mit Ziel und Richtung (steht fest, sobald einmal gefragt wurde).
func plan(n: int) -> Array:
	if _plan_n == n:
		return _plan
	_plan_n = n
	_plan = []
	var r := RandomNumberGenerator.new()
	r.seed = hash([w.world_seed, "sides", n])
	var ids: Array = w.wave_themes(n)
	var a0 := r.randf() * TAU
	var strong := 0
	for i in ids.size():   # rundum verteilt, nacheinander möglichst von gegenüber
		var idx: int = [0, 2, 1, 3][i] if ids.size() == 4 else i
		_plan.append({"name": w.TROOPS[ids[i]].name, "want": WANTS.get(ids[i], "") if n >= FROM else "", "tier": w.TROOPS[ids[i]].tier,
			"a": a0 + TAU * idx / ids.size() + (r.randf_range(-0.35, 0.35) if i > 0 else 0.0)})
		if _plan[i].tier > _plan[strong].tier:
			strong = i
	var weak := weakest() if n >= WEAK_FROM else -1.0
	if weak >= 0.0:
		var turn: float = weak - _plan[strong].a
		for t in _plan:
			t.a += turn
		if _plan.size() > 1 and w.diplo.traitor() >= 0:   # verraten: ein zweiter Trupp kommt dicht daneben, statt von gegenüber
			_plan[0 if strong != 0 else 1].a = weak + 0.45
	return _plan


## Richtung (Winkel) mit der dünnsten Verteidigung, -1 ohne jede Verteidigung.
func weakest() -> float:
	var side := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
	var sum := 0.0
	for s in w.get_tree().get_nodes_in_group("structures"):
		var at := Vector2(s.global_position.x, s.global_position.z)
		if s.hp <= 0 or s.has_meta("rival") or at.length() < 6.0 or at.length() > REACH:
			continue
		var worth: float = s.hp * (4.0 if s.id in IDS.guns else (1.0 if s.id in IDS.walls or s.id == "round_tower" else 0.0))
		side[_side(at)] += worth
		sum += worth
	if sum <= 0.0:
		return -1.0
	var best := 0
	var low := INF
	for i in 8:
		var v: float = side[i] + 0.5 * (side[(i + 1) % 8] + side[(i + 7) % 8])
		if v < low:
			low = v
			best = i
	return TAU * best / 8.0


static func _side(at: Vector2) -> int:
	return posmod(roundi(at.angle() / (TAU / 8.0)), 8)


## Nachmittags (Host): der Ausguck sieht die Lagerfeuer der Trupps, ab jetzt steht der Plan auf der Karte.
func spy() -> void:
	var friend: int = w.diplo.scout_for_us()
	if Net.is_client() or w.nights.tonight() == "calm" or w.story.ending == "burn" or w.get_tree().get_nodes_in_group("watchtowers").is_empty() and friend < 0:
		return
	show_plan(plan(w.wave + 1))
	w.net_send("wplan", [shown])
	if w.get_tree().get_nodes_in_group("watchtowers").is_empty():
		Game.notify_all("A rider of the %s warns you of tonight's enemies – see the map (M)" % w.diplo.who(friend))
	else:
		Game.notify_all("The lookout has spotted tonight's enemies – see the map (M)")
	if w.wave + 1 >= WEAK_FROM and shown.size() > 1 and w.diplo.traitor() >= 0:
		Game.notify_all("The %s has told them where your defence is weakest" % w.diplo.who(w.diplo.traitor()))
	if w.nav_dread.values().any(func(v): return v >= 4.0):
		Game.notify_all("They have learned: they will avoid the places where many of them fell")


func show_plan(p: Array) -> void:
	shown = p


## Geladen: gilt der Plan noch für die kommende Nacht, bleibt er so, wie der Wachturm ihn gemeldet hat.
func resume(p: Array) -> void:
	shown = p
	if not p.is_empty() and w.hour >= 12.0:
		_plan = p
		_plan_n = w.wave + 1


# ------------------------------------------------------------ Unterwegs
## Zwei von drei Fußkämpfern des Trupps haben das Ziel im Kopf, der Rest zieht gleich zum Signalfeuer.
func send(e: Node, want: String, i: int) -> void:
	if want == "" or i % 3 == 2 or e.STATS[e.kind].get("ranged", false) or e.kind in w.LEADERS or e.mount:   # Reiter jagen, wer draußen ist
		return
	e.raid = want
	e.raid_left = HITS[want]


## Wohin will er? null = es gibt nichts (mehr) zu holen.
func target(e: Node) -> Node3D:
	if e.raid_at != null and is_instance_valid(e.raid_at) and e.raid_at.hp > 0:
		return e.raid_at
	var best: Node3D = null
	var bd := INF
	for s in _goals(e.raid):
		var at: Vector3 = s.global_position
		if s.hp <= 0 or s.has_meta("rival") or Vector2(at.x, at.z).length() > REACH or at.y > w.ground_y(at.x, at.z) + 2.0:   # oben auf der Mauer kommt er nicht hin
			continue
		var d: float = at.distance_squared_to(e.global_position)
		if d < bd:
			bd = d
			best = s
	e.raid_at = best
	return best


func _goals(want: String) -> Array:
	if want == "herd":
		return w.get_tree().get_nodes_in_group("pens").filter(func(p): return _animals(p.get_meta("stock")) > PAIR).map(func(p): return p.get_meta("stock").farm)
	return w.get_tree().get_nodes_in_group("structures").filter(func(s): return s.id in IDS[want])


func _animals(stock: Node) -> int:
	return stock.count("chicken") + stock.count("sheep")


## Er hat an seinem Ziel zugeschlagen: je Biss fehlt ein Stück Nahrung, je Wolf am Ende ein Tier.
func bite(e: Node, s: Node) -> void:
	e.raid_left -= 1
	if e.raid in ["food", "stores"] and s.inv != null and not s.inv.ids().is_empty():
		var id: String = s.inv.ids().pick_random()
		if e.has_meta("rival"):   # Männer der Könige packen ein und tragen es heim: wer sie erwischt, bekommt es zurück
			var bag: Dictionary = e.get_meta("bag", {})
			bag[id] = bag.get(id, 0) + s.inv.take(id, 3)
			e.set_meta("bag", bag)
		else:
			lost["food"] = lost.get("food", 0) + s.inv.take(id, 1)
	elif e.raid == "herd" and e.raid_left <= 0:
		for p in w.get_tree().get_nodes_in_group("pens"):
			var stock: Node = p.get_meta("stock")
			if stock.farm == s and _animals(stock) > PAIR and stock.change("chicken" if stock.count("chicken") > 0 else "sheep", -1):
				lost["animals"] = lost.get("animals", 0) + 1
	if e.raid_left <= 0:
		e.raid = ""
		if e.has_meta("bag"):
			e.set_meta("back", true)


# ------------------------------------------------------------ Morgens
func broken(s: Node) -> void:
	if s.id in IDS.walls and not Net.is_client():   # Bresche: wer in der Nähe ist, plant sofort neu und strömt hindurch
		for e in w.get_tree().get_nodes_in_group("wave_foes"):
			if e.global_position.distance_squared_to(s.global_position) < 900.0:
				e.path_t = minf(e.path_t, randf() * 0.8)
	if s.hp <= 0 and w.hour < 6.0 and not s.has_meta("rival") and not Net.is_client():
		lost[s.id] = lost.get(s.id, 0) + 1
		gaps[_side(Vector2(s.global_position.x, s.global_position.z))] += 1


## 6 Uhr (Host): was die Nacht gekostet hat und wo die Verteidigung nachgab.
func dawn() -> void:
	shown = []
	w.net_send("wplan", [[]])
	for c in w.nav_dread.keys():   # die Erinnerung verblasst
		w.nav_dread[c] *= 0.6
		if w.nav_dread[c] < 0.5:
			w.nav_dread.erase(c)
	var parts := []
	for k in lost:
		if k in ["food", "animals"]:
			continue
		parts.append("%d %s" % [lost[k], w.tr(Game.BLUEPRINTS[k].name)])
	if not parts.is_empty():
		Game.notify_all("Destroyed in the night: %s" % ", ".join(parts.slice(0, 5)))
	if lost.get("food", 0) > 0:
		Game.notify_all("The rats ate %d of your food" % lost.food)
	if lost.get("animals", 0) > 0:
		Game.notify_all("The wolves took %d of your animals" % lost.animals)
	var worst := 0
	for i in 8:
		if gaps[i] > gaps[worst]:
			worst = i
	if gaps[worst] >= 3:
		var deg := fposmod(rad_to_deg(TAU * worst / 8.0) + 90.0, 360.0)
		Game.notify_all("Your defence gave way in the %s" % w.tr(w.DIR_NAMES[roundi(deg / 45.0) % 8]))
	if lost.is_empty() and w.wave > 0:
		Game.notify_all("Nothing was lost in the night")
	lost = {}
	gaps.fill(0)
