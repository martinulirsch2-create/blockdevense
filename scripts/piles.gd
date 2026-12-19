extends RefCounted
## Plätze im Rucksack: Game.inv_order = Gegenstand je Platz ("" = leer), Game.inv_n = Größe eines abgeteilten Stapels.
## 0 = der Hauptstapel: er enthält alles, was nicht abgeteilt ist (liegt der Gegenstand in der Hotbar, ist das der Hauptstapel).


## Beide Listen an den wirklichen Bestand anpassen: Neues auf den ersten freien Platz, Verbrauchtes weg.
static func sync() -> void:
	var o: Array = Game.inv_order
	var n: Array = Game.inv_n
	while n.size() < o.size():
		n.append(0)
	n.resize(o.size())
	for i in o.size():
		if o[i] == "" or Game.count(o[i]) <= 0:
			_clear(i)
	for id in Game.inventory:
		var total: int = Game.inventory[id]
		if total <= 0:
			continue
		var hot: bool = id in Game.hotbar
		var main := -1
		var cut := []
		var sum := 0
		for i in o.size():
			if o[i] != id:
				continue
			if n[i] > 0:
				cut.append(i)
				sum += n[i]
			elif main == -1 and not hot:
				main = i
			else:
				_clear(i)
		while not cut.is_empty() and sum >= total:   # Hauptstapel verbraucht: ein abgeteilter rückt nach
			var c: int = cut.pop_front()
			sum -= n[c]
			if hot:
				_clear(c)
			else:
				if main >= 0:
					_clear(main)
				main = c
				n[c] = 0
		if main == -1 and not hot:
			_put(id, 0)
	while o.size() > Game.INV_SLOTS and o[-1] == "":
		o.pop_back()
		n.pop_back()
	while o.size() < maxi(Game.INV_SLOTS, ceili(o.size() / 6.0) * 6):
		o.append("")
		n.append(0)


static func _clear(i: int) -> void:
	Game.inv_order[i] = ""
	Game.inv_n[i] = 0


static func _put(id: String, amount: int) -> void:
	var j := Game.inv_order.find("")
	if j == -1:
		j = Game.inv_order.size()
		Game.inv_order.append("")
		Game.inv_n.append(0)
	Game.inv_order[j] = id
	Game.inv_n[j] = amount


## Größe des Hauptstapels (in der Hotbar oder im Rucksack).
static func main_amount(id: String) -> int:
	var a: int = Game.count(id)
	for i in mini(Game.inv_order.size(), Game.inv_n.size()):
		if Game.inv_order[i] == id:
			a -= int(Game.inv_n[i])
	return maxi(0, a)


static func main_slot(id: String) -> int:
	for i in Game.inv_order.size():
		if Game.inv_order[i] == id and Game.inv_n[i] == 0:
			return i
	return -1


static func amount(i: int) -> int:
	if Game.inv_order[i] == "":
		return 0
	return Game.inv_n[i] if Game.inv_n[i] > 0 else main_amount(Game.inv_order[i])


## Stapel halbieren: die (kleinere) Hälfte kommt auf den nächsten freien Platz.
static func split(i: int) -> void:
	var half := amount(i) / 2
	if half < 1:
		return
	if Game.inv_n[i] > 0:
		Game.inv_n[i] -= half
	_put(Game.inv_order[i], half)


static func split_main(id: String) -> void:
	var half := main_amount(id) / 2
	if half >= 1:
		_put(id, half)


## Stapel von Platz a auf Platz b ziehen: gleiche Sorte wird vereint, sonst tauschen sie.
static func move(a: int, b: int) -> void:
	var o: Array = Game.inv_order
	var n: Array = Game.inv_n
	if a == b:
		return
	if o[a] == o[b]:
		n[b] = 0 if n[a] == 0 or n[b] == 0 else n[a] + n[b]
		_clear(a)
		return
	var id: String = o[a]
	var k: int = n[a]
	o[a] = o[b]
	n[a] = n[b]
	o[b] = id
	n[b] = k


## Dieser Stapel wandert in die Hotbar: er wird zum Hauptstapel (liegt dort schon welcher, kommt er dazu).
static func to_hotbar(i: int) -> void:
	var id: String = Game.inv_order[i]
	if id not in Game.hotbar and Game.inv_n[i] > 0:
		var m := main_slot(id)
		if m >= 0:
			Game.inv_n[m] = main_amount(id)
	_clear(i)


## k Stück gehen von diesem Stapel weg (gleich danach wird der Bestand um k kleiner).
static func take(i: int, k: int) -> void:
	if Game.inv_n[i] > 0:
		Game.inv_n[i] -= k
		if Game.inv_n[i] <= 0:
			_clear(i)
