extends RefCounted
## Inventar mit festen Plätzen wie eine Minecraft-Truhe: jeder Platz hält einen Stapel
## eines Gegenstands (bis STACK Stück, Werkzeuge/Rüstung einzeln).
## Benutzt von Werkstofflager, Munitionslagern und der Tasche der Arbeiter.

signal changed

const STACK := 64

var slots: Array = []   # je Platz {} (leer) oder {"id": String, "n": int}
var allowed: Array = []   # leer = alles erlaubt (Munitionslager: nur Munition)


func _init(size := 9) -> void:
	resize(size)


func resize(size: int) -> void:
	while slots.size() < size:
		slots.append({})
	changed.emit()


## Wie resize, macht aber auch kleiner: dabei verschwinden nur leere Plätze, nie Gegenstände.
func fit(size: int) -> void:
	for i in range(slots.size() - 1, -1, -1):
		if slots.size() > size and slots[i].is_empty():
			slots.remove_at(i)
	resize(size)


func size() -> int:
	return slots.size()


static func stack_max(id: String) -> int:
	if id in Game.TOOLS or Game.is_gear(id):
		return 1
	return STACK


func count(id: String) -> int:
	var n := 0
	for s in slots:
		if not s.is_empty() and s.id == id:   # id "" darf keinen leeren Platz treffen
			n += s.n
	return n


func total() -> int:
	var n := 0
	for s in slots:
		n += s.get("n", 0)
	return n


## Wie voll (0..1): belegte Stapelplätze anteilig.
func fill() -> float:
	if slots.is_empty():
		return 0.0
	var f := 0.0
	for s in slots:
		if not s.is_empty():
			f += float(s.n) / stack_max(s.id)
	return minf(f / slots.size(), 1.0)


## Legt n Stück hinein, so weit Platz ist. Gibt zurück, wie viele nicht hineinpassten.
func add(id: String, n: int) -> int:
	if not accepts(id):
		return n
	var cap := stack_max(id)
	for s in slots:   # erst vorhandene Stapel auffüllen
		if n <= 0:
			break
		if s.get("id", "") == id and s.n < cap:
			var k := mini(n, cap - s.n)
			s.n += k
			n -= k
	for i in slots.size():   # dann leere Plätze
		if n <= 0:
			break
		if slots[i].is_empty():
			var k := mini(n, cap)
			slots[i] = {"id": id, "n": k}
			n -= k
	changed.emit()
	return n


## Wie viele von id noch hineinpassen.
func accepts(id: String) -> bool:
	return allowed.is_empty() or id in allowed


func room(id: String) -> int:
	if not accepts(id):
		return 0
	var cap := stack_max(id)
	var r := 0
	for s in slots:
		if s.is_empty():
			r += cap
		elif s.id == id:
			r += cap - s.n
	return r


## Nimmt bis zu n Stück heraus. Gibt zurück, wie viele es wirklich waren.
func take(id: String, n: int) -> int:
	var got := 0
	for i in range(slots.size() - 1, -1, -1):
		if got >= n:
			break
		var s: Dictionary = slots[i]
		if s.get("id", "") == id:
			var k := mini(n - got, s.n)
			s.n -= k
			got += k
			if s.n <= 0:
				slots[i] = {}
	if got > 0:
		changed.emit()
	return got


## Ganzen Platz leeren; gibt {"id", "n"} zurück (oder {}).
func take_slot(i: int) -> Dictionary:
	var s: Dictionary = slots[i]
	slots[i] = {}
	changed.emit()
	return s


## Stapel auf einen bestimmten Platz legen (Truhen-Fenster). Gibt den Rest zurück.
func put_slot(i: int, id: String, n: int) -> int:
	if not accepts(id):
		return n
	var s: Dictionary = slots[i]
	if s.is_empty():
		var k := mini(n, stack_max(id))
		slots[i] = {"id": id, "n": k}
		changed.emit()
		return n - k
	if s.id != id:
		return n
	var k := mini(n, stack_max(id) - s.n)
	s.n += k
	changed.emit()
	return n - k


## Aufräumen: angefangene Stapel zusammenlegen und nach Art, dann nach Namen ordnen (leere Plätze ans Ende).
func sort_slots() -> void:
	var c := contents()
	var rank := func(id: String) -> int:
		if id in Game.TOOLS or Game.is_gear(id):
			return 2
		return 1 if id in Game.FOOD_ITEMS else 0
	var order := c.keys()
	order.sort_custom(func(a, b):
		var ra: int = rank.call(a)
		var rb: int = rank.call(b)
		return Game.item_name(a) < Game.item_name(b) if ra == rb else ra < rb)
	var out := []
	for id in order:
		var n: int = c[id]
		while n > 0:
			var k := mini(n, stack_max(id))
			out.append({"id": id, "n": k})
			n -= k
	for i in slots.size():
		slots[i] = out[i] if i < out.size() else {}
	changed.emit()


## Alle Gegenstände als {id: Anzahl}.
func contents() -> Dictionary:
	var out := {}
	for s in slots:
		if not s.is_empty():
			out[s.id] = out.get(s.id, 0) + s.n
	return out


## Häufigster Gegenstand (für die Optik des Lagers).
func ids() -> Array:
	var out := []
	for s in slots:
		if not s.is_empty() and s.id not in out:
			out.append(s.id)
	return out
