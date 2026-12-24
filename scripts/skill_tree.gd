extends Control
## Talentbaum-Fenster (Taste K): großer, verschiebbarer Baum wie ein Sternbild.
## Bahnen aus dem Asset Skilltree_Optik1 (geschwungen, leuchten, wenn beide Enden gelernt sind),
## kleine Kugeln = kleine Prozente, große Medaillons = große Knoten, Werkstationen mit ihrem Symbol.
## Ziehen verschiebt, Mausrad zoomt, Klick lernt.

const TreeData := preload("res://scripts/skill_tree_data.gd")
const STRIP := preload("res://assets/ui/tree_strip.png")
const MEDAL := preload("res://assets/ui/tree_medal.png")
const CLUSTER_COL := {"craft": Color(0.95, 0.72, 0.38), "farm": Color(0.6, 0.9, 0.35), "cook": Color(1.0, 0.55, 0.25),
	"fish": Color(0.4, 0.75, 1.0), "bow": Color(0.85, 0.9, 0.4), "magic": Color(0.75, 0.45, 1.0), "melee": Color(1.0, 0.35, 0.3),
	"armor": Color(0.75, 0.8, 0.9), "move": Color(0.4, 1.0, 0.85), "xp": Color(0.45, 0.95, 0.6), "": Color(1.0, 0.8, 0.45)}

var icon_fn: Callable          # id -> Texture2D (Symbole der Werkstationen, vom HUD)
var offset := Vector2(-125, 6)   # Verschiebung der Mitte
var zoom := 0.6
var hover := ""
var anim := {}                 # gerade gelernt: id -> 1..0 (Aufleuchten)
var _press := Vector2.INF
var _dragged := false
var _t := 0.0
var _icons := {}
var glow_layer: Control
var info: Label
var tip: PanelContainer
var tip_label: Label
var bonus_label: Label
var on_magic: Callable         # Knopf "Magie & Forschung"
var glow_tex: GradientTexture2D
var research := false          # true = Werkstättenbaum am Forschungstisch (Gold + Rohstoffe statt Talentpunkte)
var title: Label


func _nd() -> Dictionary:
	return Game.research_tree_data() if research else Game.tree_data()


func _has(id: String) -> bool:
	return Game.rtree_has(id) if research else Game.tree_has(id)


func _lock(id: String) -> String:
	return Game.rtree_lock(id) if research else Game.tree_lock(id)


func _learn(id: String) -> bool:
	return Game.rtree_learn(id) if research else Game.learn_node(id)


func _cost(id: String) -> String:
	return Game.research_cost_text(Game.research_cost(id)) if research else Game.tree_cost_text(id)


func _learned() -> Array:
	return _nd().keys().filter(func(i): return i != "start" and _has(i)) if research else Game.tree.keys()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	glow_tex = GradientTexture2D.new()
	glow_tex.gradient = g
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 64
	glow_tex.height = 64
	# Leuchten: eigene Ebene, additiv über allem
	glow_layer = Control.new()
	glow_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gm := CanvasItemMaterial.new()
	gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_layer.material = gm
	glow_layer.draw.connect(_draw_glow)
	add_child(glow_layer)
	# Holzrahmen des Spielers um den Baum (unter der Kopfzeile)
	var frame := TextureRect.new()
	frame.texture = load("res://assets/ui/tree_frame.png")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Rahmen ragt über den Bildschirm hinaus: von jeder Rahmenseite ist nur die innere Hälfte zu sehen.
	# Dicke je Seite in Bildpixeln (tree_frame.png 1215 x 695): links 184, rechts 186, oben 157, unten 98.
	var fx := 0.5 / (1.0 - 0.5 * (184.0 + 186.0) / 1215.0)
	var fy := 0.5 / (1.0 - 0.5 * (157.0 + 98.0) / 695.0)
	frame.anchor_left = -fx * 184.0 / 1215.0
	frame.anchor_right = 1.0 + fx * 186.0 / 1215.0
	frame.anchor_top = -fy * 157.0 / 695.0
	frame.anchor_bottom = 1.0 + fy * 98.0 / 695.0
	frame.offset_left = 0
	frame.offset_right = 0
	frame.offset_top = 0
	frame.offset_bottom = 0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	# Kopfzeile
	var bar := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.075, 0.05, 0.92)
	sb.border_color = Color(0.6, 0.45, 0.22)
	sb.border_width_bottom = 2
	sb.set_content_margin_all(8)
	bar.add_theme_stylebox_override("panel", sb)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	bar.add_child(h)
	title = Label.new()
	title.text = "Talent Tree"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	h.add_child(title)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 15)
	info.add_theme_color_override("font_color", Color(1, 0.93, 0.78))
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.clip_text = true
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(info)
	for b in [["Center", _center], ["Close (K)", close]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(b[1])
		h.add_child(btn)
	# Boni rechts
	var bp := PanelContainer.new()
	var sb2 := sb.duplicate()
	sb2.border_width_bottom = 0
	sb2.border_width_left = 2
	sb2.bg_color = Color(0.1, 0.075, 0.05, 0.82)
	bp.add_theme_stylebox_override("panel", sb2)
	bp.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bp.offset_left = -250
	bp.offset_top = 56
	bp.offset_bottom = -40
	bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bp)
	bonus_label = Label.new()
	bonus_label.add_theme_font_size_override("font_size", 13)
	bonus_label.add_theme_color_override("font_color", Color(1, 0.9, 0.72))
	bonus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bonus_label.custom_minimum_size.x = 230
	bonus_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	bonus_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bp.add_child(bonus_label)
	var hint := Label.new()
	hint.text = "Drag: move  ·  Mouse wheel: zoom  ·  Click a glowing rim: learn  ·  Workstations are free, magic costs gold and elements"
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(1, 0.9, 0.75, 0.75)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 14
	hint.offset_top = -30
	hint.visible = false   # Hinweis unten ausgeblendet
	add_child(hint)
	# Hinweisfenster am Mauszeiger
	tip = PanelContainer.new()
	var sb3 := StyleBoxFlat.new()
	sb3.bg_color = Color(0.07, 0.055, 0.04, 0.96)
	sb3.border_color = Color(0.75, 0.55, 0.25)
	sb3.set_border_width_all(2)
	sb3.set_corner_radius_all(6)
	sb3.set_content_margin_all(10)
	tip.add_theme_stylebox_override("panel", sb3)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.hide()
	add_child(tip)
	tip_label = Label.new()
	tip_label.add_theme_font_size_override("font_size", 14)
	tip_label.add_theme_color_override("font_color", Color(1, 0.93, 0.8))
	tip.add_child(tip_label)
	Game.tree_changed.connect(refresh)
	refresh()


func _center() -> void:
	offset = Vector2(-125, 6)   # rechts steht die Liste
	zoom = 0.6


func _magic() -> void:
	if on_magic.is_valid():
		on_magic.call()


func close() -> void:
	hide()
	tip.hide()
	Game.set_ui_open(false)


func refresh() -> void:
	if info == null:
		return
	title.text = "Research Table" if research else "Talent Tree"
	if research:
		info.text = "Level %d  ·  %d gold  ·  Workshops: first the building, then its upgrades – paid with resources and gold" % [Game.level, Game.money]
		var rl := ["Researched"]
		for id in _learned():
			rl.append("• " + String(_nd()[id].name))
		if rl.size() == 1:
			rl.append("Nothing yet. Start in the middle: each path unlocks a workshop, its upgrades branch out from there.")
		bonus_label.text = "\n".join(rl)
		_vis_cache = {}
		return
	info.text = "Level %d  ·  Talent points: %d  ·  %d gold  ·  %s" % [Game.level, Game.talent_points, Game.money, Game.elements_text(Game.elements, false)]
	var lines := ["Your bonuses (%d nodes)" % Game.tree.size(), ""]
	for st in TreeData.STATS:
		if absf(Game.ts(st)) > 0.0001:
			lines.append("• " + TreeData.effect_text(st, Game.ts(st)))
	if Game.tree.is_empty():
		lines.append("Nothing learned yet. Start in the middle: every path leads to an area node, the branches spread out from there. Buildings come from the Research Table.")
	bonus_label.text = "\n".join(lines)
	_vis_cache = {}


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	for k in anim.keys():
		anim[k] -= delta * 0.8
		if anim[k] <= 0.0:
			anim.erase(k)
	queue_redraw()
	glow_layer.queue_redraw()
	_update_tip()


func _scr(p: Vector2) -> Vector2:
	return size * 0.5 + offset + p * zoom


## Visibility: 2 = fully shown, 1 = only its symbol, 0 = hidden.
## Normal modes: learned nodes and their neighbours fully, the next step only as a symbol. Easy mode: everything.
var _vis_cache := {}
func _vis() -> Dictionary:
	if not _vis_cache.is_empty():
		return _vis_cache
	var nd := _nd()
	var v := {}
	var easy := Game.easy_mode() or research   # Werkstättenbaum: alles sichtbar
	for id in nd:
		v[id] = 2 if easy or _has(id) else 0
	if not easy:
		for id in nd:
			if _has(id):
				for l in nd[id].links:
					v[l] = 2
		for id in nd:
			if v[id] == 2 and not _has(id):
				for l in nd[id].links:
					if v[l] == 0:
						v[l] = 1
	_vis_cache = v
	return v


## Points of a path: mixed in polar coordinates (paths follow the circle), with a soft bow to the side.
## The axes (middle -> workstation) stay straight.
func _path(ia: String, ib: String) -> PackedVector2Array:
	var nd := _nd()
	var a: Vector2 = nd[ia].pos
	var b: Vector2 = nd[ib].pos
	var pts := PackedVector2Array()
	if a.length() < 1.0 or b.length() < 1.0:
		pts.append(_scr(a))
		pts.append(_scr(b))
		return pts
	var straight := ia.ends_with("_t") or ib.ends_with("_t") or "magic_hub" in [ia, ib]   # Magie: enger Fächer, ohne Schwung
	var a0 := a.angle()
	var da := wrapf(b.angle() - a0, -PI, PI)
	var n := clampi(int(a.distance_to(b) / 10.0), 2, 30)
	var dist := a.distance_to(b)
	var bend := 0.0 if straight else dist * 0.05 * (1.0 if posmod(int(a.x * 3.0 + b.y * 7.0 + b.x), 2) == 0 else -1.0)
	for i in n + 1:
		var f := float(i) / n
		var p := Vector2.from_angle(a0 + da * f) * lerpf(a.length(), b.length(), f)
		var dir := (b - a).normalized()
		pts.append(_scr(p + Vector2(-dir.y, dir.x) * sin(PI * f) * bend))
	return pts


func _radius(n: Dictionary) -> float:
	match n.kind:
		"start": return 34.0
		"hub": return 30.0
		"big": return 18.0
	return 11.0


func _state(id: String) -> String:
	if _has(id):
		return "done"
	return "open" if _lock(id) == "" else "locked"


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.04, 0.035, 0.97))
	# faint stars/dust in the background
	for i in 140:
		var p := Vector2(fposmod(i * 197.3 + offset.x * 0.3, size.x), fposmod(i * 113.9 + offset.y * 0.3, size.y))
		draw_circle(p, 1.0 + (i % 3) * 0.4, Color(1, 0.85, 0.6, 0.05 + 0.04 * (i % 4)))
	var nd := _nd()
	var vis := _vis()
	var w := 13.0 * zoom
	# paths
	var drawn := {}
	for id in nd:
		for l in nd[id].links:
			var key: String = id + "|" + l if id < l else l + "|" + id
			if drawn.has(key) or vis[id] == 0 or vis[l] == 0 or (vis[id] == 1 and vis[l] == 1):
				continue
			drawn[key] = true
			var a: bool = _has(id)
			var b: bool = _has(l)
			var col := Color(1, 1, 1) if a and b else (Color(0.78, 0.68, 0.56) if a or b else Color(0.42, 0.37, 0.33))
			if vis[id] == 1 or vis[l] == 1:
				col = Color(0.34, 0.3, 0.26, 0.75)
			_strip(_path(id, l), w, col)
	# nodes
	var font := get_theme_default_font()
	for id in nd:
		var n: Dictionary = nd[id]
		if vis[id] == 0:
			continue
		var c := _scr(n.pos)
		var r := _radius(n) * zoom
		if c.x < -60 or c.y < -60 or c.x > size.x + 60 or c.y > size.y + 60:
			continue
		if vis[id] == 1:   # two steps away: ring and symbol, faint (no description)
			if n.kind in ["hub", "big"]:
				draw_texture_rect(MEDAL, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.62, 0.56, 0.5, 0.85))
				draw_circle(c, r * 0.62, Color(0.08, 0.06, 0.05, 0.85))
			else:
				draw_circle(c, r, Color(0.09, 0.07, 0.055, 0.7))
				draw_arc(c, r, 0, TAU, 24, Color(0.4, 0.32, 0.22, 0.6), maxf(1.5, 2.6 * zoom), true)
			_symbol(TreeData.icon_of(n), c, r * (1.1 if n.kind in ["hub", "big"] else 1.35), Color(0.75, 0.69, 0.62, 0.8))
			if n.kind == "hub":
				_name(font, n, c, r, Color(0.72, 0.65, 0.55))
			continue
		var st := _state(id)
		var cc: Color = CLUSTER_COL.get(n.cluster, CLUSTER_COL[""])
		var sym_col := Color.WHITE if st == "done" else (Color(0.95, 0.9, 0.82) if st == "open" else Color(0.72, 0.67, 0.62))
		if n.kind in ["start", "hub", "big"]:
			var mod := Color.WHITE if st == "done" else (Color(1.0, 0.94, 0.86) if st == "open" else Color(0.6, 0.54, 0.49))
			draw_texture_rect(MEDAL, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, mod)
			if n.kind != "start":
				draw_circle(c, r * 0.62, Color(0.08, 0.06, 0.05, 0.92) if st != "done" else cc.darkened(0.55))
				_symbol(TreeData.icon_of(n), c, r * 1.1, sym_col)
			if n.kind == "hub" or n.kind == "big" and research:
				_name(font, n, c, r, cc.lightened(0.2) if st == "done" else Color(0.92, 0.85, 0.74))
		else:
			var ring := Color(0.62, 0.47, 0.24) if st != "locked" else Color(0.4, 0.32, 0.22)
			draw_circle(c, r, Color(0.09, 0.07, 0.055) if st != "done" else cc.darkened(0.45))
			_symbol(TreeData.icon_of(n), c, r * 1.35, sym_col)
			draw_arc(c, r, 0, TAU, 24, ring if st != "done" else Color(1, 0.8, 0.4), maxf(1.5, 2.6 * zoom), true)
		if st == "open":   # learnable: pulsing rim
			draw_arc(c, r + 3.0 * zoom, 0, TAU, 32, Color(1, 0.8, 0.35, 0.45 + 0.35 * sin(_t * 4.0)), maxf(1.0, 2.0 * zoom), true)
		if id == hover:
			draw_arc(c, r + 6.0 * zoom, 0, TAU, 32, Color(1, 1, 1, 0.7), 1.5, true)


## Symbol of a node: item icon, or a drawn glyph (@heart health, @bolt stamina, @drop mana, @star experience).
func _symbol(name: String, c: Vector2, s: float, col: Color) -> void:
	if name == "":
		return
	if not name.begins_with("@"):
		var tex := _icon(name)
		if tex:
			draw_texture_rect(tex, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, col)
		return
	var h := s * 0.38
	match name:
		"@heart":
			var k := Color(0.9, 0.2, 0.22) * col
			draw_circle(c + Vector2(-h * 0.48, -h * 0.25), h * 0.52, k)
			draw_circle(c + Vector2(h * 0.48, -h * 0.25), h * 0.52, k)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-h * 0.98, -h * 0.1), c + Vector2(h * 0.98, -h * 0.1), c + Vector2(0, h * 0.95)]), k)
		"@bolt":
			draw_colored_polygon(PackedVector2Array([c + Vector2(h * 0.2, -h), c + Vector2(-h * 0.6, h * 0.15), c + Vector2(-h * 0.05, h * 0.15),
				c + Vector2(-h * 0.25, h), c + Vector2(h * 0.6, -h * 0.2), c + Vector2(h * 0.05, -h * 0.2)]), Color(1.0, 0.85, 0.2) * col)
		"@drop":
			var k := Color(0.3, 0.55, 1.0) * col
			draw_circle(c + Vector2(0, h * 0.3), h * 0.62, k)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-h * 0.58, h * 0.12), c + Vector2(0, -h), c + Vector2(h * 0.58, h * 0.12)]), k)
		"@star":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * (h if i % 2 == 0 else h * 0.45))
			draw_colored_polygon(pts, Color(0.5, 1.0, 0.6) * col)


## Bahnstück mit der Textur (kachelt entlang der Kurve).
func _strip(pts: PackedVector2Array, w: float, col: Color) -> void:
	var u := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var d := b - a
		var sl := d.length()
		if sl < 0.5:
			continue
		var nrm := Vector2(-d.y, d.x) / sl * w * 0.5
		var u1 := u + sl / w
		var poly := PackedVector2Array([a - nrm, b - nrm, b + nrm, a + nrm])
		var uv := PackedVector2Array([Vector2(u, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u, 1)])
		draw_polygon(poly, PackedColorArray([col, col, col, col]), uv, STRIP)
		u = u1


## Leuchten (additiv): gelernte Bahnen und Knoten, gerade Gelerntes blitzt auf.
func _name(font: Font, n: Dictionary, c: Vector2, r: float, col: Color) -> void:
	var t := tr(n.name)
	var fs := int(clampf((19.0 if n.kind == "hub" else 15.0) * zoom, 10.0, 22.0))
	var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lp := c - Vector2(tw * 0.5, -(r + 3.0 + fs))
	draw_string_outline(font, lp, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(font, lp, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_glow() -> void:
	var nd := _nd()
	var pulse := 0.75 + 0.25 * sin(_t * 2.2)
	var drawn := {}
	for id in _learned() + ["start"]:
		if not nd.has(id):
			continue
		for l in nd[id].links:
			if not _has(l):
				continue
			var key: String = id + "|" + l if id < l else l + "|" + id
			if drawn.has(key):
				continue
			drawn[key] = true
			var fresh := maxf(float(anim.get(id, 0.0)), float(anim.get(l, 0.0)))
			glow_layer.draw_polyline(_path(id, l), Color(1, 0.55, 0.15, 0.18 * pulse + 0.5 * fresh), 9.0 * zoom, true)
		var n: Dictionary = nd[id]
		var c := _scr(n.pos)
		var r := _radius(n) * zoom * (2.6 if n.kind == "small" or n.kind == "travel" else 1.9)
		var cc: Color = CLUSTER_COL.get(n.cluster, CLUSTER_COL[""])
		glow_layer.draw_texture_rect(glow_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(cc.lerp(Color(1, 0.7, 0.3), 0.5), 0.45 * pulse))
	for id in anim:   # Aufleuchten beim Lernen: Lichtring breitet sich aus
		if not nd.has(id):
			continue
		var c := _scr(nd[id].pos)
		var a: float = anim[id]
		var r := (_radius(nd[id]) + 50.0 * (1.0 - a)) * zoom
		glow_layer.draw_texture_rect(glow_tex, Rect2(c - Vector2(r, r) * 1.4, Vector2(r, r) * 2.8), false, Color(1, 0.75, 0.35, a))
		glow_layer.draw_arc(c, r, 0, TAU, 40, Color(1, 0.85, 0.5, a), 3.0 * zoom, true)


func _icon(id: String) -> Texture2D:
	if id == "":
		return null
	if not _icons.has(id):
		var t: Texture2D = null
		var p := "res://assets/icons/%s.png" % id
		if ResourceLoader.exists(p):
			t = load(p)
		elif icon_fn.is_valid():
			t = icon_fn.call(id)
		_icons[id] = t
	return _icons[id]


func _node_at(p: Vector2) -> String:
	var nd := _nd()
	var best := ""
	var bd := 1e9
	var vis := _vis()
	for id in nd:
		if int(vis[id]) < 2:
			continue
		var d := _scr(nd[id].pos).distance_to(p)
		if d < _radius(nd[id]) * zoom + 5.0 and d < bd:
			best = id
			bd = d
	return best


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var old := zoom
			zoom = clampf(zoom * (1.12 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12), 0.35, 1.8)
			var rel := mb.position - size * 0.5 - offset   # zum Mauszeiger hin zoomen
			offset -= rel * (zoom / old - 1.0)
			accept_event()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				_press = mb.position
				_dragged = false
			else:
				if mb.button_index == MOUSE_BUTTON_LEFT and not _dragged:
					_click(_node_at(mb.position))
				_press = Vector2.INF
			accept_event()
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _press != Vector2.INF and (mm.button_mask != 0):
			if mm.position.distance_to(_press) > 5.0:
				_dragged = true
			if _dragged:
				offset += mm.relative
		hover = _node_at(mm.position)


func _click(id: String) -> void:
	if id == "":
		return
	var lock := _lock(id)
	if lock == "learned":
		return
	if lock != "":
		Game.notify(lock)
		Sfx.ui("ui_click", -14.0)
		return
	if _learn(id):
		anim[id] = 1.0
		_vis_cache = {}


func _update_tip() -> void:
	if hover == "" or int(_vis().get(hover, 0)) < 2:
		tip.hide()
		return
	var n: Dictionary = _nd()[hover]
	var lines := []
	match n.kind:
		"start":
			lines = ["Origin", "Every path starts here and leads to a workstation;", "small and big nodes branch out from there."]
		"hub":
			lines = [String(n.name)]
			if n.get("unlock", false):
				lines.append("unlocks: blueprint " + Game.BLUEPRINTS[n.station].name)
			elif n.stat != "":
				lines.append(TreeData.node_text(n))
		_:
			if n.name != "":
				lines.append(String(n.name))
			lines.append(TreeData.node_text(n))
	if research and n.kind != "start":
		lines = [String(n.name), String(n.desc)]
	var lock := _lock(hover)
	if n.kind != "start":
		lines.append("")
		if lock == "learned":
			lines.append("✓ learned")
		else:
			lines.append("Cost: " + _cost(hover))
			if lock == "":
				lines.append("Click: learn")
			elif lock != "not connected":
				lines.append("🔒 " + lock)
	tip_label.text = "\n".join(lines)
	tip.reset_size()
	var p := get_local_mouse_position() + Vector2(18, 14)
	p.x = minf(p.x, size.x - tip.size.x - 6)
	p.y = minf(p.y, size.y - tip.size.y - 6)
	tip.position = p
	tip.show()
