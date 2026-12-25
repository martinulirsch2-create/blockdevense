extends CharacterBody3D
## Ego-Spieler.
## WASD/Maus/Leertaste/Shift, E interagieren, 1-9 oder Mausrad: Hotbar,
## Linksklick: Axt schwingen oder Bauplan setzen, X gedrückt halten: Bauwerk abreißen,
## Tab: Inventar, F: Baumenü.

var swing_n := 0   # zählt Schläge und andere Handgriffe (Mehrspieler: Mitspieler sehen sie)
var act := ""      # letzter Handgriff ("" = je nach Werkzeug), Namen siehe remote_player.gd SWINGS
var act_len := 0.45
var _overloaded := false   # zu schwer beladen (Meldung nur beim Wechsel)
const Fx := preload("res://scripts/fx.gd")
const SPEED := 4.0          # Gehen (etwas langsamer als früher: 5)
const SPRINT := 6.8        # Sprinten (früher 8,5)
const JUMP := 8.0
const SENS := 0.0025
## Schaden je Werkzeug/Waffe
const DAMAGE := {"shovel": 4.0, "hoe": 4.0, "hand_axe": 5.85, "wood_axe": 3.0, "wood_pickaxe": 3.0, "axe": 5.0, "pickaxe": 8.0, "sword": 12.0, "iron_axe": 12.0, "iron_pickaxe": 10.0, "iron_sword": 24.0, "silver_sword": 20.0}
const REACH := 3.0
const BUILD_REACH := 6.0
const SPAWN := Vector3(0.5, 6, 6)
const STAMINA_MAX := 150.0   # wie Game.STAMINA_MAX
const SPRINT_COST := 20.0   # pro Sekunde
const JUMP_COST := 12.0
const SWING_COST := 10.0
const STAMINA_REGEN := 28.0
const REGEN_DELAY := 0.7

var cam: Camera3D
var ray: RayCast3D
var axe: Node3D
var pickaxe: Node3D
var sword: Node3D
var bow: Node3D
var tools := {}   # Gegenstands-ID -> Modell vor der Kamera
var manning: Node = null   # bemanntes Armbrustgeschütz
const AnimUtil := preload("res://scripts/anim_util.gd")
const IRON := Color(0.72, 0.74, 0.78)
const FEATHER_DMG := 1.35      # Federpfeile treffen härter als Kieselpfeile
const ARROW_DAMAGE := 13.0   # voll gespannt, ungeübt (früher 22 und sofort)
const BOW_COST := 6.0
var ghost: Node3D
var ghost_id := ""
var ghost_cell := Vector3i.ZERO
var ghost_ok := false
var place_hint := ""        # wie die Nachbarschaft zum Bauwerk in der Hand passt (hood.gd)
var ghost_load := 0.0      # Auslastung des Tragwerks, wenn der Bau dazukommt (1 = Grenze)
var _load_key := []
var _load_t := 0
var ghost_loose := false   # Platz frei, aber ohne Halt: lässt sich setzen und stürzt ein
## Mauern ziehen: erster Linksklick setzt den Anfang, zweiter baut die ganze Reihe.
const LINE_IDS := ["stone_wall", "rampart", "palisade", "path"]
const LINE_MAX := 24
var line_active := false
var line_flip := false   # Palisadenreihe: Innenseite (Querlatten) auf der anderen Seite
var line_start := Vector3i.ZERO
var line_ghosts: Array = []
var hud
var world
var gravity := 25.0  # stärker als Standard (9.8)
var hp := 100.0
var attack_cd := 0.0
var stamina := STAMINA_MAX
var regen_wait := 0.0
var exhausted := false   # leer gelaufen: erst ab 25 wieder sprinten
var tired_jump := false  # Sprung ohne Ausdauer: niedrig und träge
var shake := 0.0
var knock := Vector3.ZERO   # Rückstoß durch Treffer, klingt ab
var dash_cd := 0.0          # Sprint-Stoß (Talentbaum, Taste V)
const DASH_COST := 25.0
var ice_v := Vector2.ZERO   # Gleiten auf einem Eissee
var slip_t := 0.0           # ausgerutscht: so lange keine Kontrolle
var ice_t := 0.0            # so lange schon auf dem Eis
var build_diag := false   # Rundturm: dazwischen auch schräg (45°)
var build_rot := 0   # Drehung des Bauplans in 90°-Schritten (R)
var fishing := {}    # Angel in Gebrauch (_cast_rod)
var starve_t := 0.0  # Hunger/Durst bei 0: kostet regelmäßig Leben
const HUNGER_RATE := 100.0 / 2400.0   # in 40 Minuten von satt auf hungrig
const THIRST_RATE := 100.0 / 900.0    # in 15 Minuten durstig
# Eigener Körper: player_shadow.gd (Figur ohne Kopf), ihre Hände greifen an die Griffe GripR/GripL der Werkzeuge
var view: Node3D   # alles, was vor der Kamera gehalten wird (hebt sich beim Wechseln ins Bild)
var hand: Node3D   # leere Hand (kein Werkzeug ausgewählt)
var walk_phase := 0.0
var walk_amount := 0.0


func _ready() -> void:
	floor_max_angle = deg_to_rad(56.0)   # glattes Gelände: Rampen bis ~55° begehbar
	add_to_group("player")
	Game.look_changed.connect(_new_look)
	collision_mask = 1 | 4 | 2048   # 2048 = Einrichtung der Dungeons (dungeon_deco.gd)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = Game.settings.fov
	cam.far = Game.gfx_view()
	add_child(cam)
	get_viewport().scaling_3d_scale = Game.gfx_res()
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR   # hochgerechnetes Bild bleibt scharf statt pixelig
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA   # Kanten ohne Treppen
	Game.settings_changed.connect(func():
		cam.fov = Game.settings.fov
		cam.far = Game.gfx_view()
		get_viewport().scaling_3d_scale = Game.gfx_res())
	cam.current = true
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -BUILD_REACH)
	ray.collision_mask = 1 | 2 | 8 | 16 | 64 | 512   # 512 = Körperteile (hit_body.gd), 8 = Tore, 64 = Tierzäune
	ray.add_exception(self)
	cam.add_child(ray)
	view = Node3D.new()
	cam.add_child(view)
	_make_axe()
	_make_body()
	Game.hotbar_changed.connect(_on_hotbar_changed)
	Game.inventory_changed.connect(_on_hotbar_changed)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _make_axe() -> void:
	# Primitive Holzaxt (Stein als Klinge) und Eisenaxt
	axe = _tool_root("axe", "stone")
	tools["axe"] = axe
	tools["iron_axe"] = _tool_root("axe", "iron")
	tools["hand_axe"] = _tool_root("axe", "pebble")
	_hand_axe_stone(tools["hand_axe"])
	tools["wood_axe"] = _tool_root("axe", "wood")
	tools["wood_pickaxe"] = _tool_root("pickaxe", "wood")
	# Spitzhacken: Stiel mit spitzem Kopf nach beiden Seiten
	pickaxe = _tool_root("pickaxe", "stone")
	tools["pickaxe"] = pickaxe
	tools["iron_pickaxe"] = _tool_root("pickaxe", "iron")
	# Schwerter: Griff, Parierstange und Klinge
	sword = _tool_root("sword", "wood")
	tools["sword"] = sword
	tools["iron_sword"] = _tool_root("sword", "iron")
	tools["silver_sword"] = _tool_root("sword", "silver")
	tools["cobble"] = _stone_tool()
	tools["hoe"] = _hoe_model()
	tools["shovel"] = _shovel_model()
	tools["fishing_rod"] = _rod_model(false)
	tools["fine_rod"] = _rod_model(true)
	tools["throw_net"] = _tool_root()
	preload("res://scripts/throw_net.gd").held(tools["throw_net"])
	var tm := _tool_root()   # Schatzkarte: die rechte Hand am rechten Stab, die linke am linken
	var sheet := preload("res://scripts/map_sheet.gd").new()
	sheet.name = "Sheet"
	sheet.position = Vector3(-sheet.SIZE.x * 0.5, -sheet.GRIP_Y, 0)
	tm.add_child(sheet)
	_add_grip(tm, "GripL", Vector3(-sheet.SIZE.x, 0, 0))
	tm.position = Vector3(sheet.SIZE.x * 0.5, -0.245, -0.47)
	tm.rotation = Vector3(-0.22, 0, 0)
	tm.set_meta("rest", [tm.position, tm.rotation])
	tm.visibility_changed.connect(func():
		if tm.visible and world:
			sheet.read.call_deferred())
	tools["treasure_map"] = tm
	tools["wand_arcane"] = _wand_model(1)   # deine Modelle: 1 Holz mit Federn, 2 violetter Kristall, 3 Gold mit weißem Kristall
	tools["wand_frost"] = _wand_model(2)
	shield_view = Node3D.new()   # Schild am linken Arm: Vorderseite vom Spieler weg
	var sh: Node3D = load("res://assets/models/shield.glb").instantiate()
	sh.rotation.y = PI
	shield_view.add_child(sh)
	# Der Unterarm kommt von links durch die Lederschlaufe (x = -0,1), die Faust hält den Griff rechts davon
	_add_grip(shield_view, "GripL", Vector3(0.118, 0, 0.1035), Basis(Vector3(0, 0, -1), Vector3.UP, Vector3.RIGHT), ["wrap", 0.0182, 0.0])
	shield_view.get_node("GripL").set_meta("strap", true)
	shield_view.visible = false
	view.add_child(shield_view)
	tools["wand_fire"] = _wand_model(3)
	for b in [["bucket", ""], ["water_bucket", "water"], ["pitch_bucket_full", "pitch"]]:
		tools[b[0]] = _bucket_model(b[1])
	# Bogen: gebogener Holzstab mit Sehne, links vor der Kamera
	bow = Node3D.new()
	bow.position = BOW_REST
	bow.rotation = Vector3(0, -0.1, -0.25)
	view.add_child(bow)
	var bm := AnimUtil.hand_model("hand_bow", 1.0, false)
	bm.rotation.y = PI   # Modell: vorn +Z, Kamera schaut nach -Z
	bow.add_child(bm)
	_add_grip(bow, "GripL", Vector3.ZERO, FRONT, ["wrap", 0.0214, 0.35])
	# Armbrust: Schaft nach vorn, rechts vor der Kamera (Bauplan aus dem Talentbaum)
	xbow = Node3D.new()
	xbow.position = XBOW_POS
	xbow.visible = false
	view.add_child(xbow)
	var xm: Node3D = AnimUtil.crossbow_model()
	xm.rotation.y = PI
	xbow.add_child(xm)
	xbow_bolt = preload("res://scripts/shot_look.gd").bolt(0.34)
	xbow_bolt.position = Vector3(0, 0.041, -0.255)
	xbow.add_child(xbow_bolt)
	_add_grip(xbow, "GripR", XBOW_HOLD.origin, XBOW_HOLD.basis, ["wrap", 0.0195, 0.4])
	_add_grip(xbow, "GripL", Vector3(0, 0.006, -0.195), Basis(Vector3.BACK, 0.7) * UNDER, ["wrap", 0.033, 0.4])
	# AK-47: rechts an der Hüfte, Mündung nach vorn (Modell: Mündung bei -X)
	ak = Node3D.new()
	ak.position = AK_POS
	ak.visible = false
	view.add_child(ak)
	var gun: Node3D = load("res://assets/models/items/ak47.glb").instantiate()
	gun.rotation.y = -PI / 2
	gun.scale = Vector3.ONE * 0.89   # echte Länge, sonst passt keine Hand an den Griff
	gun.position = Vector3(0, 0, 0.08)
	for mi in gun.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ak.add_child(gun)
	_add_grip(ak, "GripR", Vector3(-0.0077, -0.106, 0.255), FRONT, ["wrap", 0.0215, 0.5])
	_add_grip(ak, "GripL", Vector3(-0.007, 0.073, -0.088), UNDER, ["wrap", 0.031, 0.5])
	for f in Game.EDIBLE.keys() + Game.POTIONS.keys():   # Essen und Tränke liegen sichtbar in der Hand
		var fn := _tool_root()
		var fm: Node3D = FoodLook.make(f)
		fn.get_node("GripR").set_meta("hand", FoodLook.hold(f))
		for mi in fm.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fn.add_child(fm)
		tools[f] = fn
	hand = _tool_root()
	_on_hotbar_changed()


const FRONT := Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3(0, 0, -1))      # Stiel aufrecht, Schneide nach vorn
const UNDER := Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3.RIGHT)    # linke Hand stützt den Schaft von unten
const TOOL_POS := Vector3(0.26, -0.21, -0.5)
const TOOL_ROT := Vector3(0.2, 0.3, 0.15)
const TWO_POS := Vector3(0.2, -0.17, -0.48)   # beidhändig: Stiel schräg vor der Brust
const TWO_ROT := Vector3(0.2, 0.3, -0.5)
## Werkzeugmodell -> [Griffpunkt, Neigung, Drehung um den Stiel, Größe, zweite Hand so weit unter der ersten (0 = einhändig)]
const HELD := {
	"axe": [Vector3(0, 0.3, 0), 0.0, PI / 2, Vector3(0.74, 0.74, 0.6), 0.145],
	"pickaxe": [Vector3(0, 0.3, 0), 0.0, PI / 2, Vector3(0.6, 0.74, 0.55), 0.17],
}


## Griffe: [Radius rechts, Stielmitte z, Radius links, Stielmitte z] – gemessen am Modell (tests/check_hands.gd, tools/check_hands.py)
const HOLDS := {"axe": [0.0227, 0.0017, 0.0327, -0.0111], "pickaxe": [0.0217, 0.0, 0.0232, 0.0], "hoe": [0.0312, 0.0046, 0.0268, 0.0234], "shovel": [0.0243, 0.0, 0.0247, 0.0]}


func _hold(n: Node3D, kind: String) -> void:
	var h: Array = HOLDS[kind]
	for i in 2:
		var g: Node3D = n.get_node_or_null(["GripR", "GripL"][i])
		if g:
			g.set_meta("hand", ["wrap", h[i * 2], 0.9 if kind == "shovel" else 0.5])
			g.position.z += h[i * 2 + 1]


## Griffstelle für eine Hand der Figur ("GripR"/"GripL").
func _add_grip(n: Node3D, side: String, at := Vector3.ZERO, b := FRONT, hand := ["wrap", 0.0165, 0.5]) -> void:
	var g := Node3D.new()
	g.name = side
	g.transform = Transform3D(b, at)
	g.set_meta("hand", hand)   # Haltung der Finger, Radius des Stiels, Drehspiel (fp_arms.gd)
	n.add_child(g)


## Griffe des gerade gezeigten Werkzeugs: [rechts, links] (null = Arm hängt frei).
func view_grips() -> Array:
	if busy == "drink":
		return [null, null]
	if carry_view:
		return [carry_view.get_node("GripR"), carry_view.get_node("GripL")]
	var n: Node3D = null
	for t in tools.values() + [bow, xbow, ak]:
		if t.visible:
			n = t
	var free: Array = _run_arm if _run_k > 0.01 else [null, null]   # freie Hände schwingen beim Sprinten mit
	if n == null:
		return [hand.get_node("GripR") if hand.visible and punching else free[0], free[1]]
	var right: Node3D = n.get_node_or_null("GripR")
	if n == bow and nocked and (nocked.visible or _loose > 0.0):
		right = nocked.get_node("GripR")
	var left: Node3D = n.get_node_or_null("Swing/GripPour" if busy == "pour" and _tilt < -0.7 else "GripL")
	if shield_view.visible:
		left = shield_view.get_node("GripL")
	return [right if right else free[0], left if left else free[1]]


## Halter vor der Kamera: +Y = Stiel, Griff im Ursprung. kind: Modell aus Blender (HELD), look: Material des Kopfes.
func _tool_root(kind := "", look := "", two := 0.0) -> Node3D:
	var n := Node3D.new()
	if HELD.has(kind):
		two = HELD[kind][4]
	n.position = TWO_POS if two > 0.0 else TOOL_POS
	n.rotation = TWO_ROT if two > 0.0 else TOOL_ROT
	n.set_meta("rest", [n.position, n.rotation])
	n.visible = false
	view.add_child(n)
	_add_grip(n, "GripR")
	if two > 0.0:
		_add_grip(n, "GripL", Vector3(0, -two, 0))
	if kind == "sword":   # Haltung aus Faust, Neigung und Winkel zum Unterarm (_sword_xf)
		n.add_child(AnimUtil.hand_model("sword_" + look, 1.0, false))
		n.get_node("GripR").position.y = -0.005   # Zeigefinger unter der Parierstange
		n.get_node("GripR").set_meta("hand", ["wrap", 0.0174, 0.5])
		_sword_to(SWORD_REST, n)
		n.set_meta("sword", SWORD_REST)
	elif kind != "":
		var h: Node3D = load("res://assets/models/items/%s.glb" % kind).instantiate()
		var tool: Node3D = h.find_child("Tool", true, false)
		for mi in h.find_children("*", "MeshInstance3D", true, false):
			mi.visible = mi == tool   # die Hand im Griffmodell wird nicht mehr gebraucht
		preload("res://scripts/tool_look.gd").apply(h, kind, look)
		var d: Array = HELD[kind]
		var b := Basis(Vector3.UP, d[2]) * Basis(Vector3.BACK, d[1]) * Basis.from_scale(d[3])
		tool.transform = Transform3D(b, -(b * d[0]))
		_hold(n, kind)
		n.add_child(h)
	return n


## Faustkeil: statt Stiel mit Steinklinge liegt der Faustkeil (Modell) direkt in der Faust.
func _hand_axe_stone(root: Node3D) -> void:
	const P := "res://assets/models/items/hand_axe_stone.glb"
	if not ResourceLoader.exists(P):
		return
	root.find_child("Tool", true, false).visible = false
	root.get_node("GripL").free()
	root.position = Vector3(0.22, -0.2, -0.46)
	root.rotation = Vector3(-0.1, 0.3, 0.12)   # Faust wie am Stabgriff, so bleibt das Handgelenk gerade
	root.set_meta("rest", [root.position, root.rotation])
	root.set_meta("strike", "stone")
	var st: Node3D = load(P).instantiate()
	# breite Seite in Fingerrichtung (wie ein Messerheft), der runde Rücken steckt in der Faust, Spitze ragt nach vorn heraus
	st.transform = Transform3D(Basis(Vector3.UP, PI / 2) * Basis.from_scale(Vector3(0.52, 1.15, 1.02)), Vector3(0, 0.055, 0))   # der umwickelte Rücken füllt die geschlossene Faust, die Spitze steht darüber heraus
	root.get_node("GripR").set_meta("hand", ["wrap", 0.0205, 0.5])
	root.add_child(st)


## Eigener Körper: die echte Spielerfigur, ohne Kopf vor der Kamera, ganz als Schatten.
var body_fig: Node3D


func _new_look() -> void:
	body_fig.queue_free()
	_make_body()


func _make_body() -> void:
	var fig := Node3D.new()
	fig.set_script(preload("res://scripts/player_shadow.gd"))
	add_child(fig)
	fig.setup_shadow(self)
	body_fig = fig
	# Das Werkzeug der Ich-Ansicht wirft keinen Schatten: das hält die Schattenfigur
	for mi in cam.find_children("*", "GeometryInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _hoe_model() -> Node3D:   # rechte Hand mitten am Stiel, linke darunter; der Stiel ist geschwungen (Neigung), Blatt nach vorn
	var n := _tool_root("", "", 0.19)
	n.add_child(AnimUtil.item_model("hoe", Vector3(0, 0.3, 0), -0.19, PI / 2, 1.1, Color.WHITE, false))
	_hold(n, "hoe")
	return n


## Zauberstab (assets/models/Zauberstab_n.glb, 1,9 m) auf Handlänge, Spitze schräg nach vorn oben.
func _wand_model(n: int) -> Node3D:
	var root := _tool_root()
	var w: Node3D = AnimUtil.wand_model(n)   # lange Achse +Y, Länge 1
	w.scale *= 0.62
	w.position = Vector3(-0.006, 0.17, 0.0357) if n == 1 else Vector3(0, 0.13, 0)
	if n == 1:   # krummer Stab: das Stück in der Faust gerade stellen
		w.transform = Transform3D(Basis(Vector3.BACK, -0.13), Vector3(-0.002, 0, 0.001)) * w.transform
	root.get_node("GripR").set_meta("hand", ["wrap", 0.0245 if n == 1 else 0.0164, 0.9])
	root.rotation.x = -0.2
	root.set_meta("rest", [root.position, root.rotation])
	for mi in w.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(w)
	return root


const SPELL_KIND := {"wand_arcane": "arcane", "wand_fire": "fire", "wand_frost": "frost"}
const SPELL_SPEED := {"wand_arcane": 26.0, "wand_fire": 18.0, "wand_frost": 32.0}


## Zauber aus dem Stab: kostet Mana, braucht das Talent (Magie-Reiter im Buch).
func _cast(item: String, quiet := false) -> void:
	if attack_cd > 0.0 or Game.count(item) <= 0:
		return
	# gewählter Zauber (Taste R); geht er mit diesem Stab nicht, der Arkangeschoss
	var sid: String = Game.spell_pick if Game.spell_lock(Game.spell_pick, item) == "" else "primitive"
	var sp: Dictionary = Game.SPELL_DEFS[sid]
	var rank := 0   # früher Talentrang; jetzt wirken die Knoten im Talentbaum direkt (spell.gd)
	if not Game.magic_unlocked() and Game.player_class != "magier":   # der Magier zaubert von Anfang an
		if not quiet:
			Game.notify("Magic only from level %d" % Game.magic_level())
		return
	if Game.wand_mana(item) <= 0.0:
		if not quiet:
			Game.notify("%s has no mana left – put it in the sacrificial altar to refill it" % Game.item_name(item))
		return
	attack_cd = sp.cd
	cooldown_max = sp.cd
	Game.use_wand(item, maxi(1, roundi(Game.spell_mana(sid) / 4.0)))   # Zauber zehren vom Mana im Stab (kein eigenes Mana mehr)
	_show_act("cast", 0.4)
	_swing_view(tools[item], func():   # der Zauber löst sich, wenn der Stab nach vorn stößt
		var fwd := -cam.global_transform.basis.z
		var s := Area3D.new()
		s.set_script(preload("res://scripts/spell.gd"))
		get_tree().current_scene.add_child(s)
		s.setup(cam.global_position + fwd * 1.2, fwd * sp.speed, sid, Game.spell_damage(sid, item), rank)   # Stab-Grundschaden + Zauber-Zusatzschaden
	, "cast", 0.4)


func _rod_model(fine: bool) -> Node3D:
	var n := _tool_root()
	n.add_child(AnimUtil.rod(fine, false))
	n.get_node("GripR").set_meta("hand", ["wrap", 0.0168, 0.9])
	n.rotation.x = -0.5
	n.set_meta("rest", [n.position, n.rotation])
	return n


const BUCKET_POS := Vector3(0.36, -0.13, -0.5)   # rechts vor dem Körper


## Holzeimer hängt am Henkel in der Faust (pendelt beim Laufen).
func _bucket_model(fill: String) -> Node3D:
	var n := Node3D.new()
	n.position = BUCKET_POS
	n.set_meta("rest", [n.position, n.rotation])
	n.visible = false
	view.add_child(n)
	_add_grip(n, "GripR", Vector3(0, -0.002, 0), Basis(Vector3(0, -1, 0), Vector3.LEFT, Vector3(0, 0, -1)), ["wrap", 0.0156, 0.9])   # Finger um den Henkel
	var sw := Node3D.new()   # Pendel: Drehpunkt in der Faust
	sw.name = "Swing"
	n.add_child(sw)
	sw.add_child(AnimUtil.bucket(fill))
	_add_grip(sw, "GripPour", Vector3(-0.08, -0.35, -0.15), Basis(Vector3(-0.8, 0.6, 0), Vector3.BACK, Vector3(0.6, 0.8, 0)), ["tray", 0.0, 0.5])   # gekippt trägt die linke Hand die Unterseite
	return n


var _swing_v := Vector2.ZERO   # Pendel des Eimers: Auslenkung (x: seitlich, y: vor/zurück)
var _swing_w := Vector2.ZERO


func _bucket_swing(delta: float) -> void:
	var sw: Node3D = null
	for id in ["bucket", "water_bucket", "pitch_bucket_full"]:
		if tools.has(id) and tools[id].visible:
			sw = tools[id].get_node("Swing")
	if sw == null:
		return
	var v := global_basis.inverse() * velocity   # Laufen schiebt das Pendel an, dann schwingt es aus
	var push := Vector2(v.x, -v.z) * 0.06 if is_on_floor() else Vector2.ZERO
	_swing_w += (-_swing_v * 30.0 - _swing_w * 3.0) * delta + push * delta * 8.0
	_swing_v += _swing_w * delta
	_swing_v = _swing_v.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
	var step := sin(Time.get_ticks_msec() * 0.009) * minf(Vector2(v.x, v.z).length(), 6.0) * 0.012   # Schritttakt
	sw.rotation = Vector3(_swing_v.y + step + _tilt, 0, -_swing_v.x)


var _tilt := 0.0         # Eimer gekippt
var busy := ""           # trinken, schöpfen, ausgießen: der Körper bückt sich, die Kamera geht mit (player_shadow.gd)
var _busy_tw: Tween


func _busy_start(what: String, secs: float, pitch: float) -> Tween:
	if _busy_tw and _busy_tw.is_running():
		_busy_tw.custom_step(9.0)   # die alte Bewegung sofort beenden
	busy = what
	_show_act(what, secs)
	get_node("Schatten")._swing(what, secs)
	_busy_tw = create_tween()
	var p0 := cam.rotation.x
	var look := create_tween().set_trans(Tween.TRANS_SINE)
	look.tween_property(cam, "rotation:x", pitch, secs * 0.35)
	look.tween_property(cam, "rotation:x", p0, secs * 0.4).set_delay(secs * 0.25)
	return _busy_tw


## Eimer eintauchen (erst kippen, dann voll hochheben) oder ausgießen. from/to: Gegenstand vorher und nachher.
func _bucket_move(what: String, from: String, to: String) -> void:
	const SECS := 1.1
	attack_cd = SECS
	var tw := _busy_start(what, SECS, -0.85 if what == "dip" else -0.45)
	var a: Node3D = tools[from]
	var b: Node3D = tools[to]
	var low := Vector3(0.12, -0.28, -0.82) if what == "dip" else Vector3(0.18, -0.43, -0.7)
	tw.tween_property(a, "position", low, SECS * 0.35).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(self, "_tilt", -0.7 if what == "dip" else -0.86, SECS * 0.35).set_trans(Tween.TRANS_SINE)
	var fill: Node3D = a.find_child("Fill", true, false)
	if fill:   # der Spiegel sinkt, während es herausläuft
		tw.tween_callback(func(): Fx.pour(world, a.get_node("Swing").to_global(Vector3(0, AnimUtil.BUCKET_TOP, -0.1)), -global_transform.basis.z * 1.5 - global_transform.basis.x * 0.3 + Vector3(0, 0.35, 0), AnimUtil.WATER if from == "water_bucket" else AnimUtil.PITCH))
		tw.tween_property(fill, "scale", Vector3.ONE * 0.75, SECS * 0.25)
		tw.parallel().tween_property(fill, "position:y", -0.38, SECS * 0.25)
	else:
		tw.tween_interval(SECS * 0.15)
	tw.tween_callback(func():
		a.position = BUCKET_POS
		if fill:
			fill.scale = Vector3.ONE
			fill.position.y = AnimUtil.BUCKET_TOP
		b.position = low
		if view_item == from:
			view_item = to   # der neue Eimer kommt nicht noch einmal von unten ins Bild
		if Game.count(from) > 0:   # nicht inzwischen weggelegt
			Game.swap_item(from, to))
	tw.tween_property(b, "position", BUCKET_POS, SECS * 0.4).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(self, "_tilt", 0.0, SECS * 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): busy = "")


func _shovel_model() -> Node3D:   # linke Hand unten über dem Quergriff
	var n := _tool_root("", "", 0.24)
	n.add_child(AnimUtil.item_model("shovel", Vector3(0, 0.42, 0), 0.0, 0.0, 1.0, Color.WHITE, false))
	_hold(n, "shovel")
	return n


func _box(size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	return mi


var view_item := ""
var punching := false   # Faustschlag: nur dann kommt die leere Hand ins Bild


## [Dauer-Anteil, Versatz, Drehung dazu, true = Rückweg]: zurück geht es nah am Körper links vorbei, nicht auf der Bahn des Schlags
const STRIKES := {
	"two": [[0.22, Vector3(0.04, 0.2, 0.08), Vector3(0.9, -0.1, 0.1)], [0.2, Vector3(-0.12, 0.0, -0.1), Vector3(-1.35, 0.1, 0.35)], [0.12, Vector3(-0.12, -0.02, -0.1), Vector3(-1.4, 0.1, 0.35)], [0.22, Vector3(-0.2, -0.09, 0.07), Vector3(-0.75, 0.25, 0.4), true], [0.24, Vector3.ZERO, Vector3.ZERO]],
	"one": [[0.2, Vector3(0.05, 0.14, 0.06), Vector3(0.5, -0.4, -0.5)], [0.22, Vector3(-0.26, -0.04, -0.08), Vector3(-1.2, 0.5, 0.7)], [0.1, Vector3(-0.3, -0.08, -0.06), Vector3(-1.3, 0.6, 0.8)], [0.22, Vector3(-0.27, -0.1, 0.08), Vector3(-0.55, 0.45, 0.45), true], [0.26, Vector3.ZERO, Vector3.ZERO]],
	"stone": [[0.22, Vector3(0.02, 0.2, 0.12), Vector3(0.95, 0.0, 0.0)], [0.2, Vector3(-0.14, 0.02, -0.2), Vector3(-0.75, 0.1, 0.1)], [0.1, Vector3(-0.14, 0.0, -0.18), Vector3(-0.8, 0.1, 0.1)], [0.22, Vector3(-0.2, -0.1, 0.02), Vector3(-0.35, 0.15, 0.2), true], [0.26, Vector3.ZERO, Vector3.ZERO]],
	"dig": [[0.16, Vector3(0.0, 0.1, 0.1), Vector3(-0.9, 0.0, 0.3)], [0.14, Vector3(-0.06, -0.06, -0.16), Vector3(-1.5, 0.0, 0.3)], [0.3, Vector3(-0.04, 0.08, 0.0), Vector3(-0.9, 0.5, 0.3)], [0.18, Vector3(-0.14, 0.06, 0.06), Vector3(-0.45, 0.35, 0.2), true], [0.22, Vector3.ZERO, Vector3.ZERO]],
	# zum Mund führen, abbeißen, kauen, abbeißen; Trank: ansetzen, kippen, absetzen
	# (dicht unter die Augen, aber so, dass Hand und Essen im Bild bleiben)
	"eat": [[0.18, Vector3(-0.17, 0.07, 0.14), Vector3(0.25, 0.2, 0.25)], [0.14, Vector3(-0.23, 0.07, 0.25), Vector3(0.5, 0.2, 0.3)], [0.16, Vector3(-0.2, 0.03, 0.17), Vector3(0.25, 0.2, 0.2)], [0.14, Vector3(-0.23, 0.07, 0.25), Vector3(0.5, 0.2, 0.3)], [0.12, Vector3(-0.2, 0.03, 0.17), Vector3(0.25, 0.2, 0.2)], [0.26, Vector3.ZERO, Vector3.ZERO]],
	"sip": [[0.22, Vector3(-0.2, 0.05, 0.18), Vector3(0.3, 0.0, 0.1)], [0.16, Vector3(-0.23, 0.1, 0.24), Vector3(0.7, 0.0, 0.1)], [0.32, Vector3(-0.23, 0.12, 0.25), Vector3(1.05, 0.0, 0.1)], [0.3, Vector3.ZERO, Vector3.ZERO]],
	"give": [[0.3, Vector3(-0.16, 0.08, -0.16), Vector3(-0.2, 0.1, 0.1)], [0.4, Vector3(-0.17, 0.06, -0.18), Vector3(-0.25, 0.1, 0.1)], [0.3, Vector3.ZERO, Vector3.ZERO]],
	"cast": [[0.2, Vector3(0.02, 0.1, 0.1), Vector3(0.45, 0.0, 0.0)], [0.22, Vector3(-0.08, 0.03, -0.16), Vector3(-0.7, 0.0, 0.1)], [0.14, Vector3(-0.08, 0.02, -0.14), Vector3(-0.75, 0.0, 0.1)], [0.2, Vector3(-0.12, -0.05, 0.03), Vector3(-0.3, 0.1, 0.15), true], [0.24, Vector3.ZERO, Vector3.ZERO]],
}
const FoodLook := preload("res://scripts/food_look.gd")
var _view_tw: Tween


## Handgriff, den die Mitspieler sehen sollen.
func _show_act(what: String, secs: float) -> void:
	swing_n += 1
	act = what
	act_len = secs


## Was die Figur gerade dauerhaft tut, für die Mitspieler: [Name, Wert].
func stance() -> Array:
	if manning != null and not on_bow_tower():
		return ["man", 0.0]
	if carried != "":
		return ["carry", 0.0]
	if draw_t >= 0.0:
		return ["draw", draw_frac()]
	if blocking:
		return ["guard", 1.0 if shield_view.visible else 0.0]
	if not fishing.is_empty() and is_instance_valid(fishing.get("node")):
		return ["fish", Vector2(fishing.node.global_position.x - global_position.x, fishing.node.global_position.z - global_position.z).length()]
	if demolish_k > 0.0 or _rep_t >= 0.0:
		return ["work", 0.0]
	if ak.visible and Input.is_action_pressed("attack") and not Game.ui_open:
		return ["aim", 0.0]
	return ["", 1.0 if shield_view.visible else 0.0]


## Schlag in der Ich-Ansicht: ausholen, durchziehen, zurück. Die Hände folgen dem Griff.
## hit läuft genau in dem Augenblick, in dem das Werkzeug aufkommt.
func _swing_view(n: Node3D, hit := Callable(), key := "", secs := attack_cd) -> void:
	if _view_tw:
		_view_tw.kill()
	_view_tw = create_tween()
	if n.has_meta("sword"):
		var from: Array = n.get_meta("sword")
		for i in SWORD_CUT.size():
			var c: Array = SWORD_CUT[i]
			_view_tw.tween_method(_sword_mix.bind(from, c[1], n), 0.0, 1.0, secs * c[0]).set_trans(Tween.TRANS_QUAD if i != 2 else Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN if i in [1, 3] else Tween.EASE_OUT)
			from = c[1]
			if i == 1 and hit.is_valid():
				_view_tw.tween_callback(hit)
		return
	var rest: Array = n.get_meta("rest")
	var ks: Array = STRIKES[key if key != "" else n.get_meta("strike", "two" if n.has_node("GripL") else "one")]
	for i in ks.size():
		var k: Array = ks[i]
		var ez := Tween.EASE_IN if i == 1 or k.size() > 3 else Tween.EASE_OUT   # der Schlag wird schneller, bis er trifft
		_view_tw.tween_property(n, "position", rest[0] + k[1], secs * k[0]).set_trans(Tween.TRANS_QUAD).set_ease(ez)
		_view_tw.parallel().tween_property(n, "rotation", rest[1] + k[2], secs * k[0]).set_trans(Tween.TRANS_QUAD).set_ease(ez)
		if i == 1 and hit.is_valid():
			_view_tw.tween_callback(hit)


## Schwerthaltung: [Faust, Neigung der Schlagebene (0 = senkrecht, + = nach rechts), Winkel Klinge–Unterarm].
## Das Handgelenk knickt nur in der Schlagebene (wie in echt), deshalb verzieht sich die Hand in keiner Stellung.
const SWORD_REST := [Vector3(0.25, -0.25, -0.46), 0.2, 1.4]
const SWORD_BLOCK := [Vector3(0.2, -0.24, -0.45), -0.95, 1.5]
const SWORD_CUT := [[0.24, [Vector3(0.34, -0.05, -0.36), 0.6, 1.95]], [0.2, [Vector3(0.09, -0.15, -0.62), 0.9, 1.0]],
	[0.14, [Vector3(-0.15, -0.3, -0.54), 1.1, 0.45]], [0.22, [Vector3(-0.07, -0.3, -0.38), 0.65, 1.15]], [0.2, SWORD_REST]]   # ausholen über die Schulter, schräg nach vorn durchziehen, links nah am Körper zurück


func _sword_xf(p: Array) -> Transform3D:
	var h: Vector3 = p[0]
	var sh := Vector3(0.2, -0.3, 0.06)   # Schulter vor der Kamera
	var d := h - sh
	var pole := Vector3(0.6, -1.0, -0.2)
	pole = (pole - d * pole.dot(d) / d.length_squared()).normalized()
	var elbow := sh + d * 0.5 + pole * sqrt(maxf(0.0, 0.084 - d.length_squared() * 0.25))
	var f := (h - elbow).normalized()   # Richtung des Unterarms
	var u := (Vector3.UP - f * f.y).normalized().rotated(f, p[1])
	var y := f * cos(p[2]) + u * sin(p[2])
	var z := f * sin(p[2]) - u * cos(p[2])
	return Transform3D(Basis(y.cross(z), y, z) * FRONT.inverse(), h)


func _sword_to(p: Array, n: Node3D) -> void:
	n.transform = _sword_xf(p)


func _sword_mix(k: float, a: Array, b: Array, n: Node3D) -> void:
	var p := [a[0].lerp(b[0], k), lerpf(a[1], b[1], k), lerpf(a[2], b[2], k)]
	n.set_meta("sword", p)
	_sword_to(p, n)


## Leere Hand greift oder schlägt kurz nach vorn.
func _punch() -> void:
	if not hand.visible:
		return
	var pt := create_tween()
	punching = true
	pt.tween_property(hand, "position", Vector3(0.08, -0.16, -0.62), 0.09).from(Vector3(0.28, -0.4, -0.25))
	pt.tween_property(hand, "position", Vector3(0.28, -0.45, -0.2), 0.2)
	pt.tween_callback(func(): punching = false)


func _on_hotbar_changed() -> void:
	var item := Game.selected_item()
	for id in tools:
		tools[id].visible = item == id and Game.count(id) > 0
	bow.visible = item == "bow" and Game.count("bow") > 0
	ak.visible = item == "ak47" and Game.count("ak47") > 0
	xbow.visible = item == "crossbow" and Game.count("crossbow") > 0
	var holding := bow.visible or ak.visible or xbow.visible
	for id in tools:
		holding = holding or tools[id].visible
	hand.visible = not holding and (manning == null or on_bow_tower())
	if carried != "":   # beide Arme voll
		for t in tools.values() + [bow, ak, xbow, hand]:
			t.visible = false
	if item != view_item:   # neues Werkzeug hebt sich von unten ins Bild
		view_item = item
		create_tween().tween_property(self, "view_dip", 0.0, 0.18).from(-0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Nur Bauwerke haben eine Bauvorschau (Gegenstände wie Bogen nicht)
	var bp := item if Game.BLUEPRINTS.has(item) and not Game.BLUEPRINTS[item].has("item") and carried == "" else ""
	if bp != ghost_id:
		if ghost:
			ghost.queue_free()
			ghost = null
		_cancel_line()
		ghost_id = bp
		ghost_hb = {}
		_hb_key = []
		if bp != "" and world:
			ghost = world.make_visual(bp, true)
			if bp in Game.HOUSE_BEDS or bp in world.STALLS:
				var arrow := _door_arrow(world.BIG.get(bp, 2) / 2.0)
				if bp in Game.HOUSE_BEDS:   # vor dem Gartentor
					arrow.position.x = world.HouseYard.PLACE[bp].x + world.HouseYard.DOOR[bp]
				ghost.add_child(arrow)
			world.add_child(ghost)
			ghost.visible = false


## Kleiner Pfeil am Boden vor der Vorschau: dort wird die Tür sein (Tür zeigt nach +Z).
func _door_arrow(front: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := front + 0.15
	var pts := [Vector3(-0.14, 0, z0), Vector3(0.14, 0, z0), Vector3(0.14, 0, z0 + 0.5), Vector3(-0.14, 0, z0 + 0.5),
		Vector3(-0.38, 0, z0 + 0.5), Vector3(0.38, 0, z0 + 0.5), Vector3(0, 0, z0 + 1.0)]
	for i in [0, 2, 1, 0, 3, 2, 4, 6, 5]:
		st.add_vertex(pts[i])
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.name = "DoorArrow"
	m.position.y = 0.06
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.85, 0.3, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Spielende: Enter blendet die Übersicht ein/aus – vor der Oberfläche abgefangen,
## damit kein Knopf oder Eingabefeld mit Fokus die Taste schluckt.
func _input(e: InputEvent) -> void:
	if Game.ui_open and not game_ended and hud and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE and not hud.chat_edit.visible 			and not (world.pause_menu and world.pause_menu.is_open()) and hud.any_menu():   # Esc schließt jedes Fenster, auch wenn gerade ein Eingabefeld den Fokus hat
		hud.close_menus()
		get_viewport().set_input_as_handled()
		return
	if game_ended and hud and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		hud.toggle_end()
		get_viewport().set_input_as_handled()
	elif game_ended and hud and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE \
			and world.pause_menu and not world.pause_menu.is_open() and not hud.chat_edit.visible:   # nach der Niederlage: Menü mit „Leave game“
		world.pause_menu.open()
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if hud and not Game.ui_open and (hud.book.is_open() or hud.letters.is_open()) and (e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] or e is InputEventKey and e.physical_keycode == KEY_ESCAPE):
		return   # blättern und zuklappen: das macht das Buch, nicht die Hotbar
	if e.is_action_pressed("news") and not Game.ui_open:   # die Taste, auf der Z steht
		hud.toggle_news()
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("chat") and Net.active and not Game.ui_open:
		hud.open_chat()
		get_viewport().set_input_as_handled()
		return
	if downed > 0.0 or game_ended:
		return
	# Stab in der Hand: R halten öffnet das Zauberrad (nur Zauber, die dieser Stab kann), Maus zeigt, loslassen wählt
	if e.is_action("wheel") and not e.is_echo() and (Game.SPELLS.has(Game.selected_item()) or spell_wheel):
		if e.pressed and not Game.ui_open and not wheel_open:
			wheel_open = true
			spell_wheel = true
			hud.open_spell_wheel(Game.selected_item())
		elif not e.pressed and wheel_open:
			wheel_open = false
			spell_wheel = false
			var sid: String = hud.close_arrow_wheel()
			if sid != "":
				Game.spell_pick = sid
				var d: Dictionary = Game.SPELL_DEFS[sid]
				Game.notify("Spell: %s – %d damage, %s" % [d.name, roundi(Game.spell_damage(sid, Game.selected_item())), d.fx])
		get_viewport().set_input_as_handled()
		return
	# Pfeilwahl: R halten, Maus in eine Richtung, R loslassen
	if e.is_action("wheel") and not e.is_echo():
		if e.pressed and not Game.ui_open and not wheel_open:
			wheel_open = true
			hud.open_arrow_wheel()
		elif not e.pressed and wheel_open:
			wheel_open = false
			Game.arrow_pick = hud.close_arrow_wheel()
			Game.notify("Arrows: " + ("Automatic" if Game.arrow_pick == "auto" else Game.item_name(Game.arrow_pick)))
		get_viewport().set_input_as_handled()
		return
	if wheel_open:
		if Game.ui_open:
			wheel_open = false
			spell_wheel = false
			hud.close_arrow_wheel()
		elif e is InputEventMouseMotion:
			hud.aim_arrow_wheel(e.relative)
			return
	if e.is_action_pressed("inventory"):
		hud.toggle_inventory()
		return
	if e.is_action_pressed("workers_menu"):
		hud.toggle_workers()
		return
	if e.is_action_pressed("map"):
		hud.toggle_map()
		return
	if e.is_action_pressed("skill_book"):
		hud.toggle_book()
		return
	if e.is_action_pressed("diplomacy"):
		hud.toggle_diplomacy()
		return
	if e.is_action_pressed("production"):
		hud.toggle_production()
		return
	if e.is_action_pressed("drop", true) and hud.inv_panel.visible:   # Inventar: ein Stück unter der Maus fallen lassen
		hud.drop_one()
		return
	if e.is_action_pressed("drop") and not Game.ui_open:
		var q = _target()
		if q and q.is_in_group("workers") and q.has_method("idle_reason") and q.idle_reason() != "":
			Game.say("%s: %s" % [q.worker_name, q.idle_reason()])
			return
	if e.is_action_pressed("build_menu"):
		var t = _target()
		if t and t.is_in_group("workers") and t.job in t.SQUAD and not Game.ui_open:
			t.toggle_hold()   # Krieger anschauen + F: hier bleiben / folgen
			Game.notify("%s: %s" % [t.worker_name, "stays here" if t.hold else "follows you"])
			return
		hud.toggle_build_menu()
		return
	if Game.ui_open:
		if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
			hud.close_menus()
		elif e.is_action_pressed("interact") and (((hud.bench_mode or hud.oven_mode or hud.forge_mode or hud.anvil_mode or hud.station_mode != "") and hud.build_panel.visible) or (hud.store_panel and hud.store_panel.visible) or (hud.bld_panel and hud.bld_panel.visible) or (hud.workers_panel and hud.workers_panel.visible and hud.worker_sel != null)):
			hud.close_menus()   # E schließt Werkbank, Lager und Arbeiter-Inventar wieder
		return
	if route_for != null and (e.is_action_pressed("interact") or e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE):
		_route_end(e.is_action_pressed("interact"))
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * SENS * Game.settings.sens)
		cam.rotate_x(-e.relative.y * SENS * Game.settings.sens)
		cam.rotation.x = clamp(cam.rotation.x, -1.5, 1.5)
	elif e.is_action_pressed("interact") and manning:
		unman()
	elif e.is_action_pressed("attack") and manning:
		if not on_bow_tower():
			manning.fire(-cam.global_transform.basis.z)
		elif Game.selected_item() == "bow":
			_start_draw()
		else:
			Game.notify("Take bow in hand")
	elif e.is_action_pressed("interact") and carried != "":
		set_down_animal()
	elif e.is_action_pressed("attack") and carried != "":
		Game.notify("Set the animal down first")
	elif e.is_action_pressed("interact") and horse:
		if _buck <= 0.0:
			dismount()
	elif e.is_action_pressed("interact"):
		var target = _target() if busy == "" else null
		if target:
			target.interact(self)
		elif busy == "" and _cold_pitch() != Vector3.INF:
			world.film.light(_cold_pitch(), 1.0)
			_show_act("shot", 0.3)
		elif busy == "" and fishing.is_empty() and _can_drink():
			_drink()
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if world.pause_menu:
				world.pause_menu.open()
		elif e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_9:
			Game.select_slot(e.physical_keycode - KEY_1)
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var d := -1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		Game.select_slot(wrapi(Game.selected + d, 0, Game.HOTBAR_SIZE))
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_MIDDLE and hud:
		hud.cycle_mini_zoom()   # Mausrad eindrücken: Minikarte nah / mittel / weit
	elif e.is_action_pressed("attack"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif ghost_id != "":
			_place()
		else:
			_attack()
	elif e.is_action_pressed("demolish"):
		if ghost_id == "":   # abgerissen wird mit X (gedrückt halten), nicht mehr mit Rechtsklick
			var it := Game.selected_item()
			if it in ["water_bucket", "pitch_bucket_full"] and Game.count(it) > 0 and not Game.ui_open and busy == "":   # Rechtsklick: Eimer ausschütten
				if it == "water_bucket" or not _pour_pitch():
					_bucket_done(it, "Bucket emptied", "splash" if it == "water_bucket" else "pitch_pour")
		elif line_active and ghost_id == "palisade":
			line_flip = not line_flip   # Rechtsklick beim Ziehen: Innenseite wechseln
		elif line_active:
			_cancel_line()
		else:
			if ghost_id in ["round_tower", "hoarding"]:   # auch schräg
				build_diag = not build_diag
			if not ghost_id in ["round_tower", "hoarding"] or not build_diag:
				build_rot = (build_rot + 1) % 4   # Rechtsklick dreht das Bauwerk


func _hit_distance() -> float:
	return ray.get_collision_point().distance_to(cam.global_position) if ray.is_colliding() else INF


## Linksklick gedrückt halten: an Baum oder Stein immer weiter zuschlagen.
func _hold_mine() -> void:
	if attack_cd > 0 or manning or ghost_id != "" or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if not Input.is_action_pressed("attack"):
		return
	var item := Game.selected_item()
	if Game.SPELLS.has(item):   # Stab gedrückt halten: Dauerfeuer, solange Mana reicht
		_cast(item, true)
		return
	if not tools.has(item) or not tools[item].visible or item.ends_with("sword") or item == "cobble" or Game.EDIBLE.has(item) or Game.POTIONS.has(item):
		return
	var n: Node = ray.get_collider() if ray.is_colliding() and _hit_distance() <= 2.8 else null
	while n and not n.has_method("chop"):
		n = n.get_parent()
	if n:
		_attack()


## ---- Tier auf dem Arm (Wurfnetz) ----
var carried := ""          # "sheep"/"chicken"
var carry_view: Node3D


func carry_animal(kind: String) -> bool:
	if carried != "" or horse or manning or downed > 0.0:
		return false
	_stop_fishing()
	_cancel_draw()
	carried = kind
	carry_view = preload("res://scripts/carry_animal.gd").new(kind)
	carry_view.position = carry_view.EYE[kind]
	view.add_child(carry_view)
	for g in carry_view.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Sfx.play("baa" if kind == "sheep" else "cluck", global_position + Vector3.UP, -5.0, 0.1, 0.0)
	_show_act("place", 0.4)
	_on_hotbar_changed()
	return true


## Absetzen: auf der Weide gehört es zum Hof, sonst läuft es wieder frei herum. always: auch wenn die Weide voll ist (umgefallen).
func set_down_animal(always := false) -> void:
	if carried == "":
		return
	var kind := carried
	var fwd := -global_transform.basis.z
	var at := global_position + Vector3(fwd.x, 0, fwd.z).normalized() * 1.1
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, at + Vector3.UP * 0.6, 1 | 8))
	if not hit.is_empty():   # Wand davor: vor die eigenen Füße
		at = global_position
	var farm = world.pasture.get(Vector2i(floori(at.x), floori(at.z)))
	if farm != null and is_instance_valid(farm):
		var st: Node = farm.get_node("Stock")
		if st.change(kind, 1):
			Game.notify("The sheep now belongs to your farm" if kind == "sheep" else "The chicken now belongs to your farm")
		elif not always:
			Game.notify("The pasture is full – make it bigger")
			return
		else:
			world.release_animal(kind, global_position)
	else:
		world.release_animal(kind, at)
	carried = ""
	carry_view.queue_free()
	carry_view = null
	_show_act("place", 0.4)
	_on_hotbar_changed()


## Wurfnetz schleudern.
func _throw_net() -> void:
	if attack_cd > 0.0 or stamina < SWING_COST or blocking:
		return
	attack_cd = 0.9
	cooldown_max = 0.9
	_use_stamina(SWING_COST)
	_show_act("throw", 0.5)
	_swing_view(tools["throw_net"], func():
		if Game.count("throw_net") <= 0 or Game.selected_item() != "throw_net":
			return
		Sfx.play("swing", global_position + Vector3.UP, -5.0)
		var f := -cam.global_transform.basis.z
		var n := Node3D.new()
		n.set_script(preload("res://scripts/throw_net.gd"))
		n.world = world
		n.vel = (f + Vector3.UP * 0.22 * maxf(0.0, 1.0 + f.y)) * 14.5
		n.position = cam.global_position + f * 0.6
		var before: float = Game.wear.get("throw_net", 0.0)
		if before + 1.0 >= Game.max_wear("throw_net"):   # letzter Wurf: danach ist es zerrissen
			Game.notify("%s broke!" % Game.item_name("throw_net"))
			n.torn = true
		Game.net_slot = Game.hotbar.find("throw_net") if not n.torn else -1
		Game.remove_items({"throw_net": 1})
		Game.wear["throw_net"] = 0
		n.wear = before + 1.0
		world.add_child(n), "one", 0.5)


func _attack() -> void:
	var item := Game.selected_item()
	if item == "throw_net" and Game.count(item) > 0:
		_throw_net()
		return
	if item == "treasure_map" and Game.count(item) > 0:   # mehrere Schätze: nächste Skizze
		if attack_cd <= 0.0:
			attack_cd = 0.4
			tools[item].get_node("Sheet").read(1)
			Sfx.ui("page_turn", -8.0)
		return
	if item == "bow":
		_start_draw()
		return
	if item == "ak47":
		if Game.count("ak47") > 0:
			_fire_ak()
		return
	if item == "crossbow":
		_fire_xbow()
		return
	if item == "cobble":
		_throw_stone()
		return
	if Game.SPELLS.has(item):
		_cast(item)
		return
	if item in ["fishing_rod", "fine_rod"] and Game.count(item) > 0:
		_cast_rod()
		return
	if Game.EDIBLE.has(item) and Game.count(item) > 0:
		_eat(item)
		return
	if Game.POTIONS.has(item) and Game.count(item) > 0:
		_quaff(item)
		return
	if item.begins_with("seed_") and Game.count(item) > 0:
		_plant(item)
		return
	if item == "sapling" and Game.count(item) > 0:
		_plant(item)
		return
	if item == "hoe" and Game.count("hoe") > 0 and attack_cd <= 0 and _try_till():
		return
	if item == "shovel" and Game.count("shovel") > 0 and attack_cd <= 0 and stamina >= SWING_COST * 0.5 and _try_dig():
		return
	if item == "dirt" and Game.count("dirt") > 0 and attack_cd <= 0 and _try_raise():
		return
	if item in ["bucket", "water_bucket", "pitch_bucket_full"] and Game.count(item) > 0 and attack_cd <= 0 and _use_bucket(item):
		return
	if item == "water_bucket" and Game.count(item) > 0 and attack_cd <= 0 and Game.thirst < 90.0:   # aus dem Eimer trinken
		_consume(item, func():
			Game.thirst = minf(100.0, Game.thirst + 60.0)
			Game.swap_item("water_bucket", "bucket"))
		return
	var tool_node: Node3D = tools[item] if tools.has(item) and tools[item].visible else null
	if tool_node == null and hand.visible and attack_cd <= 0:
		# leere Hand: nur ausholen (macht keinen Schaden)
		attack_cd = 0.35
		_show_act("punch", 0.35)
		_punch()
		if not _swat():
			_try_grass()
		return
	if tool_node == null or attack_cd > 0 or stamina < SWING_COST or blocking:
		return
	attack_cd = 0.45 / (1.0 + Game.ts("atk_speed"))
	var looked: Node = ray.get_collider() if _hit_distance() <= 2.8 else null
	if looked and looked.has_method("chop") and not item.ends_with("sword"):
		# Abbauen: wer geübt ist, schlägt schneller zu
		attack_cd = 0.45 * 1.25 / (1.0 + Game.ts("wood_speed" if looked.item == "wood" else "mine_speed"))
	var cost := SWING_COST
	if looked and looked.has_method("chop") and not item.ends_with("sword"):
		# geübte Holzfäller und Steinhauer ermüden weniger (bis zu halbe Kosten)
		cost /= 1.0 + Game.ts("wood_speed" if looked.item == "wood" else "mine_speed")
	_use_stamina(cost)
	Sfx.play("swing", global_position + Vector3.UP, -8.0)
	_show_act("", attack_cd)
	_swing_view(tool_node, _strike.bind(item))


func _swat() -> bool:
	return world.get_node("AmbientFx").swat(cam.global_position, -cam.global_transform.basis.z)


## Das Werkzeug kommt auf: erst jetzt splittert Holz, bricht Stein, trifft es den Gegner.
func _strike(item: String) -> void:
	if Game.selected_item() != item or hp <= 0.0 or downed > 0.0 or _swat():
		return
	var n: Node = ray.get_collider() if _hit_distance() <= 2.8 else null
	var at := ray.get_collision_point()
	if n == null or not (n.is_in_group("enemies") or n.is_in_group("animals") or n.has_method("chop")):   # knapp vorbei: die Klinge ist breiter als das Fadenkreuz
		var near := _near_foe()
		if not near.is_empty():
			n = near.n
			at = near.p
	if n == null:
		return
	while n and not (n.has_method("take_damage") or n.has_method("chop")):
		n = n.get_parent()
	if n == null:
		_try_grass()
		return
	if n.is_in_group("inhabitants") or n.is_in_group("remote_players") or n.is_in_group("workers") or n.is_in_group("structures"):
		return
	if n.has_method("chop"):
		if not item.ends_with("sword"):   # mit Schwertern fällt man keine Bäume
			if n.fits(item):
				Sfx.play("chop" if n.item == "wood" else "mine", ray.get_collision_point(), -10.0 if n.item == "wood" else -8.0, 0.06)
			else:   # falsches Werkzeug: nur ein dumpfes Klopfen, kein Abbau-Geräusch
				Sfx.play("hit_wood" if n.item == "wood" else "step_stone", ray.get_collision_point(), -6.0)
			var sk: String = "wood" if n.item == "wood" else "mining"
			# Leveln durch Tun: anfangs sehr langsam, mit Übung kräftiger und ergiebiger
			var spd := Game.ts("wood_speed" if sk == "wood" else "mine_speed")
			var strength := 0.3 * (1.0 + 2.0 * spd) * Game.cls("work")
			n.set_meta("hit_at", ray.get_collision_point())   # Splitter genau dort, wo man hinhaut
			var chopped: bool = n.chop(item, false, null, strength, Game.ts("wood_yield" if sk == "wood" else "mine_yield"))
			if is_instance_valid(n):
				n.remove_meta("hit_at")
			if chopped and (n.item == "wood" or item.ends_with("pickaxe") or item == "hand_axe"):
				if n.hp <= 0:   # Erfahrung erst, wenn der Baum fällt bzw. der Stein zerbricht
					Game.add_xp(sk, 4.0 * Game.HARVEST_XP)
				elif n.endless and n.hits % n.every == 0 and n.hits > 0:   # Quellstein in der Höhle: je Brocken etwas
					Game.add_xp(sk, 1.0 * Game.HARVEST_XP)
				Game.use_tool(item)
	else:
		Sfx.play("hit", at, -2.0)
		if "provoker" in n:
			n.provoker = null   # der Spieler selbst hat zugeschlagen
		var hp0: float = float(n.get("hp")) if n.get("hp") != null else 0.0
		var dmg: float = DAMAGE.get(item, 5.0) * (1.1 if Game.has_research("whetstone") else 1.0) * (1.0 + Game.ts("melee_dmg")) * (1.0 + Game.ring_bonus("melee")) * Game.cls("melee")
		if item == "silver_sword" and Game.silver_mult(n) > 1.0:
			dmg *= Game.silver_mult(n)
			preload("res://scripts/fx.gd").burst(world, at, Color(0.8, 0.92, 1.0), 10, 2.2, 0.05)
		n.take_damage(Game.zone_damage(n, at, dmg, true))   # Trefferzone: Kopf mehr, Beine weniger
		Game.hit_xp(n, hp0, "combat")   # nur für Treffer an Gegnern/Wild, Kill gibt mehr
		if Game.ts("lifesteal") > 0.0 and n.is_in_group("enemies"):   # Lebensraub (Talentbaum)
			hp = minf(Game.hp_max(), hp + dmg * Game.ts("lifesteal"))
			Game.set_player_hp(hp)
		Game.use_tool(item)
		shake = maxf(shake, 0.08)
		if n.is_in_group("enemies"):   # Wucht: die Welt stockt einen Wimpernschlag, beim tödlichen Hieb etwas länger
			var dead: bool = n.hp <= 0
			shake = maxf(shake, 0.24 if dead else 0.14)
			Game.slow_motion([[0.05, 0.09 if dead else 0.045]])


## Gegner oder Tier knapp neben dem Fadenkreuz in Reichweite des Hiebs: {"n", "p"} oder leer.
func _near_foe() -> Dictionary:
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.34, 0.24, 2.3)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = 512
	q.exclude = [get_rid()]
	q.transform = cam.global_transform.translated_local(Vector3(0, 0, -1.45))
	var fwd := -cam.global_basis.z
	var wall := _hit_distance()
	var best := {}
	var bd := INF
	for h in get_world_3d().direct_space_state.intersect_shape(q, 12):
		var n: Node3D = h.collider
		if n == null or n.get("hp") == null or n.hp <= 0:
			continue
		var d := clampf(fwd.dot(n.global_position + Vector3.UP * 0.6 - cam.global_position), 0.4, 2.5)
		if d < bd and d < wall + 0.4:
			bd = d
			best = {"n": n, "p": cam.global_position + fwd * d}
	return best


## Grasbüschel am anvisierten Boden abmähen (mit jedem Werkzeug, auch mit der Hand).
## Selten steckt ein Samen darin.
func _try_grass() -> void:
	var p := _ground_point()
	if p == Vector3.INF or not world.cut_grass(p):
		return
	Sfx.play("step_grass", p, -4.0)
	preload("res://scripts/fx.gd").burst(world, p + Vector3.UP * 0.2, Color(0.35, 0.58, 0.22), 8, 1.8, 0.05)
	if randf() < 0.07:
		var sid: String = ["seed_wheat", "seed_potato", "seed_carrot"].pick_random()
		world.drop_items(p + Vector3.UP * 0.2, {sid: 1})


## Boden vor dem Spieler (frei, eben, nah)? Gibt den Punkt zurück oder INF.
func _ground_point() -> Vector3:
	if _hit_distance() > 4.5:
		return Vector3.INF
	var hit: Node = ray.get_collider()
	if hit == null or ray.get_collision_normal().y < 0.7 or hit.has_method("chop") 			or hit.has_method("take_damage") or hit.is_in_group("structures") or hit.is_in_group("crops"):
		return Vector3.INF
	return ray.get_collision_point()


## Linksklick mit Samen (auf einen Acker) oder Setzling (auf freien Boden).
func _plant(seed: String) -> void:
	if attack_cd > 0:
		return
	attack_cd = 0.35
	_show_act("pick" if seed == "sapling" else "sow", 0.7)
	_punch()
	var p := _ground_point()
	if seed == "sapling":
		if p != Vector3.INF and world.plant_sapling(p):
			world.net_send("sapling", [p])
			Game.remove_items({seed: 1})
		else:
			Game.notify("Too tight")
		return
	if p != Vector3.INF and world.plant_crop(seed.trim_prefix("seed_"), p):
		world.net_send("crop", [seed.trim_prefix("seed_"), p, Game.my_perks()])   # mit der Forschung des Pflanzers
		Game.remove_items({seed: 1})
	elif p != Vector3.INF and not world.farmland.has(Vector2i(floori(p.x), floori(p.z))):
		Game.notify("Only on farmland")
	else:
		Game.notify("Something is already sown here.")


## Hacke: Acker anlegen. Gibt false zurück, wenn kein passender Boden anvisiert ist
## (dann schlägt die Hacke ganz normal zu).
func _try_till() -> bool:
	var p := _ground_point()
	if p == Vector3.INF:
		return false
	if world.near_water(floori(p.x), floori(p.z)) < 0 and not world.near_flow(floori(p.x), floori(p.z)) and not world.near_farm(floori(p.x), floori(p.z)) and world.water_level(p.x, p.z) == -INF:
		Game.notify("Fields only near water or a farmhouse")
		attack_cd = 0.4
		return true
	if not world.can_till(floori(p.x), floori(p.z)):
		return false
	attack_cd = 0.6
	_show_act("hoe", attack_cd)
	_swing_view(tools["hoe"], func():   # die Erde bricht auf, wenn das Blatt einschlägt
		if Game.selected_item() == "hoe" and hp > 0.0 and world.till(p):
			_use_stamina(SWING_COST * 0.5)
			Game.use_tool("hoe"))
	return true


## Punkt in dem Feld, das Schaufel (dig) oder Erdklumpen gerade treffen. An einer Böschung gräbt man in sie hinein und legt Erde davor.
func _soil_point(dig: bool) -> Vector3:
	var n := ray.get_collision_normal()
	if absf(n.y) > 0.6:
		return ray.get_collision_point() - n * 0.1
	var flat := Vector3(n.x, 0, n.z).normalized()
	return ray.get_collision_point() + flat * (-0.4 if dig else 0.4)


## Das Feld vor der Schaufel oder dem Erdklumpen grün zeigen (rot: dort geht es nicht).
func _mark_soil() -> void:
	var item := Game.selected_item()
	if not item in ["shovel", "dirt"] or Game.count(item) <= 0 or ghost_id != "" or Game.ui_open or manning or _hit_distance() > REACH + 1.0:
		return
	var n: Node = ray.get_collider()
	if n == null or not (n.get_parent() is MeshInstance3D and n.get_parent().get_parent() and n.get_parent().get_parent().name == "Terrain"):
		return
	var p := _soil_point(item == "shovel")
	var c := Vector2i(floori(p.x), floori(p.z))
	world.mark_cell(c, world.terrain_locked(c.x, c.y) == "")


const DIG_TIME := 1.2   # Sekunden je Erdblock (vorher 0,56)


## Schaufel: angeschauten Erdblock abgraben (gibt 1 Erde).
func _try_dig() -> bool:
	if _hit_distance() > REACH + 1.0:
		return false
	var n: Node = ray.get_collider()
	if n == null or not (n.get_parent() is MeshInstance3D and n.get_parent().get_parent() and n.get_parent().get_parent().name == "Terrain"):
		return false
	attack_cd = DIG_TIME / (1.0 + Game.ts("dig_speed"))
	_show_act("shovel", attack_cd)
	var p := _soil_point(true)
	_swing_view(tools["shovel"], func():
		if Game.selected_item() == "shovel" and hp > 0.0:
			_dig_now(p), "dig")
	return true


## Der Spaten sticht ein: jetzt löst sich der Erdblock.
func _dig_now(p: Vector3) -> void:
	var why: String = world.dig(floori(p.x), floori(p.z))
	if why != "":
		Game.notify(why)
		return
	_use_stamina(SWING_COST * 0.5)
	var dug_items := {"dirt": 1}
	Game.use_tool("shovel")
	Sfx.play("dig", p, -9.0)
	Game.add_xp("digging", 0.2 / Game.XP_RATE)   # 0,2 XP je Erde (add_xp rechnet XP_RATE wieder hinein)
	# Gras abgegraben: kleine Chance auf Samen
	if world.last_dig_grass and randf() < 0.1 + 0.15 * Game.ts("dig_speed"):
		var sid: String = ["seed_wheat", "seed_potato", "seed_carrot"].pick_random()
		dug_items[sid] = 1
	world.drop_items(p + Vector3.UP * 0.3, dug_items)
	preload("res://scripts/fx.gd").mine_hit(world, p, "dirt")


## Erdklumpen auf den angeschauten Boden legen: das Feld steigt um eine Stufe (kostet 1 Erde).
func _try_raise() -> bool:
	if _hit_distance() > REACH + 1.0:
		return false
	var n: Node = ray.get_collider()
	if n == null or not (n.get_parent() is MeshInstance3D and n.get_parent().get_parent() and n.get_parent().get_parent().name == "Terrain"):
		return false
	var p := _soil_point(false)
	attack_cd = 0.4
	_show_act("place", 0.4)
	_punch()
	var why: String = world.raise_ground(floori(p.x), floori(p.z))
	if why != "":
		Game.notify(why)
		return true
	Game.remove_items({"dirt": 1})
	Sfx.play("place", p, -6.0, 0.2)
	preload("res://scripts/fx.gd").mine_hit(world, p, "dirt")
	return true


## Bogen wie in Minecraft: Linksklick halten spannt (kostet Ausdauer), Loslassen schießt.
## Je länger gespannt, desto weiter und härter. Ungeübte Schützen wackeln beim Zielen.
const BOW_DRAW := 1.0          # Sekunden bis voll gespannt (geübt schneller)
const BOW_HOLD_COST := 9.0     # Ausdauer pro Sekunde beim Halten
const BOW_COOLDOWN := 0.75
var draw_t := -1.0             # < 0: nicht gespannt
var blocking := false         # Rechtsklick mit Schwert halten: Blocken (weniger Schaden, Ausdauer kommt schneller zurück)
const BLOCK_TAKE := 0.35       # so viel Schaden kommt beim Blocken noch durch
var wheel_open := false        # R gehalten: Pfeilwahl-Rad offen, die Maus dreht nicht die Sicht
var spell_wheel := false       # das Rad zeigt Zauber statt Pfeile
const BOW_REST := Vector3(-0.2, -0.2, -0.52)
const BOW_AIM := Vector3(0.035, -0.19, -0.66)
const BOW_CANT := 0.38         # im Anschlag nach rechts geneigt, der Pfeil liegt links oben auf
const BOW_PULL := 0.8          # so weit wird das Modell gebogen (1 = Sehne 49 cm hinter dem Griff)
var bow_e := 0.0       # Bogen im Anschlag
var bow_pull := 0.0    # Sehne zurückgezogen
var _twang := 0.0
var _loose := 0.0      # gerade losgelassen: die Hand bleibt noch kurz hinten
var sway := Vector2.ZERO       # aktuelles Zielwackeln (wird jedes Bild wieder herausgerechnet)
var sway_clock := 0.0


func _start_draw() -> void:
	if Game.count("bow") <= 0 or attack_cd > 0 or draw_t >= 0.0:
		return
	if Game.count("arrow") <= 0 and Game.count("feather_arrow") <= 0 and Game.count("silver_arrow") <= 0:
		Game.notify("No arrows")
		attack_cd = 0.5
		return
	if stamina < BOW_COST or exhausted:
		attack_cd = 0.4
		return
	draw_t = 0.0
	Sfx.play("swing", global_position + Vector3.UP, -16.0, 0.05, 0.6)


## Wie weit gespannt (0..1).
func draw_frac() -> float:
	if draw_t < 0.0:
		return 0.0
	return clampf(draw_t / (BOW_DRAW / (1.0 + Game.ts("bow_acc")) * Game.cls("draw")), 0.0, 1.0)


func _update_bow(delta: float) -> void:
	if draw_t >= 0.0:
		if Game.selected_item() != "bow" or Game.ui_open or (manning and not on_bow_tower()):
			_cancel_draw()
		elif not Input.is_action_pressed("attack"):
			_release_bow()
		else:
			draw_t += delta
			_use_stamina(BOW_HOLD_COST * maxf(0.2, 1.0 - Game.ts("bow_stam")) * delta)
			if stamina <= 0.0:
				_release_bow()   # Arme geben nach: der Pfeil geht los
	_dip_arrow(delta)
	var f := draw_frac()
	# Bogen zur Mitte ziehen, Pfeil zurückziehen, leicht heranzoomen
	var e := 1.0 - pow(1.0 - f, 2.0)
	if draw_t >= 0.0:
		bow_e = maxf(e, minf(1.0, bow_e + delta * 4.0) if draw_t < 0.25 else bow_e)   # erst anlegen, dann ziehen
		bow_pull = clampf((f - 0.18) / 0.82, 0.0, 1.0)
		bow_pull = 1.0 - pow(1.0 - bow_pull, 1.7)
		_twang = 0.0
	else:   # losgelassen: die Arme schnellen vor und zittern kurz nach, der Bogen sinkt langsam
		if bow_pull > 0.0:
			_twang = bow_pull
			bow_pull = 0.0
			_loose = 0.22
		_twang *= exp(-delta * 11.0)
		_loose = maxf(0.0, _loose - delta)
		if _loose <= 0.0:
			bow_e = move_toward(bow_e, 0.0, delta * 3.0)
	var k := smoothstep(0.0, 1.0, bow_e)
	bow.position = BOW_REST.lerp(BOW_AIM, k)
	var aim := Basis.looking_at(Vector3(0, 0, -30) - BOW_AIM, Vector3(sin(BOW_CANT), cos(BOW_CANT), 0))   # der Pfeil zeigt aufs Fadenkreuz
	bow.basis = Basis(Quaternion(Basis.from_euler(Vector3(0, -0.1, -0.25))).slerp(Quaternion(aim.orthonormalized()), k))
	AnimUtil.bend(bow, bow_pull * BOW_PULL + _twang * 0.14 * sin(Time.get_ticks_msec() * 0.075))
	_show_nocked(e)
	if f >= 1.0:   # voll gespannt: leichtes Zittern
		bow.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.002
	cam.fov = lerpf(cam.fov, 75.0 - 9.0 * f, minf(1.0, delta * 10.0))
	# Wackeln: ungeübt stark, geübt kaum; lange voll gespannt halten wird zittrig
	cam.rotation.x -= sway.x
	rotation.y -= sway.y
	if draw_t >= 0.0:
		sway_clock += delta
		var amp := (0.004 + 0.032 * maxf(0.0, 1.0 - 2.0 * Game.ts("bow_acc"))) * (0.4 + 0.6 * f) + maxf(0.0, draw_t - 2.5) * 0.01
		sway = Vector2(sin(sway_clock * 1.9) + 0.5 * sin(sway_clock * 4.7 + 1.3), sin(sway_clock * 1.3 + 0.7) + 0.5 * sin(sway_clock * 3.9)) * amp
	else:
		sway = sway.lerp(Vector2.ZERO, minf(1.0, delta * 8.0))
	cam.rotation.x += sway.x
	rotation.y += sway.y


## Armbrust: lädt von selbst (Pfeil auflegen und spannen dauert), ein Klick schießt. Trifft hart und fliegt fast gerade.
const XBOW_POS := Vector3(0.17, -0.19, -0.4)
const XBOW_HOLD := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 0.92, -0.392), Vector3(0, -0.392, -0.92)), Vector3(0, -0.086, 0.074))   # rechte Hand um den Handgriff unterm Schaft, Handrücken nach rechts
const XBOW_STRING := Basis(Vector3(0, -1, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1))   # drei Finger ziehen die Sehne rechts neben dem Schaft
const XBOW_PINCH := Basis(Vector3(0.94, -0.342, 0), Vector3(0, 0, -1), Vector3(0.342, 0.94, 0))   # Daumen und Zeigefinger legen den Bolzen von oben ein
const XBOW_LOAD := 2.2         # Sekunden zum Spannen
const XBOW_DAMAGE := 32.0      # voll gespannter Bogen: 13
var xbow: Node3D
var xbow_bolt: Node3D
var xbow_loaded := false
var xbow_load := 0.0
var xbow_kick := 0.0


func _has_arrows() -> bool:
	return Game.count("arrow") + Game.count("feather_arrow") + Game.count("silver_arrow") > 0


func _update_xbow(delta: float) -> void:
	xbow_kick = maxf(0.0, xbow_kick - delta * 5.0)
	if not xbow.visible:
		return
	xbow.position = XBOW_POS + Vector3(0, xbow_kick * 0.03, xbow_kick * 0.08)
	xbow.rotation.x = xbow_kick * 0.12
	# Laden: Sehne greifen, bis zur Nuss ziehen, Bolzen auflegen, zurück an den Schaft
	var q := 1.0 if xbow_loaded else xbow_load / XBOW_LOAD
	var pull := smoothstep(0.15, 0.55, q)
	AnimUtil.bend(xbow, pull)
	xbow_bolt.visible = q > 0.65
	var way := [[0.0, XBOW_HOLD], [0.05, Transform3D(XBOW_HOLD.basis, Vector3(0.1, -0.07, 0.08))], [0.11, Transform3D(XBOW_STRING, Vector3(0.1, 0.09, -0.17))], [0.15, Transform3D(XBOW_STRING, Vector3(0.074, 0.083, -0.19))],
		[0.55, Transform3D(XBOW_STRING, Vector3(0.064, 0.054, -0.1))], [0.58, Transform3D(XBOW_STRING, Vector3(0.09, 0.08, -0.12))], [0.581, Transform3D(XBOW_PINCH, Vector3(0.066, 0.051, -0.12))], [0.65, Transform3D(XBOW_PINCH, Vector3(0.17, -0.1, 0.02))],
		[0.73, Transform3D(XBOW_PINCH, Vector3(0.02, 0.1, -0.13))], [0.79, Transform3D(XBOW_PINCH, Vector3(0, 0.068, -0.145))], [0.84, Transform3D(XBOW_PINCH, Vector3(0.03, 0.11, -0.12))],
		[0.93, Transform3D(XBOW_HOLD.basis, Vector3(0.1, -0.07, 0.08))], [1.0, XBOW_HOLD]]
	var i := 0
	while i < way.size() - 2 and q > way[i + 1][0]:
		i += 1
	var grip: Node3D = xbow.get_node("GripR")
	grip.transform = way[i][1].interpolate_with(way[i + 1][1], smoothstep(way[i][0], way[i + 1][0], q))
	grip.set_meta("hand", ["hook", 0.0, 0.3] if q > 0.06 and q < 0.5805 else (["pinch", 0.0, 0.0] if q > 0.5 and q < 0.86 else ["wrap", 0.0195, 0.4]))
	xbow_bolt.position = Vector3(0, 0.041, -0.255) if q > 0.79 else grip.position + Vector3(0, 0, -0.145)
	if xbow_loaded or not _has_arrows() or Game.ui_open:
		return
	var before := xbow_load
	xbow_load += delta * (1.0 + Game.ts("bow_acc"))
	if before < XBOW_LOAD * 0.5 and xbow_load >= XBOW_LOAD * 0.5:
		Sfx.play("crank", global_position + Vector3.UP, -10.0, 0.06, 0.0)
	if xbow_load >= XBOW_LOAD:
		xbow_loaded = true
		Sfx.play("swing", global_position + Vector3.UP, -16.0, 0.05, 0.0)


func _fire_xbow() -> void:
	if Game.count("crossbow") <= 0 or attack_cd > 0:
		return
	if not xbow_loaded:
		Game.notify("No arrows" if not _has_arrows() else "Loading the crossbow …")
		attack_cd = 0.3
		return
	var shaft := _arrow_shaft()
	if Game.count(shaft) <= 0:
		return
	xbow_loaded = false
	xbow_load = 0.0
	xbow_kick = 1.0
	_show_act("shot", 0.3)
	attack_cd = 0.25
	var fletched := shaft in ["feather_arrow", "silver_arrow"]
	Game.remove_items({shaft: 1})
	Game.use_tool("crossbow")
	Sfx.play("ballista", global_position + Vector3.UP, -6.0, 0.06, 0.0)
	var fwd := -cam.global_transform.basis.z
	var from := cam.global_position + fwd * 0.6
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = true
	get_tree().current_scene.add_child(p)
	var dmg := XBOW_DAMAGE * (1.0 + Game.ring_bonus("bow")) * Game.cls("bow") * (FEATHER_DMG if fletched else 1.0)
	p.setup(from, from + fwd * 50.0, 58.0, dmg, Color(0.31, 0.3, 0.32), 0.06, false)
	p.fall = 2.5
	if shaft == "silver_arrow":
		p.silver = true
		p.color = Color(0.85, 0.92, 1.0)
	p.xp_skill = "archery"
	cam.rotation.x += 0.02   # Rückstoß


const AK_POS := Vector3(0.2, -0.22, -0.48)
const AK_DAMAGE := 45.0
const AK_COOLDOWN := 0.11
var ak: Node3D
var ak_kick := 0.0


## AK-47: Linksklick gedrückt halten = Dauerfeuer. Unendlich Munition, nutzt sich nicht ab.
func _update_ak(delta: float) -> void:
	ak_kick = maxf(0.0, ak_kick - delta * 6.0)
	if ak.visible:
		ak.position = AK_POS + Vector3(0, ak_kick * 0.02, ak_kick * 0.06)
		ak.rotation.x = ak_kick * 0.08
	if not ak.visible or attack_cd > 0 or manning or ghost_id != "" or Game.ui_open:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("attack"):
		_fire_ak()


func _fire_ak() -> void:
	if attack_cd > 0:
		return
	attack_cd = AK_COOLDOWN
	cooldown_max = AK_COOLDOWN
	ak_kick = 1.0
	Sfx.play("cannon", global_position + Vector3.UP, -14.0, 0.15, 0.0)
	var fwd := -cam.global_transform.basis.z
	fwd = (fwd + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.012).normalized()
	var from := cam.global_position + fwd * 0.7 + cam.global_transform.basis.y * -0.08
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = true
	p.source = self
	get_tree().current_scene.add_child(p)
	p.setup(from, from + fwd * 50.0, 60.0, AK_DAMAGE, Color(0.36, 0.22, 0.1), 0.12, false, true)
	p.make_poop()
	p.fall = 2.0
	cam.rotation.x += 0.006   # leichter Rückstoß


## Wurfstein: fliegt im Bogen, trifft umso härter, je tiefer er fällt.
const STONE_DAMAGE := 12.0
const STONE_DROP := 6.0


func _throw_stone() -> void:
	if attack_cd > 0 or Game.count("cobble") <= 0 or stamina < SWING_COST or blocking:
		return
	attack_cd = 0.7
	cooldown_max = 0.7
	_use_stamina(SWING_COST)
	_show_act("throw", 0.5)
	_swing_view(tools["cobble"], _let_go, "one", 0.5)


## Der Wurfstein verlässt die Hand.
func _let_go() -> void:
	if Game.count("cobble") <= 0:
		return
	Sfx.play("swing", global_position + Vector3.UP, -5.0)
	var fwd := -cam.global_transform.basis.z
	var from := cam.global_position + fwd * 0.5
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = true
	p.source = self
	get_tree().current_scene.add_child(p)
	p.fall = 14.0
	p.drop_bonus = STONE_DROP
	p.xp_skill = "archery"
	p.setup(from, from + (fwd + Vector3.UP * 0.12 * maxf(0.0, 1.0 + fwd.y)) * 50.0, 15.0, STONE_DAMAGE, Color(0.45, 0.44, 0.43), 0.11, false, true)
	Game.remove_items({"cobble": 1})


func _stone_tool() -> Node3D:
	var n := _tool_root()
	var mi := MeshInstance3D.new()
	mi.mesh = world.high.rock_mesh() if world else SphereMesh.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.41, 0.4)
	m.roughness = 0.95
	mi.material_override = m
	mi.scale = Vector3(0.076, 0.076, 0.076)   # passt in eine Hand
	mi.position = Vector3(0, 0, -0.003)
	n.get_node("GripR").set_meta("hand", ["wrap", 0.037, 0.9])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return n


func _cancel_draw() -> void:
	draw_t = -1.0
	dip_t = 0.0
	if arrow_fire:
		arrow_fire.visible = false
		arrow_fire.process_mode = Node.PROCESS_MODE_DISABLED


const DIP_TIME := 0.35         # so lange muss die Pfeilspitze in der Flamme sein
const DIP_REACH := 1.5         # so weit reicht der gespannte Pfeil vor die Augen
var dip_t := 0.0
var arrow_fire: Node3D         # Flamme an der Spitze des aufgelegten Pfeils


## Gespannten Bogen in eine brennende Feuerschale halten: die Pfeilspitze fängt Feuer.
func _dip_arrow(delta: float) -> void:
	if draw_t < 0.0 or draw_frac() < 0.3 or arrow_fire != null and arrow_fire.visible:
		return
	var from := cam.global_position
	var tip := from - cam.global_basis.z * DIP_REACH
	for b in get_tree().get_nodes_in_group("braziers"):
		if not b.is_lit():
			continue
		var fp: Vector3 = b.flame_pos()
		if Geometry3D.get_closest_point_to_segment(fp, from, tip).distance_to(fp) < 0.35:
			dip_t += delta
			if dip_t >= DIP_TIME:
				_light_arrow()
			return
	dip_t = 0.0


func _light_arrow() -> void:
	if arrow_fire == null:
		arrow_fire = Node3D.new()
		arrow_fire.set_script(preload("res://scripts/torch_flame.gd"))
		arrow_fire.size = 0.3
		arrow_fire.tongues = true
		arrow_fire.light_range = 4.0
		arrow_fire.light_energy = 0.9
		arrow_fire.position = Vector3(0, 0, -0.27)   # Spitze des Pfeils (Modell 0,55 m)
		_show_nocked(1.0)
		nocked.add_child(arrow_fire)
	arrow_fire.visible = true
	arrow_fire.process_mode = Node.PROCESS_MODE_INHERIT
	Sfx.play("ignite", global_position + Vector3.UP, -8.0)


var nocked: Node3D             # aufgelegter Pfeil, nur beim Spannen zu sehen


## Pfeil auf der Sehne: liegt an der Hand an und wird beim Spannen zurückgezogen (e = 0..1).
func _show_nocked(e: float) -> void:
	if nocked == null:
		nocked = preload("res://scripts/projectile.gd").arrow_model(0.55)
		view.add_child(nocked)
		_add_grip(nocked, "GripR", Vector3(0, 0, 0.275), FRONT, ["hook", 0.0, 0.3])   # drei Finger an der Sehne, der Pfeil zwischen Zeige- und Mittelfinger
	nocked.visible = draw_t >= 0.0
	if nocked.visible:
		# Nockpunkt der Sehne und Auflage am Bogen wie in tools/make_weapons.py
		var tail := bow.transform * Vector3(0, 0.055, lerpf(0.103, 0.486, bow_pull * BOW_PULL))
		var rest := bow.transform * Vector3(-0.021, 0.071, 0.0)
		var at := Transform3D(Basis.looking_at(rest - tail, bow.basis.y), tail + (rest - tail).normalized() * 0.275)
		var k := smoothstep(0.0, 1.0, clampf(draw_t / 0.2, 0.0, 1.0))   # die rechte Hand bringt den Pfeil von unten und legt ihn ein
		nocked.transform = Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.24, -0.42, -0.42)).interpolate_with(at, k)
	elif _loose > 0.0:   # die Hand gleitet nach dem Schuss ein Stück zurück
		nocked.position += Vector3(0.12, -0.05, 0.25) * get_process_delta_time()


## Welcher Pfeil fliegt: die mit R gewählte Art, solange welche da sind; sonst Silber-, Feder-, Kieselpfeile.
func _arrow_shaft() -> String:
	if Game.arrow_pick != "auto" and Game.count(Game.arrow_pick) > 0:
		return Game.arrow_pick
	for k in ["silver_arrow", "feather_arrow", "arrow"]:
		if Game.count(k) > 0:
			return k
	return "arrow"


func _release_bow() -> void:
	var f := draw_frac()
	var arrow_lit := arrow_fire != null and arrow_fire.visible
	_cancel_draw()
	if f < 0.15:   # kaum gespannt: Pfeil bleibt im Köcher
		return
	var shaft := _arrow_shaft()
	var fire := arrow_lit
	if Game.count(shaft) <= 0:
		return
	var fletched := shaft in ["feather_arrow", "silver_arrow"]
	attack_cd = BOW_COOLDOWN
	_show_act("shot", 0.3)
	cooldown_max = BOW_COOLDOWN
	_use_stamina(BOW_COST * maxf(0.2, 1.0 - Game.ts("bow_stam")))
	Game.remove_items({shaft: 1})
	Game.use_tool("bow")
	Sfx.play("bow", global_position + Vector3.UP, -4.0 - 6.0 * (1.0 - f))
	var skill := 0.0   # altes Talent Bogenschießen (jetzt Talentbaum: Genauigkeit, Kopftreffer)
	var fwd := -cam.global_transform.basis.z
	var from := cam.global_position + fwd * 0.6
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = true
	get_tree().current_scene.add_child(p)
	var dmg := ARROW_DAMAGE * pow(f, 1.5) * (1.0 + 0.8 * skill) * (1.0 + Game.ring_bonus("bow")) * Game.cls("bow") * (FEATHER_DMG if fletched else 1.0)
	p.setup(from, from + fwd * 50.0, (14.0 + 28.0 * f) * (1.15 if fletched else 1.0), dmg, Color(0.6, 0.45, 0.25), 0.06, false)
	p.fall = (6.5 if fletched else 9.0) / (1.0 + Game.ts("bow_acc"))   # Pfeile fliegen im Bogen (befiederte flacher; Genauigkeit: gerader)
	if fire:
		p.make_burning()
	if shaft == "silver_arrow":
		p.silver = true
		p.color = Color(0.85, 0.92, 1.0)
	p.xp_skill = "archery"   # Erfahrung erst beim Treffer
	var tw := create_tween()
	tw.tween_property(bow, "position:z", -0.42, 0.05)
	tw.tween_property(bow, "position:z", -0.55, 0.2)


func _place() -> void:
	if ghost_id in LINE_IDS:
		_place_line()
		return
	if ghost_id in world.SPANNERS:
		_place_beam()
		return
	if not ghost_ok and not ghost_loose:
		var why: String = world.high.block(ghost_id, ghost_hb.cell, ghost_hb.rot, global_position) if not ghost_hb.is_empty() else ("Platforms go on beams and brackets" if ghost_id == "platform" else (world.high.NEED_DECK if world.bare_beam(ghost_cell + Vector3i.DOWN) else ""))
		if ghost_id in world.STALLS or ghost_id == world.MARKET:
			why = world.stall_block(ghost_id, ghost_cell)
		elif ghost_id == "watermill" and world.Works.current(world, world.mill_at(ghost_cell, build_rot)).is_empty():
			why = "The wheel needs flowing water: turn the shaft to a stream or a ditch"
		if why != "":
			Game.notify(why)
		return
	var cost: Dictionary = Game.BLUEPRINTS[ghost_id].cost
	if not Game.has_items(cost):
		Game.notify("Missing: " + Game.cost_text(cost))
		return
	if not ghost_hb.is_empty():   # Geländer, Hurde, Treppe, Wandfackel: eingerastete Lage
		var hid := ghost_id
		var hc: Vector3i = ghost_hb.cell
		var hr: int = ghost_hb.rot
		var old = world.structures.get(hc)
		if hid == "railing" and old != null and is_instance_valid(old) and old.id == "railing":   # weiterer Rand an derselben Stelle
			hr |= int(old.get_meta("hb"))
			world.remove_structure(old)
		Game.remove_items(cost)
		world.place_structure(hid, hc, hr)
		if not ghost_ok:
			_no_hold(hc)
			return
		if hid == "platform":
			hc -= world.high.DECK
		_show_act("place", 0.4)
		_punch()
		world.build_fx(hid, hc)
		Game.add_stat("built")
		Game.add_xp("crafting", 1.5)
		Sfx.play("place", Vector3(hc) + Vector3(0.5, 0.5, 0.5), -4.0)
		return
	var id := ghost_id   # das Bezahlen kann die Hotbar leeren und damit die Vorschau wegräumen
	var held := ghost_ok
	Game.remove_items(cost)
	world.place_structure(id, ghost_cell, (snap_rot if id in ["bracket", "wall_step"] else (build_rot | 4 if id == "round_tower" and build_diag else build_rot)))
	if (id in Game.HOUSE_BEDS or id == "well") and not world.in_market(world.structure_center(id, ghost_cell)):
		Game.notify("Outside the market square – does not count for the village")
	if not held:   # ohne Halt: bricht gleich zusammen
		_no_hold(ghost_cell)
		return
	_show_act("place", 0.4)
	_punch()
	world.build_fx(id, ghost_cell)
	Game.add_stat("built")
	Game.add_xp("crafting", 1.5)   # Bauen
	Sfx.play("place", Vector3(ghost_cell) + Vector3(0.5, 0.5, 0.5), -4.0)


var snap_rot := 0   # Richtung, in die Dreieckträger und Mauerstufe eingerastet sind


## Auslastung für die Vorschau; neu gerechnet nur bei neuem Platz oder alle 0,3 s.
func _load_for(id: String, c: Vector3i, rot := 0) -> float:
	var key := [id, c, rot]
	if key != _load_key or Time.get_ticks_msec() - _load_t > 300:
		_load_key = key
		_load_t = Time.get_ticks_msec()
		ghost_load = world.load_at(id, c, rot)
	return ghost_load


## Ohne Halt gebaut: kurz steht es, dann bricht es zusammen (das entscheidet der Host).
func _no_hold(c: Vector3i) -> void:
	Game.notify("Too heavy – it gives way!" if world.carried(c) else "Nothing holds it up!")
	Sfx.play("place", Vector3(c), -4.0)
	if Net.is_client():
		world.net_send("nohold", [c])
	else:
		world.support_lost([c + Vector3i.DOWN], [c])


## Richtung der gezogenen Reihe, auf 8 Richtungen gerastet (gerade oder schräg).
func _line_dir() -> Vector3i:
	var dx := ghost_cell.x - line_start.x
	var dz := ghost_cell.z - line_start.z
	var ax := absi(dx)
	var az := absi(dz)
	if mini(ax, az) * 5 >= maxi(ax, az) * 2 and mini(ax, az) > 0:   # über ~22°: schräg
		return Vector3i(signi(dx), 0, signi(dz))
	return Vector3i(signi(dx), 0, 0) if ax >= az else Vector3i(0, 0, signi(dz))


## Zellen der Mauerreihe vom Anfang bis zur Zielzelle (gerade oder schräg, folgt dem Gelände).
## Schräge Palisaden stehen Zelle an Zelle diagonal; schräge Stein-/Wehrmauern als
## geschlossene Treppe, damit Mauer und Wehrgang durchgehend bleiben.
func _line_cells() -> Array:
	var a := line_start
	var d := _line_dir()
	var off: int = a.y - world.h_at(a.x, a.z)
	var steps: Array[Vector2i] = []
	if d.x != 0 and d.z != 0:
		var n := (absi(ghost_cell.x - a.x) + absi(ghost_cell.z - a.z)) / 2
		for i in n + 1:
			steps.append(Vector2i(i * d.x, i * d.z))
			if ghost_id == "path" and i < n:   # schräger Weg: lückenlose Treppe statt Feldern, die sich nur an der Ecke berühren
				steps.append(Vector2i((i + 1) * d.x, i * d.z))
	else:
		var n := absi(ghost_cell.x - a.x) if d.x != 0 else absi(ghost_cell.z - a.z)
		for i in n + 1:
			steps.append(Vector2i(i * d.x, i * d.z))
	var cells := []
	for st in steps.slice(0, LINE_MAX):
		var x: int = a.x + st.x
		var z: int = a.z + st.y
		var y: int = int(world.h_at(x, z)) + off
		if off > 0 and world.carried(Vector3i(x, a.y, z)):
			y = a.y   # auf Balken/Mauern: gleiche Höhe halten, egal wie das Gelände darunter verläuft
		cells.append(Vector3i(x, y, z))
	return cells


## Drehung je Zelle: 0/1 gerade (x/z), Palisaden schräg 4/5 (+x+z / +x-z); +2 = Innenseite gewechselt.
func _line_rot() -> int:
	var d := _line_dir()
	if d.x != 0 and d.z != 0:
		return 4 + (0 if d.x == d.z else 1) + (2 if line_flip and ghost_id == "palisade" else 0)
	return (0 if d.x != 0 else 1) + (2 if line_flip else 0)


func _place_line() -> void:
	if not line_active:
		if ghost.visible:
			line_active = true
			line_start = ghost_cell
			line_flip = build_rot >= 2
		return
	var cost: Dictionary = Game.BLUEPRINTS[ghost_id].cost
	var n := 0
	var line := _line_cells()
	for c in line:
		var loose := false
		if not world.can_place(ghost_id, c, global_position) or world.load_at(ghost_id, c) > 1.0:
			loose = line.size() == 1 and world.can_place(ghost_id, c, global_position, true)
			if not loose:
				continue   # in einer Reihe werden Stellen ohne Halt ausgelassen
		if not Game.has_items(cost):
			Game.notify("Missing: " + Game.cost_text(cost))
			break
		Game.remove_items(cost)
		world.place_structure(ghost_id, c, _line_rot())
		if loose:
			_no_hold(c)
			break
		world.build_fx(ghost_id, c)
		Game.add_stat("built")
		Game.add_xp("crafting", 0.5)
		n += 1
	if n > 0:
		_show_act("place", 0.4)
		_punch()
		Sfx.play("place", ghost.global_position, -4.0)
	_cancel_line()


## Balken verlegen: erster Klick = Auflager am Anfang, zweiter Klick = Auflager am Ende (gleiche Höhe).
const ROPE_REACH := 36.0
const BEAM_REACH := 14.0   # das Ende darf weiter weg sein als die Bauweite: man steht ja vor der Lücke
var beam_end := Vector3i.ZERO
var beam_key := []


func _place_beam() -> void:
	if not line_active:
		if not ghost.visible:
			return
		if ghost_id == "beam" and not "beam" in Game.blueprints:
			Game.notify("Learn Beam Construction at the research table first")
			return
		if not ghost_ok:
			Game.notify("%s start on a block, a wall or the ground" % ("Beams" if ghost_id == "beam" else "Rope bridges"))
			return
		line_active = true
		line_start = ghost_cell
		Game.notify("Now click the other end%s (right click: cancel)" % (" at the same height" if ghost_id == "beam" else ""))
		return
	var id := ghost_id
	var post: Dictionary = world.beam_post(line_start, beam_end, global_position) if id == "beam" else {}
	if not post.is_empty() and post.why != "":
		Game.notify(post.why)
		return
	var plan: Dictionary = world.beam_plan(line_start, beam_end, global_position, true) if not post.is_empty() else world.span_plan(id, line_start, beam_end, global_position)
	if plan.why != "":
		Game.notify(plan.why)
		return
	if post.is_empty() and world.load_at(id, plan.cell, plan.rot) > 1.0:
		Game.notify("The supports can't carry that")
		return
	var cost: Dictionary = world.span_cost(id, plan.n)
	if not post.is_empty():
		cost = cost.duplicate()
		var pcost: Dictionary = world.post_cost(post)
		for k in pcost:
			cost[k] = cost.get(k, 0) + pcost[k]
	if not Game.has_items(cost):
		Game.notify("Missing: " + Game.cost_text(cost))
		return
	if not post.is_empty():   # erst die Mauersäule (ggf. eine Stufe Gelände weg), dann liegt der Balken darauf
		if post.dig:
			var why: String = world.dig(beam_end.x, beam_end.z)
			if why != "":
				Game.notify(why)
				return
		for c in post.cells:
			world.place_structure(post.id, c, 0)
			_show_act("place", 0.4)
			_punch()
			world.build_fx(post.id, c)
		plan = world.beam_plan(line_start, beam_end, global_position)
		if plan.why != "":   # Mauer steht doch anders als gedacht: Mauer bleibt, Balken nicht
			Game.remove_items(world.post_cost(post))
			Game.notify(plan.why)
			_cancel_line()
			return
	var at: Vector3 = world.beam_info(plan.cell, plan.rot).pos if id == "beam" else world.high.rope_info(plan.cell, plan.rot).pos
	world.place_structure(id, plan.cell, plan.rot)
	world.upgrade_fx(at, 1.0, false)
	Game.add_stat("built")
	Game.add_xp("crafting", 1.5)
	Sfx.play("place", at, -4.0)
	_cancel_line()
	Game.remove_items(cost)   # zuletzt: der letzte Balken räumt die Vorschau weg


## Zelle, auf die der Blick zeigt (das Bauwerk oder der Boden selbst, nicht die Zelle davor).
func _beam_aim(reach: float) -> Dictionary:
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1 | 8 | world.BEAM_LAYER)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	var p: Vector3 = hit.position
	var n = world.deck_host(hit.collider)
	var c := Vector3i((p - hit.normal * 0.3).floor())
	if n.is_in_group("structures"):
		var bd := INF
		for sc: Vector3i in n.cells:
			var d := (Vector3(sc) + Vector3(0.5, 0.5, 0.5)).distance_to(p)
			if d < bd:
				bd = d
				c = sc
	elif hit.normal.y > 0.5:
		c = Vector3i(floori(p.x), world.h_at(floori(p.x), floori(p.z)) - 1, floori(p.z))
	if ghost_id == "rope_bridge":   # Hängebrücken liegen immer oben auf, auch wenn man auf die Mauerseite zielt
		c = world.high.tower_edge(c, p)[0]   # Rundturm: an der Kante, auf die man zeigt
		while world.structures.has(c) and world.structures.has(c + Vector3i.UP) and world.beam_anchor(c + Vector3i.UP):
			c.y += 1
	return {"cell": c, "dist": from.distance_to(p)}


func _update_beam() -> void:
	var rope := ghost_id == "rope_bridge"
	var aim := _beam_aim((ROPE_REACH if rope else BEAM_REACH) if line_active else BUILD_REACH)
	if not line_active:
		ghost.visible = not aim.is_empty()
		ghost_ok = false
		if aim.is_empty():
			return
		ghost_cell = aim.cell
		ghost.position = Vector3(ghost_cell) + Vector3(0.5, 1.0 + world.top_lift(ghost_cell), 0.5)
		ghost.rotation.y = build_rot * PI / 2
		var tw: Node = world._struct_at(ghost_cell) if rope else null
		if tw != null and tw.id == "round_tower":   # Pfosten auf den Rand, quer zur Brücke
			var out: Vector3 = Vector3(ghost_cell) + Vector3(0.5, 0, 0.5) - tw.position
			out.y = 0.0
			ghost.position += out.normalized() * 0.4
			ghost.rotation.y = atan2(-out.z, out.x)
		ghost_ok = world.beam_anchor(ghost_cell)
		world.tint_ghost(ghost, ghost_ok)
		return
	ghost.visible = false
	var end: Vector3i = aim.cell if not aim.is_empty() else line_start
	if aim.is_empty() or end.y != line_start.y and not rope:
		# am Ziel vorbei oder auf anderer Höhe: wo der Blick die Höhe des Anfangs schneidet
		var dir := -cam.global_basis.z
		var top: float = line_start.y + 1.0 + world.top_lift(line_start)
		var t := (top - cam.global_position.y) / dir.y if absf(dir.y) > 0.01 else -1.0
		if t > 0.0 and t < (ROPE_REACH if rope else BEAM_REACH) and (aim.is_empty() or t < aim.dist):
			var pp := cam.global_position + dir * t
			end = Vector3i(floori(pp.x), line_start.y, floori(pp.z))
		end.y = line_start.y
	if not world.beam_anchor(end):   # knapp daneben: am Nachbarfeld einrasten
		for d in world.PAL_DIRS + world.PAL_DIAG:
			if end + d != line_start and world.beam_anchor(end + d):
				end += d
				break
	beam_end = end
	var post: Dictionary = world.beam_post(line_start, end, global_position) if not rope else {}
	var plan: Dictionary = world.span_plan(ghost_id, line_start, end, global_position)
	if not post.is_empty():
		plan = world.beam_plan(line_start, end, global_position, true)
		if post.why != "":
			plan.why = post.why
	var cost: Dictionary = world.span_cost(ghost_id, plan.n)
	if not post.is_empty():
		cost = cost.duplicate()
		var pcost: Dictionary = world.post_cost(post)
		for k in pcost:
			cost[k] = cost.get(k, 0) + pcost[k]
	var key := [line_start, end, world.build_rev]
	if line_ghosts.is_empty() or key != beam_key:
		beam_key = key
		for g in line_ghosts:
			g.queue_free()
		line_ghosts.clear()
		var d := Vector3(end - line_start)
		var yaw := atan2(-d.z, d.x)
		var ri: Dictionary = world.high.rope_info(plan.cell, plan.rot) if rope and plan.why == "" else {}
		var g: Node3D = world.beam_visual(maxf(1.0, d.length()), yaw) if ri.is_empty() else world.high.visual("rope_bridge", ri, plan.rot)
		world.ghost_mats(g)
		world.add_child(g)
		g.position = (Vector3(line_start) + Vector3(end)) * 0.5 + Vector3(0.5, 1.0 + world.top_lift(line_start), 0.5)
		g.rotation.y = yaw
		if not ri.is_empty():
			g.position = ri.pos
		elif rope:   # passt (noch) nicht: gerade Linie zum anderen Ende
			g.rotation.z = atan2(d.y, Vector2(d.x, d.z).length())
		line_ghosts.append(g)
		var tag := Label3D.new()   # Länge und Kosten, bzw. warum es nicht geht
		tag.text = "%d m  ·  %s" % [plan.n, Game.cost_text(cost)] if plan.why == "" else plan.why
		if plan.why == "" and not post.is_empty():
			tag.text += "\n+ %s at the end" % Game.BLUEPRINTS[post.id].name
		for c in post.get("cells", []):   # Vorschau der Mauersäule am Ende
			var wg: Node3D = world.make_visual(post.id, true)
			world.ghost_mats(wg)
			world.add_child(wg)
			wg.position = Vector3(c) + Vector3(0.5, 0, 0.5)
			line_ghosts.append(wg)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.fixed_size = true
		tag.pixel_size = 0.0011
		tag.font_size = 30
		tag.outline_size = 10
		tag.modulate = Color(1, 0.95, 0.8) if plan.why == "" else Color(1, 0.6, 0.5)
		world.add_child(tag)
		tag.position = Vector3(end) + Vector3(0.5, 2.2, 0.5)
		line_ghosts.append(tag)
	var strain: float = _load_for(ghost_id, plan.cell, plan.rot) if plan.why == "" and post.is_empty() else 0.0
	for g in line_ghosts:
		if g is Node3D and not g is Label3D:
			world.tint_ghost(g, plan.why == "" and strain <= 1.0 and Game.has_items(cost), false, strain)


func _cancel_line() -> void:
	line_active = false
	for g in line_ghosts:
		if is_instance_valid(g):
			g.queue_free()
	line_ghosts.clear()


func _update_line_ghosts() -> void:
	var cells := _line_cells()
	while line_ghosts.size() < cells.size():
		var g: Node3D = world.make_visual(ghost_id, true)
		world.add_child(g)
		line_ghosts.append(g)
	var cost: Dictionary = Game.BLUEPRINTS[ghost_id].cost
	var left := {}
	for k in cost:
		left[k] = Game.count(k)
	for i in line_ghosts.size():
		var g: Node3D = line_ghosts[i]
		g.visible = i < cells.size()
		if not g.visible:
			continue
		var c: Vector3i = cells[i]
		g.position = Vector3(c) + Vector3(0.5, world.top_lift(c + Vector3i.DOWN), 0.5)
		if ghost_id in world.FOLLOW and c.y == world.h_at(c.x, c.z):
			g.position.y += world.wall_off(c)
		elif ghost_id == "path":
			g.position.y = world.ground_y(c.x + 0.5, c.z + 0.5)
		var r := _line_rot() if ghost_id != "path" else 0
		g.rotation.y = r * PI / 2 if r < 4 else (-PI / 4 if r % 2 == 0 else PI / 4)
		g.scale.x = 1.0 if r < 4 else 1.414
		var ok: bool = world.can_place(ghost_id, c, global_position)
		var strain: float = world.load_at(ghost_id, c) if ok and c.y > world.h_at(c.x, c.z) else 0.0
		ok = ok and strain <= 1.0
		var loose: bool = not ok and cells.size() == 1 and world.can_place(ghost_id, c, global_position, true)
		if ok:
			for k in cost:
				left[k] -= cost[k]
				ok = ok and left[k] >= 0
		world.tint_ghost(g, ok, loose, strain)
	ghost.visible = false


## Abreißen: X gedrückt halten, bis der Kreis um das Fadenkreuz voll ist.
const DEMOLISH_TIME := 1.2
var demolish_k := 0.0
var _demolish_target: Node = null


## E an etwas Beschädigtem gehalten: der Reihe nach alles Beschädigte ringsum reparieren, solange Material da ist.
const REPAIR_REACH := 9.0
## Streifenweg für einen Schützen vorlaufen: E beendet, Esc bricht ab.
var route_for: Node = null
var _route := PackedVector3Array()
var _route_len := 0.0
var _route_dots: Array = []


func start_route(wk: Node) -> void:
	route_for = wk
	_route = PackedVector3Array()
	_route_len = 0.0
	Game.notify("Walk the patrol route yourself, walls and stairs included")


func route_text() -> String:
	return "Patrol route for %s: %d m\n[E] done · [Esc] cancel" % [route_for.worker_name, roundi(_route_len)]


func _route_tick() -> void:
	if route_for == null:
		return
	if not is_instance_valid(route_for) or not route_for.is_alive() or downed > 0.0:
		_route_end(false)
		return
	if not is_on_floor() or _route_len > 400.0:
		return
	var p := global_position
	if not _route.is_empty():
		var d := _route[-1].distance_to(p)
		if d < 0.7:
			return
		_route_len += d
	_route.append(p)
	var dot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 8
	sm.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.8, 0.35)
	sm.material = m
	dot.mesh = sm
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(dot)
	dot.global_position = p + Vector3.UP * 0.12
	_route_dots.append(dot)


func _route_end(ok: bool) -> void:
	for d in _route_dots:
		if is_instance_valid(d):
			d.queue_free()
	_route_dots.clear()
	var wk := route_for
	route_for = null
	if not ok or not is_instance_valid(wk):
		Game.notify("Patrol route cancelled")
		return
	if _route_len < 5.0:
		Game.notify("Too short for a patrol (at least 5 m)")
		return
	wk.set_area({"patrol": thin_route(_route)})
	Game.notify("%s now patrols this route" % wk.worker_name)


## Überflüssige Punkte auf geraden Stücken weglassen (Douglas-Peucker, 20 cm).
static func thin_route(pts: PackedVector3Array) -> PackedVector3Array:
	if pts.size() < 3:
		return pts
	var far := 0.0
	var at := 0
	for i in range(1, pts.size() - 1):
		var d := Geometry3D.get_closest_point_to_segment(pts[i], pts[0], pts[-1]).distance_to(pts[i])
		if d > far:
			far = d
			at = i
	if far < 0.2 and pts[0].distance_to(pts[-1]) < 9.0:
		return PackedVector3Array([pts[0], pts[-1]])
	if far < 0.2:
		at = pts.size() / 2
	var a := thin_route(pts.slice(0, at + 1))
	a.append_array(thin_route(pts.slice(at)).slice(1))
	return a


const REPAIR_HOLD := 0.5    # so lange halten, bis es losgeht
const REPAIR_STEP := 0.14   # Pause je Bauwerk
var _rep_t := -1.0   # -1: aus
var _rep_n := 0


func start_repair_row() -> void:
	_rep_t = REPAIR_HOLD
	_rep_n = 0


func _repair_row(delta: float) -> void:
	if _rep_t < 0.0:
		return
	if not Input.is_action_pressed("interact") or Game.ui_open or manning:
		_repair_row_end("")
		return
	_rep_t -= delta
	if _rep_t > 0.0:
		return
	_rep_t = REPAIR_STEP
	var best: Node = null
	var best_d := REPAIR_REACH
	var wait := false
	for s in get_tree().get_nodes_in_group("structures"):
		if s.hp <= 0 or s.hp >= s.max_hp - 0.5:
			continue
		var d: float = s.global_position.distance_to(global_position)
		if d >= REPAIR_REACH:
			continue
		if s.repair_wait() > 0.0:
			wait = true
		elif d < best_d:
			best_d = d
			best = s
	if best == null:
		_repair_row_end("the rest was hit too recently" if wait else "everything nearby is whole again")
		return
	if not best.repair():
		_repair_row_end("missing: " + Game.cost_text(best.repair_cost()))
		return
	_rep_n += 1
	Sfx.play("hit_wood", best.global_position + Vector3.UP, -8.0, 0.1)
	preload("res://scripts/fx.gd").burst(world, best.global_position + Vector3.UP, Color(0.75, 0.68, 0.55), 8, 1.6, 0.05)


func _repair_row_end(why: String) -> void:
	_rep_t = -1.0
	if why != "" or _rep_n > 0:
		Game.notify("%d repaired%s" % [_rep_n, " – " + why if why != "" else ""])


func _demolish_hold(delta: float) -> void:
	var t: Node = null
	if Input.is_action_pressed("tear_down") and not Game.ui_open and ghost_id == "" and manning == null 			and ray.is_colliding() and _hit_distance() <= BUILD_REACH:
		var n = ray.get_collider()
		if n and n.is_in_group("structures"):
			t = n
		elif world.farmland.has(_field_cell()):   # Beet einebnen
			t = world.farmland[_field_cell()]
	if t == null or t != _demolish_target:
		demolish_k = 0.0
	_demolish_target = t
	if t:
		demolish_k += delta / DEMOLISH_TIME
		if demolish_k >= 1.0:
			demolish_k = 0.0
			_demolish_target = null
			_demolish()
	if hud:
		hud.set_demolish(demolish_k)


func _demolish() -> void:
	if _hit_distance() > BUILD_REACH:
		return
	var n: Node = ray.get_collider()
	if n and n.is_in_group("structures"):
		var refund: Dictionary = n.get_demolish_refund()
		world.drop_items(n.global_position + Vector3.UP * 0.6, refund)
		n.spill()
		Sfx.play("demolish", n.global_position, -4.0)
		world.remove_structure(n)
	elif world.farmland.has(_field_cell()):
		Sfx.play("dig", ray.get_collision_point(), -4.0)
		world.net_send("untill", [_field_cell()])
		world.untill(_field_cell())


## Feld unter dem Fadenkreuz (für Beete, samt dem, was darauf wächst).
func _field_cell() -> Vector2i:
	var n: Node3D = ray.get_collider()
	var p: Vector3 = n.global_position if n and n.is_in_group("crops") else ray.get_collision_point() - ray.get_collision_normal() * 0.05
	return Vector2i(floori(p.x), floori(p.z))


## Dreieckträger hängt sich an die Mauer, Mauerstufe legt sich auf die Krone und steigt zur höheren Mauer an.
## Gibt es mehrere Richtungen, zählt die Blickrichtung.
func _snap_ghost() -> void:
	var look := -cam.global_basis.z
	var all: Array = world.PAL_DIRS + world.PAL_DIAG
	ghost.scale = Vector3.ONE
	if ghost_id == "wall_step":
		ghost_cell = world.snap_step(ghost_cell)
		var best := -9.0
		for e in world.step_dirs(ghost_cell):
			var k := Vector3(all[e[0]]).normalized().dot(look)
			if k > best:
				best = k
				snap_rot = world.step_rot(e)
		if best < -8.0:
			return
		var si: Dictionary = world.step_info(ghost_cell, snap_rot)
		ghost.position = Vector3(ghost_cell) + Vector3(0.5, world.top_lift(ghost_cell + Vector3i.DOWN), 0.5)
		ghost.rotation.y = si.yaw
		ghost.scale = Vector3(si.len, si.h / 0.5, 1.0)
		return
	var most := -9.0
	for i in world.bracket_dirs(ghost_cell):
		var k := Vector3(all[i]).dot(look)
		if k > most:
			most = k
			snap_rot = i
	ghost.position = Vector3(ghost_cell) + Vector3(0.5, 1.0, 0.5)
	if most > -8.0:
		ghost.position.y += world.bracket_lift(ghost_cell, snap_rot)
		ghost.rotation.y = world._dir_yaw(all[snap_rot])


## Bauten für oben: rasten am Rand, an der Wand oder an der Kante ein, die Vorschau wird passend gebaut.
var ghost_hb := {}     # eingerastete Lage {"cell", "rot"}
var _hb_key := []


func _update_high(hit: Node) -> bool:
	ghost_hb = {}
	var high = world.high
	if not (ghost_id in ["platform", "railing", "hoarding", "stairs", "torch"]):
		return false
	hit = world.deck_host(hit)
	var n: Vector3 = ray.get_collision_normal()
	var q: Vector3 = ray.get_collision_point()
	var p := q + n * 0.5
	var c := Vector3i(p.floor())
	var edge: bool = ghost_id in ["railing", "hoarding"] and hit.is_in_group("structures") and hit.id in ["beam", "bracket"]   # auch von der Seite oder von unten
	if hit.is_in_group("structures") and (n.y > 0.5 or edge) and hit.id in world.CARRY:
		var best := INF
		for sc: Vector3i in hit.cells:
			var d := Vector2(sc.x + 0.5 - q.x, sc.z + 0.5 - q.z).length() - sc.y * 0.001
			if d < best:
				best = d
				c = sc + Vector3i.UP
	elif not hit.is_in_group("structures") and n.y > 0.5:
		c.y = maxi(c.y - 1, world.h_at(c.x, c.z))
	var e: Dictionary = high.snap(ghost_id, c, {"point": q, "normal": n, "node": hit}, -cam.global_basis.z)
	if ghost_id == "hoarding" and build_diag and not e.is_empty():   # Rechtsklick: um 45° gedreht
		e.rot |= 8
	if e.is_empty():
		if ghost_id == "torch":
			if _hb_key != []:   # wieder die normale Standfackel zeigen
				_swap_ghost(world.make_visual("torch", true))
				_hb_key = []
			return false
		_show_sample(c)
		return true
	ghost_cell = e.cell - high.DECK if ghost_id == "platform" else e.cell
	var key := [ghost_id, e.cell, e.rot]
	if key != _hb_key or ghost == null:
		var info: Dictionary = high.info(ghost_id, e.cell, e.rot)
		var v: Node3D = high.visual(ghost_id, info, e.rot)
		world.ghost_mats(v)
		_swap_ghost(v)
		ghost.position = info.pos
		ghost.rotation.y = info.yaw
		_hb_key = key
	ghost_hb = e
	ghost.visible = true
	ghost_loose = false
	var strain: float = _load_for(ghost_id, e.cell, e.rot) if ghost_id in ["railing", "hoarding"] else 0.0
	var free: bool = high.block(ghost_id, e.cell, e.rot, global_position) == ""
	ghost_ok = free and strain <= 1.0
	ghost_loose = free and not ghost_ok   # zu schwer: bricht gleich ein
	var pay := Game.has_items(Game.BLUEPRINTS[ghost_id].cost)
	world.tint_ghost(ghost, ghost_ok and pay, ghost_loose and pay, strain)
	world.set_build_grid(ghost_id, ghost_cell, ghost_ok)
	return true


func _swap_ghost(v: Node3D) -> void:
	if ghost:
		ghost.queue_free()
	ghost = v
	world.add_child(ghost)


func _show_sample(c: Vector3i) -> void:
	if _hb_key != [ghost_id]:
		_swap_ghost(world.make_visual(ghost_id, true))
		_hb_key = [ghost_id]
	ghost_cell = c
	ghost.position = Vector3(c) + Vector3(0.5, 0, 0.5)
	ghost.visible = true
	ghost_ok = false
	ghost_loose = false
	world.tint_ghost(ghost, false)


func _update_ghost() -> void:
	if ghost == null:
		return
	if ghost_id in world.SPANNERS:
		_update_beam()
		return
	var hit = world.deck_host(ray.get_collider()) if ray.is_colliding() else null
	if hit == null or hit.is_in_group("enemies") or hit.is_in_group("inhabitants"):
		ghost.visible = false
		ghost_ok = false
		ghost_loose = false
		return
	if _update_high(hit):
		return
	var p := ray.get_collision_point() + ray.get_collision_normal() * 0.5
	ghost_cell = Vector3i(floori(p.x), floori(p.y), floori(p.z))
	if hit.is_in_group("structures") and (hit.id in world.FOLLOW and ghost_id == "wall_step" or hit.id in world.CARRY and ray.get_collision_normal().y > 0.5):
		# oben drauf: die Zelle über dem Bauwerk, auch wenn es am Hang nicht genau im Raster steht
		# (Mauerstufe: auch beim Zielen auf die Seite der Mauer)
		var q := ray.get_collision_point() - ray.get_collision_normal() * 0.1
		var best := INF
		for c: Vector3i in hit.cells:
			var d := Vector2(c.x + 0.5 - q.x, c.z + 0.5 - q.z).length() - c.y * 0.001
			if d < best:
				best = d
				ghost_cell = c + Vector3i.UP
	if hit is StaticBody3D and hit.get_parent() is MeshInstance3D and hit.get_parent().get_parent() and hit.get_parent().get_parent().name == "Terrain" 			and ray.get_collision_normal().y > 0.5:
		# glattes Gelände: die Zelle unter dem Trefferpunkt, auf ihrer Rasterhöhe
		var hp: Vector3 = ray.get_collision_point()
		ghost_cell = Vector3i(floori(hp.x), world.h_at(floori(hp.x), floori(hp.z)), floori(hp.z))
	ghost.position = world.structure_center(ghost_id, ghost_cell) + Vector3.UP * world.top_lift(ghost_cell + Vector3i.DOWN)
	ghost.basis = Basis()   # Hangscherung vom letzten Bild entfernen
	ghost.rotation.y = (build_rot % 2) * PI if ghost_id in world.RECT else build_rot * PI / 2
	if ghost_id == "round_tower" and build_diag:
		ghost.rotation.y += PI / 4
	if ghost_id == "ammo_box" or ghost_id == "pitch_bucket":
		ghost_cell = world.snap_down(ghost_cell)
		ghost.position = Vector3(ghost_cell) + Vector3(0.5, 0, 0.5)
		var t = world.turret_next_to(ghost_cell) if ghost_id == "ammo_box" else world.nose_next_to(ghost_cell)
		if t:
			var d: Vector3 = t.global_position - ghost.position
			ghost.rotation.y = atan2(d.x, d.z)
	if ghost_id == "ladder":
		# Leiter schnappt an die Mauer: runter bis zum Boden, Rücken zur Mauer
		ghost_cell = world.snap_ladder(ghost_cell)
		ghost.position = Vector3(ghost_cell) + Vector3(0.5, 0, 0.5)
		var li: Dictionary = world.ladder_info(ghost_cell)
		if li.dir != Vector3i.ZERO:
			var ln: Array = world.lean_at(li.wall, li.dir)
			ghost.rotation.y = atan2(-ln[0].x, -ln[0].z)
			ghost.position -= ln[0] * ln[1]
			var wn = world._wall_near(ghost_cell + li.dir)   # Vorschau so lang wie die Mauer hoch
			world.fit_ladder(ghost, world.stack_top(wn).position.y + world.WALL_TOP - ghost.position.y if wn != null else li.h + 0.3)
	if ghost_id in world.FOLLOW and ghost_cell.y == world.h_at(ghost_cell.x, ghost_cell.z):
		ghost.position.y += world.wall_off(ghost_cell)
	if ghost_id in ["bracket", "wall_step"]:
		_snap_ghost()
	if world.flattens(ghost_id):
		# große Gebäude: mittig unter dem Fadenkreuz, auf die mittlere Höhe des Fußabdrucks (darunter planiert)
		var fs: Vector2i = world.RECT[ghost_id] if ghost_id in world.RECT else Vector2i(world.BIG.get(ghost_id, 1), world.BIG.get(ghost_id, 1))
		ghost_cell -= Vector3i(fs.x / 2, 0, fs.y / 2)
		ghost_cell.y = world.anchor_height(ghost_id, ghost_cell)
		ghost.position = world.structure_center(ghost_id, ghost_cell)
		for c in world.footprint(ghost_id, ghost_cell):   # am Hang auf den höchsten Punkt: planiert wird erst beim Bauen, sonst steckt die Vorschau im Boden
			for o in [Vector2.ZERO, Vector2.ONE]:
				ghost.position.y = maxf(ghost.position.y, world.ground_y(c.x + o.x, c.y + o.y))
	elif ghost_id in world.THIN and ghost_cell.y == world.h_at(ghost_cell.x, ghost_cell.z):
		if ghost_id == "palisade":   # am Hang geschert wie die gebaute Palisade
			var sl: Array = world.pal_slope(ghost_cell, 1 if is_equal_approx(absf(sin(ghost.rotation.y)), 1.0) else 0)
			ghost.position.y = sl[0] - 0.08
			ghost.basis = sl[1] * Basis(Vector3.UP, ghost.rotation.y)
		else:
			ghost.position.y = world.ground_y(ghost_cell.x + 0.5, ghost_cell.z + 0.5) - 0.05
	if ghost_id == "pit_trap":
		ghost_cell = world.pit_spot(ray.get_collision_point())
		ghost.position = world.structure_center(ghost_id, ghost_cell)
	if ghost_id == "bridge":   # schnappt quer über den Bach, Länge passt sich an
		var span: Dictionary = world.bridge_span(ghost_cell)
		if not span.is_empty():
			ghost.position = span.pos
			ghost.rotation = Vector3(0, span.rot, span.tilt)
			ghost.scale = Vector3(span.len / 5.0, span.len / 5.0, span.len / 5.0)
		else:
			ghost.scale = Vector3.ONE
	ghost.visible = true
	ghost_ok = world.can_place(ghost_id, ghost_cell, global_position, false, build_rot)
	ghost_loose = not ghost_ok and world.can_place(ghost_id, ghost_cell, global_position, true, build_rot)
	var strain := 0.0
	if ghost_ok:
		strain = _load_for(ghost_id, ghost_cell, snap_rot if ghost_id == "bracket" else (build_rot if ghost_id == "stone_gate" else 0))
		if strain > 1.0:   # zu schwer für das, was darunter ist
			ghost_ok = false
			ghost_loose = true
	world.set_build_grid(ghost_id, ghost_cell, ghost_ok, build_rot)
	var affordable := Game.has_items(Game.BLUEPRINTS[ghost_id].cost)
	world.tint_ghost(ghost, ghost_ok and affordable, ghost_loose and affordable, strain)
	if line_active:
		_update_line_ghosts()


## from: Position des Angreifers (für den Rückstoß), INF = keiner.
## Essen aus der Hand: Sättigung und Heilung steigen nach und nach (_food_tick).
func _eat(item: String) -> void:
	if attack_cd > 0:
		return
	if hp + food_heal >= Game.hp_max() and Game.hunger >= 98.0:
		attack_cd = 0.4
		Game.notify("You are full")
		return
	_consume(item, _eaten.bind(item))


const EAT_TIME := 1.3


## In der Hand zum Mund führen; erst am Ende ist es weg und wirkt. Wer vorher etwas anderes in die Hand nimmt, bricht ab.
func _consume(item: String, done: Callable) -> void:
	var sip: bool = item in FoodLook.DRINKS or item == "water_bucket"
	attack_cd = EAT_TIME
	_show_act("sip" if sip else "eat", EAT_TIME)
	_swing_view(tools[item], func():
		Sfx.play("drink" if sip else "eat", global_position, -4.0)
		if not sip:
			Fx.burst(world, cam.global_position - cam.global_transform.basis.z * 0.35 - cam.global_transform.basis.y * 0.12, Color(0.75, 0.55, 0.32), 6, 0.5, 0.012)
	, "sip" if sip else "eat", EAT_TIME)
	_view_tw.tween_callback(func():
		if Game.selected_item() == item and Game.count(item) > 0 and hp > 0.0 and downed <= 0.0:
			done.call())


## Heiltrank: sofort Leben. Manatrank: füllt alle Stäbe, die man dabeihat, ein Stück auf.
func _quaff(item: String) -> void:
	if attack_cd > 0:
		return
	var staffs: Array = Game.WANDS.filter(func(w): return Game.count(w) > 0 and Game.wand_mana(w) < 0.99)
	if item == "heal_potion" and hp >= Game.hp_max() or item == "mana_potion" and staffs.is_empty():
		attack_cd = 0.4
		Game.notify("You are at full health" if item == "heal_potion" else "No staff with you needs mana")
		return
	_consume(item, func():
		Game.remove_items({item: 1})
		var col := Color(1.0, 0.35, 0.35)
		if item == "heal_potion":
			hp = minf(Game.hp_max(), hp + Game.POTIONS[item])
			Game.set_player_hp(hp)
		else:
			col = Color(0.4, 0.6, 1.0)
			for w in staffs:
				Game.wear[w] = maxf(0.0, float(Game.wear.get(w, 0)) - Game.max_wear(w) * Game.POTIONS[item])
			Game.hotbar_changed.emit()
		Fx.burst(world, global_position + Vector3.UP * 1.1 - global_transform.basis.z * 0.6, col, 14, 1.0, 0.03))


func _eaten(item: String) -> void:
	var heal: float = Game.EDIBLE[item] * (1.0 + Game.ts("food_hp"))
	var food: float = Game.NUTRITION.get(item, 5.0) * (1.0 + Game.ts("food_eff"))
	food_heal = minf(Game.hp_max(), food_heal + heal)
	Game.hunger = minf(100.0, Game.hunger + food)   # fertig gekaut: gleich satt
	Game.remove_items({item: 1})
	if item == "mushroom":   # rohe Pilze sind giftig: erst mit Wasser zur Suppe kochen
		_mushroom_poison()


const FOOD_HEAL_RATE := 2.5   # Leben je Sekunde aus dem Essen
var food_heal := 0.0          # Heilung, die noch aussteht


func _food_tick(delta: float) -> void:
	if food_heal <= 0.0:
		return
	if hp <= 0.0 or downed > 0.0 or hp >= Game.hp_max():
		food_heal = 0.0
		return
	var h := minf(food_heal, FOOD_HEAL_RATE * delta)
	food_heal -= h
	hp = minf(Game.hp_max(), hp + h)
	Game.set_player_hp(hp)


## Spinnengift: 4 Sekunden lang 2 Schaden pro Sekunde (ohne Rückstoß).
func poison() -> void:
	set_meta("poison_until", Time.get_ticks_msec() / 1000.0 + 4.0)   # Effektanzeige
	for i in 4:
		await get_tree().create_timer(1.0, false).timeout
		if not is_instance_valid(self) or hp <= 0.0 or downed > 0.0:
			return
		take_damage(2.0 * maxf(0.1, 1.0 - Game.ts("elem_prot")))
		preload("res://scripts/fx.gd").burst(self, global_position + Vector3.UP * 1.2, Color(0.4, 0.8, 0.1), 6, 1.5, 0.05)


## Rohe Pilze: 6 Sekunden lang 2 Schaden pro Sekunde.
func _mushroom_poison() -> void:
	set_meta("poison_until", Time.get_ticks_msec() / 1000.0 + 6.0)
	for i in 6:
		await get_tree().create_timer(1.0, false).timeout
		if not is_instance_valid(self) or hp <= 0.0:
			return
		take_damage(2.0)


var downed := 0.0   # Mehrspieler: > 0 = liegt niedergeschlagen am Boden (Sekunden bis zum Lager)
const DOWNED_TIME := 8.0
const WAKE_TIME := 3.0   # allein: so lange liegt man, bevor man im Lager aufwacht
var spectator: Camera3D = null   # Zuschauen (nach dem Tod im Mehrspieler oder nach dem Spielende)
var game_ended := false


## Zuschauen beginnen: secs < 0 = ohne Ende (Spielende), others_only = nur Mitspieler anschauen.
func start_spectating(secs: float, others_only := true) -> void:
	stop_spectating()
	if manning:
		unman()
	spectator = Camera3D.new()
	spectator.set_script(preload("res://scripts/spectator.gd"))
	spectator.time_left = secs
	spectator.others_only = others_only
	spectator.fov = cam.fov
	spectator.global_transform = cam.global_transform
	get_parent().add_child(spectator)
	spectator.global_transform = cam.global_transform


func stop_spectating() -> void:
	if spectator and is_instance_valid(spectator):
		spectator.queue_free()
	spectator = null
	cam.current = true
	if hud:
		hud.set_spectate("")


func _spectate_tick() -> void:
	if spectator == null or not is_instance_valid(spectator) or hud == null:
		return
	var who: String = spectator.target_name()
	if game_ended:
		hud.set_spectate("The camp is lost · You are watching %s\nSpace: next view · Enter: overview · Esc: leave" % who)
	else:
		hud.set_spectate("You are watching %s · %d s left\nSpace: next view" % [who, ceili(downed)], downed / DOWNED_TIME)


## Kakteen stechen: wer hineinläuft, verliert etwas Leben und wird zurückgestoßen.
const CACTUS_DMG := 4.0
const PALISADE_DMG := 4.0   # je ~1 s, solange man oben auf Palisadenspitzen steht
var _cactus_t := 0.0


func _cactus_check(delta: float) -> void:
	_cactus_t -= delta
	if _cactus_t > 0.0:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i).get_collider()
		if c and c is Node and c.is_in_group("cacti"):
			_cactus_t = 0.9
			take_damage(CACTUS_DMG, c.global_position)
			return
		# oben auf einer Palisade (spitze Pfähle): steht man darauf, tut es weh
		if c and c is Node and get_slide_collision(i).get_normal().y > 0.6:
			var st: Node = c
			while st and not ("id" in st and str(st.get("id")).begins_with("palisade")):
				st = st.get_parent() if st.get_parent() is Node3D else null
			if st and st.is_in_group("structures"):
				_cactus_t = 0.9
				take_damage(PALISADE_DMG, st.global_position)   # schubst einen herunter
				return


func take_damage(amount: float, from := Vector3.INF) -> void:
	if downed > 0.0:
		return
	var covered := _shielded(from)
	if covered and from != Vector3.INF and Time.get_ticks_msec() / 1000.0 - _block_at < PARRY:
		_parry(from)
		return
	amount *= 1.0 - minf(0.85, Game.player_armor() * Game.cls("armor"))   # angelegte Rüstung schützt (Krieger mehr)
	if Game.player_class == "krieger":
		amount *= 0.85
	if covered:
		amount *= SHIELD_TAKE
		Sfx.play("hit_wood", global_position + Vector3.UP, -2.0, 0.1, 0.0)
	elif blocking and not shield_view.visible:
		amount *= BLOCK_TAKE
		Sfx.play("hit", global_position + Vector3.UP, -4.0, 0.1, 0.0)   # Klirren am Schwert
	hp -= amount
	if from != Vector3.INF:
		var push := global_position - from
		push.y = 0
		knock = push.normalized() * (4.0 + amount * 0.25)
		if is_on_floor():
			velocity.y = 3.5
	shake = maxf(shake, 0.25)
	Sfx.play("hurt", global_position, -3.0, 0.08, 0.25)
	Game.player_hit.emit(amount)
	if hp <= 0:
		set_down_animal(true)
		Game.add_stat("downed")
		if Net.active and not Net.remotes.is_empty():   # Mitspieler können aufhelfen
			hp = 0.0
			downed = DOWNED_TIME
			velocity = Vector3.ZERO
			if manning:
				unman()
			cam.rotation.z = 0.5
			start_spectating(DOWNED_TIME, true)
			Game.announce("You have fallen!\nA teammate can help you up (E), otherwise you wake up at the camp in %d s." % int(DOWNED_TIME))
		else:
			hp = 0.0
			downed = WAKE_TIME
			velocity = Vector3.ZERO
			if manning:
				unman()
			cam.rotation.z = 0.5
	Game.set_player_hp(hp)


func _respawn() -> void:
	var worn := {}   # Werkzeug und Stäbe behalten ihre Abnutzung
	for id in Game.inventory:
		worn[id] = Game.pack_wear(id)
	var lost := Game.lose_inventory()   # Spielregel "Beim Tod"
	if not lost.is_empty():
		if Game.rule("death") < 1.5:
			var at: Vector3 = world.room.save_pos(global_position)   # im Haus gestorben: vor die Tür, die Stube wird gleich abgebaut
			for id in lost:
				world.drop_items(at + Vector3.UP * 0.8, {id: lost[id]}, false, worn[id])
			Sfx.play("drop_bag", global_position, 0.0, 0.05, 0.0)
			Game.notify("Inventory lies where you died (5 min.)")
		else:
			Game.notify("Your inventory is lost.")
	downed = 0.0
	if not game_ended:
		stop_spectating()
	cam.rotation.z = 0.0
	hp = Game.hp_max()
	Game.body_temp = 37.0
	Game.hunger = 100.0   # nach dem Tod satt und ohne Durst neu anfangen
	Game.thirst = 100.0
	Game.player_stamina = Game.STAMINA_MAX
	global_position = SPAWN
	velocity = Vector3.ZERO
	Game.set_player_hp(hp)


## Mehrspieler: ein Mitspieler hilft uns auf.
func revive(by: String) -> void:
	if downed <= 0.0:
		return
	downed = 0.0
	cam.rotation.z = 0.0
	if not game_ended:
		stop_spectating()
	hp = 40.0
	Game.set_player_hp(hp)
	Game.announce("%s helped you up!" % by)


## Geschütz bemannen: Spieler steht fest dahinter und zielt mit der Maus.
func man(b: Node) -> void:
	if b.id == "archer_tower":   # Bogenturm: oben stehen und mit dem eigenen Bogen schießen
		if Game.count("bow") <= 0:
			Game.notify("No bow")
			return
		manning = b
		b.operator = self
		var i := Game.hotbar.find("bow")
		if i != -1:
			Game.select_slot(i)
		else:
			Game.put_in_hotbar("bow")
		_on_hotbar_changed()
		return
	manning = b
	b.operator = self
	for t in tools.values():
		t.visible = false
	bow.visible = false
	hand.visible = false


## Steht auf einem Bogenturm (schießt mit dem eigenen Bogen statt mit dem Turm).
func on_bow_tower() -> bool:
	return manning != null and is_instance_valid(manning) and manning.id == "archer_tower"


func unman() -> void:
	if manning and is_instance_valid(manning):
		manning.operator = null
		global_position = manning.exit_pos()
	manning = null
	_on_hotbar_changed()


var step_t := 0.0
var tar_slow := 0.0   # > 0: steckt im Pech
var fall_v := 0.0
const FALL_SAFE_V := 17.4   # Aufprall-Tempo ohne Schaden (~6 Blöcke tief bei Schwerkraft 25)


## Schritte und Landen hörbar machen.
func _step_sounds(delta: float, sprinting: bool) -> void:
	if not is_on_floor():
		fall_v = minf(fall_v, velocity.y)
		return
	if fall_v < -7.0:
		Sfx.play("land", global_position, -6.0)
		step_t = 0.0
		Fx.puff(self, global_position + Vector3.UP * 0.05, _dust_color(_ground_kind()), 14, 2.2, 0.12)   # Landewolke
	# Fallschaden: erst ab etwa 6 Blöcken Fallhöhe, danach langsam mehr (Wasser fängt auf, Leitern auch)
	if fall_v < -FALL_SAFE_V and not (world and global_position.y < world.water_level(global_position.x, global_position.z) + 0.2):
		var dmg := (-fall_v - FALL_SAFE_V) * 2.5
		take_damage(dmg)
	fall_v = 0.0
	var hv := Vector2(velocity.x, velocity.z).length()
	if hv < 1.0 or horse:   # die Hufe klingen selbst (horse.gd)
		step_t = 0.0
		return
	step_t -= delta
	if step_t <= 0.0:
		step_t = 0.3 if sprinting else 0.45
		var gk := _ground_kind()
		Sfx.play("step_" + gk, global_position, -20.0 if not sprinting else -17.0, 0.06, 0.0)
		# Staub bzw. Spritzer bei jedem Schritt (beim Rennen mehr)
		Fx.puff(self, global_position + Vector3.UP * 0.04 - global_transform.basis.z * 0.2, _dust_color(gk), 9 if sprinting else 6, 1.3 if sprinting else 0.8, 0.13)


## Farbe der Bodenpartikel je Untergrund.
func _dust_color(kind: String) -> Color:
	return {"grass": Color(0.55, 0.52, 0.34), "dirt": Color(0.5, 0.38, 0.25), "stone": Color(0.55, 0.55, 0.56),
		"wood": Color(0.6, 0.47, 0.3), "water": Color(0.75, 0.88, 1.0), "snow": Color(0.92, 0.95, 1.0), "sand": Color(0.83, 0.69, 0.45)}.get(kind, Color(0.5, 0.42, 0.3))


## Worauf der Spieler gerade steht: grass, dirt, stone, wood oder water.
func _ground_kind() -> String:
	var p := global_position
	if world and p.y < world.water_level(p.x, p.z) + 0.3:
		return "water"
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.2, p + Vector3.DOWN * 0.7)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var c: Node = hit.get("collider")
	if world and world.room.inside:
		return "wood"
	while c != null and not c.is_in_group("structures") and c != world:
		c = c.get_parent()
	if c != null and c.is_in_group("structures"):   # Gebautes: Holz oder Stein je nach Baustoff
		var cost: Dictionary = Game.BLUEPRINTS.get(c.id, {}).get("cost", {})
		if cost.has("dirt"):
			return "dirt"
		return "stone" if cost.get("stone", 0) + cost.get("iron", 0) > cost.get("wood", 0) else "wood"
	if world == null:
		return "grass"
	var x := floori(p.x)
	var z := floori(p.z)
	if not world.in_mine(p).is_empty() or p.y < world.h_at(x, z) - 3.5:
		return "stone"   # Höhle/Steinschicht
	if world.dug.has(Vector2i(x, z)) or world.pitch_soil(x, z) >= 2:
		return "dirt"
	if world.biome_amount(p.x, p.z, world.BIOME_SNOW) > 0.5:
		return "snow"
	if world.biome_amount(p.x, p.z, world.BIOME_DESERT) > 0.5:
		return "sand"
	return "grass"


var cooldown_max := 0.0   # für den Abklingkreis ums Fadenkreuz


## Abklingzeit 0..1 (1 = gerade erst geschossen), für den Kreis ums Fadenkreuz.
func cooldown_frac() -> float:
	if manning and is_instance_valid(manning) and manning.has_method("reload_frac") and not on_bow_tower():
		return manning.reload_frac()
	if Game.selected_item() == "crossbow" and xbow.visible:
		return 0.0 if xbow_loaded else 1.0 - clampf(xbow_load / XBOW_LOAD, 0.0, 1.0)
	if not (Game.selected_item() == "bow" or Game.SPELLS.has(Game.selected_item())) or cooldown_max <= 0.0 or attack_cd <= 0.0:
		return 0.0
	return clampf(attack_cd / cooldown_max, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	_spectate_tick()
	if game_ended:   # Spiel vorbei: man schaut nur noch zu
		velocity = Vector3.ZERO
		return
	# im Höhlengang steilere Rampen ohne Springen (draußen bleibt es bei 56°)
	floor_max_angle = deg_to_rad(66.0 if world and not world.mine_at(floori(global_position.x), floori(global_position.z)).is_empty() else 56.0)
	if downed > 0.0:   # liegt am Boden: nur fallen, warten (und einem Mitspieler zuschauen)
		downed -= delta
		if downed <= 0.0:
			_respawn()
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return
	_ride_tick(delta)
	_squad_tick(delta)
	attack_cd -= delta
	# kein Spieler-Mana mehr: Stäbe laden sich im Opferaltar auf
	_update_bow(delta)
	_update_ak(delta)
	_update_xbow(delta)
	_hold_mine()
	_demolish_hold(delta)
	_repair_row(delta)
	_route_tick()
	if manning:
		if not is_instance_valid(manning):
			unman()
		else:
			velocity = Vector3.ZERO
			global_position = manning.seat()
			_regen_stamina(delta)
			return
	var ladder: Node = world.ladder_at(global_position) if world else null
	swimming = not (ladder and not Game.ui_open) and _swim_tick(delta)
	if ladder and not Game.ui_open:
		# Klettern: vorwärts/Springen = hoch, rückwärts = runter, sonst festhalten
		var up := Input.is_action_pressed("move_forward") or Input.is_action_pressed("jump")
		var down := Input.is_action_pressed("move_back")
		velocity.y = 3.2 if up else (-3.2 if down else 0.0)
		tired_jump = false
	elif swimming:
		pass
	elif not is_on_floor():
		# erschöpfter Sprung: träge und langsam, reicht aber noch für einen Block
		velocity.y -= gravity * (0.55 if tired_jump else 1.0) * delta
	elif Input.is_action_pressed("jump") and not Game.ui_open:
		tired_jump = exhausted or stamina < JUMP_COST
		if tired_jump:
			velocity.y = 5.6
		else:
			velocity.y = JUMP
			_use_stamina(JUMP_COST)
	else:
		tired_jump = false
	var dir := Vector2.ZERO if Game.ui_open else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_block_tick(delta)
	var sprinting := Input.is_action_pressed("sprint") and dir != Vector2.ZERO and not exhausted and not blocking
	running = sprinting and horse == null
	if running:
		_use_stamina(SPRINT_COST * delta * maxf(0.2, 1.0 - Game.ts("sprint_cost")) * Game.cls("sprint"))
		if stamina <= 0:
			exhausted = true
	_regen_stamina(delta)
	_dash_tick(dir, delta)
	var speed: float = ((SPRINT if sprinting else SPEED) if horse == null else (RIDE_RUN if sprinting else RIDE_WALK)) * (1.0 + Game.ring_bonus("speed") + Game.ts("move_speed")) * Game.cls("speed") * (0.55 if blocking else 1.0) * (0.25 if busy != "" else 1.0) * (float(carry_view.SLOW[carried]) if carry_view else 1.0)
	var wm := Game.weight_mult()
	speed *= wm   # zu schwer beladen: langsamer
	if (wm < 1.0) != _overloaded:
		_overloaded = wm < 1.0
		if _overloaded:
			Game.notify("Too heavy – you move slower")
	if world and world.on_path(global_position):
		speed *= PATH_SPEED   # Pflasterweg
	if world and global_position.y + 0.3 < world.water_level(global_position.x, global_position.z):
		speed *= 0.55   # im Wasser waten
	if tar_slow > 0.0:
		tar_slow -= delta
		speed *= 0.4    # zähes Pech
	var v := (transform.basis * Vector3(dir.x, 0, dir.y)) * speed
	if horse:
		v = _ride_drive(dir, speed, delta)
	elif swimming:   # Züge schieben an, dazwischen gleitet man aus
		_glide = _glide.move_toward(v, 5.5 * delta)
		v = _glide
	else:
		v = _ice_slide(v, sprinting, delta)
		_glide = v
	if world and horse == null:
		v += world.water_fx.drag(global_position)   # der Bach nimmt mit
	velocity.x = v.x + knock.x
	velocity.z = v.z + knock.z
	knock = knock.move_toward(Vector3.ZERO, 16.0 * delta)
	move_and_slide()
	if horse and is_on_wall():   # vor einem Hindernis bleibt es stehen
		horse.v = clampf(get_real_velocity().dot(horse.global_transform.basis.z), minf(horse.v, 0.0), maxf(horse.v, 0.0))
	_cactus_check(delta)
	if world and is_on_floor():
		world.track(self, 1.0, 0.7)   # Fußspuren im Schnee
	_step_sounds(delta, sprinting)
	if global_position.y < -70:   # durch die Welt gefallen (Höhlen reichen bis etwa -35)
		fall_v = 0.0
		global_position = SPAWN
		velocity = Vector3.ZERO
	_hunger_thirst(delta, sprinting)
	_food_tick(delta)
	if hp < Game.hp_max() and Game.hunger > 30.0 and Game.thirst > 30.0:
		# von selbst heilt nichts: am Lagerfeuer 5 Leben pro Minute, sonst nur, was Ring und Talente geben
		hp = minf(Game.hp_max(), hp + delta / 60.0 * heal_per_min())
		Game.set_player_hp(hp)
	_update_fishing(delta)
	_update_ghost()
	_mark_soil()
	if hud:
		var t = _target()
		var pr: String = t.get_prompt() if t else ""
		if carried != "":
			pr = "[E] Set the sheep down" if carried == "sheep" else "[E] Set the chicken down"
		if pr == "" and _cold_pitch() != Vector3.INF:
			pr = "[E] Set the pitch on fire"
		if pr == "" and fishing.is_empty() and Game.thirst < 99.0 and _can_drink():
			pr = "[E] Drink water"
		if pr == "" and fishing.is_empty() and Game.selected_item() in ["fishing_rod", "fine_rod"] and _water_point(14.0) != Vector3.INF:
			pr = "Hold the left mouse button: cast the line"
		if _buck > 0.0:
			pr = "Hold on! Steer against the tilt"
		if place_hint != "" and ghost_id != "":
			pr = place_hint
		hud.set_prompt(pr if route_for == null else route_text())


## Eissee: kaum Halt. Man beschleunigt und bremst träge, gleitet weiter; wer auf dem Eis sprintet oder
## schnell die Richtung wechselt, rutscht aus (kurz keine Kontrolle, etwas Schaden).
func _ice_slide(v: Vector3, sprinting: bool, delta: float) -> Vector3:
	if slip_t > 0.0:
		slip_t -= delta
		v.x = 0.0
		v.z = 0.0
	var icy: bool = world != null and is_on_floor() and world.on_ice(global_position)
	if not icy and slip_t <= 0.0:
		ice_v = Vector2(v.x, v.z)
		ice_t = 0.0
		return v
	ice_t += delta
	var want := Vector2(v.x, v.z)
	var before := ice_v
	ice_v = ice_v.move_toward(want, (7.0 if want != Vector2.ZERO else 1.8) * delta)
	if slip_t <= 0.0 and before.length() > 3.2 and ice_t > 0.6:   # kurz nach dem Betreten (z. B. Sprung aufs Eis) noch nicht
		var turn := want != Vector2.ZERO and want.normalized().dot(before.normalized()) < -0.1
		if (before.length() > 5.2 and randf() < delta * 0.4) or (turn and randf() < delta * 4.0):
			_slip()   # schnell (Sprinttempo) oder harte Kehre
	v.x = ice_v.x
	v.z = ice_v.y
	return v


func _slip() -> void:
	slip_t = 1.2
	take_damage(4.0)
	Sfx.play("hit", global_position, -4.0)
	var tw := create_tween()
	tw.tween_property(cam, "rotation:z", 0.45, 0.12)
	tw.tween_property(cam, "rotation:z", 0.0, 0.7)


## Hunger und Durst sinken langsam (beim Sprinten schneller). Bei 0 kostet es Leben.
## Schwimmen in tiefem Wasser (Meer, Seemitte): Auftrieb hält den Kopf über Wasser,
## vorwärts mit Blick nach unten taucht, Springen schwimmt nach oben. Unter Wasser geht die Luft aus.
const AIR_MAX := 20.0     # Sekunden Luft
const FAINT_TIME := 10.0  # danach wird es von außen dunkel, bis man ohnmächtig wird
var air := AIR_MAX
var swimming := false
var _glide := Vector3.ZERO   # Schwimmtempo ohne Strömung
var underwater := false   # Kamera unter Wasser (HUD: Unterwasseransicht)
func _swim_tick(delta: float) -> bool:
	var wl: float = world.water_level(global_position.x, global_position.z) if world else -INF
	underwater = cam.global_position.y < (world.water_level(cam.global_position.x, cam.global_position.z) if world else -INF)
	Sfx.muffle(underwater)
	if underwater:
		air -= delta
		if air <= -FAINT_TIME and downed <= 0.0:
			air = AIR_MAX
			take_damage(99999.0)
			Game.announce("You drowned.")
	else:
		air = minf(AIR_MAX, air + delta * 8.0)
	var gp := global_position
	var ground: float = world.h_at(floori(gp.x), floori(gp.z)) if maxf(absf(gp.x), absf(gp.z)) < world.HALF else (world.bigcave.bed(gp) if world.bigcave.site_at(gp) >= 0 else world.SEA_FLOOR)
	if gp.y >= wl or wl - ground < 1.5:
		return false   # flach oder über Wasser: normal laufen
	var float_y := wl - 1.35   # Kopf knapp über Wasser
	var vy := 0.0
	if Input.is_action_pressed("jump") and not Game.ui_open:
		vy = 3.0 if global_position.y < float_y or is_on_wall() else 0.0   # am Ufer heraus klettern
	elif Input.is_action_pressed("move_forward") and cam.rotation.x < -0.25 and not Game.ui_open:
		vy = sin(cam.rotation.x) * 3.5   # abtauchen
	else:
		vy = clampf((float_y + 0.05 * sin(Time.get_ticks_msec() * 0.0019) - global_position.y) * 2.0, -1.5, 2.0)   # Auftrieb: Kopf bleibt knapp über Wasser
	velocity.y = move_toward(velocity.y, vy, 20.0 * delta)
	tired_jump = false
	return true


func _hunger_thirst(delta: float, sprinting: bool) -> void:
	var k := 1.8 if sprinting else 1.0
	# Wüste: Durst sinkt bis zu 80 % schneller, Schnee: Hunger bis zu 60 % (Kälte zehrt)
	var sand: float = world.season_amount(global_position.x, global_position.z, world.BIOME_DESERT)   # samt Jahreszeit-Grenzen
	var snow: float = world.season_amount(global_position.x, global_position.z, world.BIOME_SNOW)
	snow *= 1.0 - Game.ring_bonus("cold")
	Game.hunger = maxf(0.0, Game.hunger - HUNGER_RATE * k * (1.0 + snow * 0.6) * (1.0 - Game.ring_bonus("hunger")) * Game.cls("needs") * Game.rule("hunger") * delta)
	Game.thirst = maxf(0.0, Game.thirst - THIRST_RATE * k * (1.0 + sand * 0.8) * (1.0 - Game.ring_bonus("thirst")) * Game.cls("needs") * Game.rule("hunger") * delta)
	_body_temp(delta)
	if Game.hunger <= 0.0 or Game.thirst <= 0.0:
		starve_t += delta
		if starve_t >= 3.0:
			starve_t = 0.0
			take_damage(2.0)
	else:
		starve_t = 0.0


## Körpertemperatur: Luft (Jahreszeit, Schnee/Wüste, Nacht, Wetter) plus Wärme der Kleidung.
## Ist es gefühlt unter COMFORT_TEMP, kühlt man aus; am Lagerfeuer und im Warmen wärmt man sich wieder auf.
## Unter FREEZE_TEMP Körpertemperatur kostet es Leben.
const COMFORT_TEMP := 10.0   # darunter kühlt man aus (früher 8)
const FREEZE_TEMP := 35.6   # früher 35
const HOT_AIR := 26.0      # darüber heizt sich der Körper auf (Wüste am Tag)
const HEAT_TEMP := 39.5    # darüber kostet Hitze Leben
var _freeze_t := 0.0


## fire: Wärme von Feuer und Öfen mitrechnen (ohne = Außentemperatur für die Anzeige).
func air_temp(fire := true) -> float:
	var t: float = [14.0, 24.0, 9.0, -4.0][world.season_index()]
	t -= 16.0 * world.season_amount(global_position.x, global_position.z, world.BIOME_SNOW)
	t += 18.0 * world.season_amount(global_position.x, global_position.z, world.BIOME_DESERT)   # tags heiß: im Frühling ~32 °C, im Sommer über 40
	if world.is_night:
		t -= 10.0   # nachts generell deutlich kälter
	t -= {"rain": 3.0, "storm": 6.0}.get(world.weather, 0.0)
	if fire and _near_heat():
		t += 25.0
	return t


## Kleidung wärmt nicht die Luft: sie bremst das Auskühlen und hält die Körpertemperatur auf einem höheren Plateau.
func _body_temp(delta: float) -> void:
	var air := air_temp()
	var w := Game.player_warmth()
	Game.felt_temp = air + w   # Anzeige
	var cold := COMFORT_TEMP - air
	# so weit kühlt man ohne Kleidung höchstens aus (37 - 0,6 x Kälte, mindestens 30); jeder Wärmepunkt hebt das um 0,45 °C
	var plateau := clampf(37.0 - cold * 0.6 + w * 0.45, 30.0, 37.0)
	if cold > 0.0 and Game.body_temp > plateau:
		# ohne warme Kleidung gut drei Minuten bis zum ersten Schaden, in der kältesten Winternacht knapp zwei
		var rate := (0.005 + 0.000225 * minf(cold, 40.0)) * (1.0 - Game.ring_bonus("cold")) / (1.0 + w * 0.06)   # Kleidung: langsamer
		Game.body_temp = maxf(Game.body_temp - rate * delta, plateau)
	elif Game.body_temp < 37.0:
		Game.body_temp = minf(Game.body_temp + (0.6 if _near_heat() else 0.25) * delta, maxf(plateau, Game.body_temp) if cold > 0.0 else 37.0)
	var hot := air - HOT_AIR if not _near_heat() else 0.0
	if hot > 0.0:   # Hitze: steigt bis 37 + halbe Überhitze (Kleidung macht es schlimmer)
		var top := minf(37.0 + hot * 0.5 + w * 0.15, 42.0)
		if Game.body_temp < top:
			Game.body_temp = minf(Game.body_temp + hot * 0.0015 * (1.0 + w * 0.04) * delta, top)
	elif Game.body_temp > 37.0:
		Game.body_temp = maxf(Game.body_temp - 0.05 * delta, 37.0)
	Game.body_temp = clampf(Game.body_temp, 30.0, 42.0)
	if Game.body_temp > HEAT_TEMP:
		_freeze_t += delta
		if _freeze_t >= 3.0:
			_freeze_t = 0.0
			if Game.rule("cold") > 0.0:
				take_damage(2.0 * Game.rule("cold"))
	elif Game.body_temp < FREEZE_TEMP and cold > 0.0:   # aus der Kälte heraus schadet nichts mehr
		_freeze_t += delta
		if _freeze_t >= 3.0:
			_freeze_t = 0.0
			if Game.rule("cold") > 0.0:
				take_damage(2.0 * Game.rule("cold"))
	else:
		_freeze_t = 0.0


## Punkt auf dem Wasser, auf den der Spieler schaut (bis max_d weit), sonst INF.
## Eimer benutzen (linke Maustaste): am Wasser schöpfen, in Wasserfass, Pecheimer oder Pechnase ausgießen.
func _use_bucket(item: String) -> bool:
	var looked: Node = ray.get_collider() if _hit_distance() <= 3.0 else null
	var s: Node = looked if looked and looked.is_in_group("structures") else null
	if s:
		if s.id == "water_barrel" and item == "water_bucket":
			if s.get_meta("water", 0) >= s.BARREL_MAX:
				Game.notify("The barrel is full.")
				return true
			s.set_barrel(s.get_meta("water", 0) + 4)
			Net.send("meta", [s.cells[0], "water", s.get_meta("water")])
			_bucket_done("water_bucket", "Water poured into the barrel (%d/%d)" % [s.get_meta("water"), s.BARREL_MAX], "splash")
			return true
		if s.id == "water_barrel" and item == "bucket":
			if s.get_meta("water", 0) < 4:
				Game.notify("Not enough water in the barrel.")
				return true
			s.set_barrel(s.get_meta("water", 0) - 4)
			Net.send("meta", [s.cells[0], "water", s.get_meta("water")])
			_bucket_fill("water_bucket", "splash")
			return true
		if s.id == "pitch_bucket" and item == "pitch_bucket_full" and s.inv:
			if s.inv.room("pitch") < Game.PITCH_PER_BUCKET:
				Game.notify("The pitch bucket is full.")
				return true
			s.inv.add("pitch", Game.PITCH_PER_BUCKET)
			_bucket_done("pitch_bucket_full", "%d pitch filled in" % Game.PITCH_PER_BUCKET, "pitch_pour")
			return true
		if s.id == "brazier" and item == "pitch_bucket_full":
			if s.inv.room("pitch") < Game.PITCH_PER_BUCKET:
				Game.notify("The brazier is full.")
				return true
			s.inv.add("pitch", Game.PITCH_PER_BUCKET)
			_bucket_done("pitch_bucket_full", "%d pitch filled in" % Game.PITCH_PER_BUCKET, "pitch_pour")
			return true
		if s.id == "pitch_nose" and item == "pitch_bucket_full":
			s.interact(self)   # Pechnase nimmt Pech aus dem Eimer
			return true
	if item == "water_bucket" and looked and looked.is_in_group("crops"):
		var at: Vector3 = looked.global_position
		if world.water_crops(at) == 0:
			Game.notify("The plants are ripe – watering does nothing now.")
			return true
		Net.send("water_crops", [at])
		preload("res://scripts/fx.gd").burst(world, at + Vector3.UP * 0.5, Color(0.6, 0.8, 1.0), 14, 2.0, 0.05)
		_bucket_done("water_bucket", "Fields watered – they grow faster for a while", "splash")
		return true
	if item == "bucket" and (global_position.y + 0.4 < world.water_level(global_position.x, global_position.z) or _water_point(3.5) != Vector3.INF):
		_bucket_fill("water_bucket", "splash")
		return true
	if item == "pitch_bucket_full" and _pour_pitch():
		return true
	return false


## Pech auf Wasser oder Boden vor den Füßen gießen: bleibt dort liegen, bis man es anzündet.
func _pour_pitch() -> bool:
	var at := _film_point()
	if at == Vector3.INF or not world.film.pour(at):
		return false
	_bucket_done("pitch_bucket_full", "The pitch spreads. A torch or a fire arrow sets it alight.", "pitch_pour")
	return true


func _film_point() -> Vector3:
	var p := _water_point(5.0)
	if p == Vector3.INF and ray.is_colliding() and _hit_distance() < 5.0 and ray.get_collision_normal().y > 0.6 and not ray.get_collider().is_in_group("structures"):
		p = ray.get_collision_point()
	return p


## Kaltes Pech vor dem Spieler, das er mit einer Fackel anzünden kann (sonst INF).
func _cold_pitch() -> Vector3:
	if world == null or world.film.cells.is_empty() or Game.count("torch") <= 0:
		return Vector3.INF
	var p := _film_point()
	if p == Vector3.INF:
		return p
	var e = world.film.cells.get(Vector2i(floori(p.x), floori(p.z)))
	return p if e != null and e.burn < 0.0 else Vector3.INF


func _bucket_done(full: String, text: String, snd: String) -> void:
	_bucket_move("pour", full, "bucket")
	Game.notify(text)
	Sfx.play(snd, global_position, -6.0)


func _bucket_fill(to: String, snd: String) -> void:
	_bucket_move("dip", "bucket", to)
	Sfx.play(snd, global_position, -6.0)


func _water_point(max_d := 12.0) -> Vector3:
	if world == null:
		return Vector3.INF
	var from := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * max_d, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var limit: float = max_d if hit.is_empty() else from.distance_to(hit.position) + 0.05
	var d := 0.4
	while d <= limit:
		var p := from + fwd * d
		var wl: float = world.water_level(p.x, p.z)
		if wl > -INF and p.y <= wl + 0.02:
			return Vector3(p.x, wl, p.z)
		d += 0.2
	return Vector3.INF


## Trinken geht (noch) nur am See: im Wasser stehen oder aufs Wasser schauen.
func _can_drink() -> bool:
	if world == null:
		return false
	if global_position.y + 0.4 > world.water_level(global_position.x, global_position.z) and _water_point(3.5) == Vector3.INF:
		return false
	return true


const DRINK_TIME := 1.6


func _drink() -> bool:
	if attack_cd > 0:
		return false
	attack_cd = 0.5
	if Game.thirst >= 99.0:
		return false
	attack_cd = DRINK_TIME
	view.visible = false   # beide Hände schöpfen, das Werkzeug ist so lange weg
	var tw := _busy_start("drink", DRINK_TIME, -0.8)
	tw.tween_interval(DRINK_TIME * 0.3)
	tw.tween_callback(func(): Fx.burst(world, global_position + Vector3.UP * 0.3 - global_transform.basis.z * 0.8, Color(0.6, 0.8, 1.0), 8, 1.5, 0.05))
	tw.tween_interval(DRINK_TIME * 0.25)
	tw.tween_callback(func(): Sfx.play("drink", global_position, -4.0))
	tw.tween_interval(DRINK_TIME * 0.45)
	tw.tween_callback(func():
		busy = ""
		Game.thirst = minf(100.0, Game.thirst + 35.0)
		view.visible = true)
	return true


## Angel auswerfen (oder wieder einholen). Fische beißen nach einer Weile von selbst an.
## Angeln: Maustaste halten = ausholen (je länger, desto weiter), loslassen = auswerfen. Taucht der Schwimmer ab: sofort klicken.
## fishing.phase: "charge" ausholen, "fly" Schwimmer fliegt, "wait" warten, "bite" Fisch zieht
const BITE_TIME := 1.5


func _cast_rod() -> void:
	if fishing.is_empty():
		if attack_cd <= 0.0:
			fishing = {"phase": "charge", "k": 0.0, "from": global_position}
		return
	match fishing.phase:
		"bite": _land_fish()
		"wait":   # nichts dran: Schnur einholen
			_stop_fishing()
			_rod_jerk(0.35)
			attack_cd = 0.4


func _rod() -> Node3D:
	return tools.get(Game.selected_item())


## Rute kurz hochreißen.
func _rod_jerk(up: float) -> void:
	var n := _rod()
	if n == null or not n.has_meta("rest"):
		return
	var rest: Array = n.get_meta("rest")
	var low := _rod_low()
	if _view_tw:
		_view_tw.kill()
	_view_tw = create_tween()
	_view_tw.tween_property(n, "rotation", rest[1] + low + Vector3(up, 0, 0), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_view_tw.tween_property(n, "rotation", rest[1] + low, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_view_tw.parallel().tween_property(n, "position", rest[0], 0.3)


## Solange der Schwimmer draußen ist, liegt die Rute tiefer: so sieht man Spitze und Schnur.
func _rod_low() -> Vector3:
	return Vector3(-0.3, 0, 0.12) if fishing.get("phase", "") in ["fly", "wait", "bite"] else Vector3.ZERO


func _throw_float() -> void:
	var n := _rod()
	var rest: Array = n.get_meta("rest")
	var f := -global_transform.basis.z
	var d := lerpf(3.0, 15.0, fishing.k)
	var goal := global_position + Vector3(f.x, 0, f.z).normalized() * d
	var wl: float = world.water_level(goal.x, goal.z)
	var wet: bool = wl > -INF and wl < cam.global_position.y + 0.5
	goal.y = wl if wet else world.ground_y(goal.x, goal.z)
	var bob := _bobber()
	bob.visible = false
	world.add_child(bob)
	fishing = {"phase": "fly", "node": bob, "from": global_position, "goal": goal, "t": 0.0, "len": 0.3 + d * 0.045, "wet": wet, "y": goal.y}
	attack_cd = 0.5
	_show_act("cast", 0.5)
	Sfx.play("swing", global_position + Vector3.UP, -7.0)
	if _view_tw:
		_view_tw.kill()
	_view_tw = create_tween()
	_view_tw.tween_property(n, "rotation", rest[1] + Vector3(-0.7, 0, 0.1), 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_view_tw.parallel().tween_property(n, "position", rest[0] + Vector3(-0.08, 0.03, -0.16), 0.13)
	_view_tw.tween_callback(func():
		if is_instance_valid(bob):
			bob.global_position = (n.find_child("Tip", true, false) as Node3D).global_position
			fishing.start = bob.global_position
			bob.visible = true
			_add_line(bob, n))
	_view_tw.tween_property(n, "rotation", rest[1] + _rod_low(), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_view_tw.parallel().tween_property(n, "position", rest[0], 0.45)


func _add_line(bob: Node3D, rod: Node3D) -> Node3D:
	var l := MeshInstance3D.new()
	l.set_script(preload("res://scripts/fishing_line.gd"))
	l.from = rod.find_child("Tip", true, false)
	l.to = bob
	bob.add_child(l)
	bob.set_meta("line", l)
	return l


## Schwimmer aus Kork mit Gänsekiel, ein roter Wollfaden macht ihn sichtbar.
func _bobber() -> Node3D:
	var bob := Node3D.new()
	var Small := preload("res://scripts/small_look.gd")
	for q in [[[[0.0, -0.05], [0.02, -0.042], [0.041, -0.012], [0.043, 0.01], [0.03, 0.036], [0.012, 0.046], [0.0, 0.046]], Color(0.66, 0.47, 0.29)],
			[[[0.0, -0.09], [0.006, -0.085], [0.0065, 0.09], [0.003, 0.15], [0.0, 0.152]], Color(0.9, 0.87, 0.78)],
			[[[0.013, 0.044], [0.017, 0.05], [0.017, 0.066], [0.009, 0.071]], Color(0.68, 0.1, 0.06)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = Small.lathe(q[0], 14, 0.0, 0.05, 1.3)
		var m := StandardMaterial3D.new()
		m.albedo_color = q[1]
		m.roughness = 0.8
		mi.material_override = m
		bob.add_child(mi)
	return bob


func _stop_fishing() -> void:
	if fishing.is_empty():
		return
	if is_instance_valid(fishing.get("node")):
		fishing.node.queue_free()
	fishing = {}
	_rod_jerk(0.0)


func _next_bite() -> void:
	fishing.phase = "wait"
	fishing.t = randf_range(4.0, 9.0) / (1.0 + Game.ts("fish_speed")) / (1.35 if Game.selected_item() == "fine_rod" else 1.0)
	fishing.nib = fishing.t * randf_range(0.25, 0.7) if randf() < 0.6 else -1.0   # vorher zupft manchmal einer nur


func _update_fishing(delta: float) -> void:
	if fishing.is_empty():
		return
	if Game.selected_item() not in ["fishing_rod", "fine_rod"] or Game.count(Game.selected_item()) <= 0 or downed > 0.0 or global_position.distance_to(fishing.from) > 3.0:
		_stop_fishing()
		return
	if fishing.phase == "charge":
		if Game.ui_open:
			_stop_fishing()
			return
		fishing.from = global_position   # ausholen geht auch im Gehen
		fishing.k = minf(1.0, fishing.k + delta / 1.1)
		var n := _rod()
		var rest: Array = n.get_meta("rest")
		if _view_tw:
			_view_tw.kill()
		var e: float = sin(fishing.k * PI / 2)
		n.rotation = rest[1] + Vector3(0.62, 0, 0) * e
		n.position = rest[0] + Vector3(0.02, 0.1, 0.1) * e
		if not Input.is_action_pressed("attack"):
			_throw_float()
		return
	var bob: Node3D = fishing.node
	if not is_instance_valid(bob):
		fishing = {}
		return
	var line = bob.get_meta("line") if bob.has_meta("line") else null
	if fishing.phase == "fly":
		if not fishing.has("start"):
			return
		fishing.t += delta
		var k: float = minf(1.0, fishing.t / fishing.len)
		var a: Vector3 = fishing.start
		bob.global_position = a.lerp(fishing.goal, k) + Vector3.UP * a.distance_to(fishing.goal) * 0.8 * k * (1.0 - k)
		if k < 1.0:
			return
		if not fishing.wet:
			Sfx.play("land", fishing.goal, -12.0, 0.1, 0.05)
			Game.notify("Only on water")
			_stop_fishing()
			return
		if world.season_amount(fishing.goal.x, fishing.goal.z, world.BIOME_SNOW) > 0.5:
			Game.notify("The water is frozen – nothing bites here")
			_stop_fishing()
			return
		Sfx.play("plop", fishing.goal, -4.0)
		_ring(fishing.goal, 0.5)
		_next_bite()
		return
	fishing.t -= delta
	var now := Time.get_ticks_msec() * 0.001
	var y := sin(now * 2.6) * 0.018
	var tilt := Vector3(sin(now * 1.7) * 0.14, 0, cos(now * 2.1) * 0.14)
	var slack := 1.0
	if fishing.phase == "wait":
		if fishing.nib > 0.0 and fishing.t < fishing.nib:   # zupft nur: kurzes Wippen
			var s: float = fishing.nib - fishing.t
			if s > 0.5:
				fishing.nib = -1.0
			else:
				if s < delta * 1.5:
					_ring(bob.global_position, 0.3)
				y -= 0.035 * absf(sin(s * TAU * 2.0))
		if fishing.t <= 0.0:
			fishing.phase = "bite"
			fishing.t = BITE_TIME * (1.35 if Game.selected_item() == "fine_rod" else 1.0)
			fishing.full = fishing.t
			Sfx.play("plop", bob.global_position, 0.0)
			_ring(bob.global_position, 1.1)
			preload("res://scripts/fx.gd").burst(world, Vector3(bob.global_position.x, fishing.y, bob.global_position.z), Color(0.85, 0.93, 1.0), 14, 2.2, 0.05)
			_rod_jerk(-0.12)
	else:
		var s: float = fishing.full - fishing.t
		y -= 0.13 * minf(1.0, s * 7.0) + 0.05 * sin(s * 19.0)   # wird unter Wasser gezogen
		tilt = Vector3(0.5, 0, 0.3) * sin(s * 13.0)
		slack = 0.1
		if fposmod(s, 0.4) < delta:
			_ring(Vector3(bob.global_position.x, fishing.y, bob.global_position.z), 0.9)
		if fishing.t <= 0.0:
			Game.notify("The fish got away …")
			_next_bite()
	bob.global_position.y = fishing.y + y
	bob.rotation = tilt
	bob.scale = Vector3.ONE * clampf(cam.global_position.distance_to(bob.global_position) * 0.24, 1.2, 2.6)   # weit draußen noch zu erkennen
	if line:
		line.slack = move_toward(line.slack, slack, delta * 6.0)


## Ringe auf dem Wasser um den Schwimmer.
func _ring(at: Vector3, size: float) -> void:
	world.water_fx.ring(at, size)


## Rechtzeitig angeschlagen: der Fisch fliegt im Bogen aus dem Wasser zum Angler.
func _land_fish() -> void:
	var p: Vector3 = fishing.node.global_position
	p.y = fishing.y
	_stop_fishing()
	attack_cd = 0.6
	_rod_jerk(0.75)
	_show_act("cast", 0.5)
	Sfx.play("splash", p, -2.0)
	preload("res://scripts/fx.gd").burst(world, p, Color(0.7, 0.85, 1.0), 14, 2.6, 0.06)
	Game.add_xp("fishing", 3.0)
	Game.use_tool(Game.selected_item())   # Angel nutzt sich ab
	Game.notify("You caught a fish!")
	var f: Node3D = load("res://assets/models/Fisch.glb").instantiate()
	world.add_child(f)
	var box := AABB()
	for mi: MeshInstance3D in f.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(mi.transform * mi.get_aabb())
	f.scale = Vector3.ONE * 0.42 / maxf(0.01, box.size[box.get_longest_axis_index()])
	var goal := global_position + Vector3.UP * 0.9 - global_transform.basis.z * 0.7
	var tw := f.create_tween()
	tw.tween_method(func(k: float):
		f.global_position = p.lerp(goal, k) + Vector3.UP * (1.2 + p.distance_to(goal) * 0.12) * 4.0 * k * (1.0 - k)
		f.rotation = Vector3(k * 5.0, k * 3.0, sin(k * 40.0) * 0.5), 0.0, 1.0, 0.75)
	tw.tween_callback(func():
		f.queue_free()
		world.drop_items(goal, {"fish": 2 if randf() < Game.ts("fish_better") else 1})
		if randf() < Game.ts("fish_treasure"):   # Talentbaum: manchmal hängt ein Schatz am Haken
			var rings: Array = Game.RINGS.keys()
			var loot: Dictionary = {rings.pick_random(): 1} if randf() < 0.35 else {}
			world.drop_items(goal, loot)
			if loot.is_empty():
				Game.add_money(randi_range(15, 40))
			Game.notify("A treasure was on the hook!"))


## Eisige Berührung eines Schattengeists: raubt Ausdauer, die sich erst später erholt.
func chill() -> void:
	set_meta("chill_until", Time.get_ticks_msec() / 1000.0 + 4.0)   # Effektanzeige: so lange erholt sich die Ausdauer nicht
	_use_stamina(60.0)
	regen_wait = 4.0


func _use_stamina(amount: float) -> void:
	amount *= 1.0 - Game.ring_bonus("stamina")
	stamina = maxf(0.0, stamina - amount)
	if stamina <= 0.0:
		exhausted = true   # leer: kein Sprint und nur noch schwache Sprünge bis 25
	regen_wait = REGEN_DELAY
	Game.player_stamina = stamina


## Hungrig oder durstig: Ausdauer kommt langsamer wieder (unter 40 % immer weniger, leer nur noch 30 %).
## Nah am Lagerfeuer (bis 8 m)?
## Leben je Minute (Lagerfeuer 5, sonst 1; Medizin, Ring und Lebenskraft obendrauf). Anzeige im HUD nutzt denselben Wert.
func heal_per_min() -> float:
	var gift: float = Game.ring_bonus("regen") + Game.ts("hp_regen")
	if not _near_campfire():
		return gift
	return 5.0 * (1.5 if world and world.pact == "blood" else 1.0) * (1.3 if Game.has_research("medicine") else 1.0) * (1.0 + gift)


## Nachts wärmt und heilt das Totem, wer bei ihm steht (am Tag ist es kalt).
func _near_campfire() -> bool:
	var f = world.get_node_or_null("Camp/Campfire") if world else null
	return f != null and f.level() > 0.1 and global_position.distance_to(f.global_position) < 8.0


var _heat_at := -10000   # ms der letzten Suche
var _heat_near := false


## Wärmequelle in der Nähe: Totem bei Nacht, Ofen, Schmiede, brennende Feuerschale, Fackel oder Lagerfeuer (structure.gd warm_dist, einmal je Sekunde gesucht).
func _near_heat() -> bool:
	if _near_campfire():
		return true
	var now := Time.get_ticks_msec()
	if now - _heat_at > 1000:
		_heat_at = now
		_heat_near = get_tree().get_nodes_in_group("structures").any(func(s):
			return s.warm_dist() > 0.0 and s.global_position.distance_to(global_position) < s.warm_dist())
	return _heat_near


func need_regen_mult() -> float:
	var low := minf(Game.hunger, Game.thirst)
	return 1.0 if low >= 40.0 else lerpf(0.3, 1.0, low / 40.0)


## Maximale Ausdauer (Talentbaum: bis zu einigen Prozent mehr).
func stamina_max() -> float:
	return STAMINA_MAX * (1.0 + Game.ts("stam_max"))


## So lange dauert es bis zum nächsten Sprint-Stoß.
func dash_time() -> float:
	return 2.5 / (1.0 + Game.ts("dash_cd"))


## Sprint-Stoß (Talentbaum, Taste V): kurzer Satz in Laufrichtung (ohne Eingabe nach vorn).
func _dash_tick(dir: Vector2, delta: float) -> void:
	dash_cd = maxf(0.0, dash_cd - delta)
	if Game.ts("dash") <= 0.0 or dash_cd > 0.0 or Game.ui_open or not Input.is_action_just_pressed("dash"):
		return
	if stamina < DASH_COST:
		return
	var dd: Vector3 = transform.basis * Vector3(dir.x, 0, dir.y) if dir != Vector2.ZERO else -transform.basis.z
	dd.y = 0.0
	knock = dd.normalized() * 14.0
	dash_cd = dash_time()
	_use_stamina(DASH_COST)
	Sfx.play("swing", global_position + Vector3.UP, -4.0, 0.1, 0.1)


func _regen_stamina(delta: float) -> void:
	if tired_jump:
		return   # erschöpfter Sprung: erst nach der Landung erholen
	if regen_wait > 0:
		regen_wait -= delta
	elif stamina < stamina_max():
		# Talentbaum: Ausdauer-Erholung
		stamina = minf(stamina_max(), stamina + STAMINA_REGEN * need_regen_mult() * (1.0 + Game.ts("stam_regen")) * delta)
		Game.player_stamina = stamina
	if exhausted and stamina >= 25.0:
		exhausted = false


## Blocken: Schwert in der Hand und rechte Maustaste gehalten (nicht beim Bauen). Schwert quer vor den Körper,
## langsamer gehen, kein Angriff; Ausdauer füllt sich doppelt so schnell.
## Blockhaltung: Schwert schräg vor dem Körper (Klinge von rechts unten nach links oben), sonst die Grundhaltung aus _tool_root.
func _block_pose(t: Node3D, on: bool) -> void:
	var tw := create_tween()
	if shield_view.visible:   # der Schild deckt, das Schwert bleibt unten
		tw.tween_property(shield_view, "position", SHIELD_UP if on else SHIELD_POS, 0.09)
		tw.parallel().tween_property(shield_view, "rotation", Vector3(0.05, -0.12, 0) if on else SHIELD_ROT, 0.09)
		return
	if _view_tw:
		_view_tw.kill()
	tw.tween_method(_sword_mix.bind(t.get_meta("sword"), SWORD_BLOCK if on else SWORD_REST, t), 0.0, 1.0, 0.12)


const SHIELD_POS := Vector3(-0.46, -0.5, -0.6)
const SHIELD_ROT := Vector3(-0.15, 0.75, 0.1)
const SHIELD_UP := Vector3(-0.1, -0.17, -0.5)
const SHIELD_TAKE := 0.08      # hinter dem Schild kommt fast nichts durch
const PATH_SPEED := 1.45       # auf dem Pflasterweg (Arbeiter ebenso)
const PARRY := 0.28            # so kurz vor dem Treffer gehoben: der Angreifer taumelt
var shield_view: Node3D
var _block_at := -9.0


## Steht der Schild zwischen uns und dem Angreifer? (from INF = Richtung unbekannt: ja)
func _shielded(from: Vector3) -> bool:
	if not blocking or not shield_view.visible:
		return false
	var d := from - global_position
	return from == Vector3.INF or (-global_transform.basis.z).dot(Vector3(d.x, 0, d.z).normalized()) > 0.2


func _parry(from: Vector3) -> void:
	Sfx.play("mine", global_position + Vector3.UP, -6.0, 0.1, 0.0)
	preload("res://scripts/fx.gd").burst(world, global_position + Vector3.UP * 1.3 - global_transform.basis.z * 0.7, Color(1.0, 0.85, 0.5), 14, 3.5, 0.035)
	shake = maxf(shake, 0.12)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and e.global_position.distance_to(from) < 0.6 and e.global_position.distance_to(global_position) < 5.0:
			e.parried()


# ---------------------------------------------------------------- Reiten (horse.gd)
const RIDE_WALK := 6.2
const RIDE_RUN := 11.5
var horse: Node3D
var ride_h := 0.0        # so viel höher sitzen Kamera und Körper gerade
var _dry := Vector3.ZERO


func mount(h: Node3D) -> void:
	horse = h
	global_position = h.global_position + Vector3.UP * 0.05
	rotation.y = h.rotation.y - PI
	_dry = global_position
	h.set_rider(multiplayer.get_unique_id(), h.global_position, h.rotation.y)
	h.tell()
	_buck = 0.0 if h.tame else BUCK_TIME
	_sway = 0.0
	_shove = 0.0


## Zügel: Vorwärts treibt an, Rückwärts bremst (aus dem Stand: rückwärts treten), Seiten lenken. Ohne Seite folgt es im Bogen dem Blick.
func _ride_drive(dir: Vector2, speed: float, delta: float) -> Vector3:
	if _buck > 0.0:
		return _bucking(dir, delta)
	var want := 0.0
	if dir.y < -0.1:
		want = speed
	elif dir.y > 0.1:
		want = -1.3 if horse.v < 0.2 else -0.01
	var w := 0.0
	if absf(dir.x) > 0.1:
		w = -dir.x * 2.0 * (-1.0 if horse.v < -0.1 else 1.0)
	elif want > 0.0:
		w = wrapf(rotation.y + PI - horse.rotation.y, -PI, PI) * 2.5
	var before: float = horse.rotation.y
	horse.steer(want, w, delta)
	if absf(dir.x) > 0.1:   # der Blick geht mit in die Kurve
		rotation.y += horse.rotation.y - before
	return horse.global_transform.basis.z * horse.v


# Bocken: das wilde Pferd wirft den Reiter hin und her, man hält mit den Seitentasten dagegen
const BUCK_TIME := 9.0
var _buck := 0.0         # so lange bockt es noch
var _sway := 0.0         # Schräglage, ab 1 fliegt man
var _shove := 0.0
var _shove_t := 0.0


func _bucking(dir: Vector2, delta: float) -> Vector3:
	_buck -= delta
	_shove_t -= delta
	if _shove_t <= 0.0:
		_shove_t = randf_range(0.9, 1.7)
		_shove = randf_range(0.28, 0.5) * (1.0 if _shove < 0.0 else -1.0)
	_sway += (_shove + _sway * 0.4 + dir.x * 1.15) * delta
	cam.rotation.z = -_sway * 0.45
	horse.steer(2.2, sin(_buck * 1.9) * 2.4, delta)
	rotation.y = lerp_angle(rotation.y, horse.rotation.y - PI, minf(1.0, delta * 3.0))
	if absf(_sway) >= 1.0:
		var h := horse
		cam.rotation.z = 0.0
		_buck = 0.0
		dismount()
		h.trust = preload("res://scripts/horse.gd").TRUST - 1
		h.flee(global_position, 4.0)
		Net.world_event("horse", ["x", h.id, h.trust, global_position])
		knock = global_transform.basis.x * signf(_sway) * 5.0
		take_damage(6.0)
		Game.notify("It threw you off – calm it with food")
		return Vector3.ZERO
	if _buck <= 0.0:
		cam.rotation.z = 0.0
		world.herds.tamed(horse)
		Game.notify("The horse is yours now" if horse.stable != null else "The horse is yours now – build a stable for it")
	return horse.global_transform.basis.z * horse.v


## Futter hinhalten (horse.gd)
func offer() -> void:
	_show_act("sow", 0.9)
	if tools.has(Game.selected_item()):
		_swing_view(tools[Game.selected_item()], Callable(), "give", 0.9)


## Absitzen: links, sonst rechts oder hinten neben das Pferd. back: es geht zurück zum letzten guten Platz (Wasser, Höhle).
func dismount(back := false) -> void:
	var h := horse
	horse = null
	if not is_instance_valid(h):
		return
	h.set_rider(0, _dry if back else h.global_position, h.rotation.y)
	h.tell()
	if back:
		return
	for o in [-global_transform.basis.x, global_transform.basis.x, global_transform.basis.z * 1.8]:
		if not test_move(global_transform.translated(Vector3.UP * 0.4), o * 1.15):
			global_position += o * 1.15 + Vector3.UP * 0.1
			return


func _ride_tick(delta: float) -> void:
	ride_h = move_toward(ride_h, preload("res://scripts/horse.gd").SEAT if horse else 0.0, delta * 3.0)
	if ride_h > 0.0 or cam.position.y > 1.6:
		cam.position.y = 1.6 + ride_h + (horse.bob if is_instance_valid(horse) else 0.0)
	if horse == null:
		return
	if not is_instance_valid(horse):
		horse = null
		return
	var gp := global_position
	var deep: bool = world.water_level(gp.x, gp.z) > gp.y + 1.1
	if downed > 0.0 or deep or not world.mine_at(floori(gp.x), floori(gp.z)).is_empty():
		dismount(true)
	elif is_on_floor() and world.water_level(gp.x, gp.z) < gp.y + 0.2:
		_dry = gp


# ---------------------------------------------------------------- Truppbefehle
var _squad_t := -1.0


## Taste kurz: folgen / Stellung halten, gedrückt halten: Angriff.
func _squad_tick(delta: float) -> void:
	if Game.ui_open or downed > 0.0:
		_squad_t = -1.0
		return
	if Input.is_action_just_pressed("squad"):
		_squad_t = 0.0
	elif _squad_t >= 0.0:
		_squad_t += delta
		if _squad_t > 0.4:
			_squad_t = -1.0
			squad("attack")
		elif not Input.is_action_pressed("squad"):
			_squad_t = -1.0
			squad("follow" if get_tree().get_nodes_in_group("workers").any(func(w): return w.job in w.SQUAD and w.hold) else "hold")


func squad(o: String) -> void:
	var n := 0
	for w in get_tree().get_nodes_in_group("workers"):
		if w.job in w.SQUAD and w.is_alive():
			w.squad_order(o, multiplayer.get_unique_id())
			n += 1
	Game.notify({"follow": "Troops: follow me", "hold": "Troops: hold position", "attack": "Troops: attack!"}[o] if n > 0 else "You have no troops")
	if n > 0:
		Sfx.play("horn", global_position, -14.0, 0.05, 0.0)


func _block_tick(delta: float) -> void:
	var item := Game.selected_item()
	var armed: bool = item.ends_with("sword") and tools.has(item) and tools[item].visible and Game.player_gear.shield != "" and manning == null
	if armed != shield_view.visible:
		shield_view.visible = armed
		shield_view.position = SHIELD_POS
		shield_view.rotation = SHIELD_ROT
	var want: bool = item.ends_with("sword") and tools.has(item) and tools[item].visible and ghost_id == "" and manning == null \
		and not Game.ui_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("demolish")
	if want != blocking:
		blocking = want
		_block_at = Time.get_ticks_msec() / 1000.0
		if tools.has(item):
			_block_pose(tools[item], blocking)
	if blocking:
		regen_wait = 0.0
		_regen_stamina(delta)   # zusätzlich zur normalen Erholung


var view_dip := 0.0    # Werkzeugwechsel: kommt von unten ins Bild
var running := false   # sprintet gerade
var _sw_t := 0.0
var _step := 0.0       # Schrittphase
var _walk_k := 0.0
var _run_k := 0.0
var _lag := Vector2.ZERO
var _last_look := Vector2.ZERO
var _run_arm: Array[Node3D] = []   # Ziele der freien Hände beim Sprinten [rechts, links]


## Hände und Werkzeug leben: atmen im Stehen, wippen beim Gehen, hängen beim Umsehen leicht nach. Beim Sprinten pumpen die Arme.
func _view_sway(delta: float) -> void:
	_sw_t += delta
	var flat := Vector2(velocity.x, velocity.z).length() if is_on_floor() else 0.0
	_walk_k = move_toward(_walk_k, clampf(flat / SPEED, 0.0, 1.0), delta * 4.0)
	var pump := running and flat > 2.0 and attack_cd <= 0.0 and draw_t < 0.0 and busy == "" and not punching
	_run_k = move_toward(_run_k, 1.0 if pump else 0.0, delta * 4.0)
	_step = fposmod(_step + delta * TAU * lerpf(1.1, 1.65, _run_k), TAU)   # Takt der Schrittgeräusche
	var look := Vector2(cam.rotation.x, rotation.y)
	var turn := Vector2(look.x - _last_look.x, wrapf(look.y - _last_look.y, -PI, PI)) / maxf(delta, 0.001)
	_last_look = look
	_lag = _lag.lerp((turn * 0.014).limit_length(0.07), minf(1.0, delta * 9.0))
	var s := sin(_step)
	var c2 := cos(_step * 2.0)
	var idle := 1.0 - 0.7 * _walk_k
	var at := Vector3(sin(_sw_t * 0.9) * 0.004, sin(_sw_t * 1.7) * 0.007, 0) * idle
	var rot := Vector3(sin(_sw_t * 1.7 + 0.6) * 0.012, sin(_sw_t * 0.8) * 0.01, sin(_sw_t * 1.1) * 0.014) * idle
	at += Vector3(s * 0.013, c2 * 0.009, 0) * _walk_k * (1.0 - _run_k)
	rot += Vector3(c2 * 0.012, s * 0.014, s * 0.025) * _walk_k * (1.0 - _run_k)
	at += Vector3(s * 0.02, c2 * 0.016 - 0.03, s * 0.08) * _run_k
	rot += Vector3(s * 0.09 - 0.05, s * 0.03, s * 0.04) * _run_k
	rot += Vector3(-_lag.x, -_lag.y, 0)
	var calm := 0.15 if draw_t >= 0.0 else 1.0   # beim Zielen ruhig
	view.position = at * calm + Vector3(0, view_dip, 0)
	view.rotation = rot * calm
	if _run_arm.is_empty():
		for i in 2:
			_run_arm.append(Node3D.new())
			cam.add_child(_run_arm[i])
	for i in 2:   # gegengleich vor und zurück, vorn oben im Bild, hinten unten am Körper
		var side := 1.0 if i == 0 else -1.0
		var f := 0.5 + 0.5 * s * side
		_run_arm[i].position = Vector3(side * lerpf(0.36, 0.2, f), lerpf(-0.6, -0.2, f) - (1.0 - _run_k) * 0.5, lerpf(-0.08, -0.52, f))
		_run_arm[i].basis = Basis(Vector3.RIGHT, lerpf(-0.9, 0.55, f)) * Basis(Vector3.UP, side * 0.35 * f) * FRONT


func _process(delta: float) -> void:
	if _view_tw and _view_tw.is_valid():   # selbst weiterschalten: von allein liefe der Schlag erst nach den Händen, sie hingen ein Bild hinterher
		_view_tw.pause()
		_view_tw.custom_step(delta)
	_bucket_swing(delta)
	_view_sway(delta)
	world.preview_market(world.structure_center(ghost_id, ghost_cell) if ghost and ghost.visible and ghost_id == world.MARKET else Vector3.INF)
	place_hint = world.hood.preview(ghost_id, world.structure_center(ghost_id, ghost_cell) if ghost and ghost.visible and ghost_id in world.hood_ids else Vector3.INF)
	# Kamerawackeln bei Treffern
	if shake > 0:
		shake = maxf(0.0, shake - delta)
		var k := shake * 0.25
		cam.h_offset = randf_range(-k, k)
		cam.v_offset = randf_range(-k, k)
	elif cam.h_offset != 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _target() -> Node:
	if _hit_distance() > REACH:
		return null
	var n: Node = ray.get_collider()
	while n and not n.has_method("interact"):
		n = n.get_parent()
	return n
