extends "res://scripts/npc.gd"
## Das Signalfeuer in der Dorfmitte: sein Licht lockt Händler und Siedler, aber auch alle Orks an; fällt es, ist das Spiel verloren.
## Gegen Baustoff und Brennstoff wächst es von der Feuerstelle bis zum Steinturm (beacon_look.gd), und das Logbuch des letzten Türmers verrät die Baupläne.
## Bis Dez 2026 stand hier ein sprechendes Totem; die inneren Namen ("Totem", totem_gold ...) blieben wegen der Spielstände.

const FxLib := preload("res://scripts/fx.gd")
const TorchFlame := preload("res://scripts/torch_flame.gd")
const HudScript := preload("res://scripts/hud.gd")
const Look := preload("res://scripts/beacon_look.gd")
const HP := 500.0
const HEIGHT := 5.0       # Leiste und Kollision des Steinturms; kleinere Stufen: set_body
const EMBER := Color(1.0, 0.42, 0.1)
const SPIRIT := Color(1.0, 0.72, 0.3)   # frisch nachgelegt
## Nur wenige Aufträge, und als Lohn nur, was man in die Hand nimmt oder isst. Bauwerke erforscht man am Forschungstisch
## (Game.WORKSHOP_TREE); einzige Ausnahme: Werkbank und Forschungstisch selbst, sonst käme man nicht dorthin.
## Die ersten Game.INTRO_TOTEM Aufträge sind die Einleitung, danach gibt es Erfahrung.
const QUESTS := [
	{
		"intro": "The last keeper left his log under a stone by the hearth: 'Whoever finds this, light the fire again. Without it no trader and no settler will ever find you. But the orcs will see it too, every night.' It needs 10 wood.",
		"need": {"wood": 10},
		"reward": {"gold": 20, "blueprint": ["bread", "baked_potato", "cooked_meat", "axe", "pickaxe"]},
		"thanks": "The embers catch. 'Day one: baked bread, bound stone to wood with sinew. Axe and pickaxe. For both you need a workbench – the plan is a few pages further on.'",
	},
	{
		"intro": "'The old tower has fallen, only the fire pit is left. Hands alone build nothing that lasts.' Bring 5 stone and 3 sticks for a proper hearth.",
		"need": {"stone": 5, "stick": 3},
		"reward": {"gold": 20, "blueprint": ["workbench", "research_table"]},
		"thanks": "Two drawings were folded into the page: a workbench, and a table to think at. 'Palisades and spikes first, if you are clever. I was not.'",
	},
	{
		"intro": "'They come with claws and iron. I had a broom.' 14 wood and 7 sticks: fuel for the night and shafts for you.",
		"need": {"wood": 14, "stick": 7},
		"reward": {"gold": 20, "blueprint": ["sword", "bow", "arrows", "feather_arrows", "fishing_rod", "cooked_fish"]},
		"thanks": "'A blade of hard oak, a bow and arrows. Aim for the head. And a fishing rod, for the quiet hours. There are few.'",
	},
	{
		"intro": "Two nights, and the fire still burns. Now lift it off the ground: 30 stone for the footing, 6 iron for a fire basket and 4 hides for the lashings.",
		"need": {"stone": 30, "iron": 6, "hide": 4},
		"reward": {"item": "copper_armor", "gold": 180},
		"thanks": "Behind a loose stone lies the keeper's breastplate. He no longer needs it.",
		"requires_waves": 2,
	},
	{
		"intro": "'Something large is coming. Nobody keeps watch on an empty stomach.' 6 cooked meat, 4 bread and 10 feather arrows for the watch by the fire.",
		"need": {"cooked_meat": 6, "bread": 4, "feather_arrow": 10},
		"reward": {"item": "ring_guard", "gold": 300},
		"thanks": "The last page: 'I took this ring from the Orc King's father, at my own door. Take it. The fire is yours now, keeper.'",
		"requires_waves": 4,
	},
]

## Brennstoff für die Nacht (ab 16 Uhr): je Abend steht genau eines im Logbuch, Preis steigt jede Nacht (offer). Wirkung: ballista.gd, player.gd, world.gd.
const PACTS := {
	"iron": {"name": "Red-Hot Bolts", "text": "Your turrets and siege weapons deal 10 % more damage tonight.", "need": {"iron": 12}},
	"blood": {"name": "Feast by the Fire", "text": "You heal half again as fast tonight, and the beacon is mended half again as fast.", "need": {"meat": 12}},
	"mist": {"name": "Thick Smoke", "text": "One in ten of tonight's attackers loses its way.", "need": {"wood": 60, "hide": 8}},
	"greed": {"name": "The High Fire", "text": "The light carries across the whole land: half as many attackers again, and half again as much gold at the beacon.", "need": {"stone": 40}},
}
const PACT_RISE := 0.25   # so viel vom Grundpreis kommt jede Nacht dazu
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
	voice = "Keeper's log"
	quests = QUESTS
	max_hp = HP
	hp = HP
	regen = REGEN
	done_text = "You know the log by heart. Search the ruins and caves – others have left their notes there."
	super()
	apply_kind()
	add_child(body)
	cs.shape = cyl
	set_body(1.65, HEIGHT)
	add_child(cs)
	set_label_height(HEIGHT + 0.5)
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
		_skip_known()


func _near(r: float) -> bool:
	return is_instance_valid(world.player) and world.player.global_position.distance_to(global_position) < r


## Was das Lager schon kann, fragt das Totem nicht mehr ab: alte Spielstände, Funde aus Truhen
## und im Mehrspieler die Gaben der anderen (Baupläne gehören allen).
func _skip_known() -> void:
	var was := stage
	while stage < quests.size():
		var bp = quests[stage].reward.get("blueprint", [])
		if bp is Array and bp.is_empty():   # Gold und Ausrüstung: nie überspringen
			break
		if not (bp if bp is Array else [bp]).all(func(id): return id in Game.blueprints):
			break
		stage += 1
	if stage == was:
		return
	talked = false
	Game.set_quest(npc_name, {})
	Game.check_intro()
	Game.quest_changed.emit()


func get_prompt() -> String:
	if not is_alive():
		return ""
	if world.totem_gold > 0:
		return "[E] Take the gold: %d" % world.totem_gold
	if world.story.has_lore():
		return "[E] Read on in the keeper's log"
	if world.story.ready_to_choose():
		return "[E] Decide what becomes of the fire"
	if talked and stage < quests.size() and Game.has_items(quests[stage].need):
		return "[E] Bring: %s" % Game.cost_text(quests[stage].need)
	if world.pact_open() and (talked or stage >= quests.size()):
		return "[E] Stoke the fire for the night"
	return "[E] Read the keeper's log"


func interact(p: Node) -> void:
	if is_alive() and world.totem_gold > 0:   # erst der Lohn der Nacht, dann erlischt das Feuer
		world.take_totem_gold()
		return
	if is_alive() and world.story.has_lore():
		vision_t = 2.0
		Sfx.play("fire_whoosh", global_position + Vector3.UP * fire_y, -2.0)
		world.story.tell()
		return
	if is_alive() and world.story.ready_to_choose():
		p.hud.open_choice(self)
		return
	if world.pact_open() and (stage >= quests.size() or talked and not Game.has_items(quests[stage].need)):
		p.hud.open_pact(self)
		return
	listen(p)


func listen(p: Node) -> void:
	var was := stage
	var first := not talked
	super.interact(p)
	if stage > was:
		var bp = quests[was].reward.get("blueprint", [])
		var ids: Array = bp if bp is Array else [bp]
		vision(ids)
		world.net_send("totem", [ids])
	elif first and talked:   # erste Seite: die Glut im Schutt flackert auf
		vision_t = 1.6
		Sfx.play("fire_whoosh", global_position + Vector3.UP * fire_y, -2.0)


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


## Ein Auftrag ist erfüllt: das Feuer lodert auf, und die Zeichnungen aus dem Logbuch schweben als Bilder vor dem Spieler.
func vision(ids: Array) -> void:
	blaze_up(3.0)
	var at := global_position
	if not _near(22.0):
		return
	var p: Node3D = world.player
	var dir := p.global_position - at
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.BACK
	var show := ids.slice(0, 5)
	for i in show.size():
		_ghost(show[i], at + dir * 2.2 + dir.cross(Vector3.UP) * (i - (show.size() - 1) / 2.0) * 0.95 + Vector3.UP * 2.3, at + Vector3(0, 0.9, 1.9), 0.4 + i * 0.35)


## Ein Bauplan als Geisterbild: kommt aus dem Schürloch, dreht sich vor dem Spieler, zerfällt zu Funken.
func _ghost(id: String, to: Vector3, from: Vector3, delay: float) -> void:
	var bp: Dictionary = Game.BLUEPRINTS[id]
	var n := Node3D.new()
	world.add_child(n)
	n.global_position = from
	n.scale = Vector3.ONE * 0.01
	if bp.has("item"):
		var icon: Texture2D = HudScript.model_icon(bp.item)
		n.add_child(_glow(0.75, Color(1.0, 0.95, 0.85), icon) if icon else _glow(0.6, SPIRIT))
	else:
		var v: Node3D = world.make_visual(id)
		var gm := StandardMaterial3D.new()   # warmer Schein über dem echten Modell
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.albedo_color = Color(SPIRIT, 0.22)
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			mi.material_overlay = gm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.scale = Vector3.ONE * 0.62 / maxf(1.0, world.BIG.get(id, 1))
		v.position.y = -0.3
		n.add_child(v)
	n.add_child(_glow(1.3, Color(SPIRIT, 0.25)))
	var tw := n.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(n, "global_position", to, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(n, "scale", Vector3.ONE, 1.1)
	tw.parallel().tween_property(n, "rotation:y", TAU, 5.0)
	tw.tween_callback(func(): FxLib.burst(world, to, SPIRIT, 18, 2.0, 0.05))
	tw.tween_callback(n.queue_free)


## Fällt er, bricht das Mauerwerk in Staub und Brocken zusammen.
func _fall() -> void:
	Sfx.play("explosion", global_position + Vector3.UP * 2.0, 2.0)
	for i in 4:
		FxLib.burst(world, global_position + Vector3.UP * (0.8 + i * 1.3), Color(0.4, 0.37, 0.33), 40, 5.0, 0.16)
	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y - HEIGHT, 2.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(self, "rotation:z", 0.25, 2.5)
