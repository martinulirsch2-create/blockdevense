extends RefCounted
## Was über alle Spiele hinweg bleibt (user://profile.cfg): Erfolge, Lebensstatistik und Freischaltungen.
## Je Welt (Weltsaat) werden nur Höchstwerte gemerkt: Neuladen eines Spielstands zählt nichts doppelt.

const STATS := [["nights", "Nights repelled"], ["best", "Longest camp (days)"], ["kills", "Enemies defeated"], ["castles", "Castles conquered"],
	["trees", "Trees felled"], ["stones", "Stones mined"], ["built", "Built"], ["given", "Evenings the fire was stoked"], ["games", "Worlds started"], ["lost", "Camps lost"]]
## [Kennung, Art, nötige Echos, Name, Beschreibung]. Echos: 1 je Nacht, 4 je Burg, 3 für ein gefallenes Lager, 10 je Ende.
const UNLOCKS := [
	["wood", "kit", 3, "Woodcutter's Kit", "Stone axe, 20 wood and 10 sticks"],
	["hunter", "kit", 8, "Hunter's Kit", "Bow, 25 arrows and 4 cooked meat"],
	["stone", "totem", 15, "Granite Tower", "Half again as much health, but it heals only half as fast"],
	["merchant", "kit", 22, "Merchant's Kit", "150 gold"],
	["winter", "world", 30, "Endless Winter", "The snow never melts: cold and hungry from the first day"],
	["builder", "kit", 40, "Builder's Kit", "40 wood, 30 stone and 10 nails"],
	["blood", "totem", 50, "Scrap-Iron Tower", "The iron of every fallen attacker mends it, but it has a fifth less health"],
	["moon", "world", 65, "Eternal Blood Moon", "From the third night on, the moon bleeds every night"],
	["gold", "totem", 80, "Toll Tower", "40 % more gold each night, but a quarter more attackers"],
]
const NONE := {"kit": ["No starting gear", "You start with empty hands"], "totem": ["Old Tower", "The beacon you know"], "world": ["Changing Seasons", "The world you know"]}

static var _d := {}


## Tests bekommen eigene Dateien, damit sie nie etwas vom Spieler überschreiben.
static func file(name: String) -> String:
	for a in OS.get_cmdline_args():
		if "tests/" in a:
			return "user://test_" + name
	return "user://" + name


static func d() -> Dictionary:
	if _d.is_empty():
		var c := ConfigFile.new()
		c.load(file("profile.cfg"))
		_d = {"worlds": c.get_value("profile", "worlds", {}), "ach": c.get_value("profile", "ach", {})}
	return _d


static func save() -> void:
	var c := ConfigFile.new()
	for k in d():
		c.set_value("profile", k, _d[k])
	c.save(file("profile.cfg"))


static func total(k: String) -> int:
	var n := 0
	for w in d().worlds.values():
		if k == "best":
			n = maxi(n, int(w.get("days", 0)))
		else:
			n += 1 if k == "games" else int(w.get(k, 0))
	return n


static func echoes() -> int:
	return total("nights") + 4 * total("castles") + 3 * total("lost") + 10 * total("ended")


static func has(id: String) -> bool:
	return UNLOCKS.any(func(u): return u[0] == id and echoes() >= u[2])


## Nächste Freischaltung oder [] (alles frei).
static func next() -> Array:
	for u in UNLOCKS:
		if echoes() < u[2]:
			return u
	return []


## Stand einer Welt festhalten. Liefert, was dadurch neu frei geworden ist.
static func bank(w: Node, extra := {}) -> Array:
	var now := {"nights": Game.waves_done, "days": w.day_count, "kills": w.kill_count, "castles": w.castles_won.size(), "given": w.story.given,
		"trees": Game.stats.get("trees", 0), "stones": Game.stats.get("stones", 0), "built": Game.stats.get("built", 0)}
	now.merge(extra)
	var before := echoes()
	var rec: Dictionary = d().worlds.get(w.world_seed, {})
	for k in now:
		rec[k] = maxi(int(rec.get(k, 0)), int(now[k]))
	_d.worlds[w.world_seed] = rec
	save()
	var fresh := UNLOCKS.filter(func(u): return u[2] > before and u[2] <= echoes())
	for u in fresh:
		Game.notify("Unlocked for new worlds: %s" % u[3])
	return fresh


## Startausrüstung einer neuen Welt.
static func give_kit(id: String) -> void:
	var items: Dictionary = {"wood": {"axe": 1, "wood": 20, "stick": 10}, "hunter": {"bow": 1, "arrow": 25, "cooked_meat": 4},
		"builder": {"wood": 40, "stone": 30, "nail": 10}}.get(id, {})
	for k in items:
		Game.add_item(k, items[k])
		if k in Game.TOOLS:
			Game.quick_to_hotbar(k)
	if id == "merchant":
		Game.add_money(150)


## Erfolge und Lebensstatistik als fertige Liste (Hauptmenü und Pausenmenü).
static func fill(box: VBoxContainer) -> void:
	var UI := preload("res://scripts/ui_style.gd")
	var got: Dictionary = d().ach
	var st := GridContainer.new()
	st.columns = 4
	st.add_theme_constant_override("h_separation", 22)
	for s in STATS:
		st.add_child(UI.label(s[1], 15, Color(0.85, 0.82, 0.75)))
		st.add_child(UI.label(str(total(s[0])), 15, Color(1, 0.85, 0.45)))
	st.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(st)
	var n := next()
	box.add_child(UI.label("Echoes: %d" % echoes() if n.is_empty() else "Echoes: %d  ·  next at %d: %s" % [echoes(), n[2], TranslationServer.translate(n[3])], 17, Color(0.6, 1.0, 0.65)))
	box.add_child(UI.label("%d of %d done" % [got.size(), Game.ACHIEVEMENTS.size()], 18, Color(1, 0.85, 0.5)))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 2)
	for a in Game.ACHIEVEMENTS:
		var ok: bool = got.has(a[0])
		g.add_child(UI.label(("🏆 " if ok else "·  ") + TranslationServer.translate(a[1]), 16, Color(1, 0.82, 0.35) if ok else Color(0.6, 0.58, 0.55)))
		var l := UI.label(a[2], 15, Color(0.9, 0.88, 0.8) if ok else Color(0.55, 0.53, 0.5))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		g.add_child(l)
	box.add_child(g)
