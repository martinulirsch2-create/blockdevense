extends Node
## Heizen: die Arbeiter verfeuern Holz oder Kohle aus dem Werkstofflager. Kohle hält viermal so lange wie Holz.
## Im Winter ist es nötig (ohne Wärme sinkt die Zufriedenheit auf 0 und sie gehen), sonst macht es sie zufriedener.

const VALUE := {"coal": 4.0, "wood": 1.0}      # Wärme je Stück; Kohle wird zuerst genommen
const NEED := [2.0, 1.0, 2.0, 6.0]             # Wärme je Arbeiter und Tag: Frühling, Sommer, Herbst, Winter
const BONUS := [5, 3, 5, 6]                    # Zufriedenheit, wenn geheizt ist
const MALUS := [-5, -2, -6, -10]
const MODES := ["Wood and coal", "Coal only", "Off"]
const FREEZE_H := 3.0                          # so viele Stunden ohne Wärme, dann frieren sie im Winter

var w: Node
var mode := 0
var fuel := 0.0      # Wärme, die gerade noch brennt
var warm := true
var cold_h := 0.0
var _hour := -1.0
var _t := 0.0
var _warn := 0.0
var _sent := []


func _process(delta: float) -> void:
	_warn -= delta
	_t -= delta
	if _t > 0.0 or w == null or w.player == null or Net.is_client():
		return
	_t = 1.0
	var n := get_tree().get_nodes_in_group("workers").size()
	if _hour < 0.0:
		_hour = w.hour
	var dh := fposmod(w.hour - _hour, 24.0)
	_hour = w.hour
	if dh > 3.0:   # Uhr verstellt (Laden): nicht nachrechnen
		dh = 0.0
	if n > 0:
		burn(n * float(NEED[w.season_index()]) / 24.0 * dh)
		cold_h = 0.0 if warm else cold_h + dh
		if freezing() and _warn <= 0.0:
			_warn = 60.0
			Game.alert_all("Your workers are freezing! They need wood or coal in the Material Storage.")
	var s := [mode, snappedf(fuel, 1.0), warm, snappedf(cold_h, 1.0)]
	if s != _sent:
		_sent = s
		w.net_send("heat", s)


## So viel Wärme verbrauchen; ist nichts mehr da, das nächste Stück aus dem Lager holen.
func burn(need: float) -> void:
	var used := {}
	while fuel < need + 0.001:
		var id := _next()
		if id == "":
			break
		fuel += VALUE[id]
		for s in get_tree().get_nodes_in_group("storages"):
			if s.spare(id) > 0 and s.inv.take(id, 1) > 0:
				used[s] = true
				break
	for s in used:
		w.refresh_store(s)
		w.net_store(s)
	warm = fuel > 0.0 and fuel >= need
	fuel = maxf(0.0, fuel - need)


func _next() -> String:
	if mode < 2:
		for id in (["coal", "wood"] if mode == 0 else ["coal"]):
			if stock(id) > 0:
				return id
	return ""


func stock(id: String) -> int:
	var n := 0
	for s in get_tree().get_nodes_in_group("storages"):
		n += s.spare(id)
	return n


func freezing() -> bool:
	return not warm and cold_h >= FREEZE_H and w.season_index() == 3


## Zusatzpunkte für die Zufriedenheit. Ohne Lager (Spielbeginn) zählt es außerhalb des Winters noch nicht.
func mood() -> int:
	var si: int = w.season_index()
	if si != 3 and get_tree().get_nodes_in_group("storages").is_empty():
		return 0
	return BONUS[si] if warm else MALUS[si]


## Reicht noch so viele Tage (bei der jetzigen Jahreszeit).
func days_left() -> float:
	var n := maxi(1, get_tree().get_nodes_in_group("workers").size())
	var all := fuel
	if mode < 2:
		all += stock("coal") * float(VALUE.coal)
	if mode == 0:
		all += stock("wood") * float(VALUE.wood)
	return all / (n * float(NEED[w.season_index()]))


func text() -> String:
	var st := "Your workers are warm" if warm else ("Your workers are FREEZING" if freezing() else "Your workers are cold")
	return "%s · fuel for %.1f days (%d wood, %d coal)" % [st, days_left(), stock("wood"), stock("coal")]


## Nächste Einstellung; der Mitspieler bittet den Host darum.
func set_mode(m: int) -> void:
	mode = m
	if Net.is_client():
		w.net_send("heatmode", [m])
	else:
		_t = 0.0


func save() -> Dictionary:
	return {"mode": mode, "fuel": fuel, "warm": warm, "cold": cold_h}


func load_state(d: Dictionary) -> void:
	mode = d.get("mode", 0)
	fuel = d.get("fuel", 0.0)
	warm = d.get("warm", true)
	cold_h = d.get("cold", 0.0)
	_hour = -1.0
