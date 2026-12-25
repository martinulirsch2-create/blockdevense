extends StaticBody3D
## Handelskarawane: kommt an manchen Tagen (world.caravan_comes) von einem Rand der Welt (Schneeland im Norden oder Wüste im Süden)
## auf einem von drei festen Wegen durch die Wiesen (mit Abstand zum Lager), rastet tagsüber dort und zieht abends weiter.
## Ihr Weg hängt nur von Tag und Uhrzeit ab (world.caravan_plan): im Mehrspieler sieht jeder dieselbe Karawane,
## ohne dass etwas übertragen wird. Sie verkauft Waren ihrer Heimat und kauft, was am Ziel gebraucht wird.

const AnimUtil := preload("res://scripts/anim_util.gd")
const T_START := 6.0     # bricht am Rand auf
const T_ARRIVE := 11.0   # rastet in der Wiese
const T_LEAVE := 17.0    # zieht weiter
const T_END := 22.0      # verschwindet am anderen Rand
const KINDS := {
	"north": {"name": "Northern Caravan", "from": "from the snowlands", "cloth": Color(0.85, 0.86, 0.9)},
	"south": {"name": "Desert Caravan", "from": "from the desert", "cloth": Color(0.8, 0.3, 0.18)},
}
## Ware je Strecke (world.caravan_plan "road"): sell = was sie verkauft, buy = was sie ankauft (Preis je Stück).
const ROADS := {
	"snow": {"sell": {"hide": 12.0, "fur_vest": 90.0, "fur_boots": 55.0, "silver_ore": 24.0, "iron_ore": 10.0, "feather": 4.0, "ring_frost": 900.0},
		"buy": {"wool": 6.0, "bread": 3.0, "cooked_meat": 3.5, "wheat": 1.6, "wood": 0.5, "pitch": 7.0, "copper_bar": 11.0}},
	"meadow": {"sell": {"seed_wheat": 3.0, "sapling": 6.0, "plank": 5.0, "nail": 6.0, "feather_arrow": 4.0, "bucket": 18.0, "copper_helmet": 75.0, "ring_hearth": 800.0},
		"buy": {"egg": 1.8, "fish": 2.5, "potato": 1.2, "carrot": 1.2, "mushroom": 1.5, "stone_brick": 1.2, "iron": 7.0}},
	"desert": {"sell": {"pitch": 18.0, "copper_bar": 26.0, "copper_ore": 10.0, "seed_potato": 4.0, "seed_carrot": 4.0, "ring_oasis": 850.0},
		"buy": {"silver_ore": 9.0, "silver_bar": 26.0, "hide": 5.0, "cooked_fish": 4.0, "wood": 0.5, "water_bucket": 3.0}},
}

## Kauft jede Karawane an; ROADS "buy" zahlt für das, was am Ziel gefragt ist, mehr. Immer weniger als irgendein Verkaufspreis.
const BUY_ALL := {
	"stone_brick": 0.9, "stone": 0.8, "cobble": 0.25, "pebble": 0.15, "stone_ball": 1.0, "stone_tip": 0.25, "dirt": 0.3, "coal": 1.5,
	"wood": 0.5, "plank": 0.9, "beam": 2.0, "stick": 0.12, "sapling": 1.0, "pitch": 5.0, "nail": 1.8,
	"iron": 6.0, "iron_ore": 2.5, "copper_ore": 3.0, "copper_bar": 9.0, "silver_ore": 7.0, "silver_bar": 20.0, "crystal": 6.0,
	"wheat": 1.0, "potato": 1.0, "carrot": 1.0, "mushroom": 1.0, "egg": 1.2, "fish": 1.5, "meat": 1.5, "wool": 4.0, "hide": 3.5, "feather": 1.0,
	"bread": 3.0, "baked_potato": 2.0, "mushroom_soup": 2.5, "heal_potion": 5.0, "mana_potion": 12.0, "cooked_fish": 3.0, "cooked_meat": 3.0, "fried_egg": 1.8, "smoked_meat": 4.0, "smoked_fish": 4.0, "honey": 4.0, "wax": 2.5, "candle": 1.5, "flour": 1.2,
	"arrow": 0.35, "feather_arrow": 1.2, "silver_arrow": 5.0,
	"fur_boots": 16.0, "fur_vest": 32.0, "fur_helmet": 12.0, "fur_legs": 24.0,
	"copper_boots": 38.0, "copper_helmet": 38.0, "copper_legs": 57.0, "copper_armor": 57.0,
	"iron_boots": 40.0, "iron_helmet": 53.0, "iron_legs": 80.0, "armor": 105.0,
	"iron_axe": 42.0, "iron_pickaxe": 42.0, "iron_sword": 66.0, "silver_sword": 100.0, "bow": 6.0,
}

var kind := "north"
var plan := {}
var BASE := {}   # Ankaufspreise (so heißt das Feld auch beim Rohstoffhändler: das HUD liest es)
var title := ""
var anims: Array = []
var hud: Node
const HOLD_FOR_PLAYER := false   # früher: hielt unterwegs an, wenn ein Spieler daneben stand
var held := 0.0   # Stunden, die sie für den Spieler angehalten hat
var _rest := 0.0
var _last_h := -1.0


func setup(p: Dictionary) -> void:
	plan = p
	kind = p.kind
	BASE = BUY_ALL.merged(ROADS[p.get("road", "meadow")].buy, true)
	title = KINDS[kind].name


const MODEL := "res://assets/models/caravan_rig.glb"   # Planwagen mit zwei Pferden (Räder Wheel0..3)
var wheels: Array[Node3D] = []
var horses: AnimationPlayer
var _last_pos := Vector3.INF


func _ready() -> void:
	var has_model := ResourceLoader.exists(MODEL)
	if has_model:
		var m: Node3D = load(MODEL).instantiate()
		add_child(m)
		for w in m.find_children("Wheel*", "Node3D", true, false):
			if not w is MeshInstance3D:
				wheels.append(w)
		var aps := m.find_children("*", "AnimationPlayer", true, false)
		if not aps.is_empty():
			horses = aps[0]
			for a in ["walk", "idle"]:
				if horses.has_animation(a):
					horses.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	else:
		_old_cart()
	var lead: Node3D = load("res://assets/models/trader.glb").instantiate()
	lead.position = Vector3(1.9, 0, 1.6) if has_model else Vector3(0, 0, 1.7)
	add_child(lead)
	anims.append(AnimUtil.setup(lead, "worker"))
	for s in [-1.0, 1.0]:   # zwei Begleiter
		var g: Node3D = load("res://assets/models/worker_knight.glb").instantiate()
		g.position = Vector3(2.1 * s, 0, -2.2) if has_model else Vector3(1.3 * s, 0, -1.6)
		add_child(g)
		anims.append(AnimUtil.setup(g, "worker"))
	_finish(has_model)


## Alter Wagen aus Grundformen (falls das Modell fehlt).
func _old_cart() -> void:
	var wood := Color(0.42, 0.28, 0.14)
	var cloth: Color = KINDS[kind].cloth
	add_child(_box(Vector3(1.3, 0.5, 2.2), wood, Vector3(0, 0.8, -0.6)))   # Wagenkasten
	add_child(_box(Vector3(1.4, 0.08, 2.3), wood.darkened(0.2), Vector3(0, 1.06, -0.6)))   # Kastenrand
	for s in [-1.0, 1.0]:
		for z in [-1.35, 0.15]:
			var wh := MeshInstance3D.new()   # vier Räder, außen am Kasten
			var cy := CylinderMesh.new()
			cy.top_radius = 0.5
			cy.bottom_radius = 0.5
			cy.height = 0.1
			cy.radial_segments = 14
			wh.mesh = cy
			wh.material_override = _mat(wood.darkened(0.35))
			wh.rotation.z = PI / 2
			wh.position = Vector3(0.78 * s, 0.5, z)
			add_child(wh)
			add_child(_box(Vector3(0.14, 0.16, 0.16), Color(0.25, 0.25, 0.27), Vector3(0.85 * s, 0.5, z)))   # Nabe
	var cover := MeshInstance3D.new()   # gewölbte Plane: halber Zylinder über der Ladung
	var cc := CylinderMesh.new()
	cc.top_radius = 0.66
	cc.bottom_radius = 0.66
	cc.height = 2.0
	cc.radial_segments = 16
	cover.mesh = cc
	cover.material_override = _mat(cloth)
	cover.rotation.x = PI / 2
	cover.scale = Vector3(1.0, 1.0, 0.95)
	cover.position = Vector3(0, 1.1, -0.7)
	add_child(cover)
	for z in [-1.6, -0.7, 0.2]:   # Spriegel (Holzbögen) über der Plane
		var rib := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.66
		tor.outer_radius = 0.72
		tor.rings = 16
		rib.mesh = tor
		rib.material_override = _mat(wood.darkened(0.25))
		rib.rotation.z = PI / 2
		rib.position = Vector3(0, 1.1, z)
		add_child(rib)
	for k in 2:   # Fässer hinten
		var fa := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = 0.2
		fc.bottom_radius = 0.2
		fc.height = 0.45
		fa.mesh = fc
		fa.material_override = _mat(wood.lightened(0.12))
		fa.position = Vector3(-0.3 + k * 0.6, 1.3, 0.35)
		add_child(fa)
	add_child(_box(Vector3(0.08, 0.08, 1.2), wood, Vector3(0, 0.6, 1.0)))   # Deichsel


func _finish(has_model: bool) -> void:
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.004
	label.outline_size = 10
	label.add_to_group("name_tags")   # nur beim Hinschauen (world._name_tags)
	label.set_meta("wide", 1.6)
	label.modulate = Color(1.0, 0.85, 0.45)
	label.position.y = 4.4 if has_model else 2.6
	add_child(label)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.6, 7.2) if has_model else Vector3(1.6, 1.9, 4.2)
	cs.shape = box
	cs.position = Vector3(0, 1.3, 0.0) if has_model else Vector3(0, 0.95, 0.1)
	add_child(cs)
	_place(true)


## Punkt auf der Straße zur Uhrzeit h (Rand → Rastplatz → anderer Rand), ob sie gerade zieht, und Blickrichtung.
func spot(h: float) -> Array:
	h -= held
	if h < T_ARRIVE:
		return _along(plan.p1, clampf((h - T_START) / (T_ARRIVE - T_START), 0.0, 1.0)) + [true]
	if h < T_LEAVE:
		return _along(plan.p1, 1.0) + [false]
	return _along(plan.p2, clampf((h - T_LEAVE) / (T_END - T_LEAVE), 0.0, 1.0)) + [true]


## [Punkt, Richtung] bei Anteil f der Länge des Linienzugs.
func _along(pl: PackedVector2Array, f: float) -> Array:
	var total := 0.0
	for k in pl.size() - 1:
		total += pl[k].distance_to(pl[k + 1])
	var want := total * f
	for k in pl.size() - 1:
		var ln := pl[k].distance_to(pl[k + 1])
		if want <= ln or k == pl.size() - 2:
			return [pl[k].lerp(pl[k + 1], clampf(want / maxf(ln, 0.001), 0.0, 1.0)), pl[k + 1] - pl[k]]
		want -= ln
	return [pl[-1], Vector2.ZERO]


func _place(snap: bool) -> void:
	var w := get_parent()
	var s := spot(w.hour)
	var p: Vector2 = s[0]
	var y: float = maxf(maxf(w.ground_y(p.x, p.y), w.water_level(p.x, p.y)), w.bridge_y(p.x, p.y))
	var target := Vector3(p.x, y, p.y)
	global_position = target if snap else global_position.lerp(target, 0.5)
	var d: Vector2 = s[1]
	if d.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.y), 1.0 if snap else 0.1)
	for ap in anims:
		AnimUtil.loop(ap, "walk" if s[2] else "idle")
	if horses and visible:
		var want := "walk" if s[2] else "idle"
		if horses.current_animation != want and horses.has_animation(want):
			horses.play(want, 0.3)
	if _last_pos != Vector3.INF and not wheels.is_empty():   # Räder rollen mit der gefahrenen Strecke
		var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
		for wh in wheels:
			wh.rotation.x += moved / 0.7
	_last_pos = global_position


func _process(_delta: float) -> void:
	var pl = get_parent().player
	var near: bool = pl == null or pl.global_position.distance_squared_to(global_position) < 140.0 * 140.0
	visible = near
	for ap in anims:
		if ap:
			ap.active = near   # weit weg: keine Animation, kein Zeichnen
	if horses:
		horses.active = near
	# Unterwegs hält sie an, solange ein Spieler direkt dabei steht (dann kann man handeln), und holt die Zeit nicht auf.
	# shortcut: nur der eigene Spieler zählt, im Mehrspieler kann sie bei anderen kurz anders stehen
	var h: float = get_parent().hour
	if HOLD_FOR_PLAYER and _last_h >= 0.0 and h >= _last_h and pl and pl.global_position.distance_squared_to(global_position) < 7.0 * 7.0 and spot(h)[2]:
		held += h - _last_h
	_last_h = h
	_place(false)


func get_prompt() -> String:
	if spot(get_parent().hour)[2]:
		return "%s – travelling, only trades at the rest stop (%d–%d o'clock)" % [title, int(T_ARRIVE), int(T_LEAVE)]
	return "[E] Trade with the %s (%s)" % [title, KINDS[kind].from]


func interact(p: Node) -> void:
	if spot(get_parent().hour)[2]:
		return   # fährt gerade: kein Handel
	hud = p.hud
	p.hud.open_trade(self)


## Ankauf: feste Preise (die Karawane zieht weiter, ihr Preis sinkt nicht).
func price(id: String) -> float:
	return BASE.get(id, 0.0)


func sell(id: String, n: int) -> int:
	n = mini(n, Game.count(id))
	if n <= 0 or not BASE.has(id):
		return 0
	Game.remove_items({id: n})
	_rest += price(id) * n   # wie trader.gd
	var gold := floori(_rest + 0.0001)
	_rest -= gold
	Game.add_money(gold)
	Sfx.ui("coin" if gold > 0 else "ui_click", -4.0)
	return gold


## Was sie verkauft: Ware -> Preis je Stück.
func wares() -> Dictionary:
	return ROADS[plan.get("road", "meadow")].sell


func buy(id: String, n: int) -> bool:
	var cost := ceili(wares().get(id, 0.0) * n)
	if cost <= 0 or Game.money < cost or not Game.has_room(id):
		return false
	Game.add_money(-cost)
	Game.add_item(id, n)
	Sfx.ui("coin", -4.0)
	return true


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _box(size: Vector3, c: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c)
	mi.position = pos
	return mi
