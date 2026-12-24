extends Node
## Alle Namen und Beschreibungen aus game.gd müssen im deutschen Wörterbuch stehen. Gleich lautende Wörter sind erlaubt.
const SAME := ["Silver", "Gold", "Name", "Warm", "Butter", "Honig", "Radius", "Start", "Region", "Arm", "Hammer", "Archer"]


func _ready() -> void:
	var de: Translation = load("res://scripts/lang.gd").new()
	var miss := {}
	var consts: Dictionary = Game.get_script().get_script_constant_map()
	var todo := []
	for k in ["ITEM_NAMES", "RINGS", "GEAR_NAMES", "BLUEPRINTS", "RESEARCH", "ELEMENT_NAMES", "ELEMENT_HINTS", "DIFFICULTY_TEXT", "SKILLS", "SPELL_DEFS", "MAGIC_RESEARCH", "CLASSES", "STAT_NAMES", "CATEGORIES", "RULE_DEFS", "ACHIEVEMENTS"]:
		todo.append([k, consts.get(k)])
	while not todo.is_empty():
		var t: Array = todo.pop_back()
		var v = t[1]
		if v is Dictionary:
			for k in v:
				if not k in ["cat", "item", "station", "icon", "req", "size", "gear", "wand", "talent", "per_m", "items", "bp", "cost", "need", "badge", "type", "kind"]:
					todo.append([t[0] + "." + str(k), v[k]])
		elif v is Array:
			for i in v.size():
				todo.append(["%s[%d]" % [t[0], i], v[i]])
		elif v is String and v.length() > 2 and (v[0] == v[0].to_upper() and v[0].to_lower() != v[0].to_upper()):
			if String(de._get_message(v, &"")) == v and not v in SAME:
				miss[v] = t[0]
	var lit := RegEx.create_from_string("\"([A-Z\\[][^\"]* [^\"]*)\"")   # ganze Sätze direkt aus dem Quelltext
	for f in ["tax", "collector", "torn_book", "book_prop"]:
		for line in FileAccess.get_file_as_string("res://scripts/%s.gd" % f).split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			for r in lit.search_all(line):
				var v := r.get_string(1).c_unescape()
				if String(de._get_message(v, &"")) == v and not v in SAME:
					miss[v] = f
	for m in miss:
		print("TEST fehlt ", miss[m], ": ", m.c_escape())
	print("TEST ohne Deutsch: ", miss.size())
	print("TEST Muster: ", de._get_message("3 Wood (you have 4)", &""), " | ", de._get_message("Only in the Sawmill", &""), " | ", de._get_message("Workbench only", &""))
	get_tree().quit()
