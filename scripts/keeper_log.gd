extends VBoxContainer
## Das Buch der Wächter: was über alle Welten bleibt (profile.gd), als Bild statt als Tabelle.
## Seite 1: Kette von Signalfeuern über die Hügel, jedes Echo trägt das Licht ein Stück weiter. Seite 2: Medaillen. Seite 3: Lebenswerk.

const UI := preload("res://scripts/ui_style.gd")
const GOLD := Color(1.0, 0.82, 0.4)
const GREEN := Color(0.6, 1.0, 0.65)
const W := 900.0
## Bild je Freischaltung: Symbol, "@…" = hier gezeichnet (_sign)
const PIC := {"wood": "axe", "hunter": "bow", "merchant": "@coin", "builder": "beam", "stone": "@tower:9aa0a4", "blood": "@tower:b0603a", "gold": "@tower:e0b040",
	"winter": "fx_ice", "moon": "@moon:d8412e", "kit": "@none", "totem": "@tower:a08468", "world": "sapling"}
## Medaillen: Bild und, wo zählbar, [Wert, Ziel] für den Ring
const MEDAL := {"tree1": ["sapling"], "trees25": ["axe", "trees", 25], "stones25": ["iron_pickaxe", "stones", 25], "built50": ["workbench", "built", 50], "taxfree": ["iron_sword"],
	"wave1": ["shield"], "wave10": ["palisade", "nights", 10], "kills100": ["sword", "kills", 100], "rich": ["@coin"], "week": ["candle", "days", 7], "workers5": ["hut"], "camp3": ["house"],
	"castle": ["stone_gate"], "doors": ["key_d1"], "temple": ["fx_curse"], "dwarf": ["anvil"], "nights20": ["torch", "nights", 20], "moons": ["@moon:e8e2c8"], "nemesis": ["chief_helmet"],
	"level20": ["magic_table"], "rich5000": ["personal_chest"], "castles3": ["round_tower", "castles", 3], "royal": ["ring_king"], "offer10": ["campfire", "given", 10], "refuse10": ["coal"],
	"winter5": ["fx_ice"], "moon5": ["@moon:d8412e"], "end_feed": ["@tower:ffb050"], "end_burn": ["stone_pile"], "end_watch": ["watchtower"]}
const LIFE := {"nights": "torch", "best": "candle", "kills": "sword", "castles": "stone_gate", "trees": "axe", "stones": "iron_pickaxe", "built": "workbench", "given": "campfire", "games": "treasure_map", "lost": "stone_pile"}
const SOURCES := [["nights", 1, "Night held"], ["castles", 4, "Castle taken"], ["lost", 3, "Camp fallen"], ["ended", 10, "Story ended"]]

static var _glow: GradientTexture2D
static var _pics := {}   # Bilder festhalten: ein nur zum Zeichnen geladenes ist im nächsten Augenblick wieder weg
var pages: Array[Control] = []
var _tabs: Array[Button] = []


func _init() -> void:
	add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	for n in ["Chain of Fires", "Achievements", "Life's Work"]:
		var b := UI.button(n, show_page.bind(_tabs.size()))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(200, 42)
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_stylebox_override("pressed", UI.frame(Color(0.5, 0.33, 0.12), 1.0, 10))
		row.add_child(b)
		_tabs.append(b)
	pages = [_fires(), _medals(), _life()]
	for p in pages:
		add_child(p)
	show_page(0)


## Ganzes Fenster mit Titel und „Zurück“ (Hauptmenü und Pause). high = Bildschirmhöhe.
static func window(high: float, close: Callable) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.frame(Color(0.17, 0.12, 0.08), 0.98, 22))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(UI.title("Keeper's Log", 44))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(920, minf(520.0, high - 220.0))
	v.add_child(sc)
	var log: Control = load("res://scripts/keeper_log.gd").new()
	log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(log)
	var back := UI.button("Back", close)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(back)
	return dim


func show_page(i: int) -> void:
	for k in pages.size():
		pages[k].visible = k == i
		_tabs[k].set_pressed_no_signal(k == i)


# ---------------------------------------------------------------- Zeichnen
static func _light(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	c.draw_texture_rect(_glow, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


static func _flame(c: CanvasItem, at: Vector2, h: float, t: float) -> void:
	_light(c, at + Vector2(0, -h * 0.4), h * 2.6, Color(1.0, 0.55, 0.15, 0.32 + 0.05 * sin(t * 7.0)))
	for l in [[1.0, Color(0.95, 0.35, 0.08)], [0.68, Color(1.0, 0.65, 0.15)], [0.38, Color(1.0, 0.94, 0.65)]]:
		var k: float = h * l[0]
		var tip := Vector2(sin(t * 5.0 + l[0] * 3.0) * h * 0.12, -k * (1.0 + 0.1 * sin(t * 9.0 + l[0] * 5.0)))
		var p := PackedVector2Array([at])
		for q in [Vector2(-0.30, -0.18), Vector2(-0.24, -0.48), Vector2(-0.08, -0.74)]:
			p.append(at + q * k + Vector2(tip.x * -q.y, 0))
		p.append(at + tip)
		for q in [Vector2(0.10, -0.70), Vector2(0.27, -0.44), Vector2(0.30, -0.16)]:
			p.append(at + q * k + Vector2(tip.x * -q.y, 0))
		c.draw_colored_polygon(p, l[1])


## Steinturm mit Feuerschale, Fuß bei at.
static func _tower(c: CanvasItem, at: Vector2, h: float, col: Color, lit: bool, t := 0.0) -> void:
	var w := h * 0.24
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-w, 0), at + Vector2(-w * 0.7, -h * 0.8), at + Vector2(w * 0.7, -h * 0.8), at + Vector2(w, 0)]), col)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(w * 0.25, 0), at + Vector2(w * 0.2, -h * 0.8), at + Vector2(w * 0.7, -h * 0.8), at + Vector2(w, 0)]), col.darkened(0.25))
	for i in 4:   # Fugen
		var y := -h * (0.14 + 0.17 * i)
		c.draw_line(at + Vector2(-w * (1.0 + y / h * 0.35), y), at + Vector2(w * (1.0 + y / h * 0.35), y), col.darkened(0.4), maxf(1.0, h * 0.02))
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-w * 1.25, -h), at + Vector2(-w * 0.8, -h * 0.8), at + Vector2(w * 0.8, -h * 0.8), at + Vector2(w * 1.25, -h)]), col.lightened(0.12))
	if lit:
		_flame(c, at + Vector2(0, -h * 0.96), h * 0.62, t)


## Runde Plakette mit Bild. ring = Farbe des Rands, part = Fortschritt des Rings (1 = voll), dim = noch nicht geschafft.
static func medallion(c: CanvasItem, o: Vector2, r: float, pic: String, ring: Color, dim := false, part := 0.0) -> void:
	c.draw_circle(o + Vector2(0, r * 0.08), r * 1.1, Color(0, 0, 0, 0.4), true, -1.0, true)
	c.draw_circle(o, r * 1.06, Color(0.09, 0.06, 0.04), true, -1.0, true)
	c.draw_circle(o, r, Color(0.13, 0.1, 0.08) if dim else Color(0.27, 0.19, 0.11), true, -1.0, true)
	if not dim:
		_light(c, o - Vector2(0, r * 0.25), r * 0.95, Color(1.0, 0.8, 0.45, 0.28))
	c.draw_arc(o, r, 0, TAU, 48, Color(0.3, 0.25, 0.2) if dim else ring, r * 0.1, true)
	if dim and part > 0.0:
		c.draw_arc(o, r, -PI / 2, -PI / 2 + TAU * part, 48, GREEN.darkened(0.15), r * 0.1, true)
	_sign(c, o, r, pic, Color(0.42, 0.42, 0.45, 0.75) if dim else Color.WHITE)


static func _sign(c: CanvasItem, o: Vector2, r: float, pic: String, tint: Color) -> void:
	var a := pic.split(":")
	match a[0]:
		"@none":
			c.draw_line(o - Vector2(r * 0.3, 0), o + Vector2(r * 0.3, 0), Color(0.75, 0.68, 0.55), r * 0.1, true)
		"@coin":
			for k in [[Vector2(0.2, 0.2), 0.34], [Vector2(-0.16, -0.1), 0.42]]:
				var q: Vector2 = o + k[0] * r
				c.draw_circle(q, r * k[1], Color(0.45, 0.29, 0.05) * tint, true, -1.0, true)
				c.draw_circle(q, r * k[1] * 0.88, Color(0.98, 0.76, 0.22) * tint, true, -1.0, true)
				c.draw_arc(q, r * k[1] * 0.62, 0, TAU, 24, Color(0.75, 0.52, 0.1) * tint, r * 0.05, true)
		"@moon":
			var col := Color(a[1]) * tint
			_light(c, o, r * 0.85, Color(col, 0.4 * tint.a))
			c.draw_circle(o, r * 0.5, col, true, -1.0, true)
			for k in [[Vector2(-0.16, -0.12), 0.12], [Vector2(0.17, 0.05), 0.09], [Vector2(-0.05, 0.22), 0.07]]:
				c.draw_circle(o + k[0] * r, r * k[1], col.darkened(0.2), true, -1.0, true)
		"@tower":
			_tower(c, o + Vector2(0, r * 0.68), r * 0.95, Color(a[1]) * tint, tint == Color.WHITE, 0.4)
		_:
			if not _pics.has(pic):
				_pics[pic] = load("res://assets/icons/%s.png" % pic)
			c.draw_texture_rect(_pics[pic], Rect2(o - Vector2(r, r) * 0.68, Vector2(r, r) * 1.36), false, tint)


static func _text(c: CanvasItem, at: Vector2, w: float, s: String, px: int, col: Color) -> void:
	var f := UI.body_font()
	for word in s.replace("-", " ").split(" "):   # ein langes Wort lässt sich nicht umbrechen: kleiner schreiben
		while px > 9 and f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w - 2.0:
			px -= 1
	for q in [[Vector2(1.5, 1.5), Color(0, 0, 0, 0.8 * col.a)], [Vector2.ZERO, col]]:
		c.draw_multiline_string(f, at + Vector2(-w / 2, 0) + q[0], s, HORIZONTAL_ALIGNMENT_CENTER, w, px, 3, q[1])


# ---------------------------------------------------------------- Seite 1: Kette der Signalfeuer
func _fires() -> Control:
	var P := Game.Profile
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.add_child(chain(0, P.echoes()))
	var row := HBoxContainer.new()   # woher die Echos kommen
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	for s in SOURCES:
		var n: int = P.total(s[0])
		var c := Control.new()
		c.custom_minimum_size = Vector2(212, 58)
		c.draw.connect(func():
			medallion(c, Vector2(30, 29), 25, {"nights": "@moon:e8e2c8", "castles": "stone_gate", "lost": "stone_pile", "ended": "treasure_map"}[s[0]], GOLD, n == 0)
			var f := UI.body_font()
			c.draw_string(f, Vector2(64, 25), tr(s[2]), HORIZONTAL_ALIGNMENT_LEFT, 148, 16, Color(0.95, 0.88, 0.75))
			c.draw_string(f, Vector2(64, 46), "%d × %d" % [n, s[1]], HORIZONTAL_ALIGNMENT_LEFT, 126, 16, GREEN if n > 0 else Color(0.6, 0.57, 0.5)))
		row.add_child(c)
	return v


## Bild der Kette. Das Licht wandert von from bis to Echos (auch am Spielende).
static func chain(from: int, to: int) -> Control:
	var P := Game.Profile
	var c := Control.new()
	c.custom_minimum_size = Vector2(W, 300)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.clip_contents = true
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var st := {"t": 0.0, "at": float(from), "over": -1, "last": Time.get_ticks_msec()}
	var beat := Timer.new()   # Feuer flackert, Licht wandert
	beat.wait_time = 0.033
	beat.autostart = true
	beat.timeout.connect(func():
		if c.is_visible_in_tree():
			c.queue_redraw())
	c.add_child(beat)
	var n := P.UNLOCKS.size()
	var gap := (W - 110.0) / n
	var ridge := func(x: float) -> float: return 200.0 + sin(x * 0.0355 + 0.6) * 15.0 + sin(x * 0.011) * 10.0
	var spot := func(i: int) -> Vector2:   # 0 = erstes Feuer, danach die Freischaltungen
		var x := 48.0 + gap * i
		return Vector2(x, ridge.call(x))
	var need := func(i: int) -> float: return 0.0 if i == 0 else float(P.UNLOCKS[i - 1][2])
	c.gui_input.connect(func(e):
		if e is InputEventMouse:
			st.over = clampi(roundi((e.position.x - 48.0) / gap), 0, n) - 1)
	c.mouse_exited.connect(func(): st.over = -1)
	c.draw.connect(func():
		st.t += minf(0.1, (Time.get_ticks_msec() - st.last) / 1000.0)
		st.last = Time.get_ticks_msec()
		var t: float = st.t
		st.at = lerpf(from, to, smoothstep(0.5, 0.9 + clampf((to - from) * 0.06, 0.0, 2.4), t))   # erst kurz stehen, dann wandert das Licht
		for i in 72:   # Abendhimmel
			c.draw_rect(Rect2(0, i * 3, W, 3), Color(0.04, 0.06, 0.15).lerp(Color(0.42, 0.22, 0.2), pow(i / 71.0, 1.8)))
		for i in 46:
			var q := Vector2(fmod(i * 197.3, W), fmod(i * 83.7, 120.0))
			c.draw_circle(q, 0.7 + (i % 3) * 0.4, Color(1, 1, 0.9, 0.35 + 0.3 * sin(t * 1.4 + i)))
		for l in [[150.0, 0.012, 26.0, Color(0.17, 0.13, 0.2)], [176.0, 0.019, 18.0, Color(0.11, 0.1, 0.15)]]:   # ferne Berge
			var h := PackedVector2Array([Vector2(0, 300)])
			for x in range(0, int(W) + 21, 20):
				h.append(Vector2(x, l[0] + sin(x * l[1] + l[0]) * l[2] + sin(x * l[1] * 2.7) * l[2] * 0.4))
			h.append(Vector2(W, 300))
			c.draw_colored_polygon(h, l[3])
		var hill := PackedVector2Array([Vector2(0, 300)])
		for x in range(0, int(W) + 11, 10):
			hill.append(Vector2(x, ridge.call(float(x)) + 2.0))
		hill.append(Vector2(W, 300))
		c.draw_colored_polygon(hill, Color(0.09, 0.105, 0.075))
		var k := 0   # so weit ist das Licht
		while k < n and st.at >= need.call(k + 1):
			k += 1
		var part: float = 0.0 if k >= n else (st.at - need.call(k)) / (need.call(k + 1) - need.call(k))
		var head := 48.0 + gap * (k + part)
		var way := PackedVector2Array()
		var x := 48.0
		while x < 48.0 + gap * n:
			if x < head:
				way.append(Vector2(x, ridge.call(x) + 3.0))
			elif int(x / 8.0) % 2 == 0:
				c.draw_circle(Vector2(x, ridge.call(x) + 3.0), 1.4, Color(0.65, 0.6, 0.5, 0.45))
			x += 4.0
		way.append(Vector2(head, ridge.call(head) + 3.0))
		if way.size() > 1:
			c.draw_polyline(way, Color(1.0, 0.6, 0.2, 0.25), 9.0, true)
			c.draw_polyline(way, Color(1.0, 0.8, 0.4), 2.6, true)
		for i in n + 1:
			var lit := i <= k
			var o: Vector2 = spot.call(i)
			_tower(c, o + Vector2(0, 4), 34.0, Color(0.42, 0.39, 0.36) if lit else Color(0.2, 0.19, 0.2), lit, t + i * 1.7)
			if i == 0:
				_text(c, o + Vector2(0, 26), gap, TranslationServer.translate("Your first fire"), 13, Color(0.9, 0.82, 0.68))
				continue
			var u: Array = P.UNLOCKS[i - 1]
			var hot: bool = st.over == i - 1
			medallion(c, o + Vector2(0, -86), 31.0 if hot else 27.0, PIC[u[0]], GOLD, not lit, part if i == k + 1 else 0.0)
			_text(c, o + Vector2(0, 26), gap + 6.0, TranslationServer.translate(u[3]), 13, GOLD if hot else (Color(1, 0.92, 0.75) if lit else Color(0.68, 0.64, 0.58)))
			if not lit:
				_text(c, o + Vector2(0, -46), gap, str(u[2]), 14, GREEN if i == k + 1 else Color(0.62, 0.6, 0.55))
		if k < n:
			_light(c, Vector2(head, ridge.call(head) + 1.0), 16.0 + sin(t * 6.0) * 2.0, Color(1.0, 0.85, 0.5, 0.9))
		_text(c, Vector2(W / 2, 28), 400, TranslationServer.translate("%d Echoes") % roundi(st.at), 25, GREEN)
		var s: int = st.over if st.over >= 0 else mini(k, n - 1)   # unten: was es ist, ohne Maus das nächste
		var say := "%s – %s" % [TranslationServer.translate(P.UNLOCKS[s][3]), TranslationServer.translate(P.UNLOCKS[s][4])]
		if st.over < 0 and k < n:
			say = "%s  %s" % [TranslationServer.translate("Next light:"), say]
		_text(c, Vector2(W / 2, 288), W - 20.0, say, 16, Color(1, 0.92, 0.75))
		c.draw_rect(Rect2(1, 1, W - 2, 298), Color(0.62, 0.46, 0.22), false, 2.0))
	return c


# ---------------------------------------------------------------- Seite 2: Medaillen
func _medals() -> Control:
	var P := Game.Profile
	var got: Dictionary = P.d().ach
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(UI.label("%d of %d done" % [got.size(), Game.ACHIEVEMENTS.size()], 18, GOLD))
	var info := UI.label(" ", 17, Color(1, 0.92, 0.75))
	var g := GridContainer.new()
	g.columns = 10
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 4)
	v.add_child(g)
	for a in Game.ACHIEVEMENTS:
		var m: Array = MEDAL.get(a[0], ["shield"])
		var ok: bool = got.has(a[0])
		var part := 0.0
		if m.size() > 1:   # bester Stand einer Welt
			for w in P.d().worlds.values():
				part = maxf(part, clampf(float(w.get(m[1], 0)) / m[2], 0.0, 1.0))
		var c := Control.new()
		c.custom_minimum_size = Vector2(88, 112)
		c.mouse_filter = Control.MOUSE_FILTER_PASS
		var hot := [false]
		c.draw.connect(func():
			medallion(c, Vector2(44, 34), 32.0 if hot[0] else 29.0, m[0], GOLD, not ok, part)
			_text(c, Vector2(44, 80), 92, tr(a[1]), 13, GOLD if hot[0] else (Color(1, 0.92, 0.75) if ok else Color(0.62, 0.59, 0.54))))
		c.mouse_entered.connect(func():
			hot[0] = true
			info.text = tr(a[2]) + ("  (%d / %d)" % [roundi(part * m[2]), m[2]] if m.size() > 1 and not ok else "")
			c.queue_redraw())
		c.mouse_exited.connect(func():
			hot[0] = false
			info.text = " "
			c.queue_redraw())
		g.add_child(c)
	v.add_child(info)
	return v


# ---------------------------------------------------------------- Seite 3: Lebenswerk
func _life() -> Control:
	var P := Game.Profile
	var g := GridContainer.new()
	g.columns = 5
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 14)
	for s in P.STATS:
		var n: int = P.total(s[0])
		var c := Control.new()
		c.custom_minimum_size = Vector2(170, 178)
		c.draw.connect(func():
			medallion(c, Vector2(85, 52), 46, LIFE[s[0]], GOLD, n == 0)
			_text(c, Vector2(85, 130), 166, str(n), 28, GOLD if n > 0 else Color(0.6, 0.57, 0.5))
			_text(c, Vector2(85, 152), 166, tr(s[1]), 15, Color(0.92, 0.87, 0.78)))
		g.add_child(c)
	return g


# ---------------------------------------------------------------- Neue Welt: Auswahl als Plaketten statt Aufklapplisten
static func choices(rules: Dictionary) -> Control:
	var P := Game.Profile
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var info := UI.label("", 16, Color(1, 0.92, 0.75))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	v.add_child(row)
	var all: Array[Control] = []
	for kind in [["kit", "Starting gear"], ["totem", "Tower"], ["world", "World"]]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		row.add_child(box)
		box.add_child(UI.label(kind[1], 16, Color(0.95, 0.8, 0.6)))
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 2)
		box.add_child(line)
		var list := [["", kind[0], 0, P.NONE[kind[0]][0], P.NONE[kind[0]][1]]] + P.UNLOCKS.filter(func(u): return u[1] == kind[0])
		for u in list:
			var ok: bool = P.echoes() >= u[2]
			var c := Control.new()
			c.custom_minimum_size = Vector2(62, 66)
			c.mouse_filter = Control.MOUSE_FILTER_STOP
			c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if ok else Control.CURSOR_ARROW
			c.draw.connect(func():
				var on: bool = rules.get(kind[0], "") == u[0]
				if on:
					_light(c, Vector2(31, 32), 40, Color(1.0, 0.75, 0.3, 0.55))
				medallion(c, Vector2(31, 32), 25, PIC[u[0] if u[0] != "" else u[1]], GOLD if on else Color(0.5, 0.38, 0.2), not ok, float(P.echoes()) / maxf(u[2], 1.0))
				if not ok:
					_text(c, Vector2(31, 64), 60, str(u[2]), 14, GREEN))
			c.mouse_entered.connect(func():
				info.text = "%s – %s" % [TranslationServer.translate(u[3]), TranslationServer.translate(u[4])] + ("" if ok else "  ·  " + TranslationServer.translate("%d of %d echoes") % [P.echoes(), u[2]]))
			c.gui_input.connect(func(e):
				if ok and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					rules[kind[0]] = u[0]
					all.map(func(x): x.queue_redraw()))
			line.add_child(c)
			all.append(c)
	info.text = "Echoes stay with you when a world ends: 1 per night, 4 per castle, 3 for a lost camp, 10 per ending."
	v.add_child(info)
	return v
