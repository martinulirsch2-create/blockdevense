extends Node
## Was Arbeiter vermissen, muss in der Liste und in der Sprechblase ganz deutsch sein. Dazu Namen aller Baupläne und Gegenstände.


func _ready() -> void:
	Game.set_language("de", false)
	var en := RegEx.create_from_string("(?i)\\b(the|and|your|you|with|needs?|for|is|are|not|to|of|has|at|a|an|or|no|empty|first)\\b")
	var bad := 0
	var all := ["crops are growing – no room for more fields at the farmhouse", "lake is frozen – waiting for spring", "needs an axe", "needs Stone Axe or better", "needs a bucket",
		"needs a farmhouse (research table)", "needs a fishing rod", "needs a food storage", "needs a material storage", "needs a work area (map M)", "needs an ammo depot", "needs an oven",
		"needs arrows in the ammo depot", "needs food storage", "needs seeds", "needs arrows", "needs a staff to heal", "no pitch spring discovered", "no pond explored", "nothing to cook", "pitch springs empty – waiting", "sleeps outside"]
	for id in ["wood", "arrow", "coal", "iron", "wheat"]:
		all.append("no " + Game.item_name(id))
	for p in load("res://scripts/worker.gd").PROD.values():
		all.append("needs a " + Game.BLUEPRINTS[p].name)
	for s: String in all:
		var said: String = "I need " + s.trim_prefix("needs ") + "." if s.begins_with("needs ") else s[0].to_upper() + s.substr(1) + "."
		for t in [s, said]:
			var de := String(TranslationServer.translate(t))
			if de == t or en.search(de):
				bad += 1
				print("TEST FEHLER ", t, "  ->  ", de)
	print("TEST Fehler ", bad, " von ", all.size() * 2)
	print("TEST DONE")
	get_tree().quit()
