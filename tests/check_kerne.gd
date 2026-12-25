extends Node
## Rechnen auf mehreren Kernen: der erste Durchlauf einer Zeile ohne feste Datentypen darf nicht auf mehreren Kernen zugleich
## passieren (Fehler in Godot 4.7, das Spiel stürzt lautlos ab). Ohne die Stichproben in world._parallel kommt "TEST DONE" nie.
## Baut die Welt nicht auf, dauert wenige Sekunden.
func _ready() -> void:
	var w = load("res://scripts/world.gd").new()
	var sum := [0]
	for r in 1500:
		var s := "extends RefCounted\nfunc f(i):\n\tvar L = [i, 2]\n\tvar a = L[0]\n\tvar b = L[1]\n"
		for k in 60:
			s += "\tvar c%d = a + b * %d - a\n" % [k, k + r]
		var g := GDScript.new()
		g.source_code = s
		g.reload()
		var o = g.new()
		w._parallel(64, o.f)
		sum[0] += 1
	print("TEST ", "OK" if sum[0] == 1500 else "FEHLER", " Kerne ", sum[0])
	w.free()
	print("TEST DONE")
	get_tree().quit()
