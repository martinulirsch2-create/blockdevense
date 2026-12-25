extends "res://scripts/npc.gd"
## Das Signalfeuer in der Dorfmitte: sein Licht lockt Händler und Siedler, aber auch alle Orks an; fällt es, ist das Spiel verloren.
## Gegen Baustoff und Brennstoff wächst es von der Feuerstelle bis zum Steinturm (beacon_look.gd).
## Bis Dez 2026 stand hier ein sprechendes Totem; die inneren Namen ("Totem", totem_gold ...) blieben wegen der Spielstände.

const FxLib := preload("res://scripts/fx.gd")
const TorchFlame := preload("res://scripts/torch_flame.gd")
const Look := preload("res://scripts/beacon_look.gd")
const HP := 500.0
const HEIGHT := 5.0       # Leiste und Kollision des Steinturms; kleinere Stufen: set_body
const EMBER := Color(1.0, 0.42, 0.1)
const SPIRIT := Color(1.0, 0.72, 0.3)   # frisch nachgelegt
## Wenige Ausbaustufen. Das Feuer spricht nicht: der Hinweis nennt den Baustoff, die Baupläne stehen im zerrissenen Buch (torn_book.gd).
## Die ersten Game.INTRO_TOTEM Stufen sind die Einleitung, danach gibt es Erfahrung.
const QUESTS := [
	{"need": {"wood": 10}, "reward": {"gold": 20}},
	{"need": {"stone": 5, "stick": 3}, "reward": {"gold": 20}},
	{"need": {"wood": 14, "stick": 7}, "reward": {"gold": 20}},
	{"need": {"stone": 30, "iron": 6, "hide": 4}, "reward": {"item": "copper_armor", "gold": 180}, "requires_waves": 2},
	{"need": {"cooked_meat": 6, "bread": 4, "feather_arrow": 10}, "reward": {"item": "ring_guard", "gold": 300}, "requires_waves": 4},
]

## Brennstoff für die Nacht (ab 16 Uhr): je Abend genau eines, Preis steigt jede Nacht (offer). Wirkung: ballista.gd, player.gd, world.gd.
const PACTS := {
	"iron": {"name": "Red-Hot Bolts", "text": "Your turrets and siege weapons deal 10 % more damage tonight.", "need": {"iron": 12}},
	"blood": {"name": "Feast by the Fire", "text": "You heal half again as fast tonight, and the beacon is mended half again as fast.", "need": {"meat": 12}},
	"mist": {"name": "Thick Smoke", "text": "One in ten of tonight's attackers loses its way.", "need": {"wood": 60, "hide": 8}},
	"greed": {"name": "The High Fire", "text": "The light carries across the whole land: half as many attackers again, and half again as much gold at the beacon.", "need": {"stone": 40}},
}
const PACT_RISE := 0.25   # so viel vom Grundpreis kommt jede Nacht dazu
const LURE := [1.0, 1.12, 1.25, 1.4]   # je schwächer das Feuer, desto mehr Feinde lockt es an
const PHASE_COLORS := [Color(0.36, 0.72, 0.2), Color(0.86, 0.74, 0.14), Color(0.95, 0.46, 0.08), Color(0.85, 0.1, 0.06)]
const PHASE_NAMES := ["The signal fire stands strong", "The signal fire is damaged – its smoke draws more enemies", "The signal fire is badly damaged – more and more enemies come", "The signal fire is about to fall – every enemy smells it"]


## Viertel des Lebensbalkens: 0 = grün … 3 = rot.
func phase() -> int:
	return clampi(4 - ceili(hp / max_hp * 4.0 - 0.001), 0, 3)


func lure() -> float:
	return LURE[phase()]


const REGEN := 0.15   # 9 Leben pro Minute: von fast tot bis heil knapp ein Tag und eine Nacht (55 Minuten)

var girth := 1.6   # Halbmesser: Gegner schlagen vom Rand aus zu (enemy.gd)
var world: Node
var body := Node3D.new()    # Feuerstelle, Gestell, Turm (beacon_look.gd)
var cyl := CylinderShape3D.new()
var cs := CollisionShape3D.new()
var fire_y := 2.0           # hier brennt es gerade (beacon_look.gd)
var t := 0.0
var flare_t := 0.0
var vision_t := 0.0         # > 0: gerade nachgelegt, das Feuer lodert auf
var _tick := 0.0
var crackle: AudioStreamPlayer3D
var pile: MultiMeshInstance3D   # der Wellenlohn vor dem Holzstoß


func _ready() -> void:
	npc_name = "Totem"
	shown_name = "Beacon"
	quests = QUESTS
	max_hp = HP
	hp = HP
	regen = REGEN
	super()
	apply_kind()
	add_child(body)
	cs.shape = cyl
	set_body(1.65, HEIGHT)
	add_child(cs)
	set_label_height(HEIGHT + 0.5)
	label.visible = false   # kein schwebender Name über dem Feuer: Leiste und Kompass sagen es schon
	_make_pile()
	var look := Look.new()
	look.totem = self
	look.name = "Look"
	add_child(look)
	var snd := Node3D.new()
	snd.position.y = 3.0
	add_child(snd)
	crackle = Sfx.loop(snd, "fire_loop", -60.0, 6.0)


## Größe der Stufe: Kollision und wie nah Gegner zum Zuschlagen herankommen.
func set_body(r: float, h: float) -> void:
	cyl.radius = r
	cyl.height = h
	cs.position.y = h / 2
	girth = r - 0.05


## Mitternacht, das Horn: das Feuer lodert auf (bei jedem Spieler selbst).
func flare() -> void:
	flare_t = 9.0


## Freigeschaltetes Totem (Regel "totem", profile.gd): Leben, Heilung.
const KINDS := {"stone": [1.5, 0.5], "blood": [0.8, 1.0], "gold": [1.0, 1.0]}
var kind := ""


func apply_kind() -> void:
	kind = Game.rules.get("totem", "")
	var k: Array = KINDS.get(kind, [1.0, 1.0])
	var full := hp >= max_hp
	max_hp = HP * k[0]
	hp = max_hp if full else minf(hp, max_hp)


## Leuchtpunkt, der immer zur Kamera schaut.
func _glow(size: float, c: Color, tex: Texture2D = null) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex if tex else TorchFlame.soft_dot()
	s.pixel_size = size / s.texture.get_width()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	s.modulate = c
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s


## Goldhaufen: flache Münzen, zur Mitte hin höher geschichtet.
func _make_pile() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.05
	cm.height = 0.012
	cm.radial_segments = 12
	cm.rings = 0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.76, 0.22)
	m.metallic = 0.7
	m.roughness = 0.32
	m.emission_enabled = true   # auch nachts gut zu sehen
	m.emission = Color(0.5, 0.3, 0.05)
	cm.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cm
	mm.instance_count = 220
	for i in mm.instance_count:
		var r := 0.42 * sqrt(rng.randf())
		var a := rng.randf() * TAU
		var top := 0.26 * (1.0 - r / 0.42)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
		mm.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * r, 0.012 + top * rng.randf_range(0.7, 1.0), sin(a) * r)))
	pile = MultiMeshInstance3D.new()
	pile.multimesh = mm
	pile.position = Vector3(0.75, 0, 2.2)
	pile.visible = false
	add_child(pile)


func _process(delta: float) -> void:
	regen = REGEN * (1.5 if world.pact == "blood" else 1.0) * (0.5 if kind == "stone" else 1.0)
	super(delta)
	_soak = minf(BURST, _soak + delta * MAX_DPS)
	pile.visible = world.totem_gold > 0
	t += delta
	vision_t = maxf(0.0, vision_t - delta)
	flare_t = maxf(0.0, flare_t - delta)
	if crackle:
		crackle.volume_db = lerpf(-60.0, 2.0, sqrt(clampf(world.pyre.level(), 0.0, 1.0))) if is_alive() else -60.0
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		if Game.rule("intro") == 0.0 and Game.intro_stage() < Game.INTRO_TOTEM:
			Game.skip_intro(quests)
		world.story.turn_pages()
		_show_need()


## Nächte, die vor der nächsten Stufe noch zu überstehen sind.
func _wait() -> int:
	return maxi(0, int(quests[stage].get("requires_waves", 0)) - Game.waves_done) if stage < quests.size() else 0


## Der Baustoff der nächsten Stufe steht auf dem Pergament, sobald er gebraucht wird.
func _show_need() -> void:
	var need: Dictionary = quests[stage].need if is_alive() and stage < quests.size() and _wait() == 0 else {}
	if Game.quests.get(npc_name, {}) != need:
		Game.set_quest(npc_name, need)


func get_prompt() -> String:
	if not is_alive():
		return ""
	if world.totem_gold > 0:
		return "[E] Take the gold: %d" % world.totem_gold
	if world.story.ready_to_choose():
		return "[E] Decide what becomes of the fire"
	if stage < quests.size() and _wait() == 0 and Game.has_items(quests[stage].need):
		return "[E] Build up the fire: %s" % Game.cost_text(quests[stage].need)
	if world.pact_open():
		return "[E] Stoke the fire for the night"
	var ring: String = tr("[E] Hide the stone border" if Game.settings.border > 0.5 else "[E] Show the stone border")
	if stage < quests.size():
		return tr("To build up the fire: %s" % Game.cost_text(quests[stage].need) if _wait() == 0 else "Nights until the fire can grow: %d" % _wait()) + "\n" + ring
	return ring


func interact(p: Node) -> void:
	if not is_alive():
		return
	if world.totem_gold > 0:   # erst der Lohn der Nacht, dann erlischt das Feuer
		world.take_totem_gold()
	elif world.story.ready_to_choose():
		p.hud.open_choice(self)
	elif stage < quests.size() and _wait() == 0 and Game.has_items(quests[stage].need):
		_build_up()
	elif world.pact_open():
		p.hud.open_pact(self)
	else:   # Steinkranz, in dem nichts gebaut werden darf, nur aus- und einblenden
		Game.set_setting("border", 0.0 if Game.settings.border > 0.5 else 1.0)
		world.get_node("SafeZone").visible = Game.settings.border > 0.5


## Nächste Stufe bezahlt: das Feuer wächst, der Lohn kommt als Randmeldung.
func _build_up() -> void:
	var q: Dictionary = quests[stage]
	Game.remove_items(q.need)
	Game.add_money(q.reward.gold)
	Game.notify("+%d gold" % q.reward.gold)
	if q.reward.has("item"):
		Game.add_item(q.reward.item, 1)
		Game.notify("Found under a loose stone: %s" % Game.item_name(q.reward.item))
	grown(stage + 1)
	world.net_send("totem", [stage])
	if stage >= quests.size():
		all_done.emit(self)


## Das Feuer hat Stufe n erreicht (auch von einem Mitspieler gebaut oder aus dem Spielstand des Hosts).
func grown(n: int, quiet := false) -> void:
	if n <= stage:
		return
	stage = n
	_show_need()
	var was_unlocked := Game.xp_unlocked
	Game.check_intro(quiet)   # Einleitung geschafft? Dann gibt es ab jetzt Erfahrung
	if Game.xp_unlocked and not was_unlocked:
		share_intro_unlock()
	Game.quest_changed.emit()
	if not quiet:
		blaze_up(3.0)


## Womit heute Abend geschürt wird (nur von Weltsaat und Tag abhängig: bei allen Spielern gleich).
func offer() -> String:
	return PACTS.keys()[absi(hash([world.world_seed, "pact", world.day_count])) % PACTS.size()]


func price(id: String) -> Dictionary:
	var out := {}
	for k in PACTS[id].need:
		out[k] = ceili(PACTS[id].need[k] * (1.0 + PACT_RISE * (world.day_count - 1)))
	return out


## Nachgelegt: das Feuer lodert auf, Funken stieben, Ansage (bei jedem Spieler selbst).
func bless(id: String) -> void:
	blaze_up(2.5)
	Game.announce("%s\n%s" % [PACTS[id].name, PACTS[id].text])


func blaze_up(secs: float) -> void:
	vision_t = secs
	var at := global_position + Vector3.UP * (fire_y + 0.6)
	Sfx.play("fire_whoosh", at, 3.0)
	FxLib.burst(world, at, SPIRIT, 60, 5.0, 0.06)
	var ft := create_tween()
	ft.tween_method(world.pyre.set_spirit, 0.0, 1.0, 0.4)
	ft.tween_interval(secs - 0.8)
	ft.tween_method(world.pyre.set_spirit, 1.0, 0.0, 1.2)


## Dickes Mauerwerk: mehr als MAX_DPS Schaden je Sekunde dringt nicht durch, egal wie viele zuschlagen.
## So bleiben nach einem Durchbruch gut 30 Sekunden zum Eingreifen (vorher 7 bis 15, gemessen mit tests/check_nights.gd).
const MAX_DPS := 15.0
const BURST := 45.0   # ein einzelner schwerer Hieb zählt noch ganz
var _soak := BURST


func take_damage(amount: float) -> void:
	amount = minf(amount, _soak)
	_soak -= amount
	if amount > 0.0:
		super(amount)


## Fällt er, bricht das Mauerwerk in Staub und Brocken zusammen.
func _fall() -> void:
	Sfx.play("explosion", global_position + Vector3.UP * 2.0, 2.0)
	for i in 4:
		FxLib.burst(world, global_position + Vector3.UP * (0.8 + i * 1.3), Color(0.4, 0.37, 0.33), 40, 5.0, 0.16)
	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y - HEIGHT, 2.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(self, "rotation:z", 0.25, 2.5)
