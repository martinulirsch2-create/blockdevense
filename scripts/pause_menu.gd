extends CanvasLayer
## Esc im Spiel: pausiert und zeigt "Zurück" und "Spiel verlassen".

const UI := preload("res://scripts/ui_style.gd")

var root: Control
var slots_box: VBoxContainer   # Speicherplätze (zum Speichern oder Laden)
var slots_mode := 0            # 0 = zu, 1 = speichern, 2 = laden
var extras: VBoxContainer
var mp_box: VBoxContainer      # Mehrspieler: Adresse zum Weitergeben (Klick kopiert)
var ach_box: VBoxContainer     # Erfolge (aufklappbar)
const ENEMY_NAMES := {"orc": "Ork", "orc_archer": "Orc Archer", "dwarf": "Dwarf", "cultist": "Cultist", "skeleton": "Skeleton", "witch": "Witch", "skeleton_small": "Bone Wight",
	"troll": "Troll", "wolf": "Wolf", "ice_wolf": "Ice Wolf", "spider": "Spider", "scorpion": "Desert Scorpion", "wraith": "Ghost", "rat": "Rat", "ram": "Battering Ram", "ladder": "Ladder Carrier", "siege_tower": "Siege Tower", "siege_catapult": "Orc Catapult", "chief": "Chieftain (boss)", "dark_knight": "Black Knight (boss)"}


var death_button: Button


func _death_text(b: Button) -> void:
	b.disabled = Net.active and not Net.hosting
	var names := ["Keep inventory", "Drop inventory", "Lose inventory"]
	b.text = "On death: %s" % names[clampi(roundi(Game.rule("death")), 0, 2)]
	if b.disabled:
		b.tooltip_text = "Only the host can change the rule."


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS   # muss auch bei pausiertem Spiel reagieren
	root = ColorRect.new()
	root.color = Color(0, 0, 0, 0.55)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	# Scrollbar, falls alles nicht ins Fenster passt (Mausrad oder Leiste rechts)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.08, 0.06, 0.94), Color(0.45, 0.35, 0.2)))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	col.add_child(UI.title("Pause", 54, Color(1, 0.85, 0.5)))
	col.add_child(UI.button("Back", close))
	mp_box = VBoxContainer.new()
	mp_box.add_theme_constant_override("separation", 6)
	col.add_child(mp_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UI.button("Save game", _show_slots.bind(true)))
	row.add_child(UI.button("Load game", _show_slots.bind(false)))
	col.add_child(row)
	col.add_child(UI.button("Game settings", _open_rules))
	slots_box = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	col.add_child(slots_box)
	col.add_child(UI.button("Achievements", _show_achievements))
	ach_box = VBoxContainer.new()
	ach_box.add_theme_constant_override("separation", 2)
	col.add_child(ach_box)
	col.add_child(UI.button("Leave game", _leave))
	extras = VBoxContainer.new()   # Lautstärke und Testhilfen (zu, solange Speicherplätze offen sind)
	extras.add_theme_constant_override("separation", 14)
	col.add_child(extras)
	col = extras
	# Lautstärke: Musik, Geräusche, Umgebung (wird gespeichert)
	var vol := GridContainer.new()
	vol.columns = 2
	vol.add_theme_constant_override("h_separation", 12)
	for b in [["Music", "Music"], ["SFX", "Sounds"], ["Ambience", "Ambience"]]:
		vol.add_child(UI.label(b[1], 18, Color(0.95, 0.8, 0.6)))
		var sl := HSlider.new()
		sl.custom_minimum_size = Vector2(220, 24)
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = Sfx.volumes[b[0]]
		sl.value_changed.connect(func(v): Sfx.set_volume(b[0], v))
		vol.add_child(sl)
	# Steuerung und Bild (wird gespeichert)
	for s in [["sens", "Mouse", 0.3, 3.0, 0.05], ["view", "View distance", 120.0, 500.0, 20.0], ["fov", "Field of view", 60.0, 100.0, 1.0], ["res3d", "3D resolution (less = more FPS)", 0.5, 1.0, 0.05]]:
		vol.add_child(UI.label(s[1], 18, Color(0.95, 0.8, 0.6)))
		var sl2 := HSlider.new()
		sl2.custom_minimum_size = Vector2(220, 24)
		sl2.min_value = s[2]
		sl2.max_value = s[3]
		sl2.step = s[4]
		sl2.value = Game.settings[s[0]]
		var key: String = s[0]
		sl2.value_changed.connect(func(v): Game.set_setting(key, v))
		vol.add_child(sl2)
	col.add_child(vol)
	col.add_child(UI.button("Fullscreen on/off (F11)", Game.toggle_fullscreen))
	# Spielregel "Beim Tod" auch im laufenden Spiel ändern (im Mehrspieler nur der Host, gilt dann für alle)
	var death_b := UI.button("", func(): pass)
	death_b.pressed.connect(func():
		Game.rules["death"] = fmod(Game.rule("death") + 1.0, 3.0)
		_death_text(death_b)
		var w = get_parent()   # die Welt
		if w and w.has_method("net_send"):
			w.net_send("rules", [Game.rules.duplicate()]))
	death_button = death_b
	_death_text(death_b)
	death_b.visible = false   # steht jetzt unter "Game settings", Reiter "Game"
	col.add_child(death_b)
	var cheat := UI.button("Unlock everything + 10000 gold + 100 of everything + unlimited carrying", _unlock_all)
	cheat.add_theme_font_size_override("font_size", 18)
	col.add_child(cheat)
	var ak := UI.button("Get AK-47", _give_ak47)
	ak.add_theme_font_size_override("font_size", 18)
	col.add_child(ak)
	# Testhilfe: Gegner direkt vor dem Spieler erscheinen lassen
	col.add_child(UI.label("Test: spawn an enemy in front of you", 18, Color(0.95, 0.8, 0.6)))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)
	for kind in ENEMY_NAMES:
		var b := UI.button(ENEMY_NAMES[kind], _spawn_test.bind(kind))
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size = Vector2(110, 34)
		grid.add_child(b)
	root.visible = false


var rules_box: Control   # Fenster "Game settings"


## Schwierigkeit und Spielregeln im laufenden Spiel (im Mehrspieler ändert nur der Host, gilt sofort für alle).
func _open_rules() -> void:
	_close_rules()
	rules_box = ColorRect.new()
	rules_box.color = Color(0, 0, 0, 0.6)
	rules_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(rules_box)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	rules_box.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.frame(Color(0.17, 0.12, 0.08), 0.98, 22))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(UI.title("Game settings", 46))
	var rp = preload("res://scripts/rules_panel.gd").new()
	rp.name = "Rules"
	v.add_child(rp)
	rp.setup(Game.rules, Net.active and not Net.hosting)
	rp.changed.connect(func():
		var w = get_parent()   # die Welt
		if w and w.has_method("net_send"):
			w.net_send("rules", [Game.rules.duplicate()]))
	v.add_child(UI.label("Changes take effect at once. Enemies already on the map keep their strength.", 15, Color(0.9, 0.85, 0.75, 0.75)))
	var back := UI.button("Back", _close_rules)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(back)


func _close_rules() -> void:
	if is_instance_valid(rules_box):
		rules_box.queue_free()
	rules_box = null


## Speicherplätze unter den Knöpfen zeigen (nochmal drücken klappt sie wieder zu).
func _show_slots(saving: bool) -> void:
	if Net.is_client():
		Game.notify("In multiplayer only the host saves and loads.")
		return
	for c in slots_box.get_children():
		c.queue_free()
	for c in ach_box.get_children():
		c.queue_free()
	var mode := 1 if saving else 2
	if slots_mode == mode:
		slots_mode = 0
		extras.visible = true
		return
	slots_mode = mode
	extras.visible = false
	slots_box.add_child(UI.label("Where to save?" if saving else "Which save to load?", 18, Color(0.95, 0.8, 0.6)))
	var paths: Array = Game.SAVE_SLOTS.duplicate()
	if not saving:
		paths.append(Game.AUTO_SAVE)
	for p in paths:
		var info: String = Game.save_info(p)
		var name := "Automatic" if p == Game.AUTO_SAVE else "Slot %d" % (Game.SAVE_SLOTS.find(p) + 1)
		var b := UI.button("%s:  %s" % [name, info if info != "" else "empty"], _slot_pressed.bind(p, saving))
		b.add_theme_font_size_override("font_size", 17)
		b.disabled = not saving and info == ""
		slots_box.add_child(b)


func _slot_pressed(path: String, saving: bool) -> void:
	if saving:
		if get_parent().save_game(false, path):
			slots_mode = 0
			for c in slots_box.get_children():
				c.queue_free()
			close()
		else:
			Game.notify("Saving is not possible right now.")
		return
	get_tree().paused = false
	Net.leave()   # anderen Spielstand laden: Mitspieler werden getrennt
	Game.reset()
	Game.load_path = path
	Game.load_pending = true
	preload("res://scripts/loading_screen.gd").go(get_tree())


func is_open() -> bool:
	return root.visible


func open() -> void:
	root.visible = true
	_death_text(death_button)
	_fill_mp_box()
	get_tree().paused = not Net.active   # im Mehrspieler läuft die Welt weiter
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Adresse für Mitspieler zeigen; ein Klick kopiert sie in die Zwischenablage.
func _fill_mp_box() -> void:
	for c in mp_box.get_children():
		c.queue_free()
	if not Net.active:
		return
	var addrs: Array = Net.local_ips() if Net.hosting else [Net.last_ip]
	if Net.hosting and addrs.is_empty():
		addrs = ["127.0.0.1"]
	if Net.hosting and Net.code != "":
		addrs.push_front(Net.code)
	mp_box.add_child(UI.label("Multiplayer – address (click to copy):", 17, Color(0.95, 0.8, 0.6)))
	mp_box.add_child(UI.label("Chat: key T   ·   game version %s" % Net.version, 15, Color(0.8, 0.8, 0.75)))
	if Net.hosting:
		mp_box.add_child(UI.label("The code is only valid while you host – send a new code after a restart." if Net.code != "" else "No game code yet (matchmaking unreachable) – home network still works.", 14, Color(0.8, 0.75, 0.65)))
	for a in addrs:
		var b := UI.button(str(a), func():
			DisplayServer.clipboard_set(str(a))
			Game.notify("Address %s copied" % a))
		b.add_theme_font_size_override("font_size", 20)
		b.tooltip_text = "Copy to clipboard"
		b.text = ("Code: " if Net.is_code(str(a)) else "Home network: ") + str(a)
		mp_box.add_child(b)


func close() -> void:
	root.visible = false
	_close_rules()
	slots_mode = 0
	extras.visible = true
	for c in slots_box.get_children():
		c.queue_free()
	for c in ach_box.get_children():
		c.queue_free()
	get_tree().paused = false
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(e: InputEvent) -> void:
	if root.visible and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if is_instance_valid(rules_box):
			_close_rules()
		else:
			close()


func _leave() -> void:
	get_tree().paused = false
	Net.leave()
	get_tree().change_scene_to_file("res://menu.tscn")


## Testhilfe: einen Gegner 6 Blöcke vor dem Spieler absetzen (Spiel läuft danach weiter).
func _spawn_test(kind: String) -> void:
	var world := get_parent()
	var p: Node3D = world.player
	if p == null:
		return
	var fwd := -p.global_transform.basis.z
	fwd.y = 0
	var pos := p.global_position + fwd.normalized() * 6.0
	pos.y = world.ground_y(pos.x, pos.z) + 0.3
	# als Wächter mit Platz hier: greift dich an, statt ziellos Richtung Lager loszulaufen
	var e: Node = world._guard_at(kind, pos)
	e.alerted = true
	e.provoked = 20.0
	e.look_at(Vector3(p.global_position.x, pos.y, p.global_position.z))
	Game.notify("Test: %s appears in front of you" % ENEMY_NAMES[kind])
	close()


## Testhilfe: alle Baupläne, Axt, Händler und 10000 Gold.
func _unlock_all() -> void:
	for id in Game.BLUEPRINTS:
		Game.unlock_blueprint(id)
	if not Game.has_axe:
		Game.give_axe()
	Game.add_money(10000)
	cheat_items()
	var world := get_parent()
	if world.has_method("net_send"):
		world.net_send("cheat", [])   # Mitspieler bekommen die Sachen auch (Pläne und Gold teilen sich ohnehin)
	if world.has_method("_spawn_merchant") and world.get_node_or_null("Haendler") == null:
		world._spawn_merchant()
	Game.announce("Everything unlocked\nLevel 100, introduction complete, 10000 gold")
	close()


## AK-47 in den Rucksack (sie ist sonst ausgeblendet). Unendlich Munition.
func _give_ak47() -> void:
	if Game.count("ak47") <= 0:
		Game.add_item("ak47", 1)
		Game.notify("AK-47 received (hold left click = automatic fire)")
	else:
		Game.notify("You already have an AK-47")
	close()


## Die Gegenstände aus "Alles bekommen" (auch bei Mitspielern, über das Netz-Ereignis "cheat").
static func cheat_items() -> void:
	Game.cheat_carry = true   # ab jetzt unendlich tragen
	if not Game.has_axe:
		Game.give_axe()
	# nur das Wichtige, damit das Inventar (4 Reihen) nicht überläuft: keine Samen, Setzlinge, Rohwaren
	for id in ["wood", "stone", "iron", "stick", "pebble", "copper_bar", "arrow", "stone_ball", "nail",
			"silver_ore", "silver_bar", "pitch", "hide", "beam", "plank", "stone_brick"]:   # auch was neuere Baupläne brauchen (Stäbe, Altar ...); 24 Plätze, je Sorte einer
		Game.add_item(id, 100)
	for id in ["iron_pickaxe", "iron_sword", "bow", "silver_sword", "wand_arcane", "wand_fire", "wand_frost"]:
		Game.add_item(id, 1)
	Game.mana = Game.mana_max()
	for id in ["bread", "cooked_meat"]:
		Game.add_item(id, 20)
	# Einleitung als durchgespielt (Junge und alter Mann) und Stufe 100 mit den Talentpunkten dafür
	if Game.intro_stage("Boy") < Game.INTRO_BOY:
		Game.npc_progress["Boy"] = [Game.INTRO_BOY, false]
		Game.set_quest("Boy", {})
	if Game.intro_stage("Old Man") < Game.INTRO_OLD_MAN:
		Game.npc_progress["Old Man"] = [Game.INTRO_OLD_MAN, false]
		Game.set_quest("Old Man", {})
	Game.check_intro(true)
	for r in Game.MAGIC_RESEARCH:   # auch die ganze Magie-Forschung
		Game.learn_magic_research(r, true)
	Game.quest_changed.emit()   # Einleitungsliste oben rechts verschwindet
	if Game.level < Game.MAX_LEVEL:
		Game.talent_points += Game.MAX_LEVEL - Game.level
		Game.level = Game.MAX_LEVEL
		Game.xp = 0.0
		if not "wand_arcane" in Game.blueprints:
			Game.unlock_blueprint("wand_arcane", false)
		Game.level_up.emit(Game.level)


## Erfolge aufklappen: geschaffte golden mit Häkchen, offene grau mit Aufgabe.
func _show_achievements() -> void:
	var was_open := ach_box.get_child_count() > 0
	for c in ach_box.get_children():
		c.queue_free()
	extras.visible = was_open   # Einstellungen ausblenden, solange die Liste offen ist
	if was_open:
		return
	slots_mode = 0
	for c in slots_box.get_children():
		c.queue_free()
	# kurze Statistik dieses Spiels
	var w := Net.world()
	var st: Dictionary = Game.stats
	var line := "Day %d  ·  %d trees  ·  %d stones  ·  %d built  ·  %d waves repelled  ·  %d enemies defeated" % [
		int(w.get("day_count")) if w else 1, st.get("trees", 0), st.get("stones", 0), st.get("built", 0),
		Game.waves_done, int(w.get("kill_count")) if w and w.get("kill_count") != null else 0]
	ach_box.add_child(UI.label(line, 15, Color(0.85, 0.9, 1.0)))
	ach_box.add_child(UI.label("%d of %d done" % [Game.achievements.size(), Game.ACHIEVEMENTS.size()], 18, Color(1, 0.85, 0.5)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	for a in Game.ACHIEVEMENTS:
		var got: bool = a[0] in Game.achievements
		grid.add_child(UI.label(("🏆 " if got else "·  ") + a[1], 16, Color(1, 0.82, 0.35) if got else Color(0.6, 0.58, 0.55)))
		grid.add_child(UI.label(a[2], 15, Color(0.9, 0.88, 0.8) if got else Color(0.55, 0.53, 0.5)))
	ach_box.add_child(grid)
