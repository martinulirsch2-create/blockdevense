extends Node
## Unstimmigkeiten in den Spieldaten: Symbole, deutsche Namen, Herkunft und Verwendung jedes Gegenstands, Gold-Schleifen beim Händler.


func _ready() -> void:
	var src := ""
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd") and f != "lang_de.gd":
			src += FileAccess.get_file_as_string("res://scripts/" + f)
	var de: Dictionary = preload("res://scripts/lang_de.gd").D
	var made := {}
	var used := {}
	for id in Game.BLUEPRINTS:
		var bp: Dictionary = Game.BLUEPRINTS[id]
		if not de.has(bp.name):
			print("TEST ohne Deutsch (Bauplan): ", id, " ", bp.name)
		if bp.has("item"):
			made[bp.item] = true
			if not Game.ITEM_NAMES.has(bp.item):
				print("TEST Bauplan liefert unbekannten Gegenstand: ", id, " ", bp.item)
		for c in bp.get("cost", {}):
			used[c] = true
			if not Game.ITEM_NAMES.has(c):
				print("TEST Bauplan braucht unbekannten Gegenstand: ", id, " ", c)
	for id in Game.ITEM_NAMES:
		var n: String = Game.ITEM_NAMES[id]
		if not de.has(n):
			print("TEST ohne Deutsch: ", id, " ", n)
		if not id.begins_with("key_") and src.count("\"%s\"" % id) <= 2:
			print("TEST kaum verwendet: ", id, " ", src.count("\"%s\"" % id))
	# Gold-Schleife: Rohstoffe kaufen/abbauen ist frei, aber nie darf das Ergebnis eines Rezepts viel mehr bringen als die Zutaten
	var rec: Dictionary = preload("res://scripts/worker.gd").RECIPES
	for price: Dictionary in [preload("res://scripts/trader.gd").PRICES, preload("res://scripts/caravan.gd").BUY_ALL]:
		for s in rec:
			for r in rec[s]:
				var a := 0.0
				var b := 0.0
				for k in r[2]:
					a += price.get(k, 0.0) * r[2][k]
				for k in r[3]:
					b += price.get(k, 0.0) * r[3][k]
				if b > a * 2.5:
					print("TEST Goldmaschine ", s, " ", r[0], " rein ", snappedf(a, 0.1), " raus ", snappedf(b, 0.1))
	for id in Game.RESEARCH:
		var r: Dictionary = Game.RESEARCH[id]
		for c in r.get("cost", {}):
			if not Game.ITEM_NAMES.has(c) and c != "gold":
				print("TEST Forschung braucht unbekannt: ", id, " ", c)
	print("TEST fertig ", Game.ITEM_NAMES.size(), " Gegenstände, ", Game.BLUEPRINTS.size(), " Baupläne")
	get_tree().quit()
