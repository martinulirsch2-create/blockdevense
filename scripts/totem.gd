extends "res://scripts/npc.gd"
## Das Totem in der Dorfmitte: lockt die Monster an, muss verteidigt werden (fällt es, ist das Spiel verloren)
## und verrät gegen Opfergaben die Baupläne. Aufträge wie bei den früheren Lagerfiguren (npc.gd).

const FxLib := preload("res://scripts/fx.gd")
const TorchFlame := preload("res://scripts/torch_flame.gd")
const HudScript := preload("res://scripts/hud.gd")
const HP := 500.0
const K := 3.5            # Maßstab: Modell ist 1,323 hoch (ohne Füße, Unterkante bei 0)
const FOOT := 0.25       # steckt so hoch im Holzstoß
const HEIGHT := 1.323 * K + FOOT
const EMBER := Color(1.0, 0.42, 0.1)
const SPIRIT := Color(0.35, 1.0, 0.45)
## Alles, was man für den Marktplatz braucht (früher brachte das der Händler mit)
const MARKET_PLANS := ["market_post", "worker_stall", "hut", "well", "storage", "personal_chest", "food_storage", "fishing_rod", "cooked_fish", "cooked_meat", "copper_bar", "iron_bar"]
## Die ersten Game.INTRO_TOTEM Aufträge sind die Einleitung, danach gibt es Erfahrung.
const QUESTS := [
	{
		"intro": "So... flesh and blood dares to stand before me. They come for me, little one, every night. Keep me standing, and I will whisper what the dead have built. Feed the fire: 10 wood.",
		"need": {"wood": 10},
		"reward": {"gold": 15, "blueprint": ["bread", "baked_potato"]},
		"thanks": "Mmmh... it burns. The dead remember hunger. Bread. Baked potatoes. Take the food in your hand and left click – eat, before something eats you.",
	},
	{
		"intro": "Your hand axe is a toy. Lay 5 stone and 3 sticks at my claws, and I will show you an edge that bites.",
		"need": {"stone": 5, "stick": 3},
		"reward": {"blueprint": ["pickaxe", "axe"], "gold": 20},
		"thanks": "Stone, bound to wood with sinew. Axe and pickaxe – you will need a workbench for both. Ask me for it.",
	},
	{
		"intro": "Hands alone build nothing that lasts. 10 wood and 4 stone. Give.",
		"need": {"wood": 10, "stone": 4},
		"reward": {"blueprint": ["workbench", "oven"]},
		"thanks": "See it in the flames: a workbench. And an oven, for those who prefer their meat dead.",
	},
	{
		"intro": "You are alone. I can hear it. Bring me 8 wood and 6 stone, and I will show you a place where the living gather and trade.",
		"need": {"wood": 8, "stone": 6},
		"reward": {"blueprint": MARKET_PLANS},
		"thanks": "A market! Plant the market post where you want the square. Raise a trader's stall inside it – one day later he will come and sell you workers. Only huts and a well inside the square let your village grow. And a growing village draws more traders.",
	},
	{
		"intro": "They will have claws. You have nothing. 6 wood and 2 sticks.",
		"need": {"wood": 6, "stick": 2},
		"reward": {"blueprint": ["wood_block", "sword"]},
		"thanks": "A blade of hard oak. And blocks, firmly joined – every fortress began like this.",
	},
	{
		"intro": "I feel them scratching at the edge of the night. 8 wood, quickly.",
		"need": {"wood": 8},
		"reward": {"blueprint": "palisade"},
		"thanks": "Sharp stakes, deep in the earth, close together – around ME. Leave a gate for your people and set spikes in front of it. Rotate with R.",
	},
	{
		"intro": "The robed ones kill from afar. So shall you. 6 wood and 5 sticks.",
		"need": {"wood": 6, "stick": 5},
		"reward": {"blueprint": ["bow", "arrows", "feather_arrows"]},
		"thanks": "Bow and arrows. The bow at the workbench, arrows anywhere. Aim for the eyes. I always did.",
	},
	{
		"intro": "Two nights, and I still stand. You amuse me. 30 stone, 6 iron and 4 hides – and the walls themselves will shoot.",
		"need": {"stone": 30, "iron": 6, "hide": 4},
		"reward": {"item": "copper_armor", "gold": 120, "blueprint": "crossbow_tower"},
		"thanks": "Thick walls below, arrow slits above. The crossbow tower shoots by itself when it has bolts. And this breastplate – its owner no longer needs it.",
		"requires_waves": 2,
	},
	{
		"intro": "Far out, almost at the edge of the world, the earth bleeds black. Bring me 6 pitch. I want to taste it.",
		"need": {"pitch": 6},
		"reward": {"blueprint": "pitch_nose"},
		"thanks": "Hot pitch from the wall... how they will scream. Hold a drawn bow into burning pitch, and your arrow flies as fire.",
		"requires_waves": 3,
	},
	{
		"intro": "Something large is coming. A feast before the slaughter: 6 cooked meat, 4 bread and 10 feather arrows.",
		"need": {"cooked_meat": 6, "bread": 4, "feather_arrow": 10},
		"reward": {"blueprint": "catapult", "gold": 60},
		"thanks": "Good. Now see: a catapult. It hurls stone far over your walls.",
		"requires_waves": 4,
	},
	{
		"intro": "Their chieftain has fallen, and still they come. One last secret sleeps in me. 15 iron, 8 copper bars and 10 pitch.",
		"need": {"iron": 15, "copper_bar": 8, "pitch": 10},
		"reward": {"blueprint": "cannon", "gold": 250},
		"thanks": "Iron, cast around powder and fire – a cannon! I have nothing more to give. Now you are the thing they fear in the night.",
		"requires_waves": 5,
	},
]

## Opfer für die Nacht (ab 16 Uhr): je Abend bietet das Totem genau eines an, Preis steigt jede Nacht (offer). Wirkung: ballista.gd, player.gd, world.gd.
const PACTS := {
	"iron": {"name": "Blessing of Iron", "text": "Your turrets and siege weapons deal 10 % more damage tonight.", "need": {"iron": 12}},
	"blood": {"name": "Blessing of Blood", "text": "You heal half again as fast tonight, and so does the totem.", "need": {"meat": 12}},
	"mist": {"name": "Blessing of Mist", "text": "One in ten of tonight's attackers loses its way.", "need": {"wood": 60, "hide": 8}},
	"greed": {"name": "Curse of Greed", "text": "Half as many attackers again, and half again as much gold from the totem.", "need": {"stone": 40}},
}
const PACT_RISE := 0.25   # so viel vom Grundpreis kommt jede Nacht dazu
const REGEN := 0.15   # 9 Leben pro Minute: von fast tot bis heil knapp ein Tag und eine Nacht (55 Minuten)

var girth := 1.35   # Halbmesser: Gegner schlagen vom Rand aus zu (enemy.gd)
var world: Node
var eyes: Array = []        # leuchtende Augen
var eye_light: OmniLight3D
var t := 0.0
var vision_t := 0.0         # > 0: das Totem offenbart gerade etwas
var _tick := 0.0
var _whisper_t := 20.0
var pile: MultiMeshInstance3D   # der Wellenlohn vor dem Holzstoß


func _ready() -> void:
	npc_name = "Totem"
	quests = QUESTS
	max_hp = HP
	hp = HP
	regen = REGEN
	done_text = "I have shown you everything. Search the ruins and caves – others have died there with their secrets."
	super()
	apply_kind()
	var model: Node3D = load("res://assets/models/totem.glb").instantiate()
	model.scale = Vector3.ONE * K
	model.position.y = FOOT
	model.set_meta("far_view", true)
	add_child(model)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.5
	cyl.height = HEIGHT
	cs.shape = cyl
	cs.position.y = HEIGHT / 2
	add_child(cs)
	set_label_height(HEIGHT + 0.5)
	for x in [-0.08, 0.08]:
		var e := _glow(0.34, EMBER)
		e.position = Vector3(x * K, (0.37 + 0.605) * K + FOOT, 0.2 * K)
		add_child(e)
		eyes.append(e)
	eye_light = OmniLight3D.new()
	eye_light.light_color = EMBER
	eye_light.omni_range = 7.0
	eye_light.position = Vector3(0, 0.74 * HEIGHT, 1.5)
	add_child(eye_light)
	_make_pile()


## Freigeschaltetes Totem (Regel "totem", profile.gd): Leben und Augenfarbe.
const KINDS := {"stone": [1.5, 0.5, Color(0.6, 0.8, 1.0)], "blood": [0.8, 1.0, Color(1.0, 0.08, 0.05)], "gold": [1.0, 1.0, Color(1.0, 0.85, 0.2)]}
var ember := EMBER
var kind := ""


func apply_kind() -> void:
	kind = Game.rules.get("totem", "")
	var k: Array = KINDS.get(kind, [1.0, 1.0, EMBER])
	var full := hp >= max_hp
	max_hp = HP * k[0]
	hp = max_hp if full else minf(hp, max_hp)
	ember = k[2]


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
	pile.position = Vector3(0.3, 0, 2.05)
	pile.visible = false
	add_child(pile)


func _process(delta: float) -> void:
	regen = REGEN * (1.5 if world.pact == "blood" else 1.0) * (0.5 if kind == "stone" else 1.0)
	super(delta)
	_soak = minf(BURST, _soak + delta * MAX_DPS)
	pile.visible = world.totem_gold > 0
	t += delta
	vision_t = maxf(0.0, vision_t - delta)
	var wave: bool = world.wave_alive > 0 or world.is_night
	var c := SPIRIT if vision_t > 0.0 else (Color(1.0, 0.05, 0.02) if world.story.ending == "feed" else ember)
	if world.story.ending == "burn":   # die Toten sind fort: die Augen sind erloschen
		c = Color.BLACK
	var a := 0.55 + 0.12 * sin(t * 5.0) + 0.08 * sin(t * 13.0)
	if vision_t > 0.0:
		a = 1.0
	elif wave:
		a = 0.8 + 0.2 * sin(t * 3.0)
	for e in eyes:
		e.modulate = e.modulate.lerp(Color(c, a if is_alive() else 0.0), minf(1.0, delta * 6.0))
	eye_light.light_color = eyes[0].modulate
	eye_light.light_energy = (1.6 if vision_t > 0.0 else 0.5) * a if is_alive() else 0.0
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		if Game.rule("intro") == 0.0 and Game.intro_stage() < Game.INTRO_TOTEM:
			Game.skip_intro(quests)
		_skip_known()
	_whisper_t -= delta
	if _whisper_t <= 0.0:   # nachts flüstert es, wenn man danebensteht
		_whisper_t = randf_range(25.0, 60.0)
		if world.is_night and is_alive() and _near(12.0):
			Sfx.play("whisper", global_position + Vector3.UP * 3.0, -8.0)


func _near(r: float) -> bool:
	return is_instance_valid(world.player) and world.player.global_position.distance_to(global_position) < r


## Was das Lager schon kann, fragt das Totem nicht mehr ab: alte Spielstände, Funde aus Truhen
## und im Mehrspieler die Gaben der anderen (Baupläne gehören allen).
func _skip_known() -> void:
	var was := stage
	while stage < quests.size():
		var bp = quests[stage].reward.blueprint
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
		return "[E] The totem wants to tell you something"
	if world.story.ready_to_choose():
		return "[E] Give the totem your answer"
	if talked and stage < quests.size() and Game.has_items(quests[stage].need):
		return "[E] Offer: %s" % Game.cost_text(quests[stage].need)
	if world.pact_open() and (talked or stage >= quests.size()):
		return "[E] Make an offering for the night"
	return "[E] Listen to the totem"


func interact(p: Node) -> void:
	if is_alive() and world.totem_gold > 0:   # erst der Lohn der Nacht, dann erlischt das Feuer
		world.take_totem_gold()
		return
	if is_alive() and world.story.has_lore():
		vision_t = 2.0
		Sfx.play("whisper", global_position + Vector3.UP * 3.0, 0.0)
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
		var bp = quests[was].reward.blueprint
		var ids: Array = bp if bp is Array else [bp]
		vision(ids)
		world.net_send("totem", [ids])
	elif first and talked:   # es erwacht: Augen flammen auf, Flüstern
		vision_t = 1.6
		Sfx.play("whisper", global_position + Vector3.UP * 3.0, 0.0)


## Was das Totem heute Abend verlangt (nur von Weltsaat und Tag abhängig: bei allen Spielern gleich).
func offer() -> String:
	return PACTS.keys()[absi(hash([world.world_seed, "pact", world.day_count])) % PACTS.size()]


func price(id: String) -> Dictionary:
	var out := {}
	for k in PACTS[id].need:
		out[k] = ceili(PACTS[id].need[k] * (1.0 + PACT_RISE * (world.day_count - 1)))
	return out


## Das Opfer ist angenommen: Augen flammen auf, Funken, Ansage (bei jedem Spieler selbst).
func bless(id: String) -> void:
	var curse := id == "greed"
	vision_t = 2.0
	var at := global_position
	Sfx.play("whisper", at + Vector3.UP * 3.0, 2.0)
	Sfx.play("roar" if curse else "fire_whoosh", at + Vector3.UP * 2.0, 0.0)
	FxLib.burst(world, at + Vector3.UP * 0.8, Color(1.0, 0.15, 0.08) if curse else SPIRIT, 60, 5.0, 0.1)
	Game.announce("%s\n%s" % [PACTS[id].name, PACTS[id].text])


## Knorriges, verzaubertes Holz: mehr als MAX_DPS Schaden je Sekunde dringt nicht durch, egal wie viele zuschlagen.
## So bleiben nach einem Durchbruch gut 30 Sekunden zum Eingreifen (vorher 7 bis 15, gemessen mit tests/check_nights.gd).
const MAX_DPS := 15.0
const BURST := 45.0   # ein einzelner schwerer Hieb zählt noch ganz
var _soak := BURST


func take_damage(amount: float) -> void:
	amount = minf(amount, _soak)
	_soak -= amount
	if amount > 0.0:
		super(amount)


## Die Offenbarung: das Feuer schlägt grün hoch, Runen steigen um den Stamm auf, ringsum wird es dunkel,
## und aus dem Maul schweben die Baupläne als leuchtende Geisterbilder.
func vision(ids: Array) -> void:
	vision_t = 7.0
	var at := global_position
	Sfx.play("whisper", at + Vector3.UP * 3.0, 2.0)
	Sfx.play("roar", at + Vector3.UP * 4.0, -4.0)
	Sfx.play("fire_whoosh", at, 2.0)
	FxLib.burst(world, at + Vector3.UP * 0.8, SPIRIT, 60, 5.0, 0.1)
	if world.fire_light:
		var l: OmniLight3D = world.fire_light
		var lt := create_tween()
		lt.tween_property(l, "light_color", SPIRIT, 0.4)
		lt.tween_interval(5.6)
		lt.tween_property(l, "light_color", Color(1, 0.6, 0.25), 1.2)
	var pyre: Node = get_parent().get_node("Campfire")   # das Feuer wird grün
	var ft := create_tween()
	ft.tween_method(pyre.set_spirit, 0.0, 1.0, 0.5)
	ft.tween_interval(5.2)
	ft.tween_method(pyre.set_spirit, 1.0, 0.0, 1.2)
	for i in 14:
		var r := _glow(0.32, Color(SPIRIT, 0.0), _rune(i))
		add_child(r)
		var a0 := TAU * i / 14.0
		var tw := create_tween()
		tw.tween_method(func(k: float):
			var a := a0 + k * 4.0
			r.position = Vector3(cos(a) * 1.7, 0.4 + k * 4.8, sin(a) * 1.7)
			r.modulate.a = sin(k * PI), 0.0, 1.0, 4.5).set_delay(i * 0.16)
		tw.tween_callback(r.queue_free)
	if not _near(22.0):
		return
	var p: Node3D = world.player
	p.shake = maxf(p.shake, 0.5)
	_darken()
	var dir := p.global_position - at
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.BACK
	var show := ids.slice(0, 5)
	for i in show.size():
		_ghost(show[i], at + dir * 2.2 + dir.cross(Vector3.UP) * (i - (show.size() - 1) / 2.0) * 0.95 + Vector3.UP * 2.3, at + Vector3(0, 3.1, 1.0), 0.8 + i * 0.35)


## Ein Bauplan als Geisterbild: kommt aus dem Maul, dreht sich vor dem Spieler, zerfällt zu Funken.
func _ghost(id: String, to: Vector3, from: Vector3, delay: float) -> void:
	var bp: Dictionary = Game.BLUEPRINTS[id]
	var n := Node3D.new()
	world.add_child(n)
	n.global_position = from
	n.scale = Vector3.ONE * 0.01
	if bp.has("item"):
		var icon: Texture2D = HudScript.model_icon(bp.item)
		n.add_child(_glow(0.75, Color(0.8, 1.0, 0.8), icon) if icon else _glow(0.6, SPIRIT, _rune(id.length())))
	else:
		var v: Node3D = world.make_visual(id)
		var gm := StandardMaterial3D.new()   # grüner Geisterschein über dem echten Modell
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.albedo_color = Color(SPIRIT, 0.22)
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			mi.material_overlay = gm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.scale = Vector3.ONE * 0.62 / maxf(1.0, world.BIG.get(id, world.PLOTS[id].size if id in world.PLOTS else 1))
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


## Es wird dunkel ringsum: Rand des Bildes schwarzgrün, unter dem HUD.
func _darken() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item; uniform float k = 0.0;
void fragment() { float d = length(UV - vec2(0.5)) * 1.5; COLOR = vec4(0.0, 0.03, 0.015, k * smoothstep(0.15, 0.95, d + 0.05 * sin(TIME * 4.0))); }"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("k", 0.0)
	r.material = m
	layer.add_child(r)
	var tw := layer.create_tween()
	tw.tween_property(m, "shader_parameter/k", 0.93, 0.7).from(0.0)
	tw.tween_interval(4.8)
	tw.tween_property(m, "shader_parameter/k", 0.0, 1.5)
	tw.tween_callback(layer.queue_free)


static var _runes := {}


## Rune: ein Stab mit zwei, drei Ästen, je Nummer anders.
static func _rune(i: int) -> Texture2D:
	i %= 7
	if not _runes.has(i):
		var img := Image.create(32, 48, false, Image.FORMAT_RGBA8)
		var strokes := [[Vector2(10, 4), Vector2(10, 44)]]
		strokes.append_array([
			[[Vector2(10, 6), Vector2(26, 18)], [Vector2(10, 18), Vector2(26, 30)]],
			[[Vector2(10, 14), Vector2(24, 24)], [Vector2(24, 24), Vector2(10, 34)]],
			[[Vector2(10, 4), Vector2(24, 14)], [Vector2(24, 14), Vector2(24, 44)]],
			[[Vector2(24, 4), Vector2(24, 44)], [Vector2(10, 16), Vector2(24, 30)]],
			[[Vector2(10, 24), Vector2(26, 6)], [Vector2(10, 24), Vector2(26, 42)]],
			[[Vector2(2, 16), Vector2(24, 32)], [Vector2(2, 32), Vector2(24, 16)]],
			[[Vector2(10, 4), Vector2(26, 16)], [Vector2(26, 16), Vector2(10, 26)], [Vector2(10, 26), Vector2(28, 44)]]][i])
		for s in strokes:
			for q in 61:
				var p: Vector2 = s[0].lerp(s[1], q / 60.0)
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						img.set_pixel(clampi(int(p.x) + dx, 0, 31), clampi(int(p.y) + dy, 0, 47), Color.WHITE)
		_runes[i] = ImageTexture.create_from_image(img)
	return _runes[i]


## Fällt es, birst es in Glut und versinkt.
func _fall() -> void:
	Sfx.play("roar", global_position + Vector3.UP * 4.0, 4.0)
	for i in 4:
		FxLib.burst(world, global_position + Vector3.UP * (0.8 + i * 1.3), EMBER, 40, 5.0, 0.1)
	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y - HEIGHT, 2.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(self, "rotation:z", 0.25, 2.5)
