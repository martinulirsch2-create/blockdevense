extends Node
## Diplomatie: Ruf, Verträge, Geschenke und Bitten bei fünf Mächten: die vier fremden Lager (rival.gd, Nummer 0 bis 3) und
## König Osric (tax.gd, Nummer CROWN). Einer der vier ist Osrics Liebling, ein anderer ihm verhasst (aus dem Weltkeim).
## Jeder hat eigene Charakterzüge (FOLK) und eigene Freunde und Feinde (REL): was dem einen gefällt, spüren die anderen.
## Der Host entscheidet, alle sehen denselben Stand (d). Das Menü (diplomacy_panel.gd) zeigt nur, was deals() liefert.

const CROWN := 4
const WAR := 0
const TRUCE := 1
const TRADE := 2
const ALLY := 3
const PACTS := ["At war", "Truce", "Trade treaty", "Alliance"]
const SLACK := 20.0             # so weit darf der Ruf darunter fallen, bevor er kündigt
const FEE := [0, 100, 60, 150]  # Gold für die Unterschrift
const MEET_DAY := 3             # ab hier kennt man die Nachbarn
## Wer wen mag: Anteil einer Ruf-Änderung bei [Zeile], der bei [Spalte] ankommt.
const REL := [
	[0.0, -0.4, -0.2, 0.2],
	[-0.4, 0.0, 0.2, 0.0],
	[-0.2, 0.2, 0.0, -0.3],
	[0.2, 0.0, -0.3, 0.0],
]
## Charakter: start = Ruf am Anfang, need = Ruf je Vertrag, words = [Erfolg, Gewinn, Verlust beim Schmeicheln], gold/goods/wish = wie sehr ihn
## das freut, temper = greift nur an, solange der Ruf darunter liegt, price = Warenpreis, men/days = Hilfe im Bündnis, drift = Ziel des Rufs je Vertrag
const FOLK := [
	{"title": "Warlord of the red banner", "start": -25.0, "need": [-100.0, 0.0, 30.0, 60.0], "words": [0.7, 6.0, -6.0], "gold": 1.0, "goods": 1.0, "wish": 1.0, "temper": 101.0,
		"price": 0.9, "men": 4, "days": 2, "drift": [-20.0, 5.0, 40.0, 70.0],
		"traits": [["Proud", "Loves praise, but a clumsy word makes him furious"], ["Warlike", "Attacks everyone without a treaty. Respects those who strike down his warriors"]],
		"likes": {"iron": 6, "stone_brick": 12}, "wishes": [["cooked_meat", 6], ["arrow", 30], ["hide", 5], ["stone", 40]],
		"wares": [["iron", 10], ["coal", 20], ["hide", 8], ["copper_bar", 6], ["nail", 30]]},
	{"title": "Lord of the blue halls", "start": -15.0, "need": [-100.0, 0.0, 30.0, 60.0], "words": [0.6, 4.0, -3.0], "gold": 0.7, "goods": 1.5, "wish": 1.2, "temper": 25.0,
		"price": 0.9, "men": 4, "days": 2, "drift": [-15.0, 15.0, 50.0, 80.0],
		"traits": [["Calculating", "Gold leaves him cold, good building material does not"], ["Reliable", "His trust grows by itself as long as a treaty holds"]],
		"likes": {"plank": 20, "stone_brick": 8}, "wishes": [["wood", 40], ["stone", 40], ["bread", 6], ["plank", 15]],
		"wares": [["plank", 30], ["stone_brick", 24], ["wheat", 30], ["wool", 8], ["silver_bar", 3]]},
	{"title": "Merchant prince of the dunes", "start": 5.0, "need": [-100.0, 0.0, 15.0, 65.0], "words": [0.95, 2.0, 0.0], "gold": 1.6, "goods": 0.9, "wish": 1.0, "temper": -25.0,
		"price": 0.7, "men": 3, "days": 3, "drift": [0.0, 10.0, 35.0, 70.0],
		"traits": [["Greedy", "Gold wins his heart faster than any word, and he sells cheaply"], ["Peaceable", "Only goes to war if you truly anger him"]],
		"likes": {"wood": 40, "wool": 4}, "wishes": [["wood", 50], ["hide", 6], ["cooked_meat", 6], ["plank", 12]],
		"wares": [["copper_bar", 10], ["silver_bar", 4], ["wool", 10], ["wheat", 40], ["iron", 12]]},
	{"title": "Wolf of the north", "start": -5.0, "need": [-100.0, 5.0, 35.0, 65.0], "words": [0.1, 4.0, -6.0], "gold": 0.5, "goods": 1.2, "wish": 1.8, "temper": 5.0,
		"price": 0.95, "men": 6, "days": 3, "drift": [-10.0, 10.0, 40.0, 80.0],
		"traits": [["Honest", "Despises flattery. Help him when he asks, and he never forgets it"], ["Loyal", "Slow to trust, but sends six of his best. Whoever breaks a treaty loses his respect"]],
		"likes": {"bread": 6, "coal": 10}, "wishes": [["bread", 8], ["coal", 15], ["wheat", 20], ["wood", 40]],
		"wares": [["hide", 14], ["coal", 30], ["cooked_meat", 10], ["wool", 10], ["iron", 10]]},
]
const KNIGHTS := [["Borin", "Harald", "Ketil", "Sten", "Ulf", "Yorick"], ["Aubin", "Corvin", "Emeric", "Lucan", "Perrin", "Tristan"],
	["Darian", "Farid", "Kamal", "Nadir", "Samir", "Tarek"], ["Arne", "Bjorn", "Eirik", "Leif", "Sigurd", "Torben"]]

var w: Node
## met = Boten sind möglich, rep/pact je König, word/gift/wares/help = Tag der letzten Gelegenheit (Nummer 2 = Krone),
## wish = {id, n, until} oder {}, hint = höchster Vertrag, auf den schon hingewiesen wurde, log = die letzten Ereignisse [Tag, Text]
var d := {"met": false, "rep": [-25.0, -15.0, 5.0, -5.0], "pact": [WAR, WAR, WAR, WAR], "word": [-9, -9, -9, -9, -9], "gift": [-9, -9, -9, -9, -9], "wares": [-9, -9, -9, -9], "help": [-9, -9, -9, -9],
	"wish": [{}, {}, {}, {}], "wish_day": [0, 0, 0, 0], "hint": [0, 0, 0, 0], "eased": -1, "day": 0, "log": [[], [], [], [], []]}
var _t := 0.0


func save() -> Dictionary:
	return d.duplicate(true)


func load_state(s: Dictionary) -> void:
	s = s.duplicate(true)
	if s.has("rep") and s.rep.size() < 4:   # Stand mit nur zwei fremden Königen: die neuen kommen hinzu, die Krone rückt ans Ende
		for k in ["word", "gift"]:
			s[k].insert(2, -9)
			s[k].insert(3, -9)
		for k in ["rep", "pact", "wares", "help", "wish", "wish_day", "hint"]:
			s[k].append_array(d[k].slice(2, 4))
	d.merge(s, true)
	Game.quest_changed.emit()
	changed.emit("", 0)


signal changed(answer: String, glad: int)   # answer = Antwort für das Menü ("" = nur neuer Stand), glad = 1 erfreut, -1 verärgert


func _share() -> void:
	w.net_send("diplo", [d.duplicate(true)])
	changed.emit("", 0)


## Nummer des Königs, den Osric schätzt; der andere ist ihm verhasst.
func loved() -> int:
	return absi(hash([w.world_seed, "loved"])) % w.rivals.camps.size() if not w.rivals.camps.is_empty() else -1


func hated() -> int:
	var n: int = w.rivals.camps.size()
	return (loved() + 1 + absi(hash([w.world_seed, "hated"])) % (n - 1)) % n if n > 1 else -1


## Zieht er überhaupt in den Krieg? Nicht mit Vertrag, nicht unter Osrics Schutz und nur, wenn der Ruf schlecht genug ist.
func hostile(i: int) -> bool:
	return not peace(i) and not (i == loved() and w.tax.protects()) and d.rep[i] < FOLK[i].temper


func _note(i: int, text: String) -> void:
	d.log[i].push_front([w.day_count, text])
	d.log[i].resize(mini(d.log[i].size(), 6))


func peace(i: int) -> bool:
	return i < CROWN and d.pact[i] > WAR


func alive(i: int) -> bool:
	return i < w.rivals.camps.size() and not w.rivals.camps[i].dead


func who(i: int) -> String:
	return w.tax.KING if i == CROWN else w.rivals.NAMES[i]


## Kann man ihm gerade schreiben?
func reachable(i: int) -> bool:
	return d.met and (alive(i) if i < CROWN else w.tax.d.on and Game.rule("tax") > 0.0)


## Stimmung 0..1 für den Balken. Osrics Gunst bleibt verborgen: nur grobe Stufen.
func mood(i: int) -> float:
	if i < CROWN:
		return clampf((d.rep[i] + 100.0) / 200.0, 0.0, 1.0)
	return snappedf(clampf(0.4 + w.tax.d.favour / 25.0 - w.tax.d.strikes * 0.15, 0.05, 1.0), 0.2)


func mood_text(i: int) -> String:
	var m := mood(i)
	return "Hates you" if m < 0.25 else ("Distrusts you" if m < 0.5 else ("Respects you" if m < 0.65 else ("Likes you" if m < 0.8 else "A true friend")))


# ------------------------------------------------------------ Was gerade möglich ist
## [{id, group, text, cost (Dictionary), why ("" = geht)}]. Menü und Host prüfen dieselbe Liste.
func deals(i: int) -> Array:
	var out := []
	if not reachable(i):
		return out
	var day: int = w.day_count
	var wait := "Wait until tomorrow"
	out.append(_deal("flatter", "Words", "Flatter", {}, wait if d.word[i] >= day else ""))
	if i == CROWN:
		var tx: Node = w.tax
		out.append(_deal("gift", "Gifts", "Send a chest of gold", {"gold": 150}, "He has just received a gift" if day - d.gift[i] < 4 else ""))
		out.append(_deal("ease", "Requests", "Ask for lower taxes", {}, "He has already lowered them" if d.eased == tx.d.visits else ("The collector is already on his way" if tx.d.state != "" else ("His favour is too small" if tx.d.favour < 3.0 else ""))))
		out.append(_deal("men", "Requests", "Ask for soldiers", {}, "His soldiers are already here" if not tx.guests().is_empty() else ("His favour is too small" if tx.d.favour < tx.OFFERS[0].from or tx.d.state != "" or tx.d.army >= 0 else "")))
		return out
	var spent: String = wait if d.gift[i] >= day else ""
	out.append(_deal("gift1", "Gifts", "A small gift", {"gold": 60}, spent))
	out.append(_deal("gift2", "Gifts", "A generous gift", {"gold": 200}, spent))
	out.append(_deal("gift3", "Gifts", "What he likes best", FOLK[i].likes, spent))
	if not d.wish[i].is_empty():
		out.append(_deal("wish", "Gifts", "Grant his wish", {d.wish[i].id: d.wish[i].n}, ""))
	var p: int = d.pact[i]
	if p < ALLY:
		var why := "He does not trust you enough yet" if d.rep[i] < FOLK[i].need[p + 1] else ""
		if p + 1 == ALLY and range(CROWN).any(func(k): return d.pact[k] == ALLY and REL[i][k] <= -0.3):
			why = "You are already allied with his enemy"
		out.append(_deal("sign", "Treaties", "Offer: %s" % tr(PACTS[p + 1]), {"gold": FEE[p + 1]}, why))
	if p >= TRADE:
		for k in 2:
			var g := ware(i, k)
			out.append(_deal("buy%d" % k, "His wares today", "%d %s" % [g.n, tr(Game.item_name(g.id))], {"gold": g.gold}, "Sold out until tomorrow" if d.wares[i] >= day else ""))
	if p == ALLY:
		var busy: String = "He has just sent you men" if day - d.help[i] < 5 else ""
		var foe := common_foe(i)
		out.append(_deal("help", "Requests", "Ask for warriors", {}, busy))
		out.append(_deal("strike", "Requests", tr("Raid the camp of the %s together") % tr(who(foe)) if foe >= 0 else "Raid an enemy camp together", {"gold": 80},
			busy if foe >= 0 else "You have no common enemy"))
	if p > WAR:
		out.append(_deal("war", "Treaties", "Declare war", {}, ""))
	return out


func _deal(id: String, group: String, text: String, cost: Dictionary, why: String) -> Dictionary:
	return {"id": id, "group": group, "text": text, "cost": cost, "why": why}


func affordable(cost: Dictionary) -> bool:
	return cost.keys().all(func(k): return w.tax.have(k) >= cost[k])


## Seine Ware heute: zwei Angebote, etwas billiger als beim Händler, für Verbündete noch einmal günstiger.
func ware(i: int, k: int) -> Dictionary:
	var g: Array = FOLK[i].wares[(w.day_count + k * 2 + absi(w.world_seed) % 5) % 5]
	var each: float = preload("res://scripts/trader.gd").PRICES.get(g[0], 3.0)
	return {"id": g[0], "n": g[1], "gold": maxi(5, roundi(each * g[1] * FOLK[i].price * (0.8 if d.pact[i] == ALLY else 1.0)))}


# ------------------------------------------------------------ Handeln
## Ein Spieler wählt etwas im Menü. Bezahlt wird beim Spieler selbst, den Rest entscheidet der Host.
## (shortcut: handeln zwei Mitspieler im selben Augenblick dasselbe aus, zahlen beide)
func choose(i: int, id: String) -> void:
	var a: Dictionary = _find(i, id)
	if a.is_empty() or a.why != "" or not affordable(a.cost):
		return
	w.tax._take(a.cost)
	if Net.is_client():
		w.net_send("diplodo", [i, id])
	else:
		act(i, id)


func _find(i: int, id: String) -> Dictionary:
	for a in deals(i):
		if a.id == id:
			return a
	return {}


## Ruf-Änderung durch eine Wahl beim König selbst (Schmeicheln: wenn es gelingt).
func gain(i: int, id: String) -> float:
	var f: Dictionary = FOLK[i]
	match id:
		"flatter": return f.words[1]
		"gift1": return 7.0 * f.gold
		"gift2": return 18.0 * f.gold
		"gift3": return 14.0 * f.goods
		"wish": return 15.0 * f.wish
		"buy0", "buy1": return 2.0
		"strike": return 3.0
		"war": return -40.0 if d.pact[i] < ALLY else -60.0
	return 0.0


## Was dieselbe Wahl bei allen vieren bewirkt (Menü zeigt es beim Darüberfahren, _rep rechnet damit).
func ripple(i: int, x: float) -> Array:
	var out := [0.0, 0.0, 0.0, 0.0]
	for k in CROWN:
		if alive(k):
			out[k] = x if k == i else x * REL[i][k] * (1.0 if x > 0.0 else 0.5)
	return out


func forecast(i: int, id: String) -> Array:
	if i == CROWN:
		return [0.0, 0.0, 0.0, 0.0]
	var out := ripple(i, gain(i, id))
	if id == "war" and i != 3 and alive(3):   # der Jarl verachtet Vertragsbrecher
		out[3] -= 20.0
	if id == "strike" and common_foe(i) >= 0:
		out[common_foe(i)] -= 15.0
	if id == "sign" and d.pact[i] + 1 == ALLY:
		for k in CROWN:
			if REL[i][k] <= -0.3 and alive(k):
				out[k] -= 20.0
	return out


func _rep(i: int, x: float) -> void:
	_apply(ripple(i, x))


func _apply(by: Array) -> void:
	for k in CROWN:
		d.rep[k] = clampf(d.rep[k] + by[k], -100.0, 100.0)


## Host: die Wahl gilt (bezahlt ist schon).
func act(i: int, id: String) -> void:
	var a := _find(i, id)
	if a.is_empty() or a.why != "":
		return
	var day: int = w.day_count
	var say := ""
	var glad := 1
	match id:
		"flatter":
			d.word[i] = day
			var well: bool = randf() < (0.75 if i == CROWN else FOLK[i].words[0])
			if i == CROWN:
				w.tax.d.favour = maxf(0.0, w.tax.d.favour + (0.5 if well else -0.5))
			else:
				_rep(i, FOLK[i].words[1 if well else 2])
			say = LINES[i].flattered if well else LINES[i].bored
			glad = 1 if well else -1
			_note(i, "Your words pleased him" if well else "Your words annoyed him")
		"gift":
			d.gift[i] = day
			w.tax.d.favour += 2.0
			say = LINES[i].gift
			_note(i, "Received a gift")
		"gift1", "gift2", "gift3":
			_apply(forecast(i, id))
			d.gift[i] = day
			say = LINES[i].gift
			_note(i, "Received a gift")
		"wish":
			_apply(forecast(i, id))
			d.wish[i] = {}
			say = LINES[i].wish
			_note(i, "You granted his wish")
		"sign":
			_apply(forecast(i, id))
			_sign(i, d.pact[i] + 1)
			say = LINES[i].sign
			_note(i, "Signed: %s" % PACTS[d.pact[i]])
		"war":
			_apply(forecast(i, id))
			_war(i)
			say = LINES[i].war
			glad = -1
			_note(i, "You declared war on him")
		"buy0", "buy1":
			var g := ware(i, int(id.right(1)))
			_apply(forecast(i, id))
			d.wares[i] = day
			w.drop_items(Vector3(3.4, w.CAMP_H + 1.0, 2.2), {g.id: g.n})
			Game.notify_all("A messenger left goods by your fire: %s" % Game.cost_text({g.id: g.n}))
			say = LINES[i].trade
		"strike":
			d.help[i] = day
			_apply(forecast(i, id))
			_strike(i, common_foe(i))
			say = LINES[i].help
		"help":
			d.help[i] = day
			_warriors(i)
			say = LINES[i].help
			_note(i, "Sent you warriors")
		"ease":
			w.tax.d.favour -= 3.0
			d.eased = w.tax.d.visits
			for k in w.tax.d.owed:
				w.tax.d.owed[k] = maxi(1, w.tax.d.owed[k] / 2)
			say = LINES[i].ease
			_note(i, "Lowered your taxes")
		"men":
			var tier := 0
			for k in w.tax.OFFERS.size():
				if w.tax.d.favour >= w.tax.OFFERS[k].from:
					tier = k
			w.tax.d.offer = tier
			w.tax.act("troops")
			say = LINES[i].help
			_note(i, "Sent you warriors")
	if i == CROWN:
		w.tax._share()
	_share()
	changed.emit(say, glad)
	w.net_send("diplosay", [say, glad])


func _sign(i: int, p: int) -> void:
	d.pact[i] = p
	d.wish_day[i] = w.day_count
	w.rivals.stand_down(i)
	Game.announce_all("%s\nYou and the %s have signed." % [PACTS[p], who(i)])
	if not reachable(CROWN):
		return
	if i == loved():
		w.tax.d.favour += 1.0
	elif i == hated() and p >= TRADE:   # mit seinem Feind handelt man nicht ungestraft
		w.tax.d.favour = maxf(0.0, w.tax.d.favour - (1.0 if p == TRADE else 4.0))
		if p == ALLY:
			w.tax.d.streak = 0
			for k in w.tax.d.owed:
				w.tax.d.owed[k] = ceili(w.tax.d.owed[k] * 1.25)
			Game.letter_all("Choose your friends better", "I hear you share bread with the %s. He is a thief and an oath-breaker.\n\nWhoever is his friend can pay more to be mine." % who(i), w.tax.KING, w.tax.SEAL)
	w.tax._share()


func _war(i: int) -> void:
	d.pact[i] = WAR
	d.hint[i] = TRUCE
	Game.announce_all("War!\nYour treaty with the %s is broken." % who(i))
	if reachable(CROWN):
		if i == loved():
			w.tax.d.favour = maxf(0.0, w.tax.d.favour - 3.0)
			w.tax.d.streak = 0
		elif i == hated():
			w.tax.d.favour += 1.0
		w.tax._share()


## Gegen wen zöge er mit? Wer mit dir im Krieg liegt und ihm am wenigsten bedeutet; Freunde greift er nicht an.
func common_foe(i: int) -> int:
	var best := -1
	for k in CROWN:
		if k != i and alive(k) and d.pact[k] == WAR and REL[i][k] <= 0.0 and (best < 0 or REL[i][k] < REL[i][best]):
			best = k
	return best


## Gemeinsamer Überfall auf ein fremdes Lager: es verliert zwei Drittel seiner Krieger und braucht Zeit, sich zu erholen.
func _strike(i: int, foe: int) -> void:
	var c: Dictionary = w.rivals.camps[foe]
	var fell: int = ceili(c.army * 0.66)
	c.army -= fell
	c.next = maxi(c.next, w.day_count + 3)
	w.rivals._share(foe)
	_note(i, tr("Raided the %s with you") % tr(who(foe)))
	_note(foe, "Your ally raided his camp")
	Game.announce_all("The %s has raided the %s!\n%d warriors will not march against you." % [who(i), who(foe), fell])


## Heute Nacht brennt das Signalfeuer schlecht: ein Verbündeter sieht es und schickt seine Reiter, ohne dass man fragt.
func _relief() -> void:
	var fire: Node = w.get_node("Camp/Totem")
	if w.wave_alive <= 0 or w.hour > 6.0 or fire.hp <= 0 or fire.hp > fire.max_hp * 0.6:
		return
	for i in CROWN:
		if alive(i) and d.pact[i] == ALLY and w.day_count - d.help[i] >= 3:
			d.help[i] = w.day_count
			var at := Vector2(w.rivals.camps[i].at).normalized() * 30.0
			for k in FOLK[i].men:
				var g: Node = w.tax._guest(k, w.day_count, i + 1)
				var p: Vector2 = at + at.orthogonal().normalized() * (k - FOLK[i].men / 2.0) * 1.6
				g.global_position = Vector3(p.x, w.ground_y(p.x, p.y) + 0.4, p.y)
			_note(i, "Came to your aid at night")
			Game.announce_all("The %s has seen your beacon!\nHis warriors ride to your aid." % who(i))
			_share()
			return


## Wer heute Nacht vor den Gegnern warnt, auch ohne Wachturm: ein Handelspartner oder Verbündeter. -1 = niemand.
func scout_for_us() -> int:
	for i in CROWN:
		if alive(i) and d.pact[i] >= TRADE:
			return i
	return -1


## Wer dich hasst, verrät den Horden deine schwache Stelle. -1 = niemand.
func traitor() -> int:
	for i in CROWN:
		if d.met and alive(i) and d.pact[i] == WAR and d.rep[i] <= -45.0:
			return i
	return -1


## Verbündete Krieger: dienen ein paar Tage wie die geliehenen Soldaten des Königs.
func _warriors(i: int) -> void:
	for k in FOLK[i].men:
		w.tax._guest(k, w.day_count + FOLK[i].days, i + 1)
	Game.announce_all("Allies!\n%d warriors of the %s fight at your side for %d days." % [FOLK[i].men, who(i), FOLK[i].days])


## Ein Krieger des Kriegsherrn fiel bei seinem Überfall: das imponiert ihm.
func slew(i: int) -> void:
	if i == 0:
		d.rep[0] = minf(d.rep[0] + 0.7, 100.0)


# ------------------------------------------------------------ Tageslauf (nur Host)
## Host: die Könige lernen das Dorf kennen, ab jetzt kann man ihnen schreiben.
func meet() -> void:
	if d.met or w.rivals.camps.is_empty():
		return
	d.met = true
	d.day = w.day_count
	for i in CROWN:
		d.wish_day[i] = w.day_count + i
	Game.letter_all("We are not alone", "I talked to a pedlar on the road. Four rulers have their camps out there, two in the meadows, one in the desert and one in the snow.\n\nThe %s drinks from King Osric's own cup. The %s would hang if Osric ever caught him.\n\nMaybe we can talk to them before they talk to us with arrows. I can carry messages. (Diplomacy: J)" % [who(loved()), who(hated())],
		"The Boy, on lookout", Color(0.5, 0.36, 0.16))
	_share()


## Testhilfe "Alles freischalten": jeder Herrscher ist sofort zu sprechen, auch Osric.
func unlock() -> void:
	if not Net.is_client():
		meet()
		w.tax.begin()


func _process(delta: float) -> void:
	_t -= delta
	if w == null or w.player == null or _t > 0.0:
		return
	_t = 1.0
	if Net.is_client() or w.game_over or not Game.intro_done() or w.rivals.camps.is_empty():
		return
	_relief()
	if not d.met:
		if w.day_count >= MEET_DAY and w.hour >= 9.0 and w.hour < 19.0:
			meet()
		return
	var news := false
	if w.day_count != d.day and w.hour >= 8.0:
		d.day = w.day_count
		news = true
		for i in CROWN:
			if alive(i):
				_morning(i)
	for i in w.rivals.camps.size():
		if not alive(i):
			d.pact[i] = WAR
			d.wish[i] = {}
			continue
		var p: int = d.pact[i]
		if p > WAR and d.rep[i] < FOLK[i].need[p] - SLACK:   # er kündigt
			d.pact[i] = p - 1
			d.hint[i] = p
			news = true
			_note(i, "Ended the treaty")
			Game.letter_all("Our agreement is over", "You have disappointed me, and I do not sign my name under disappointment.\n\nThis was our agreement: %s. From today it is worth nothing." % tr(PACTS[p]), "The " + who(i), w.rivals.CLOTH[i])
		elif p < ALLY and d.hint[i] <= p and d.rep[i] >= FOLK[i].need[p + 1]:
			d.hint[i] = p + 1
			news = true
			Game.notify_all("The %s would sign a treaty with you: %s (J)" % [who(i), PACTS[p + 1]])
	if news:
		_share()


## Neuer Tag: Gefühle kühlen ab, Verträge festigen sich, und ab und zu wünscht er sich etwas.
func _morning(i: int) -> void:
	var p: int = d.pact[i]
	d.rep[i] = move_toward(d.rep[i], FOLK[i].drift[p], 2.5 if i == 1 and p > WAR else 1.5)
	if not d.wish[i].is_empty():
		if w.day_count > d.wish[i].until:
			d.wish[i] = {}
			d.wish_day[i] = w.day_count
			d.rep[i] -= 4.0
			_note(i, "Waited in vain for your help")
		return
	if w.day_count - d.wish_day[i] >= 4 and d.rep[i] > -60.0:
		var g: Array = FOLK[i].wishes[randi() % FOLK[i].wishes.size()]
		d.wish_day[i] = w.day_count
		d.wish[i] = {"id": g[0], "n": g[1], "until": w.day_count + 2}
		Game.notify_all("A messenger of the %s asks for %s (J)" % [who(i), Game.cost_text({g[0]: g[1]})])


## Einer der Könige ist gefallen (rival.gd): seine Feinde freuen sich, seine Freunde nicht.
func fell(i: int) -> void:
	d.pact[i] = WAR
	d.wish[i] = {}
	for k in CROWN:
		if alive(k):
			d.rep[k] = clampf(d.rep[k] - 75.0 * REL[i][k], -100.0, 100.0)
	_share()


# ------------------------------------------------------------ Was sie sagen
## Begrüßung je nach Vertrag und Laune, dann die Antworten.
func greeting(i: int) -> String:
	if i < CROWN and not alive(i):
		return "His fire is cold."
	if not reachable(i):
		return "The king beyond the mountains has not noticed your village yet." if i == CROWN and not w.tax.d.free and Game.rule("tax") > 0.0 else ("He wants nothing more to do with you." if i == CROWN else "Nobody knows the way to his camp yet.")
	if i == CROWN:
		return LINES[i].cold if mood(i) < 0.35 else (LINES[i].warm if mood(i) > 0.65 else LINES[i].plain)
	if not d.wish[i].is_empty():
		return LINES[i].ask % Game.cost_text({d.wish[i].id: d.wish[i].n})
	return [LINES[i].cold if d.rep[i] < -5.0 else LINES[i].plain, LINES[i].truce, LINES[i].partner, LINES[i].warm][d.pact[i]]


const LINES := [
	{"cold": "You built your fire on my hunting ground. Give me one reason not to put it out.", "plain": "You are stubborn. I like that more than I should.", "truce": "My swords stay in their sheaths. Do not make me regret it.",
		"partner": "Good iron for good gold. That is a language I understand.", "warm": "Whoever marches against you marches against me!", "ask": "My people are short of %s. Send it, and I will remember it.",
		"flattered": "Ha! You have a sharp tongue. Keep talking.", "bored": "Save your honey for the bees.", "gift": "A gift? My men will drink to you tonight.", "wish": "You kept your word. Few do.",
		"sign": "Here is my mark. Break it, and I break you.", "war": "Finally! I was getting bored.", "trade": "My cart is already on its way.", "help": "Four of my best. Bring them back in one piece."},
	{"cold": "Every tree you fell, I count. Every single one.", "plain": "We could be of use to each other. Perhaps.", "truce": "Peace is cheaper than arrows. For now we agree.",
		"partner": "Fair prices, straight planks, no questions.", "warm": "My friend! Sit down, my table is yours.", "ask": "I will be honest, I need %s. Can you help?",
		"flattered": "How kind. And even true.", "bored": "I have heard that before, and from better liars.", "gift": "Well chosen. You know what is proper.", "wish": "That was generous. I am in your debt.",
		"sign": "Signed and sealed. May it last.", "war": "A pity. I had a better opinion of you.", "trade": "Packed and counted. My carter leaves at once.", "help": "They are yours for two days. Feed them well."},
	{"cold": "Another traveller who drinks my water and pays with sand?", "plain": "Come in, come in! Tell me, what do you have, and what does it cost?", "truce": "A quiet road is a good road. My caravans thank you.",
		"partner": "For you, my friend, only the best price. Almost the best.", "warm": "Half my tent is yours. The other half costs a little extra.", "ask": "In the desert everything is far away, also this: %s. You would not have some?",
		"flattered": "Ah, sweet words! They cost nothing, so they are worth little. Go on.", "bored": "Yes, yes. And now to business?", "gift": "It shines! Oh, how it shines!", "wish": "You saved my caravan. I will tell everyone your price was fair.",
		"sign": "Ink, seal, dates and tea. So it is done properly.", "war": "War? Do you know what war costs? You will see the bill.", "trade": "Sold! No, no returns.", "help": "Three guards of my own caravan. Bring them back with their boots."},
	{"cold": "The wind is honest. You are not.", "plain": "Speak plainly or be silent.", "truce": "Your word stands. So does mine.",
		"partner": "Fur for grain. Simple. Good.", "warm": "Your enemies will learn how cold the north can be.", "ask": "I ask once. We need %s. The winter does not wait.",
		"flattered": "Hm. That was at least short.", "bored": "Pretty words freeze first.", "gift": "You did not have to. I will remember it.", "wish": "My people ate because of you. I am in your debt until the ice melts, and it never melts.",
		"sign": "A handshake is enough for me. You may keep the paper.", "war": "So your word is snow in spring.", "trade": "The sled leaves tonight.", "help": "Six wolves. They follow you as they follow me."},
	{"cold": "Another letter from the village that forgets to pay.", "plain": "Speak. My time is worth more than your village.", "warm": "Ah, my faithful village by the ninth fire.",
		"flattered": "You may write to me more often.", "bored": "Does your ink cost you nothing?", "gift": "The crown accepts your chest, and your good sense.", "ease": "Half of it, this once. Do not tell your neighbours.",
		"help": "My soldiers will reach you today. Treat them as you would treat me."},
]
