extends Node
## Diplomatie: Ruf, Verträge, Geschenke und Bitten bei den drei Mächten: die beiden fremden Könige (rival.gd, Nummer 0 und 1) und
## König Osric (tax.gd, Nummer CROWN). Einer der beiden ist Osrics Liebling, der andere ihm verhasst (aus dem Weltkeim).
## Der Host entscheidet, alle sehen denselben Stand (d). Das Menü (diplomacy_panel.gd) zeigt nur, was deals() liefert.

const CROWN := 2
const WAR := 0
const TRUCE := 1
const TRADE := 2
const ALLY := 3
const PACTS := ["At war", "Truce", "Trade treaty", "Alliance"]
const NEED := [-100.0, 0.0, 30.0, 60.0]   # Ruf, ab dem er den Vertrag unterschreibt
const SLACK := 20.0             # so weit darf der Ruf darunter fallen, bevor er kündigt
const FEE := [0, 100, 60, 150]  # Gold für die Unterschrift
const MEET_DAY := 3             # ab hier kennt man die Nachbarn
const GIFTS := [{"stone_brick": 12, "iron": 4}, {"plank": 20, "wool": 4}]          # worüber er sich am meisten freut
const WARES := [[["iron", 10], ["coal", 20], ["hide", 8], ["copper_bar", 6], ["nail", 30]], [["plank", 30], ["stone_brick", 24], ["wheat", 30], ["wool", 8], ["silver_bar", 3]]]
const WISHES := [["cooked_meat", 6], ["bread", 6], ["wood", 40], ["stone", 40], ["arrow", 30], ["hide", 5], ["wheat", 15]]
const KNIGHTS := [["Borin", "Harald", "Ketil", "Sten", "Ulf", "Yorick"], ["Aubin", "Corvin", "Emeric", "Lucan", "Perrin", "Tristan"]]

var w: Node
## met = Boten sind möglich, rep/pact je König, word/gift/wares/help = Tag der letzten Gelegenheit (Nummer 2 = Krone),
## wish = {id, n, until} oder {}, hint = höchster Vertrag, auf den schon hingewiesen wurde
var d := {"met": false, "rep": [-25.0, -15.0], "pact": [WAR, WAR], "word": [-9, -9, -9], "gift": [-9, -9, -9], "wares": [-9, -9], "help": [-9, -9],
	"wish": [{}, {}], "wish_day": [0, 0], "hint": [0, 0], "eased": -1, "day": 0}
var _t := 0.0


func save() -> Dictionary:
	return d.duplicate(true)


func load_state(s: Dictionary) -> void:
	d.merge(s.duplicate(true), true)
	Game.quest_changed.emit()
	changed.emit("")


signal changed(answer: String)   # answer = Antwort für das Menü ("" = nur neuer Stand)


func _share() -> void:
	w.net_send("diplo", [d.duplicate(true)])
	changed.emit("")


## Nummer des Königs, den Osric schätzt; der andere ist ihm verhasst.
func loved() -> int:
	return absi(hash([w.world_seed, "loved"])) % 2


func peace(i: int) -> bool:
	return i < 2 and d.pact[i] > WAR


func alive(i: int) -> bool:
	return i < w.rivals.camps.size() and not w.rivals.camps[i].dead


func who(i: int) -> String:
	return w.tax.KING if i == CROWN else w.rivals.NAMES[i]


## Kann man ihm gerade schreiben?
func reachable(i: int) -> bool:
	return d.met and (alive(i) if i < 2 else w.tax.d.on and Game.rule("tax") > 0.0)


## Stimmung 0..1 für den Balken. Osrics Gunst bleibt verborgen: nur grobe Stufen.
func mood(i: int) -> float:
	if i < 2:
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
	out.append(_deal("gift3", "Gifts", "What he likes best", GIFTS[i], spent))
	if not d.wish[i].is_empty():
		out.append(_deal("wish", "Gifts", "Grant his wish", {d.wish[i].id: d.wish[i].n}, ""))
	var p: int = d.pact[i]
	if p < ALLY:
		var why := "He does not trust you enough yet" if d.rep[i] < NEED[p + 1] else ""
		if p + 1 == ALLY and d.pact[1 - i] == ALLY:
			why = "You are already allied with his enemy"
		out.append(_deal("sign", "Treaties", "Offer: %s" % tr(PACTS[p + 1]), {"gold": FEE[p + 1]}, why))
	if p >= TRADE:
		for k in 2:
			var g := ware(i, k)
			out.append(_deal("buy%d" % k, "His wares today", "%d %s" % [g.n, tr(Game.item_name(g.id))], {"gold": g.gold}, "Sold out until tomorrow" if d.wares[i] >= day else ""))
	if p == ALLY:
		out.append(_deal("help", "Requests", "Ask for warriors", {}, "He has just sent you men" if day - d.help[i] < 5 else ""))
	if p > WAR:
		out.append(_deal("war", "Treaties", "Declare war", {}, ""))
	return out


func _deal(id: String, group: String, text: String, cost: Dictionary, why: String) -> Dictionary:
	return {"id": id, "group": group, "text": text, "cost": cost, "why": why}


func affordable(cost: Dictionary) -> bool:
	return cost.keys().all(func(k): return w.tax.have(k) >= cost[k])


## Seine Ware heute: zwei Angebote, etwas billiger als beim Händler, für Verbündete noch einmal günstiger.
func ware(i: int, k: int) -> Dictionary:
	var g: Array = WARES[i][(w.day_count + k * 2 + absi(w.world_seed) % 5) % WARES[i].size()]
	var each: float = preload("res://scripts/trader.gd").PRICES.get(g[0], 3.0)
	return {"id": g[0], "n": g[1], "gold": maxi(5, roundi(each * g[1] * (0.7 if d.pact[i] == ALLY else 0.9)))}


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


## Host: die Wahl gilt (bezahlt ist schon).
func act(i: int, id: String) -> void:
	var a := _find(i, id)
	if a.is_empty() or a.why != "":
		return
	var day: int = w.day_count
	var say := ""
	match id:
		"flatter":
			d.word[i] = day
			var well := randf() < 0.75
			if i == CROWN:
				w.tax.d.favour = maxf(0.0, w.tax.d.favour + (0.5 if well else -0.5))
			else:
				_rep(i, 5.0 if well else -3.0)
			say = LINES[i].flattered if well else LINES[i].bored
		"gift":
			d.gift[i] = day
			w.tax.d.favour += 2.0
			say = LINES[i].gift
		"gift1", "gift2", "gift3":
			d.gift[i] = day
			_rep(i, {"gift1": 7.0, "gift2": 18.0, "gift3": 14.0}[id])
			say = LINES[i].gift
		"wish":
			d.wish[i] = {}
			_rep(i, 15.0)
			say = LINES[i].wish
		"sign":
			_sign(i, d.pact[i] + 1)
			say = LINES[i].sign
		"war":
			_war(i)
			say = LINES[i].war
		"buy0", "buy1":
			var g := ware(i, int(id.right(1)))
			d.wares[i] = day
			_rep(i, 2.0)
			w.drop_items(Vector3(3.4, w.CAMP_H + 1.0, 2.2), {g.id: g.n})
			Game.notify_all("A messenger left goods by your fire: %s" % Game.cost_text({g.id: g.n}))
			say = LINES[i].trade
		"help":
			d.help[i] = day
			_warriors(i)
			say = LINES[i].help
		"ease":
			w.tax.d.favour -= 3.0
			d.eased = w.tax.d.visits
			for k in w.tax.d.owed:
				w.tax.d.owed[k] = maxi(1, w.tax.d.owed[k] / 2)
			say = LINES[i].ease
		"men":
			var tier := 0
			for k in w.tax.OFFERS.size():
				if w.tax.d.favour >= w.tax.OFFERS[k].from:
					tier = k
			w.tax.d.offer = tier
			w.tax.act("troops")
			say = LINES[i].help
	if i == CROWN:
		w.tax._share()
	_share()
	changed.emit(say)
	w.net_send("diplosay", [say])


## Ruf ändern. Die beiden sind Feinde: was dem einen gefällt, ärgert den anderen.
func _rep(i: int, x: float) -> void:
	d.rep[i] = clampf(d.rep[i] + x, -100.0, 100.0)
	if alive(1 - i):
		d.rep[1 - i] = clampf(d.rep[1 - i] - x * (0.4 if x > 0.0 else 0.2), -100.0, 100.0)


func _sign(i: int, p: int) -> void:
	d.pact[i] = p
	d.wish_day[i] = w.day_count
	w.rivals.stand_down(i)
	Game.announce_all("%s\nYou and the %s have signed." % [PACTS[p], who(i)])
	if p == ALLY:
		_rep(1 - i, -20.0)
	if not reachable(CROWN):
		return
	if i == loved():
		w.tax.d.favour += 1.0
	elif p >= TRADE:   # mit seinem Feind handelt man nicht ungestraft
		w.tax.d.favour = maxf(0.0, w.tax.d.favour - (1.0 if p == TRADE else 4.0))
		if p == ALLY:
			w.tax.d.streak = 0
			for k in w.tax.d.owed:
				w.tax.d.owed[k] = ceili(w.tax.d.owed[k] * 1.25)
			Game.letter_all("Choose your friends better", "I hear you share bread with the %s. He is a thief and an oath-breaker.\n\nWhoever is his friend can pay more to be mine." % who(i), w.tax.KING, w.tax.SEAL)
	w.tax._share()


func _war(i: int) -> void:
	_rep(i, -40.0 if d.pact[i] < ALLY else -60.0)
	d.pact[i] = WAR
	d.hint[i] = TRUCE
	Game.announce_all("War!\nYour treaty with the %s is broken." % who(i))
	if reachable(CROWN):
		if i == loved():
			w.tax.d.favour = maxf(0.0, w.tax.d.favour - 3.0)
			w.tax.d.streak = 0
		else:
			w.tax.d.favour += 1.0
		w.tax._share()


## Verbündete Krieger: dienen zwei Tage wie die geliehenen Soldaten des Königs.
func _warriors(i: int) -> void:
	for k in 4:
		w.tax._guest(k, w.day_count + 2, i + 1)
	Game.announce_all("Allies!\nFour warriors of the %s fight at your side for two days." % who(i))


# ------------------------------------------------------------ Tageslauf (nur Host)
func _process(delta: float) -> void:
	_t -= delta
	if w == null or w.player == null or _t > 0.0:
		return
	_t = 1.0
	if Net.is_client() or w.game_over or not Game.intro_done() or w.rivals.camps.size() < 2:
		return
	if not d.met:
		if w.day_count >= MEET_DAY and w.hour >= 9.0 and w.hour < 19.0:
			d.met = true
			d.day = w.day_count
			d.wish_day = [w.day_count, w.day_count + 1]
			Game.letter_all("Two kings in one valley", "I talked to a pedlar on the road. Two kings have their camps out there, and they hate each other.\n\nThe %s drinks from King Osric's own cup. The %s would hang if Osric ever caught him.\n\nMaybe we can talk to them before they talk to us with arrows. I can carry messages. (Diplomacy: J)" % [who(loved()), who(1 - loved())],
				"The Boy, on lookout", Color(0.5, 0.36, 0.16))
			_share()
		return
	var news := false
	if w.day_count != d.day and w.hour >= 8.0:
		d.day = w.day_count
		news = true
		for i in 2:
			if alive(i):
				_morning(i)
	for i in 2:
		if not alive(i):
			d.pact[i] = WAR
			d.wish[i] = {}
			continue
		var p: int = d.pact[i]
		if p > WAR and d.rep[i] < NEED[p] - SLACK:   # er kündigt
			d.pact[i] = p - 1
			d.hint[i] = p
			news = true
			Game.letter_all("Our agreement is over", "You have disappointed me, and I do not sign my name under disappointment.\n\nThis was our agreement: %s. From today it is worth nothing." % tr(PACTS[p]), "The " + who(i), w.rivals.CLOTH[i])
		elif p < ALLY and d.hint[i] <= p and d.rep[i] >= NEED[p + 1]:
			d.hint[i] = p + 1
			news = true
			Game.notify_all("The %s would sign a treaty with you: %s (J)" % [who(i), PACTS[p + 1]])
	if news:
		_share()


## Neuer Tag: Gefühle kühlen ab, Verträge festigen sich, und ab und zu wünscht er sich etwas.
func _morning(i: int) -> void:
	var p: int = d.pact[i]
	d.rep[i] = move_toward(d.rep[i], [-20.0, 5.0, 40.0, 70.0][p], 1.5)
	if not d.wish[i].is_empty():
		if w.day_count > d.wish[i].until:
			d.wish[i] = {}
			d.wish_day[i] = w.day_count
			_rep(i, -4.0)
		return
	if w.day_count - d.wish_day[i] >= 3 and d.rep[i] > -60.0:
		var g: Array = WISHES[randi() % WISHES.size()]
		d.wish_day[i] = w.day_count
		d.wish[i] = {"id": g[0], "n": g[1], "until": w.day_count + 2}
		Game.notify_all("A messenger of the %s asks for %s (J)" % [who(i), Game.cost_text({g[0]: g[1]})])


## Einer der Könige ist gefallen (rival.gd): der andere freut sich.
func fell(i: int) -> void:
	d.pact[i] = WAR
	d.wish[i] = {}
	if alive(1 - i):
		d.rep[1 - i] = clampf(d.rep[1 - i] + 30.0, -100.0, 100.0)
	_share()


# ------------------------------------------------------------ Was sie sagen
## Begrüßung je nach Vertrag und Laune, dann die Antworten.
func greeting(i: int) -> String:
	if i < 2 and not alive(i):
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
	{"cold": "Another letter from the village that forgets to pay.", "plain": "Speak. My time is worth more than your village.", "warm": "Ah, my faithful village by the ninth fire.",
		"flattered": "You may write to me more often.", "bored": "Does your ink cost you nothing?", "gift": "The crown accepts your chest, and your good sense.", "ease": "Half of it, this once. Do not tell your neighbours.",
		"help": "My soldiers will reach you today. Treat them as you would treat me."},
]
