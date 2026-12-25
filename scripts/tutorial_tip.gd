extends PanelContainer
## Erklärkasten der Einleitung: dunkle Tafel mit dünnem, hellem Rahmen, Überschrift in Kapitälchen, Stichwörter unterstrichen,
## die Taste orange umrandet. Was danach kommt, steht blass darunter. Im Text: *Wort* = Stichwort, {Aktion} = Taste.

const UiStyle := preload("res://scripts/ui_style.gd")
var _text := RichTextLabel.new()
var _shown := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiStyle.tip_box())
	_text.bbcode_enabled = true
	_text.custom_minimum_size.x = 328.0   # sonst bricht jeder Buchstabe um
	_text.fit_content = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("normal_font", UiStyle.body_font())
	_text.add_theme_font_size_override("normal_font_size", 17)
	_text.add_theme_color_override("default_color", Color(0.86, 0.82, 0.72))
	add_child(_text)
	resized.connect(func(): get_parent()._under_tut())
	hide()


func _process(_d: float) -> void:
	modulate.a = 0.0 if Game.ui_open else 1.0   # nicht hinter offenen Fenstern hervorschauen


## [Überschrift, Erklärung] der offenen Schritte, der erste ist dran.
static func steps(book, reading: bool) -> Array:
	var out := []
	if not Game.xp_unlocked:
		if not Game.has_axe:
			out.append(["Hand Axe", "Pick up *sticks* and *pebbles* from the ground, then press {build_menu} to make a *hand axe*. It fells trees and breaks stone."])
		if not Game.has_book:
			out.append(["The torn book", "Someone left a *book* by the fire. Step up to it and press {interact}."])
	if reading:
		out.append(["Blueprints", tr_s("Open the *torn book* with {book} and turn the pages. You learn a *blueprint* as soon as you carry its materials. They are not used up. Learned: %d of %d.") % [book.known(), book.plans().size()]])
	if not Game.xp_unlocked:
		out.append(["The signal fire", tr_s("Bring the *signal fire* what it asks for and press {interact}. Each *repair* makes it stronger and teaches you something new. Done: %d of %d.") % [Game.intro_stage(), Game.INTRO_TOTEM]])
	return out


static func tr_s(s: String) -> String:
	return String(TranslationServer.translate(s))


func show_steps(hud: Node, reading: bool) -> void:
	var st := steps(hud.book, reading)
	visible = not st.is_empty()
	if not visible:
		return
	var b := "[center][font_size=21]%s[/font_size]\n%s" % [caps(tr_s(st[0][0])), rich(tr_s(st[0][1]))]
	for k in range(1, st.size()):
		b += "\n[color=#8a8271]%s[/color]" % caps(tr_s(st[k][0]), 15, 12)
	b += "[/center]"
	if b != _shown:
		_shown = b
		_text.text = b
		reset_size.call_deferred()


## Kapitälchen: Großbuchstaben, die kleinen Buchstaben des Wortes kleiner gesetzt.
static func caps(s: String, big := 21, small := 16) -> String:
	var out := "[font_size=%d]" % big
	for w in s.split(" "):
		out += w.left(1).to_upper() + "[font_size=%d]%s[/font_size] " % [small, w.substr(1).to_upper()]
	return out.strip_edges() + "[/font_size]"


static func rich(s: String) -> String:
	var out := s
	var re := RegEx.create_from_string("\\{(\\w+)\\}")
	for m in re.search_all(out):
		var key: String = Game.key_text(m.get_string(1))
		out = out.replace(m.get_string(0), "[table=1,center][cell border=#d58a32 padding=5,0,5,0][color=#ffd9a0]%s[/color][/cell][/table]" % key)
	var bits := out.split("*")
	for i in range(1, bits.size(), 2):
		bits[i] = "[color=#f4ead0][u]%s[/u][/color]" % bits[i]
	return "".join(bits)
