extends Translation
## Deutsche Übersetzung zur Laufzeit: genaue Treffer aus lang_de.gd, sonst Muster mit %d/%s, sonst Zeilen und Satzteile einzeln.
## So müssen zusammengesetzte Texte im Spiel nicht umgebaut werden.

const D := preload("res://scripts/lang_de.gd").D
const SEPS := ["\n", "  ·  ", "   ·   ", " · ", "  –  ", " + ", ": ", ", ", "  "]
const CACHE_MAX := 3000

var _cache := {}
var _pats: Array = []      # [längstes festes Stück, RegEx, deutsche Vorlage, Zahl fester Zeichen, Reihenfolge der Platzhalter]
var _hold := RegEx.create_from_string("%[+0-9.]*[dsf]|%%")
var _core := RegEx.create_from_string("^([^\\p{L}\\[]*)(.*?)([^\\p{L}\\])]*)$")


func _init() -> void:
	locale = "de"
	var esc := RegEx.create_from_string("[\\\\^$.|?*+()\\[\\]{}]")
	for k: String in D:
		if not "%" in k:
			continue
		var pat := "(?s)^"
		var last := 0
		var best := ""
		var fixed := 0
		var pct := true
		for m in _hold.search_all(k):
			var lit := k.substr(last, m.get_start() - last)
			pat += esc.sub(lit, "\\$0", true)
			fixed += lit.length()
			best = lit if lit.length() > best.length() else best
			last = m.get_end()
			if m.get_string() == "%%":
				pat += "%"
			else:
				pct = false
				pat += "(.*?)" if m.get_string().ends_with("s") else "([+-]?[0-9.]+)"
		var end := k.substr(last)
		best = end if end.length() > best.length() else best
		pat += esc.sub(end, "\\$0", true) + "$"
		if not pct and best.strip_edges() != "":
			_pats.append([best, RegEx.create_from_string(pat), D[k], fixed + end.length()])
	_pats.sort_custom(func(a, b): return a[3] > b[3])   # genauere Muster zuerst


func _get_message(src: StringName, ctx: StringName) -> StringName:
	var s := String(src)
	if ctx == &"compass":
		return StringName(s.replace("E", "O"))   # Osten; einzelne Buchstaben gehören nicht ins Wörterbuch
	if s == "":
		return src
	if _cache.has(s):
		return _cache[s]
	var out := _find(s, 0)
	if _cache.size() > CACHE_MAX:
		_cache.clear()
	_cache[s] = StringName(out)
	return _cache[s]


func _find(s: String, depth: int) -> String:
	if D.has(s):
		var hit: String = D[s]
		return hit.replace("%%", "%") if "%%" in s else hit
	if depth > 8 or s.length() < 2:
		return s
	if s.begins_with("I need "):   # Arbeiter sagt, was ihm fehlt: wie "needs an axe" im Dorfbuch, nur in der Ich-Form
		var de := _find("needs " + s.trim_prefix("I need ").trim_suffix("."), depth + 1)
		if de.begins_with("braucht"):
			return "Ich brauche" + de.trim_prefix("braucht") + "."
	if s.begins_with("no ") and D.has(s.substr(3)):   # "no Wood": geht für jedes Geschlecht
		return "es fehlt: " + D[s.substr(3)]
	if s.ends_with(".") and s[0] != s[0].to_lower():   # Meldung aus der Liste als Satz gesprochen
		var plain := s[0].to_lower() + s.substr(1, s.length() - 2)
		if D.has(plain) or plain.begins_with("no "):
			var de := _find(plain, depth + 1)
			if de != plain:
				return de[0].to_upper() + de.substr(1) + "."
	for p in _pats:
		if not p[0] in s:
			continue
		var m: RegExMatch = p[1].search(s)
		if m == null:
			continue
		var i := [0]
		var got := m.strings
		var out := ""
		var last := 0
		var de: String = p[2]
		for h in _hold.search_all(de):
			out += de.substr(last, h.get_start() - last)
			last = h.get_end()
			if h.get_string() == "%%":
				out += "%"
			else:
				i[0] += 1
				out += _find(got[i[0]], depth + 1) if i[0] < got.size() else ""
		return out + de.substr(last)
	for sep in SEPS:
		if sep in s:
			var parts := s.split(sep)
			var any := false
			for j in parts.size():
				var t := _find(parts[j], depth + 1)
				any = any or t != parts[j]
				parts[j] = t
			if any:
				return sep.join(parts)
	var t := s.strip_edges()
	if t.begins_with("(") and t.ends_with(")") and t.count("(") == 1:   # Zusatz in Klammern
		return s.replace(t, "(%s)" % _find(t.substr(1, t.length() - 2), depth + 1))
	var c := _core.search(s)   # Zahlen, Zeichen und Leerstellen außen herum abtrennen: "+3 Wood", "⚠ ..."
	if c and c.get_string(2) != s and c.get_string(2).length() > 1:
		return c.get_string(1) + _find(c.get_string(2), depth + 1) + c.get_string(3)
	return s
