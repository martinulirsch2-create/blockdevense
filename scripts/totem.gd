extends "res://scripts/npc.gd"
## Das Totem in der Dorfmitte: lockt die Monster an, muss verteidigt werden (fällt es, ist das Spiel verloren)
## und verrät gegen Opfergaben die Baupläne. Aufträge wie bei den früheren Lagerfiguren (npc.gd).

const FxLib := preload("res://scripts/fx.gd")
const TorchFlame := preload("res://scripts/torch_flame.gd")
const HudScript := preload("res://scripts/hud.gd")
const Growth := preload("res://scripts/totem_growth.gd")
const HP := 500.0
const K := 0.86           # Maßstab: Modell ist 6 m hoch (Steinsäule mit Gesicht und Moos, tools/make_moss_totem.py)
const FOOT := -0.06      # steckt so tief im Boden
const HEIGHT := 6.0 * K + FOOT
const EMBER := Color(1.0, 0.42, 0.1)
const SPIRIT := Color(0.35, 1.0, 0.45)
## Nur wenige Aufträge, und als Lohn nur, was man in die Hand nimmt oder isst. Bauwerke erforscht man am Forschungstisch
## (Game.WORKSHOP_TREE); einzige Ausnahme: Werkbank und Forschungstisch selbst, sonst käme man nicht dorthin.
## Die ersten Game.INTRO_TOTEM Aufträge sind die Einleitung, danach gibt es Erfahrung.
const QUESTS := [
	{
		"intro": "So... you have found me, little one. They come for me, every night. Keep me standing, and I will tell you what the dead knew. Bring me 10 wood.",
		"need": {"wood": 10},
		"reward": {"gold": 20, "blueprint": ["bread", "baked_potato", "cooked_meat", "axe", "pickaxe"]},
		"thanks": "Mmmh... good wood. The dead remember hunger, and stone bound to wood with sinew. Axe and pickaxe – you will need a workbench for both. Ask me for it.",
	},
	{
		"intro": "Hands alone build nothing that lasts. Lay 5 stone and 3 sticks at my feet.",
		"need": {"stone": 5, "stick": 3},
		"reward": {"gold": 20, "blueprint": ["workbench", "research_table"]},
		"thanks": "Look into my eyes: a workbench, and a table to think at. Whatever you want to build, you will find out there yourself – palisades and spikes first, if you are clever.",
	},
	{
		"intro": "They will have claws. You have nothing. 14 wood and 7 sticks.",
		"need": {"wood": 14, "stick": 7},
		"reward": {"gold": 20, "blueprint": ["sword", "bow", "arrows", "feather_arrows", "fishing_rod", "cooked_fish"]},
		"thanks": "A blade of hard oak, a bow and arrows. Aim for the eyes. I always did. And a rod, for the quiet hours. There are few.",
	},
	{
		"intro": "Two nights, and I still stand. You amuse me. 30 stone, 6 iron and 4 hides.",
		"need": {"stone": 30, "iron": 6, "hide": 4},
		"reward": {"item": "copper_armor", "gold": 180},
		"thanks": "Take this breastplate – its owner no longer needs it.",
		"requires_waves": 2,
	},
	{
		"intro": "Something large is coming. A feast before the slaughter: 6 cooked meat, 4 bread and 10 feather arrows.",
		"need": {"cooked_meat": 6, "bread": 4, "feather_arrow": 10},
		"reward": {"item": "ring_guard", "gold": 300},
		"thanks": "Good. This ring sat on a king's finger, until I swallowed the hand. I have nothing more to give. Now you are the thing they fear in the night.",
		"requires_waves": 4,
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
var flare_t := 0.0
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
	var model: Node3D = load("res://assets/models/moss_totem.glb").instantiate()
	world.mossy(model, 0.5)
	var moos := StandardMaterial3D.new()
	moos.albedo_texture = preload("res://assets/ground/moss_c.webp")
	moos.albedo_color = Color(1.25, 1.3, 0.9)
	moos.normal_enabled = true
	moos.normal_texture = preload("res://assets/ground/moss_n.webp")
	moos.normal_scale = 1.6
	moos.roughness = 1.0
	moos.uv1_triplanar = true
	moos.uv1_scale = Vector3.ONE * 0.9
	(model.find_child("Moos*", true, false) as MeshInstance3D).material_override = moos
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
	for x in [-0.37, 0.37]:
		var e := _glow(0.34, EMBER)
		e.position = Vector3(x * K, 5.0 * K + FOOT, 0.68 * K)
		add_child(e)
		eyes.append(e)
	eye_light = OmniLight3D.new()
	eye_light.light_color = EMBER
	eye_light.omni_range = 7.0
	eye_light.position = Vector3(0, 0.74 * HEIGHT, 1.5)
	add_child(eye_light)
	_make_pile()
	var gr := Growth.new()
	gr.totem = self
	gr.name = "Growth"
	add_child(gr)


## Mitternacht, das Horn: die Augen flammen auf (bei jedem Spieler selbst).
func flare() -> void:
	flare_t = 9.0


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
	if flare_t > 0.0:   # das Horn: die Augen lodern auf und werfen ihr Licht übers Dorf
		flare_t = maxf(0.0, flare_t - delta)
		var f := smoothstep(0.0, 4.0, flare_t) * smoothstep(9.0, 8.2, flare_t)
		for e in eyes:
			e.scale = Vector3.ONE * (1.0 + 1.1 * f)
		eye_light.light_energy += 5.0 * f
		eye_light.omni_range = 7.0 + 13.0 * f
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
			Sfx.play("totem_hum", global_position + Vector3.UP * 3.0, -9.0)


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
		Sfx.play("totem_hum", global_position + Vector3.UP * 3.0, 0.0)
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
	elif first and talked:   # es erwacht: Augen leuchten auf, tiefes Summen
		vision_t = 1.6
		Sfx.play("totem_hum", global_position + Vector3.UP * 3.0, 0.0)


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
	Sfx.play("totem_hum" if curse else "totem_gift", at + Vector3.UP * 3.0, 0.0)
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


## Die Offenbarung: grünes Licht, Runen steigen um den Stamm auf, ringsum wird es dunkel,
## und aus dem Maul schweben die Baupläne als leuchtende Geisterbilder.
func vision(ids: Array) -> void:
	vision_t = 7.0
	var at := global_position
	Sfx.play("totem_gift", at + Vector3.UP * 3.0, 1.0)
	FxLib.burst(world, at + Vector3.UP * 0.8, SPIRIT, 60, 5.0, 0.1)
	if world.fire_light:
		var l: OmniLight3D = world.fire_light
		var lt := create_tween()
		lt.tween_property(l, "light_color", SPIRIT, 0.4)
		lt.tween_interval(5.6)
		lt.tween_property(l, "light_color", world.TOTEM_GLOW, 1.2)
	var pyre: Node = get_parent().get_node("Campfire")   # das Licht wird grün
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


## Fällt es, bröckelt Moos und Stein, und es versinkt.
func _fall() -> void:
	Sfx.play("totem_sad", global_position + Vector3.UP * 4.0, 4.0)
	for i in 4:
		FxLib.burst(world, global_position + Vector3.UP * (0.8 + i * 1.3), Color(0.34, 0.42, 0.24), 40, 5.0, 0.1)
	var tw := create_tween()
	tw.tween_property(self, "position:y", position.y - HEIGHT, 2.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(self, "rotation:z", 0.25, 2.5)
