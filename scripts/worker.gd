extends CharacterBody3D
## Gekaufter Arbeiter. Werte 1-10: Genauigkeit (Geschütz), Geschwindigkeit
## (Laufen), Holz, Stein, Anbau (Arbeitstempo im jeweiligen Beruf).
## Neue Arbeiter warten ohne Beruf an ihrem eigenen Platz am Lagerfeuer.
## E am Arbeiter (oder Klick in der Arbeiterübersicht G): Beruf, Ausrüstung und Tasche.
## Ausrüstung: Kopf, Brust, Beine, Füße (Rüstung), Werkzeug und Waffe.
## Tasche: Samen, Setzlinge, Pfeile usw. – Bauern säen nur mit Samen aus der Tasche
## und holen sich welche aus dem Werkstofflager.
## Ertrag tragen sie ins Werkstofflager (ohne Lager: zum Lagerfeuer).
## Schützen holen erst Munition, wenn die Kiste ihres Geschützes leer ist – nur aus dem großen
## Munitionslager; Munition in ihrer Tasche legen sie selbst in die Kiste. Wege werden geplant (A*), Mauern über Leitern erklommen.

const AnimUtil := preload("res://scripts/anim_util.gd")
const FxLib := preload("res://scripts/fx.gd")
const Inv := preload("res://scripts/inv.gd")
## Werkstatt-Takt: bei Handwerk 5 genau CRAFT_PER_MIN fertige Stücke pro Minute (je Punkt Handwerk ±4 %).
const CRAFT_PER_MIN := 5.0
static func _craft_rate(out: int, skill: int) -> float:
	return CRAFT_PER_MIN / (60.0 * out) * (0.8 + skill * 0.04)


const JOBS := ["", "wood", "stone", "farm", "hunt", "fish", "cook", "ballista", "warrior", "archer", "saw", "mason", "fletch", "coal", "smelt", "craft", "healer", "bake", "smoke", "bees"]   # Pechsammler ausgeblendet (Code bleibt)
const JOB_NAMES := {"": "idle", "wood": "Lumberjack", "stone": "Miner", "farm": "Farmer", "hunt": "Hunter", "fish": "Fisher", "cook": "Cook", "ballista": "Marksman", "pitch": "Pitch Collector", "warrior": "Warrior", "archer": "Archer", "saw": "Carpenter", "mason": "Stonemason", "fletch": "Fletcher", "coal": "Charcoal Burner", "smelt": "Founder", "craft": "Craftsman", "healer": "Healer", "bake": "Baker", "smoke": "Smoker", "bees": "Beekeeper"}
## Produktionsberufe: Rohstoff aus dem Werkstofflager holen, im Gebäude verarbeiten, Ware zurückbringen.
## [Rohstoff, Menge je Durchgang, Ware, Menge, Gebäude, Fertigkeit]
const PROD := {"saw": "sawmill", "mason": "stonemason", "fletch": "arrow_workshop", "coal": "charcoal_kiln", "smelt": "foundry", "bake": "windmill", "smoke": "smokehouse", "bees": "beehives"}   # Beruf -> Gebäude (alle üben "Handwerk")
const HAULERS := ["bake", "smoke", "bees"]   # ihr Gebäude arbeitet selbst (works.gd): sie bringen Rohware und holen die Ware
const HAUL_MIN := {"bake": 6, "smoke": 4, "bees": 3}   # so viel fertige Ware lohnt den Weg


## Beruf zu einem Gebäude (die Wassermühle hat denselben Bäcker wie die Windmühle), null = keiner.
static func job_for(site_id: String) -> Variant:
	return PROD.find_key("windmill" if site_id == "watermill" else site_id)


## Produktionsarten je Gebäude (Tabelle "Wirtschaftsgebäude"): [Schlüssel, Name, Zutaten, Ergebnis]; ein Zyklus dauert bei Handwerk 5 eine Minute.
## Die gewählte Art steht als Meta "akind" am Gebäude (Name aus der Zeit, als nur die Pfeilmanufaktur umschaltbar war).
const RECIPES := {
	# Sägewerk und Steinmetz holen gut doppelt so viel heraus wie die Handarbeit (Stöcke und Kiesel: 1 -> 7 statt 1 -> 3)
	"sawmill": [["plank", "Planks", {"wood": 4}, {"plank": 3}], ["stick", "Sticks", {"wood": 1}, {"stick": 7}], ["beam", "Beams", {"wood": 2}, {"beam": 1}]],
	"stonemason": [["stone_brick", "Stone Block", {"stone": 4}, {"stone_brick": 3}], ["stone_tip", "Stone Tips", {"stone": 1}, {"stone_tip": 7}], ["cobble", "Cobblestone", {"stone": 1}, {"cobble": 5}], ["pebble", "Pebbles", {"stone": 1}, {"pebble": 7}]],
	"arrow_workshop": [["arrow", "Pebble Arrow", {"pebble": 3, "stick": 3}, {"arrow": 6}], ["feather_arrow", "Feather Arrow", {"stick": 3, "stone_tip": 3, "feather": 3}, {"feather_arrow": 6}],
		["silver_arrow", "Silver Arrow", {"stick": 3, "silver_bar": 3, "feather": 3}, {"silver_arrow": 6}]],
	"charcoal_kiln": [["coal", "Coal", {"wood": 2}, {"coal": 1}]],
	"foundry": [["iron", "Iron", {"iron_ore": 2, "coal": 2}, {"iron": 1}], ["copper_bar", "Copper", {"copper_ore": 2, "coal": 2}, {"copper_bar": 1}], ["silver_bar", "Silver", {"silver_ore": 2, "coal": 2}, {"silver_bar": 1}]],
}
const CYCLE_S := 30.0   # Sekunden je Zyklus bei Handwerk 5 (war 60)
const AMMO := ["arrow", "feather_arrow", "silver_arrow"]


## Produktionsarten, die an diesem Gebäude wählbar sind.
static func recipes_for(site_id: String) -> Array:
	return RECIPES.get(site_id, []).filter(func(r): return r[0] != "beam" or "beam" in Game.blueprints)   # Balken erst nach der Forschung


## Eingestellte Produktionsart eines Gebäudes (unbekannt/alt, z. B. "auto": die erste).
static func recipe_of(site: Node) -> Array:
	var rs := recipes_for(site.id)
	if rs.is_empty():
		return []
	var k: String = site.get_meta("akind", "")
	for r in rs:
		if r[0] == k:
			return r
	return rs[0]
## Pfeilart der Manufaktur (Meta "akind" am Gebäude, mit [E] umschalten): auto = Federpfeile, wenn Federn da sind
const ARROW_KINDS := ["auto", "arrow", "feather_arrow"]
const JOB_LOCK_H := 72.0   # nach einer Berufsvergabe 3 Spieltage kein Wechsel
const WARRIOR_AGGRO := 13.0   # so weit sieht ein Krieger Gegner (um sich und um den Spieler)
const WORK_RADIUS := {"hunt": 150.0, "wood": 60.0, "stone": 70.0, "farm": 200.0, "ballista": 120.0, "fish": 200.0, "cook": 60.0, "bake": 60.0, "pitch": 260.0}
const PITCH_CARRY := 4   # so viel Pech passt in einen Eimer-Gang
## Werkzeuge, die zum Beruf passen (nur dann gibt es einen Werkzeugplatz)
const JOB_TOOLS := {"wood": ["hand_axe", "wood_axe", "axe", "iron_axe"], "stone": ["hand_axe", "wood_pickaxe", "pickaxe", "iron_pickaxe"], "farm": ["hoe"], "hunt": ["bow"], "fish": ["fishing_rod"], "pitch": ["bucket"]}
const ARMOR_SLOTS := ["head", "chest", "legs", "feet"]
const GROUPS := {"wood": "harvest_wood", "stone": "harvest_stone", "farm": "crops", "ballista": "ballistas"}
const CARRY_MAX := 20    # so viel trägt ein Arbeiter, dann geht er zum Lager (vorher 6)
const SEEDS := ["seed_wheat", "seed_potato", "seed_carrot"]
const FARM_JOBS := ["farm", "hunt"]   # brauchen einen Bauernhof
var tool_wear := 0   # Einsätze des angelegten Werkzeugs; bei Game.DURABILITY * TOOL_LIFE zerbricht es
const TOOL_LIFE := 4   # bei Arbeitern halten Werkzeuge so viel länger als beim Spieler
# Mitspieler: Tätigkeit und Antwort auf "warum arbeitest du nicht" kommen vom Host ("wsay")
var r_act := ""
var r_idle := ""
var _say_sent := ""
var _say_n := 0
const SEED_KEEP := 4   # so viele Samen je Sorte behält der Bauer, mehr bringt er ins Lager
var _resow := ""   # gerade geerntete Sorte: gleich wieder auf denselben Acker
const WorkPose := preload("res://scripts/work_pose.gd")

var worker_name := "Workers"
var stats := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5, "fight": 5, "craft": 5}
var job := ""
var job_t := -1000.0   # Spielstunde (Tag*24+Uhr) der letzten Berufsvergabe
var target: Node3D = null
var manning: Node = null
## Ausrüstung: je ein Gegenstand aus Game.GEAR (leer = "")
var gear := {"head": "", "chest": "", "legs": "", "feet": "", "tool": "", "weapon": ""}
var bag = Inv.new(6)       # Tasche: Samen, Setzlinge, Pfeile ...
var idle_spot := Vector3.ZERO   # eigener Warteplatz am Lagerfeuer
var errand := {}           # Botengang: {"from", "to", "id", "n", "stage"}
var fight_cd := 0.0
var gear_vis: Node3D
var bow_node: Node3D
var torch_node: Node3D   # Krieger tragen nachts eine Fackel in der linken Hand
var bow_arrow: Node3D
var work_t := 0.0
var stuck_t := 0.0
var mine_wp := Vector3.INF   # letzter Höhlen-Wegpunkt (zum Freisetzen, wenn er festhängt)
var unstuck_n := 0   # wie oft schon freigesetzt (für Tests)
var unstick := Vector3.ZERO   # kurzer Schritt zur Seite, wenn er festhängt
var unstick_t := 0.0
var ignore := {}        # Ziele, an die er nicht herankam: id -> Zeit bis wieder erlaubt
var gravity := 25.0
var model: Node3D
var anim: AnimationPlayer
var label: Label3D
var clock := 0.0
var MAX_HP: float:   # jeder Rang bringt Leben
	get: return 60.0 + rank() * RANK_HP
var hp := 60.0
var last_alert := -10000   # ms, Drosselung der Angriffswarnung
var carry := {}            # getragener Ertrag: Gegenstand -> Anzahl
var delivering := false
var store_full := false    # Werkstofflager voll: wartet mit seiner Last
var pose: Node             # Arbeitsbewegung (SkeletonModifier3D)
var tool_holder: Node3D    # Werkzeug in der rechten Hand
var farm_bucket: Node3D    # Eimer in der linken Hand (Bauer)
var tools := {}            # Beruf -> Werkzeugmodell
var bundle: Node3D         # Bündel auf dem Rücken beim Tragen
var skel: Skeleton3D
## Einsatzgebiet (Karte, M): {} = frei um das Lager, {"circle": Vector2, "r": float}
## = nur in diesem Kreis, {"mine": Index} = Steinquelle dieser Höhle, {"quarry": Index} = dieser Steinbruch.
var area := {}
# Wegfindung
var path: Array = []
var path_goal := Vector3(1e9, 0, 0)
var path_t := 0.0
var plan_at := 0.0      # wann zuletzt geplant
var plan_ms := 0         # so lange hat das gerechnet
var way_ok := true      # führt der Weg wirklich bis ans Ziel?
var no_way := false     # steht gerade, weil es keinen Weg gibt
var _rev := -1
var moving := false
var restock_t := 0.0
var ammo_check_t := 0.0
var _at_work := false   # steht am Arbeitsplatz (Ufer, Ofen)
var hunger := 100.0      # 100 = satt; hungrige Arbeiter werden langsam
var eat_check := 0.0
var xp := {}             # Übung je Wert: steigt der Wert um 1, wenn genug beisammen ist
# Mehrspieler: Arbeiter denken beim Host; Mitspieler sehen Abbilder und schicken Befehle hin
var net_id := 0
var puppet := false
var hat_hue := -1.0
var _p_pos := Vector3.ZERO
var _p_rot := 0.0
var _p_speed := 0.0
var _p_gear := ""
var _p_carry := ""
var _p_bag := ""
const HUNGER_RATE := 100.0 / 900.0   # in 15 Minuten hungrig (vorher 30: Bewohner essen jetzt doppelt so viel)
const THIRST_RATE := 100.0 / 900.0    # in 15 Minuten durstig
var bought := 0   # gekauft als Nummer n (0 = nicht gekauft, z. B. geschenkt)
const DEFENDER_JOBS := ["ballista", "warrior"]   # schlafen tagsüber, wachen nachts
const MOOD_W := {"Housing": 0.3, "Food": 0.25, "Water": 0.25, "Weather": 0.2}
var thirst := 100.0      # 100 = kein Durst
var water_q := 1.0       # Güte des letzten Wassers: Brunnen/Fass 1.0, See 0.7
var recent_food: Array = []   # die letzten Mahlzeiten (Abwechslung macht froh)
var _extras := {}
var _extras_t := 0.0
var drink_check := 0.0
var ditch_check := 0.0    # bis dahin keinen Graben versuchen (kam nicht hin)
var _at_home := false   # hat gerade abgeliefert: jetzt essen und trinken
var mood := 70.0         # Zufriedenheit 0..100 (Behausung, Essen, Wasser, Wetter)
var _mood_t := 0.0
var home: Node = null    # Hütte mit Schlafplatz
var _home_t := 0.0
var sleeping := 0        # 0 wach, 1 schläft in der Hütte, 2 schläft draußen
var _sleep_walk := 0.0
var _wake_t := 0.0
var unhappy_t := 0.0     # so lange schon sehr unzufrieden (ab LEAVE_AFTER geht er)
const FETCHERS := ["wood", "stone", "hunt", "fish", "farm"]   # schaffen Rohstoffe heim: essen und trinken nur nach dem Abliefern
const HOME_FED_AT := 60.0   # ... dafür schon früher: der nächste Gang nach Hause kann dauern
const STARVING := 5.0       # Notfall: dann lassen sie doch alles liegen
const CAMP_REACH := 3.3     # so nah an die Dorfmitte: davor steht das Totem mit seinem Holzstoß
const FED_AT := 30.0        # ab hier holen Arbeiter sich Essen/Trinken
const UNHAPPY_AT := 20.0    # erst darunter drücken Hunger/Durst die Zufriedenheit
const LEAVE_MOOD := 25.0
const LEAVE_AFTER := 300.0
var leaving := 0.0       # > 0: verlässt gerade das Lager


## Satt = etwas schneller, hungrig = langsamer (Laufen und Arbeiten).
func hunger_mult() -> float:
	if hunger <= 0.0:
		return 0.55
	if hunger < 25.0:
		return 0.8
	if hunger > 70.0:
		return 1.1
	return 1.0


## Leveln durch Tun: jede getane Arbeit übt den passenden Wert (bis 10).
func _train(stat: String, amount := 1.0) -> void:
	if not stats.has(stat) or stats[stat] >= 10:
		return
	xp[stat] = xp.get(stat, 0.0) + amount
	var need: float = 15.0 + stats[stat] * 10.0
	if xp[stat] >= need:
		xp[stat] -= need
		stats[stat] += 1


## Hungrig? Essen holen: aus dem Lebensmittellager (das Nahrhafteste zuerst), sonst aus dem Vorrat am Feuer.
## Darf er sich jetzt um sich kümmern? Holzfäller, Minenarbeiter usw. nur, wenn sie gerade Rohstoffe heimgebracht haben
## (_at_home) oder nichts zu tun ist – nicht mitten im Wald umkehren.
func _need_at() -> float:
	if not job in FETCHERS or _no_work():
		return FED_AT
	return HOME_FED_AT if _at_home else STARVING


func _no_work() -> bool:
	return target == null and carry.is_empty()


func _want_food() -> bool:
	if hunger >= _need_at() or not errand.is_empty() or clock < eat_check:
		return false
	eat_check = clock + 5.0
	var foods: Array = Game.EDIBLE.keys()
	foods.sort_custom(func(a, b): return Game.NUTRITION.get(a, 0.0) > Game.NUTRITION.get(b, 0.0))
	for f in foods:
		var fs := _store_with("food_storages", f)
		if fs:
			errand = {"kind": "eat", "from": fs, "to": null, "id": f, "n": 1, "stage": 0}
			return true
	for f in foods:
		if Game.count(f) > 0:
			errand = {"kind": "eat", "from": "camp", "to": null, "id": f, "n": 1, "stage": 0}
			return true
	return false


func _eat_errand(delta: float) -> void:
	var from = errand.from
	if not (from is String) and not is_instance_valid(from):
		errand = {}
		return
	var spot: Vector3 = Vector3(0, get_parent().CAMP_H, 0) if from is String else from.global_position
	if not _go(spot, CAMP_REACH if from is String else 1.7, delta):
		return
	var id: String = errand.id
	var ok := false
	if from is String:
		if Game.count(id) > 0:
			Game.remove_items({id: 1})
			ok = true
	else:
		ok = from.spare(id) > 0 and from.inv.take(id, 1) == 1
	if ok:
		recent_food.append(id)
		if recent_food.size() > 5:
			recent_food.pop_front()
		hunger = minf(100.0, hunger + Game.NUTRITION.get(id, 10.0) * 1.3)
		hp = minf(MAX_HP, hp + Game.EDIBLE.get(id, 5.0))
		eat_check = 0.0   # noch nicht satt: gleich weiteressen
		_update_label()
	errand = {}


func _ready() -> void:
	floor_max_angle = deg_to_rad(56.0)   # glattes Gelände: Rampen bis ~55° begehbar
	add_to_group("workers")
	collision_layer = 2   # Spieler läuft durch, kann ihn aber ansprechen
	collision_mask = 1
	_build_model()
	# Mütze in zufälliger Farbe, damit man die Arbeiter unterscheiden kann
	if hat_hue < 0.0:
		hat_hue = randf()
	var hat_col := Color.from_hsv(hat_hue, 0.6, 0.7)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = hat_col
	for part in [[Vector3(0.34, 0.08, 0.34), 1.72], [Vector3(0.22, 0.12, 0.22), 1.8]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		bm.material = hm
		mi.mesh = bm
		mi.position.y = part[1]
		mi.set_meta("hat", true)
		add_child(mi)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.6
	cs.shape = cap
	cs.position.y = 0.8
	add_child(cs)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 44
	label.pixel_size = 0.004
	label.outline_size = 10
	label.add_to_group("name_tags")   # nur beim Hinschauen (world._name_tags)
	label.position.y = 2.1
	add_child(label)
	_make_hp_bar()
	if idle_spot == Vector3.ZERO:
		idle_spot = global_position
	_refresh_gear()
	_update_label()


## Lebensbalken (grün) unter dem Namen: sichtbar, wenn er verletzt ist und der Spieler in der Nähe.
const BAR_W := 0.7
var hp_bar: Node3D
var _bar_mesh: QuadMesh
var _bar_t := 0


func _bar_mat(col: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false   # von Blöcken verdeckt
	m.render_priority = prio
	return m


func _make_hp_bar() -> void:
	hp_bar = Node3D.new()
	hp_bar.position.y = 1.95
	hp_bar.visible = false
	var bg := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(BAR_W + 0.06, 0.11)
	bg.mesh = bq
	bg.material_override = _bar_mat(Color(0.03, 0.05, 0.02, 0.85), 10)
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hp_bar.add_child(bg)
	var fill := MeshInstance3D.new()
	_bar_mesh = QuadMesh.new()
	_bar_mesh.size = Vector2(BAR_W, 0.06)
	fill.mesh = _bar_mesh
	fill.material_override = _bar_mat(Color(0.3, 0.85, 0.25), 11)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hp_bar.add_child(fill)
	add_child(hp_bar)


func _bar_tick() -> void:
	_bar_t += 1
	if hp_bar == null or _bar_t % 8 != 0:
		return
	var p = get_parent().get("player") if get_parent() else null
	var show: bool = p != null and is_instance_valid(p) and hp > 0 and hp < MAX_HP - 0.5 and visible and not sleeping in [1, 3] 		and global_position.distance_squared_to(p.global_position) < 18.0 * 18.0
	hp_bar.visible = show
	if show:
		var frac := clampf(hp / MAX_HP, 0.0, 1.0)
		_bar_mesh.size.x = maxf(BAR_W * frac, 0.001)
		_bar_mesh.center_offset.x = -BAR_W * 0.5 * (1.0 - frac)


func _update_label() -> void:
	_build_model()
	_show_rank()
	label.text = "%s · %s" % [worker_name, JOB_NAMES[job]]
	if tool_holder:
		for k in tools:
			tools[k].visible = k == job and not k in CRAFT_TOOLS
		if farm_bucket:
			farm_bucket.visible = job == "farm"
	var extra := []
	if hp < MAX_HP:
		extra.append("♥ %d" % maxi(0, ceili(hp)))
	if mood < 40.0:
		extra.append("☹ unhappy")
	if sleeping == 2:
		extra.append("Zzz")
	if not extra.is_empty():
		label.text += "\n" + "  ".join(PackedStringArray(extra))


func is_alive() -> bool:
	return hp > 0


## Schutz der Rüstung (0..1): Summe aller angelegten Teile.
func armor_value() -> float:
	return Game.armor_points_of(gear) * Game.ARMOR_PER_POINT


## Gegner greifen Arbeiter an (Schützen auf Geschützen besonders oft).
var fleeing := false
var fighting := false
var threat_t := 0.0   # > 0: kurz nach einem Treffer, achtet weiter auf Gegner


const FLEE_MSG_CD := 90.0
var _flee_msg_at := -1000.0
var _flee_turn := 0.0
var _flee_turn_t := 0.0


var _foe_seen: Node3D = null
var _foe_t := 0.0
var _flee_to := Vector3.INF
var _flee_to_t := 0.0
var _flee_shut := false   # zum Fluchtpunkt führt kein Weg


## Gegner in der Nähe: mit Waffe stellt er sich zum Kampf, ohne Waffe rennt er weg.
## Gibt true zurück, solange er damit beschäftigt ist.
func _defend(delta: float) -> bool:
	threat_t -= delta
	_foe_t -= delta
	if _foe_t <= 0.0 or _foe_seen != null and (not is_instance_valid(_foe_seen) or _foe_seen.hp <= 0):   # nicht in jedem Schritt alle Gegner durchgehen
		_foe_t = randf_range(0.12, 0.2)
		_foe_seen = null
		var fd := 11.0 if threat_t > 0.0 else 6.0
		for e in preload("res://scripts/foes.gd").awake(get_tree()):
			if e.hp <= 0 or absf(e.global_position.y - global_position.y) > 4.0:
				continue
			var d := global_position.distance_to(e.global_position)
			if d < fd:
				fd = d
				_foe_seen = e
	var foe := _foe_seen
	if foe == null:
		fleeing = false
		fighting = false
		return false
	if gear.weapon != "":
		fleeing = false
		fighting = true
		if _flat(foe.global_position) > 1.6:
			_go(foe.global_position, 1.5, delta)
		rotation.y = lerp_angle(rotation.y, atan2(foe.global_position.x - global_position.x, foe.global_position.z - global_position.z), 10 * delta)
		return true
	fighting = false
	if not fleeing:
		fleeing = true
		if clock - _flee_msg_at > FLEE_MSG_CD:   # nicht bei jedem kurzen Weglaufen melden
			_flee_msg_at = clock
			Game.notify_all("%s is under attack and flees!" % worker_name)
	var world := get_parent()
	var camp := Vector3(0, world.CAMP_H, 0)
	_flee_to_t -= delta
	if _flee_to_t > 0.0 and _flee_to != Vector3.INF and not _flee_shut and _flat(_flee_to) > 2.0:   # Fluchtpunkt kurz behalten: ein neuer in jedem Schritt hieß jedes Mal neue Wegsuche
		_go(_flee_to, 5.0 if _flee_to == camp else 1.0, delta, 3.0)
		_flee_shut = no_way
		return true
	_flee_to_t = 0.4
	var away: Vector3 = global_position - foe.global_position
	away.y = 0.0
	var goal: Vector3
	if camp.distance_to(foe.global_position) > camp.distance_to(global_position) + 2.0 and _flat(camp) > 5.5:
		goal = camp   # Gegner steht nicht zwischen ihm und dem Lager: heim
	else:
		if _flee_shut and clock > _flee_turn_t:   # kein Weg in diese Richtung: seitlich ausbrechen statt stehen bleiben
			_flee_turn_t = clock + 1.5
			_flee_turn = randf_range(0.8, 1.7) * (1.0 if randf() < 0.5 else -1.0)
		elif clock > _flee_turn_t + 1.5:
			_flee_turn = 0.0
		goal = global_position + away.normalized().rotated(Vector3.UP, _flee_turn) * 9.0
	_flee_to = goal
	_go(goal, 5.0 if goal == camp else 1.0, delta, 3.0)   # in der Mitte steht das Totem: bis davor
	_flee_shut = no_way
	return true


func take_damage(amount: float) -> void:
	if guest() > 0:
		amount *= 0.5   # Kettenhemd
	if hp <= 0 or puppet:
		return
	threat_t = 5.0
	if sleeping > 0:
		_wake()   # getroffen: aufwachen
	amount *= 1.0 - armor_value()   # Rüstung schützt
	hp -= amount
	_update_label()
	FxLib.burst(self, global_position + Vector3.UP * 1.1, Color(0.8, 0.1, 0.1), 5, 1.5, 0.05)
	if hp > 0:
		var now := Time.get_ticks_msec()
		if now - last_alert > 5000:
			last_alert = now
			Game.alert_all("⚠ %s (%s) is under attack!" % [worker_name, JOB_NAMES[job]])
		return
	# tot: Ausrüstung und Tasche fallen zu Boden
	if guest() > 0:
		gear.weapon = ""
	get_parent().drop_items(global_position + Vector3.UP * 0.6, _belongings())
	_release()
	_drop_target()
	target = null
	remove_from_group("workers")
	collision_layer = 0
	set_physics_process(false)
	if Net.active and net_id != 0:
		Net.send("wdie", [net_id])
	Game.announce("%s has fallen! Their belongings lie on the ground." % worker_name)
	var tw := create_tween()
	if anim and anim.has_animation("dead2") and randf() < 0.5:   # zweite Todesart: nach hinten umfallen
		AnimUtil.once(anim, "dead2")
	else:
		if anim:
			anim.stop()
		tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
	tw.tween_interval(20.0)
	tw.tween_callback(queue_free)


func get_prompt() -> String:
	if job in SQUAD:
		if guest() > 0:
			return "%s (%s) · [F] %s" % [worker_name, "King's Soldier" if int(stats.get("house", 0)) == 0 else "Ally", "follow" if hold else "stay here"]
		return "[E] %s (%s) · [F] %s" % [worker_name, JOB_NAMES[job], "follow" if hold else "stay here"]
	var s := "[E] %s (%s): inventory & job" % [worker_name, JOB_NAMES[job]]
	if idle_reason() != "":
		s += "
[Q] Why aren't you working?"
	return s


## Steht er mit Beruf untätig am Lagerfeuer? Dann seine Antwort, warum – sonst "".
func idle_reason() -> String:
	if puppet:
		return r_idle
	if job in ["", "warrior", "archer", "ballista", "craft", "healer"] or sleeping != 0 or _sleep_time() or delivering or fighting or fleeing:
		return ""
	if not errand.is_empty() or target != null or manning != null:
		return ""
	if Vector2(global_position.x, global_position.z).length() > 9.0:
		return ""   # nicht am Lagerfeuer: ist wohl unterwegs
	var why := _missing()
	if why.begins_with("needs "):
		return "I need " + why.trim_prefix("needs ") + "."
	if why == "no pond explored":
		return "I don't know any pond yet – explore one on the map."
	if why != "":
		return why[0].to_upper() + why.substr(1) + "."
	return "I can't find anything to do – maybe everything in my work area is done."


## Krieger: Stellung halten (bewegt sich nur bei Gegnern in der Nähe) oder dem Spieler folgen.
var hold := false
var hold_pos := Vector3.ZERO


func toggle_hold() -> void:
	if _forward("toggle_hold", []):
		hold = not hold
		_update_label()
		return
	hold = not hold
	hold_pos = global_position
	_update_label()


func interact(p: Node) -> void:
	if guest() > 0:
		Game.notify("%s serves the king and takes only troop orders (C)" % worker_name)
	elif p.get("hud"):
		p.hud.open_worker(self)


## Was der Arbeiter gerade tut (kurz, für Übersicht und Detailansicht).
func activity() -> String:
	if hp <= 0:
		return "fallen"
	if puppet and r_act != "":
		return r_act
	if sleeping == 1:
		return "sleeps in the hut"
	if sleeping == 3:
		return "shoots from the window"
	if sleeping == 2:
		return "sleeps outside by the fire (no hut)"
	if _sleep_time() and not delivering:
		return "goes to sleep"
	if mending:
		return "gets treated by the healer" if velocity.length() < 0.3 else "runs to the healer"
	if fleeing:
		return "flees from enemies!"
	if fighting and job != "healer":
		return "fights!"
	if job == "healer" and gear.weapon == "":
		return "needs a staff to heal"
	if job == "healer" and is_instance_valid(target):
		return "treats %s" % target.worker_name if target.is_in_group("workers") else "treats you"
	if job == "archer" and bag.count("arrow") <= 0 and errand.is_empty():
		return "needs arrows"
	if job in SQUAD and errand.is_empty():
		return "holds position" if hold else "follows you"
	if not errand.is_empty():
		if errand.get("kind") == "eat":
			return "goes to eat"
		if errand.get("kind") == "drink":
			return "goes to drink" + (" (well)" if errand.to is Node else (" (stream)" if errand.has("ditch") else " (lake)"))
		if errand.get("kind") == "ammo":
			return "refills ammo crate"
		return "fetches %s" % Game.item_name(errand.id)
	if manning and is_instance_valid(manning):
		return "operates %s" % manning.w.name
	if job == "ballista" and area.has("patrol"):
		if bag.count("arrow") <= 0:
			return "on patrol without arrows (ammo depot)"
		return "shoots at enemies" if _pat_foe else "patrols the walls"
	if delivering:
		if store_full:
			return "Storage full – waiting"
		return "carries %s away" % _carry_text()
	if job == "":
		return "waits at the campfire"
	if job == "craft":
		if order.get("id", "") == "mend":
			return "repairs damaged buildings"
		if not order.is_empty():
			return "makes %s" % Game.item_name(order.id) if _at_work else "has an order: " + Game.item_name(order.id)
		return "waits for a workshop (map)"
	var why := _missing()
	if why != "":
		return why
	if target == null:
		return "looks for work" if job != "ballista" else "waits for a turret"
	if job == "farm" and target.is_in_group("till_marks"):
		return "lays out a field"
	if job == "farm" and target.is_in_group("pens"):
		return "tends the animals"
	var t := {"wood": "fells trees", "stone": "cuts stone", "farm": "tends the fields", "hunt": "hunts game", "ballista": "goes to the turret",
		"fish": "fishing", "cook": "cooks at the oven" if _at_work else "goes to the oven",
		"saw": "saws planks" if _at_work else "goes to the sawmill", "mason": "cuts stone blocks" if _at_work else "goes to the stonemason",
		"pitch": "scoops pitch" if _at_work else "goes to the pitch spring",
		"fletch": "makes arrows" if _at_work else "goes to the arrow workshop",
		"coal": "burns charcoal" if _at_work else "goes to the charcoal kiln", "smelt": "casts bars" if _at_work else "goes to the foundry",
		"bake": ("bakes bread" if target.is_in_group("ovens") else "looks after the mill") if _at_work else "goes to the mill",
		"smoke": "looks after the smoke" if _at_work else "goes to the smokehouse", "bees": "looks after the bees" if _at_work else "goes to the beehives"}
	var s: String = t[job]
	if job in PROD and not job in HAULERS and _at_work and target and target.get("id") == PROD[job]:
		s = "makes " + recipe_of(target)[1]
	if job == "fish" and not _at_work:
		s = "goes to the shore"
	if not carry.is_empty():
		s += " (carries %s)" % _carry_text()
	return s


## Was fehlt, damit er arbeiten kann (kurz), sonst "".
func _no_store() -> bool:
	if job in HAULERS:
		return _food_store() == null
	if job in PROD and _storage() == null:   # ohne Lager geht es, solange Material in der Werkstatt liegt
		var site := _prod_site()
		return site == null or not _site_has(site, recipe_of(site))
	return (job in ["wood", "stone", "pitch"] and _storage() == null) or (job in ["fish", "farm", "cook", "hunt"] and _food_store() == null)


func _missing() -> String:
	var world := get_parent()
	if not _has_tool():
		var first: String = Game.item_name(JOB_TOOLS[job][0])
		return "needs " + (first if JOB_TOOLS[job].size() == 1 else "%s or better" % first)
	if job in FARM_JOBS and get_tree().get_nodes_in_group("farmhouses").is_empty():
		return "needs a farmhouse (research table)"
	if job in ["farm", "hunt"] and _food_store() == null:
		return "needs a food storage"
	if job == "hunt" and not area.has("circle"):
		return "needs a work area (map M)"
	if job == "hunt" and bag.count("arrow") <= 0 and _depot_with("arrow") == null:
		return "needs arrows in the ammo depot"
	# ohne Lager wüssten sie nicht, wohin mit dem Ertrag
	if _no_store() and not job in ["fish", "farm", "cook", "hunt"]:
		return "needs a food storage" if job in HAULERS else "needs a material storage"
	if job == "fletch" and get_tree().get_nodes_in_group("ammo_depots").is_empty():
		return "needs an ammo depot"
	if job in PROD:
		if _prod_site() == null:
			return "needs a " + Game.BLUEPRINTS[PROD[job]].name
		if target == null and not job in HAULERS:
			var rc := recipe_of(_prod_site())
			for k in rc[2]:
				if bag.count(k) + _prod_site().inv.count(k) + _in_stores("storages", k) < rc[2][k]:
					return "no " + Game.item_name(k)
	if job in ["fish", "farm", "cook"] and _food_store() == null:
		return "needs a food storage"
	match job:
		"wood":
			if _job_tool() == "":
				return "needs an axe"
			if not area.has("circle"):
				return "needs a work area (map M)"
		"stone":
			if not area.has("circle") and not area.has("mine") and not area.has("quarry"):
				return "needs a work area (map M)"
		"farm":
			if target == null and not _can_sow() and _seed_source() == null:
				return "needs seeds"
			if target == null and _can_till() and get_parent().farm_full() and get_parent().empty_plots().is_empty():
				return "crops are growing – no room for more fields at the farmhouse"
		"fish":
			if gear.tool != "fishing_rod":
				return "needs a fishing rod"
			if fish_lake() < 0:
				return "no pond explored"
			if get_parent().lakes[fish_lake()].get("frozen", false):
				return "lake is frozen – waiting for spring"
		"pitch":
			if gear.tool != "bucket":
				return "needs a bucket"
			if _known_pits().is_empty():
				return "no pitch spring discovered"
			if target == null and _known_pits().filter(func(p): return p.charges > 0).is_empty():
				return "pitch springs empty – waiting"
		"cook":
			if get_tree().get_nodes_in_group("ovens").is_empty():
				return "needs an oven"
			if _food_store() == null:
				return "needs food storage"
			if target == null and _raw_in_bag() == "" and _raw_in_store() == "":
				return "nothing to cook"
	return ""


func _carry_text() -> String:
	var parts := []
	for k in carry:
		parts.append("%d %s" % [carry[k], Game.item_name(k)])
	return ", ".join(PackedStringArray(parts))


## Einsatzgebiet setzen (Karte). Eine Höhle macht ihn zum Steinhauer.
func set_area(a: Dictionary) -> void:
	if _forward("set_area", [a]):
		area = a
		return
	if (a.has("mine") or a.has("quarry")) and job != "stone":
		if not set_job("stone", true, true):
			return   # Beruf noch gesperrt
	elif a.has("lake") and job != "fish":   # am See wird geangelt, Bauern arbeiten am Bauernhof
		if not set_job("fish", true, true):
			return
	area = a
	_patrol_i = -1
	_drop_target()
	target = null
	if a.has("patrol") and manning and is_instance_valid(manning):   # vom Geschütz auf Streife
		var pt := manning
		_release()
		global_position = pt.exit_pos()
	if a.has("gun") and manning and is_instance_valid(manning) and manning != _assigned_gun():   # anderem Geschütz zugewiesen: absteigen
		var mt := manning
		_release()
		global_position = mt.exit_pos()


## Schütze, auf der Karte einem bestimmten Turm/Geschütz zugewiesen (area.gun = erste Zelle); sonst null.
func _assigned_gun() -> Node3D:
	if not area.has("gun"):
		return null
	var c := Vector3i(area.gun[0], area.gun[1], area.gun[2])
	for b in get_tree().get_nodes_in_group("ballistas"):
		if not b.cells.is_empty() and b.cells[0] == c:
			return b
	return null


func _now_h() -> float:
	var w := get_parent()
	return w.clock() + 30.0 if w and "day_count" in w else 0.0


## Geliehener Soldat des Königs (tax.gd): Tag, an dem er heimzieht; 0 = eigener Arbeiter. Er isst, wohnt und klagt nicht und nimmt nur Truppbefehle an.
func guest() -> int:
	return int(stats.get("guest", 0))


## Wie viele Spielstunden der Beruf noch gesperrt ist (0 = frei; ohne Beruf nie gesperrt).
func job_lock_h() -> float:
	return 0.0 if job == "" else maxf(0.0, job_t + JOB_LOCK_H - _now_h())


## Beruf setzen (Inventarfenster oder Arbeiterübersicht). quiet: ohne Sprechblase.
## by_player: vom Spieler gewählt – dann gilt die 3-Tage-Sperre. Gibt false zurück, wenn gesperrt.
func set_job(j: String, quiet := false, by_player := false) -> bool:
	if by_player and guest() > 0:
		return false
	if by_player and j != job and job_lock_h() > 0.0 and not (j in PROD and (job in PROD or job == "craft")):   # Handwerker: Werkstatt jederzeit (Karte), anderer Beruf erst nach der Sperre
		Game.say("%s: I'll stay for %s %s." % [worker_name, _lock_text(), JOB_NAMES[job]])
		return false
	if _forward("set_job", [j, true, by_player]):
		if j != job and j != "":
			job_t = _now_h()
		job = j
		_update_label()
		if not quiet:
			Game.say("%s: %s" % [worker_name, JOB_NAMES[job]])
		return true
	if j != job and j != "":
		job_t = _now_h()
	_release()
	_drop_target()
	errand = {}
	if ((area.has("mine") or area.has("quarry")) and j != "stone") or (area.has("lake") and j != "fish") or (area.has("circle") and j not in ["wood", "stone", "hunt"]):
		area = {}
	if area.has("patrol") and j != "ballista":
		area = {}
	job = j
	target = null
	_at_work = false
	if gear.tool != "" and gear.tool not in JOB_TOOLS.get(job, []):
		unequip("tool")   # Werkzeug passt nicht zum neuen Beruf: zurück in den Vorrat
	if gear.weapon != "" and not can_equip(gear.weapon):
		unequip("weapon")
	_update_label()
	if quiet:
		return true
	if job == "":
		Game.say("%s: idle" % worker_name)
		return true
	Game.say("%s: %s" % [worker_name, JOB_NAMES[job]])
	return true


func _lock_text() -> String:
	var h := job_lock_h()
	return ("%d days" % ceili(h / 24.0)) if h > 24.0 else ("%d hours" % ceili(h))


func _release() -> void:
	if manning and is_instance_valid(manning) and manning.operator == self:
		manning.operator = null
	manning = null


var _far := false     # weiter als 12 m von der Kamera
var _light := false   # letzter Schritt war nur Laufen
var _owed := 0.0      # noch nicht verrechnete Zeit


func _physics_process(delta: float) -> void:
	_bar_tick()
	_talk_tick(delta)
	_torch_tick()
	_greet_tick(delta)
	if puppet:
		_puppet(delta)
		return
	if leaving > 0.0:
		_walk_away(delta)
		return
	var step := delta
	_owed += delta
	if _far and not _light and sleeping == 0 and manning == null and hp > 0:
		_light = true   # Leistung: weiter weg denkt er nur in jedem zweiten Schritt, laufen tut er in jedem (wie enemy.gd)
		if is_on_floor():
			if velocity.is_zero_approx():
				return
		else:
			velocity.y -= gravity * delta
		move_and_slide()
		return
	_light = false
	delta = _owed
	_owed = 0.0
	var lens := get_viewport().get_camera_3d()
	_far = lens != null and lens.global_position.distance_squared_to(global_position) > 144.0
	clock += delta
	if hp < MAX_HP:   # heilt langsam (1 Leben alle 4 s)
		var before := ceili(hp)
		hp = minf(MAX_HP, hp + delta / 4.0 * (1.3 if Game.team_has("medicine") else 1.0))
		if ceili(hp) != before:
			_update_label()
	if not is_on_floor():
		velocity.y -= gravity * step
	var slow := 0.4 if sleeping > 0 else 1.0   # im Schlaf kaum Hunger und Durst
	hunger = maxf(0.0, hunger - HUNGER_RATE * delta * slow)
	thirst = maxf(0.0, thirst - THIRST_RATE * delta * (minf(slow, 0.4) if _on_watch() else slow))   # Schütze im Dienst: teilt sich sein Wasser ein
	if guest() > 0:
		hunger = 100.0
		thirst = 100.0
	_mood_t -= delta
	if _mood_t <= 0.0 and guest() == 0:
		_mood_t = 1.0
		mood = move_toward(mood, mood_target(), 1.5)   # ändert sich langsam
		_find_home()
		_check_leave()
		_share_state()
	if _take_shelter(delta) or _sleep(delta):
		return
	if sleeping == 0:
		_fight(delta)
		if _mend(delta):
			move_and_slide()
			AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * 1.35)
			_update_pose(delta, moving)
			return
	if manning:
		if not is_instance_valid(manning) or manning.operator != self:
			manning = null
		elif manning._nearest_enemy() == null and ((hunger < FED_AT and _want_food()) or (thirst < FED_AT and _want_water())):
			var mt := manning
			_release()
			global_position = mt.exit_pos()
			target = null
		else:
			global_position = manning.seat()
			velocity = Vector3.ZERO
			AnimUtil.loop(anim, "idle")
			_shoot_pose(delta)
			_check_ammo(delta)
			return
	if bow_node.visible and not _bowman():
		bow_node.visible = false
		pose.aim = 0.0
	var world := get_parent()
	moving = false
	no_way = false
	attack_t -= delta
	_count_fight(delta)
	_beam_tick()
	if job != "healer":
		heal_at = Vector3.INF
	if job in SQUAD:
		if errand.is_empty() and hunger < 30.0 and not fighting:
			_want_food()
		if errand.is_empty() and thirst < 30.0 and not fighting:
			_want_water()
		if errand.is_empty():
			match job:
				"warrior": _warrior(delta)
				"archer": _archer(delta)
				_: _healer(delta)
			move_and_slide()
			AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * (1.25 if fighting else 1.0))
			_update_pose(delta, moving)
			return
	if job == "ballista" and area.has("patrol") and errand.is_empty() and not delivering and _patrol(delta):
		move_and_slide()
		AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * 0.8)
		return
	if _defend(delta):
		move_and_slide()
		AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * (1.3 if fleeing else 1.0))
		_update_pose(delta, moving)
		return
	if errand.is_empty() and job != "" and not delivering:
		_want_food()
	if errand.is_empty() and not delivering:
		_want_water()
	if errand.is_empty() and not delivering:
		_at_home = false   # satt und getrunken (oder nichts da): zurück an die Arbeit
	if errand.get("kind") == "eat":
		_eat_errand(delta)
	elif errand.get("kind") == "drink":
		_drink_errand(delta)
	elif not errand.is_empty():
		_do_errand(delta)
	elif delivering:
		var store := _drop_store()
		var spot: Vector3 = store.global_position if store else Vector3(0, world.CAMP_H, 0)
		if _go(spot, 1.7 if store else CAMP_REACH, delta):
			_deliver()
	elif job == "craft" and _order_tick(delta):
		pass   # stellt fehlende Werkzeuge fürs Munitionslager her
	elif job in ["", "craft"]:   # Handwerker ohne Werkstatt wartet am Feuer
		if _go(idle_spot, 0.2, delta, 1.0):
			rotation.y = lerp_angle(rotation.y, atan2(-global_position.x, -global_position.z), 6 * delta)
	else:
		if not _target_ok():
			_drop_target()
			_restock()
			if errand.is_empty():
				target = _find_target()
			work_t = 0.0
			stuck_t = 0.0
			if target == null and not carry.is_empty() and errand.is_empty():
				delivering = true   # nichts mehr zu tun: Rest abliefern
		if target:
			var tp := target.global_position
			var reach: float = {"ballista": 1.3, "fish": 0.35, "cook": 1.3, "pitch": 3.3, "hunt": 13.0, "wood": 1.3}.get(job, 1.5)
			if job == "hunt" and target.hp <= 0:
				reach = 1.2   # erlegt: hin zum Tier, Beute einsammeln
			if job in PROD and not target.is_in_group("ovens"):   # Werkstatt: bis an den Rand (wächst mit der Grundfläche)
				var r: Vector2i = get_parent().RECT.get(target.id, Vector2i.ONE * get_parent().BIG.get(target.id, 1))
				reach = maxi(r.x, r.y) / 2.0 + 0.9
			_at_work = _go(tp, reach, delta, 1.4 if job == "ballista" else 2.5)
			if _at_work:
				var look: Vector3 = target.get_meta("look") if target.has_meta("look") else tp
				rotation.y = lerp_angle(rotation.y, atan2(look.x - global_position.x, look.z - global_position.z), 8 * delta)
				_work(delta * hunger_mult() * mood_mult())
		elif errand.is_empty():
			_go(idle_spot, 0.2, delta, 1.0)   # nichts zu tun: zurück ans Feuer
	move_and_slide()
	if global_position.y < -60:   # aus der Welt gefallen: zurück ans Lager
		global_position = idle_spot + Vector3.UP
		velocity = Vector3.ZERO
	# festgefahren? Weg neu planen, notfalls Ziel für eine Weile meiden
	# in/an Höhlen zählt auch Hüpfen auf der Stelle als festhängen (springt sonst endlos gegen die Kante)
	if no_way or moving and Vector2(get_real_velocity().x, get_real_velocity().z).length() < 0.4 and (absf(get_real_velocity().y) < 0.5 or mine_wp != Vector3.INF):
		stuck_t += delta
		if stuck_t > 0.8 and unstick_t <= 0.0:   # seitlich ausweichen
			unstick = global_transform.basis.x * (1.0 if randf() < 0.5 else -1.0)
			unstick_t = 0.6
		if stuck_t > 1.5 and path_t > clock + 0.5 and not no_way:
			path_t = maxf(clock, plan_at + 1.5)   # neu planen
		if no_way and stuck_t > 3.0 and _climb_out():
			stuck_t = 0.0
		if stuck_t > 3.0 and mine_wp != Vector3.INF:   # in/an der Höhle verkeilt: auf den nächsten Wegpunkt setzen
			global_position = mine_wp + Vector3.UP * 0.3
			velocity = Vector3.ZERO
			stuck_t = 0.0
			unstuck_n += 1
		if stuck_t > 6.0:
			stuck_t = 0.0
			if order.get("id", "") == "mend" and not delivering and is_instance_valid(order.bench):   # kommt nicht hin: das nächste
				ignore[order.bench.get_instance_id()] = clock + 180.0
				order = {}
				delivering = not carry.is_empty()
			elif target and not delivering:
				ignore[target.get_instance_id()] = clock + 60.0
				_drop_target()
			elif delivering and _drop_store() and _flat(_drop_store().global_position) < 2.8:   # hängt direkt am Lager: gilt als da
				_deliver()
			elif delivering and _drop_store():   # Ablage unerreichbar: eine Weile meiden
				ignore[_drop_store().get_instance_id()] = clock + 120.0
			elif not errand.is_empty():
				if errand.get("kind") == "drink":   # kommt nicht ans Wasser: nicht gleich wieder versuchen
					drink_check = clock + 30.0
					if errand.has("ditch"):
						ditch_check = clock + 180.0
				errand = {}
	else:
		stuck_t = maxf(0.0, stuck_t - delta)
	AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * 0.8)
	_update_pose(delta, moving)


# ---------------------------------------------------------------- Laufen
func _flat(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Auf goal zulaufen (geplanter Weg). true = angekommen (näher als reach, Höhe passt).
func _go(goal: Vector3, reach: float, delta: float, dy_tol := 2.5) -> bool:
	if _flat(goal) <= reach and absf(goal.y - global_position.y) < dy_tol:
		velocity.x = 0
		velocity.z = 0
		path.clear()
		path_goal = Vector3(1e9, 0, 0)
		return true
	var world := get_parent()
	var wp: Vector3
	var inside: bool = not world.in_mine(global_position).is_empty()
	mine_wp = Vector3.INF
	if inside or not world.in_mine(goal).is_empty():
		mine_wp = world.route(global_position, goal)   # Höhlengänge: fester Weg mit Stufen
	if inside or (mine_wp != Vector3.INF and _flat(mine_wp) < 2.5):
		wp = mine_wp
		if is_on_wall() and is_on_floor():
			velocity.y = 8.2
	else:
		if mine_wp != Vector3.INF:
			goal = mine_wp   # draußen: normal per Wegsuche bis vor den Eingang (nicht geradeaus über die Kante)
		if _rev != world.nav_rev:   # etwas gebaut, abgerissen oder gegraben: gleich neu schauen, ob es jetzt (besser) geht
			_rev = world.nav_rev
			path_t = minf(path_t, maxf(clock + randf() * (2.5 if way_ok and stuck_t < 0.5 else 0.3), plan_at + (0.7 if plan_ms < 40 else 3.0)))
			ignore.clear()
		if not _planning and not world.way_busy and (path_goal.distance_to(goal) > 1.0 or clock > path_t) and Time.get_ticks_msec() >= world.way_ms:
			_plan(goal, reach)   # kurze Wege sind sofort fertig, weite brauchen einige Bilder
		while not path.is_empty() and _flat(path[0]) < (0.15 if _by_stairs() else 0.4) and global_position.y > path[0].y - 0.6:
			path.pop_front()
		if _planning and path.is_empty():   # überlegt noch
			velocity.x = 0
			velocity.z = 0
			return false
		if path.is_empty() and not way_ok and not _straight(goal):   # weiter geht es nicht: stehen bleiben statt gegen die Wand laufen
			no_way = true
			velocity.x = 0
			velocity.z = 0
			return false
		wp = path[0] if not path.is_empty() else goal
		if is_on_wall() and is_on_floor() and world.quarry_at(Vector2(global_position.x, global_position.z), world.QUARRY_S * 1.3) >= 0:
			velocity.y = 8.2   # Steinbruch: über die unregelmäßigen Felsstufen springen
	_steer(wp, delta)
	return false


var _planning := false   # seine Wegsuche läuft gerade (über mehrere Bilder)


func _plan(goal: Vector3, reach: float) -> void:
	var world := get_parent()
	_planning = true
	if path_goal.distance_to(goal) > 3.0:   # neues Ziel: dem alten Weg nicht weiter folgen
		path.clear()
	path_goal = goal
	plan_at = clock
	var from := global_position
	var p: Array = await world.find_path_sliced(from, goal, maxf(reach - 0.1, 0.9))   # 1,6 m: das Feld neben einem 2x2-Lager zählt als angekommen
	_planning = false
	if from.distance_to(global_position) > 1.0:   # unterwegs weitergelaufen: nicht zum Anfang des neuen Weges zurück
		while p.size() > 1 and _flat(p[1]) < Vector2(p[1].x - p[0].x, p[1].z - p[0].z).length():
			p.pop_front()
	path = p
	way_ok = world.nav_found
	plan_ms = world.way_cost
	world.way_ms = Time.get_ticks_msec() + mini(plan_ms * 2, 30)   # die anderen warten kurz
	path_t = clock + (5.0 if plan_ms < 40 else 12.0) + randf() * 2.0


## Sitzt in einem Graben fest (Wände höher als eine Stufe): hinausklettern, am liebsten zum Ziel hin.
func _climb_out() -> bool:
	var world := get_parent()
	var me := Vector2i(floori(global_position.x), floori(global_position.z))
	if not world.dug.has(me) or not is_on_floor():
		return false
	var h: int = world.h_at(me.x, me.y)
	var best := Vector2i.MAX
	var bd := INF
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			var c := me + Vector2i(dx, dz)
			var up: int = world.nav_h(c) - h
			if up < 2 or up > 4 or world.nav_h(c) != world.h_at(c.x, c.y):
				continue
			var s := Vector2(dx, dz).length() * 3.0 + Vector2(c.x + 0.5 - path_goal.x, c.y + 0.5 - path_goal.z).length()
			if s < bd:
				bd = s
				best = c
	if best == Vector2i.MAX:
		return false
	global_position = Vector3(best.x + 0.5, world.h_at(best.x, best.y) + 0.1, best.y + 0.5)
	velocity = Vector3.ZERO
	path_t = clock
	return true


## Ist das letzte Stück bis zum Ziel frei (keine Wand, kein Graben)?
func _straight(goal: Vector3) -> bool:
	if _flat(goal) > 6.0 or absf(goal.y - global_position.y) > 1.6:
		return false
	var from := global_position + Vector3.UP * 0.8
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, Vector3(goal.x, from.y, goal.z), 1, [get_rid()])).is_empty()


## Liegt der nächste oder übernächste Wegpunkt auf einer Treppe? Dann genau mittig zwischen die Geländer laufen.
func _by_stairs() -> bool:
	var ns: Dictionary = get_parent().nav_stairs
	for i in mini(2, path.size()):
		if ns.has(Vector2i(floori(path[i].x), floori(path[i].z))):
			return true
	return false


func _steer(wp: Vector3, delta: float) -> void:
	var to := wp - global_position
	to.y = 0
	var d := to.length()
	var spd: float = (2.2 + stats.speed * 0.25) * 0.8 * hunger_mult() * (1.6 if mending else 1.0)   # 0.8: alle etwas langsamer
	_train("speed", delta * 0.04)
	var climbing := false
	var lad: Node = get_parent().ladder_at(global_position)
	if lad and wp.y > lad.cells[0].y + 0.5 and wp.y > global_position.y - 0.4:
		velocity.y = 3.2   # Leiter hinauf, bis über die Mauerkante
		climbing = true
	elif wp.y > global_position.y + 0.45 and is_on_floor() and d < 1.4 and wp.y < global_position.y + 1.6 and not (get_parent().nav_stairs.has(Vector2i(floori(global_position.x), floori(global_position.z))) and not is_on_wall()):
		velocity.y = 8.2   # eine Stufe hinauf springen
	if d > 0.05:
		var dir := to / d
		var k := 0.4 if climbing else 1.0
		if get_parent().on_path(global_position):
			k *= 1.45   # Pflasterweg (wie player.gd PATH_SPEED)
		velocity.x = dir.x * spd * k
		velocity.z = dir.z * spd * k
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 8 * delta)
		moving = true
		# anderen Arbeitern ausweichen statt sie vor sich herzuschieben
		for o in get_tree().get_nodes_in_group("workers"):
			if o != self:
				var dv: Vector3 = global_position - o.global_position
				dv.y = 0
				var l := dv.length()
				if l < 0.8 and l > 0.01:
					velocity.x += dv.x / l * (0.8 - l) * 3.0
					velocity.z += dv.z / l * (0.8 - l) * 3.0
		if unstick_t > 0.0:
			unstick_t -= delta
			velocity.x += unstick.x * spd
			velocity.z += unstick.z * spd
	else:
		velocity.x = 0
		velocity.z = 0


# ---------------------------------------------------------------- Lager und Botengänge
## Werkstofflager (gebautes Bauwerk), oder null.
func _storage() -> Node3D:
	return _best_store("storages")


## Das nächste Lager dieser Gruppe; mit Last eines, in das noch etwas davon passt. Unerreichbare und volle zuletzt.
func _best_store(group: String) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for s in get_tree().get_nodes_in_group(group):
		var d: float = s.global_position.distance_to(global_position)
		if ignore.get(s.get_instance_id(), 0.0) > clock:
			d += 10000.0
		if not carry.is_empty() and not carry.keys().any(func(k): return s.inv.accepts(k) and s.inv.room(k) > 0):
			d += 1000.0
		if d < bd:
			bd = d
			best = s
	return best


## Das nächste Lager dieser Gruppe mit mindestens n Stück davon (über dem Mindestbestand), oder null.
func _store_with(group: String, id: String, n := 1) -> Node3D:
	var best: Node3D = null
	for s in get_tree().get_nodes_in_group(group):
		if s.spare(id) >= n and (best == null or s.global_position.distance_to(global_position) < best.global_position.distance_to(global_position)):
			best = s
	return best


func _in_stores(group: String, id: String) -> int:
	var n := 0
	for s in get_tree().get_nodes_in_group(group):
		n += s.spare(id)
	return n


## Lebensmittellager (gebautes Bauwerk), oder null.
func _food_store() -> Node3D:
	return _best_store("food_storages")


## Wohin er seine Last bringt: Angler und Koch ins Lebensmittellager, sonst ins Werkstofflager.
func _drop_store() -> Node3D:
	if job == "pitch" and carry.has("pitch"):   # Pech zuerst in Pecheimer an den Pechnasen
		var best: Node3D = null
		for b in get_tree().get_nodes_in_group("pitch_buckets"):
			if b.inv.room("pitch") > 0 and ignore.get(b.get_instance_id(), 0.0) <= clock:
				if best == null or b.global_position.distance_to(global_position) < best.global_position.distance_to(global_position):
					best = b
		if best:
			return best
	if carry.keys().any(func(k): return k in AMMO or job == "craft" and k in JOB_TOOL_IDS):   # Pfeile und bestellte Werkzeuge ins Munitionslager (das nächste mit Platz)
		var best: Node3D = null
		for d in get_tree().get_nodes_in_group("ammo_depots"):
			if carry.keys().any(func(k): return d.inv.accepts(k) and d.inv.room(k) > 0):
				if best == null or d.global_position.distance_to(global_position) < best.global_position.distance_to(global_position):
					best = d
		if best:
			return best
	var fs := _food_store()
	if fs and (job in ["fish", "cook", "farm", "hunt"] or job in HAULERS) and carry.keys().any(func(k): return fs.inv.accepts(k)):
		return fs   # Essen ins Lebensmittellager
	return _storage()


## Rohes Essen in der Tasche, das reicht, um eine Portion zu kochen ("" = nichts).
func _raw_in_bag() -> String:
	for k in Game.COOK:
		if bag.count(k) >= Game.COOK[k][1]:
			return k
	return ""


func _raw_in_store() -> String:
	for k in Game.COOK:
		if k == "wheat" and get_tree().get_nodes_in_group("workers").any(func(w): return w.job == "bake" and w._prod_site() != null):
			continue   # der Bäcker mahlt erst: aus Mehl wird dreimal so viel Brot
		if _store_with("food_storages", k, Game.COOK[k][1]):
			return k
	return ""


## Teich des Anglers: zugewiesen oder der nächste erkundete.
func fish_lake() -> int:
	if area.has("lake"):
		return area.lake
	return get_parent().nearest_explored_lake(global_position)


func _nearest_oven() -> Node3D:
	return _nearest(get_tree().get_nodes_in_group("ovens"))


func _deliver() -> void:
	if job == "farm":   # gehortete Samen (alte Spielstände) gehen mit ins Lager
		for sid in SEEDS:
			var extra := bag.count(sid) - SEED_KEEP
			if extra > 0:
				bag.take(sid, extra)
				carry[sid] = carry.get(sid, 0) + extra
	var store := _drop_store()
	var brought := {}
	for k in carry.keys():
		var n: int = carry[k]
		var left: int = store.inv.add(k, n) if store else 0
		if not store:
			Game.add_item(k, n)
		if n - left > 0:
			brought[k] = n - left
		if left > 0:
			carry[k] = left
		else:
			carry.erase(k)
	if not brought.is_empty():
		if get_parent() and get_parent().has_method("count_yield"):
			get_parent().count_yield(brought)
	if store and store.is_in_group("food_storages") and not carry.is_empty() and carry.keys().all(func(k): return not store.inv.accepts(k)):
		return   # Fell, Federn: weiter zum Werkstofflager (bzw. ans Feuer), _drop_store wählt es jetzt
	store_full = not carry.is_empty()
	if store_full:
		var now := Time.get_ticks_msec()
		if now - last_alert > 15000:
			last_alert = now
			Game.alert_all("%s full! %s is waiting – empty the storage or upgrade it (E at the storage)." % [Game.BLUEPRINTS[store.id].name.get_slice(" (", 0) if store else "Storage", worker_name])
		return
	delivering = false
	_at_home = true   # gerade heimgekommen: jetzt ist Zeit für Essen und Trinken
	eat_check = 0.0
	drink_check = 0.0
	_refresh_bundle()


func _carried() -> int:
	var n := 0
	for k in carry:
		n += carry[k]
	return n


## Woher Samen kommen: Werkstofflager mit Samen (oder ohne Lager der Vorrat am Feuer).
func _seed_source() -> Variant:
	if _food_store():
		for sid in SEEDS:
			var store := _store_with("food_storages", sid)
			if store:
				return store
		return null
	for sid in SEEDS:
		if Game.count(sid) > 0:
			return "camp"
	return null


## Fehlt etwas für die Arbeit (Samen, Setzlinge)? Dann einen Botengang ins Lager starten.
func _restock() -> void:
	if clock < restock_t:
		return
	restock_t = clock + 3.0
	if not _has_tool():   # Werkzeug zerbrochen: Ersatz aus dem Werkstofflager holen
		var sp := _spare_tool()
		if not sp.is_empty():
			errand = {"kind": "tool", "from": sp[0], "to": null, "id": sp[1], "n": 1, "stage": 0}
		return
	var want := []
	if job == "farm" and not _can_sow():
		want = SEEDS
	if job == "farm" and bag.count("wheat") <= 0 and get_tree().get_nodes_in_group("pens").any(func(g): return g.get_meta("stock").hungry()):   # Futter fürs Vieh
		var fs := _store_with("food_storages", "wheat")
		if fs:
			errand = {"kind": "fetch", "from": fs, "to": null, "id": "wheat", "n": 15, "stage": 0}
			return
	if job == "hunt" and bag.count("arrow") <= 0:   # Pfeile aus dem Munitionslager
		var depot = _depot_with("arrow")
		if depot:
			errand = {"kind": "fetch", "from": depot, "to": null, "id": "arrow", "n": 20, "stage": 0}
		return
	if want.is_empty():
		return
	for id in want:
		var store := _store_with("food_storages", id)
		if store:
			errand = {"kind": "fetch", "from": store, "to": null, "id": id, "n": 8, "stage": 0}
			return
		if _food_store() == null and Game.count(id) > 0:
			errand = {"kind": "fetch", "from": "camp", "to": null, "id": id, "n": 8, "stage": 0}
			return


## Schütze in einer Ruhepause: Munition in seiner Tasche legt er in die Kiste (z. B. wenn du ihm
## Pfeile gibst). Ist die Kiste leer, holt er Nachschub – nur aus dem großen Munitionslager,
## nie aus deinem Inventar oder vom Lagerfeuer.
func _check_ammo(delta: float) -> void:
	ammo_check_t -= delta
	if ammo_check_t > 0.0:
		return
	ammo_check_t = 2.0
	var box: Node = manning._box()
	if box == null or manning._nearest_enemy() != null:
		return
	var aid: String = manning.ammo_id()
	var room: int = box.inv.room(aid)
	if bag.count(aid) > 0 and room > 0:
		errand = {"kind": "ammo", "from": null, "to": box, "id": aid, "n": room, "stage": 1}
	elif box.inv.count(aid) <= 0:
		var depot = _depot_with(aid)
		if depot == null:
			return
		errand = {"kind": "ammo", "from": depot, "to": box, "id": aid, "n": room, "stage": 0}
	else:
		return
	var t := manning
	_release()
	global_position = t.exit_pos()
	target = null


# ---------------------------------------------------------------- Schütze auf Streife
## area.patrol: Wegpunkte (PackedVector3Array), die der Spieler einmal vorgelaufen ist – über Mauern und Treppen.
## Er läuft sie hin und her (oder im Kreis, wenn Anfang und Ende zusammenliegen) und schießt auf alles, was er sieht.
const PATROL_RANGE := 26.0
var _patrol_i := -1
var _pat_step := 1
var _pat_wait := 0.0
var _pat_foe: Node3D = null
var _pat_scan := 0.0
var _pat_near := INF     # bisher kleinster Abstand zum Wegpunkt
var _pat_stuck := 0.0


func _bowman() -> bool:
	return job in ["hunt", "archer"] or job == "ballista" and area.has("patrol") and manning == null


func _patrol(delta: float) -> bool:
	var way: PackedVector3Array = area.patrol
	if way.size() < 2:
		return false
	if hunger < 30.0 and _want_food() or thirst < 30.0 and _want_water():
		return false
	if bag.count("arrow") <= 0 and clock > restock_t:
		restock_t = clock + 4.0
		var depot = _depot_with("arrow")
		if depot:
			errand = {"kind": "fetch", "from": depot, "to": null, "id": "arrow", "n": 30, "stage": 0}
			return false
	velocity.x = 0.0
	velocity.z = 0.0
	_pat_scan -= delta
	if _pat_scan <= 0.0:
		_pat_scan = 0.3
		_pat_foe = _patrol_foe() if bag.count("arrow") > 0 else null
	if not is_instance_valid(_pat_foe) or _pat_foe.hp <= 0:
		_pat_foe = null
	pose.act = ""
	bow_node.visible = _pat_foe != null
	pose.aim = move_toward(pose.aim, 1.0 if _pat_foe else 0.0, delta * 4.0)
	if _pat_foe:
		var to := _pat_foe.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 10 * delta)
		work_t += delta * (0.55 + stats.accuracy * 0.04)
		pose.draw = clampf(work_t * 1.2, 0.0, 1.0)
		bow_arrow.visible = work_t > 0.1
		_bow_string()
		if work_t >= 1.0:
			work_t = 0.0
			_patrol_shot(_pat_foe)
		return true
	work_t = 0.0
	if _patrol_i < 0 or _patrol_i >= way.size():   # (wieder) einsteigen: am nächsten Punkt
		_patrol_i = 0
		for i in way.size():
			if way[i].distance_squared_to(global_position) < way[_patrol_i].distance_squared_to(global_position):
				_patrol_i = i
		_pat_near = INF
		_pat_stuck = 0.0
	var p := way[_patrol_i]
	var d := _flat(p)
	if _pat_wait > 0.0:   # am Ende kurz Ausschau halten, vom Lager weg
		_pat_wait -= delta
		rotation.y = lerp_angle(rotation.y, atan2(global_position.x, global_position.z) + sin(clock * 0.9) * 0.7, 3 * delta)
		return true
	if d < 0.35 and absf(p.y - global_position.y) < 1.2:
		_pat_near = INF
		_pat_stuck = 0.0
		var loop := way[0].distance_to(way[way.size() - 1]) < 2.5
		if loop:
			_patrol_i = (_patrol_i + 1) % way.size()
		else:
			if _patrol_i + _pat_step < 0 or _patrol_i + _pat_step >= way.size():
				_pat_step = -_pat_step
				_pat_wait = randf_range(3.0, 5.0)
			_patrol_i += _pat_step
		return true
	var prev := way[clampi(_patrol_i - _pat_step, 0, way.size() - 1)]
	var off := Geometry3D.get_closest_point_to_segment(global_position, prev, p).distance_to(global_position)
	if off < 1.6 and _pat_stuck < 2.0:
		_steer(p, delta)   # auf dem vorgelaufenen Weg: geradewegs weiter
	else:
		_go(p, 0.3, delta, 1.2)   # abseits: mit Wegsuche zurück
	if d < _pat_near - 0.25:
		_pat_near = d
		_pat_stuck = 0.0
	else:
		_pat_stuck += delta
		if _pat_stuck > 12.0:   # kommt nicht hin (Mauer weg, hängen geblieben): auf den Weg stellen, wenn dort noch Boden ist
			_pat_stuck = 0.0
			_pat_near = INF
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 0.8, 1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				_patrol_i = wrapi(_patrol_i + _pat_step, 0, way.size())
			else:
				global_position = p + Vector3.UP * 0.15
				velocity = Vector3.ZERO
	return true


## Nächster Gegner, den er von hier aus sieht.
func _patrol_foe(any := false) -> Node3D:
	var cands := []
	for e in preload("res://scripts/foes.gd").awake(get_tree()):
		if e.hp > 0 and (any or not (e.guard and not e.alerted)):
			var d: float = e.global_position.distance_to(global_position)
			if d < PATROL_RANGE:
				cands.append([d, e])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(cands.size(), 5):
		var from := global_position + Vector3.UP * 1.5
		var to: Vector3 = cands[i][1].global_position + Vector3.UP * 1.0
		var q := PhysicsRayQueryParameters3D.create(from + (to - from).normalized() * 0.7, to, 1, [get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return cands[i][1]
	return null


func _patrol_shot(foe: Node3D) -> void:
	bag.take("arrow", 1)
	_train("accuracy")
	var from := bow_tip()
	var t := foe.global_position + Vector3.UP * 1.0
	var v: Vector3 = foe.velocity if foe is CharacterBody3D else Vector3.ZERO
	t += Vector3(v.x, 0, v.z) * from.distance_to(t) / 45.0   # vorhalten
	var dir := (t - from).normalized()
	var spread := deg_to_rad(11.0 - stats.accuracy) * 0.5
	dir = dir.rotated(Vector3.UP, randf_range(-spread, spread))
	var pr := Area3D.new()
	pr.set_script(preload("res://scripts/projectile.gd"))
	pr.hit_enemies = true
	pr.source = self
	pr.life = PATROL_RANGE * 1.3 / 45.0
	get_parent().add_child(pr)
	pr.setup(from, from + dir * 40.0, 45.0, 20.0, Color(0.45, 0.3, 0.15), 0.06, false)
	Sfx.play("bow", from, -2.0, 0.06, 0.0)


# ---------------------------------------------------------------- Bestellungen: Mindestvorrat im Munitionslager
## Bestellung des Handwerkers: {"id" Werkzeug, "bench" Werkbank oder Amboss, "stage" 0 Material holen / 1 herstellen}.
## Das Material steckt so lange in carry: bricht er ab, trägt er es zurück ins Lager.
var order := {}
var _order_t := 0.0
const ORDER_S := 14.0   # so lange arbeitet er an einem Werkzeug (Handwerk 5)
const JOB_TOOL_IDS := ["hoe", "hand_axe", "wood_axe", "axe", "iron_axe", "wood_pickaxe", "pickaxe", "iron_pickaxe", "shovel", "fishing_rod", "fine_rod", "bucket", "bow"]


## Werkzeuge, die man als Mindestvorrat einstellen kann: was die eigene Siedlung schon herstellen darf.
static func stock_tools() -> Array:
	return Game.GEAR.tool.filter(func(id): return Game.BLUEPRINTS.has(id) and not Game.BLUEPRINTS[id].get("hidden", false) and id in Game.blueprints)


## Werkbank oder Amboss, an dem dieses Werkzeug entsteht (nächster), oder null.
func _order_bench(id: String) -> Node3D:
	var bid := "anvil" if Game.BLUEPRINTS[id].get("anvil", false) else "workbench"
	var best: Node3D = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == bid and s.hp > 0 and (best == null or s.global_position.distance_to(global_position) < best.global_position.distance_to(global_position)):
			best = s
	return best


func _next_order() -> Dictionary:
	if _storage() == null:
		return {}
	for d in get_tree().get_nodes_in_group("ammo_depots"):
		var want: Dictionary = d.get_meta("want", {})
		for id in want:
			if not id in Game.GEAR.tool or not Game.BLUEPRINTS.has(id) or not id in Game.blueprints or d.inv.room(id) <= 0:
				continue
			var coming := 0   # schon in Arbeit oder unterwegs
			for w in get_tree().get_nodes_in_group("workers"):
				if w != self and w.get("order") != null and (w.order.get("id", "") == id or w.job == "craft" and w.carry.has(id)):
					coming += 1
			if d.inv.count(id) + coming >= int(want[id]):
				continue
			var cost: Dictionary = Game.BLUEPRINTS[id].cost
			if cost.keys().any(func(k): return _in_stores("storages", k) < cost[k]):
				continue
			var b := _order_bench(id)
			if b:
				return {"id": id, "bench": b, "stage": 0}
	return _next_mend()


## Nichts bestellt: am Tag das nächste beschädigte Bauwerk flicken (kostet Material aus dem Lager wie beim Spieler).
## Häuser flicken ihre Bewohner selbst (structure.gd _home_repair).
func _next_mend() -> Dictionary:
	var w := get_parent()
	if w.hour < 7.0 or w.hour > 18.0 or w.wave_near:
		return {}
	var best: Node = null
	var bd := INF
	for s in get_tree().get_nodes_in_group("structures"):
		if s.hp <= 0 or s.hp > s.max_hp * 0.97 or s.has_meta("rival") or Game.HOUSE_BEDS.has(s.id) or s.repair_wait() > 0.0 or ignore.get(s.get_instance_id(), 0.0) > clock:
			continue
		var d := _flat(s.global_position) * (0.5 if s.id in w.raid.IDS.walls or s.id in w.raid.IDS.guns else 1.0)   # Verteidigung geht vor
		if d >= bd or Vector2(s.global_position.x, s.global_position.z).length() > 75.0:
			continue
		if get_tree().get_nodes_in_group("workers").any(func(o): return o != self and o.get("order") != null and o.order.get("bench") == s):
			continue
		var cost: Dictionary = s.repair_cost()
		if cost.keys().any(func(k): return _in_stores("storages", k) < cost[k]):
			continue
		bd = d
		best = s
	return {"id": "mend", "bench": best, "stage": 0, "cost": best.repair_cost()} if best else {}


## true = er hat zu tun (sonst wartet er am Feuer).
func _order_tick(delta: float) -> bool:
	_at_work = false
	target = null
	if order.is_empty():
		_order_t -= delta
		if _order_t > 0.0:
			return false
		_order_t = 2.0
		order = _next_order()
		if order.is_empty():
			return false
	var mend: bool = order.id == "mend"
	var cost: Dictionary = order.cost if mend else Game.BLUEPRINTS[order.id].cost
	if not is_instance_valid(order.bench) or order.bench.hp <= 0 or mend and (order.bench.hp >= order.bench.max_hp or order.bench.repair_wait() > 0.0):
		order = {}
		delivering = not carry.is_empty()
		return true
	if order.stage == 0:
		var lack := cost.keys().filter(func(k): return carry.get(k, 0) < cost[k])   # kann auf mehrere Lager verteilt sein
		if lack.is_empty():
			work_t = 0.0
			order.stage = 1
			return true
		var store := _store_with("storages", lack[0])
		if store == null:
			order = {}
			delivering = not carry.is_empty()
			return true
		if _go(store.global_position, 1.7, delta):
			for k in lack:
				var got: int = store.inv.take(k, mini(store.spare(k), cost[k] - carry.get(k, 0)))
				if got > 0:
					carry[k] = carry.get(k, 0) + got
			_refresh_bundle()
		return true
	var around: float = get_parent().BIG.get(order.bench.id, 1) / 2.0 + 1.0
	if not _go(order.bench.global_position, around if mend else 1.5, delta, 4.0 if mend else 2.5):
		return true
	_at_work = true
	target = order.bench   # für die Arbeitsbewegung
	rotation.y = lerp_angle(rotation.y, atan2(target.global_position.x - global_position.x, target.global_position.z - global_position.z), 8 * delta)
	work_t += delta * hunger_mult() * mood_mult() * (0.8 + stats.get("craft", 5) * 0.04) / ORDER_S
	if work_t >= 1.0:
		work_t = 0.0
		_train("craft")
		for k in cost:
			carry[k] = carry.get(k, 0) - cost[k]
			if carry[k] <= 0:
				carry.erase(k)
		if mend:
			order.bench.mend()
		else:
			carry[order.id] = carry.get(order.id, 0) + 1
		FxLib.burst(get_parent(), target.global_position + Vector3.UP, Color(1.0, 0.75, 0.4), 12, 1.8, 0.04)
		Sfx.play("mine", target.global_position, -8.0)
		order = {}
		target = null
		delivering = not carry.is_empty()
		_refresh_bundle()
	return true


func _depot_with(aid: String) -> Node:
	for d in get_tree().get_nodes_in_group("ammo_depots"):
		if d.spare(aid) > 0:
			return d
	return null


func _do_errand(delta: float) -> void:
	var e := errand
	if e.stage == 0:
		var from = e.from
		if e.get("kind") == "ammo" and e.to is Node and is_instance_valid(e.to) and e.to.inv.count(e.id) > 0:
			errand = {}   # inzwischen hat jemand die Kiste gefüllt: zurück ans Geschütz
			return
		if from is String:   # Vorrat am Lagerfeuer
			if _go(Vector3(0, get_parent().CAMP_H, 0), CAMP_REACH, delta):
				var got := mini(Game.count(e.id), mini(e.n, bag.room(e.id)))
				Game.remove_items({e.id: got})
				bag.add(e.id, got)
				_errand_next()
			return
		if from == null or not is_instance_valid(from):
			errand = {}
			return
		if _go(from.global_position, 1.7, delta):
			if e.get("kind") == "tool":   # gleich anlegen (ist es inzwischen weg, sucht er beim nächsten Mal neu)
				if gear.tool == "" and e.id in JOB_TOOLS.get(job, []) and from.spare(e.id) > 0 and from.inv.take(e.id, 1) > 0:
					gear.tool = e.id
					tool_wear = 0
					_refresh_gear()
				errand = {}
				return
			var got: int = from.inv.take(e.id, mini(from.spare(e.id), mini(e.n, bag.room(e.id))))
			bag.add(e.id, got)
			_errand_next()
	else:
		var to = e.to
		if to == null or not is_instance_valid(to):
			errand = {}
			return
		if _go(to.global_position, 1.3, delta, 1.4):
			var n: int = bag.count(e.id)
			var left: int = to.inv.add(e.id, n)
			bag.take(e.id, n - left)
			errand = {}


func _errand_next() -> void:
	if errand.to == null:
		errand = {}
	else:
		errand.stage = 1


# ---------------------------------------------------------------- Aussehen
## Eigene Figuren für einige Berufe, sonst der Junge mit Mütze.
const JOB_MODELS := {"wood": "worker_lumber", "stone": "worker_stone", "cook": "worker_chef", "fish": "worker_angler", "warrior": "worker_warrior",
	"farm": "worker_farmer", "hunt": "worker_hunter", "": "worker_idle", "mason": "worker_mason", "saw": "worker_sawyer", "fletch": "worker_fletcher", "ballista": "worker_archer", "archer": "worker_archer", "coal": "worker_coal", "smelt": "worker_mason", "craft": "worker_idle", "healer": "worker_healer", "bake": "worker_chef", "smoke": "worker_coal", "bees": "worker_farmer"}   # Gießer vorerst wie Steinmetz
## Frauennamen aus merchant.NAMES: ohne Beruf tragen sie Kleid und Kopftuch statt der Männerfigur
const WOMEN := ["Gunda", "Ida", "Hilde", "Adela", "Mechthild", "Liutgard", "Walburga", "Frieda", "Irmgard", "Agnes", "Alheid", "Bertha",
	"Clothilde", "Dietlinde", "Elsbeth", "Erna", "Gerlinde", "Gertrud", "Hadwig", "Hedwig", "Hiltrud", "Imma", "Jutta", "Kunigunde",
	"Mathilde", "Notburga", "Oda", "Radegund", "Richardis", "Rotraut", "Sigrun", "Swanhild", "Ulrike", "Waltraud", "Wilburg", "Yrsa",
	"Kriemhild", "Ute", "Hildegard"]
var model_key := ""


## Figur und Bildnis nach Beruf ("Ida 12": die Nummer zählt nicht zum Namen)
static func figure(j: String, wname: String) -> String:
	var key: String = JOB_MODELS.get(j, "worker_idle")
	return "worker_farmer" if key == "worker_idle" and wname.get_slice(" ", 0) in WOMEN else key


## Lädt die Figur passend zum Beruf (beim Berufswechsel neu, samt Werkzeug und Rüstung).
func _build_model() -> void:
	var key: String = figure(job, worker_name) if guest() == 0 else "worker_knight"
	if not ResourceLoader.exists("res://assets/models/%s.glb" % key):   # Figur (noch) nicht da: Ersatz
		key = {"fish": "worker_fisher"}.get(job, "boy")
	if model and key == model_key:
		return
	model_key = key
	if model:
		remove_child(model)
		model.queue_free()   # nimmt Werkzeug, Bogen und Rüstungsteile an den Knochen mit
	tools.clear()
	_armor_parts.clear()
	model = load("res://assets/models/%s.glb" % key).instantiate()
	if guest() > 0:
		preload("res://scripts/rival.gd").dress(model, ([preload("res://scripts/tax.gd").CLOTH] + preload("res://scripts/rival.gd").CLOTH)[int(stats.get("house", 0))])
	model.scale = Vector3.ONE * (1.1 if key == "boy" else 1.0)
	add_child(model)
	anim = AnimUtil.setup(model, "worker")
	_make_tools()
	if sleeping == 2:
		model.rotation.x = -PI / 2
		model.position.y = 0.25
	if gear_vis:
		_refresh_gear()


## Werkzeuge an der rechten Hand und ein Bündel für den Rücken.
func _make_tools() -> void:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	skel = sk
	pose = WorkPose.new()
	sk.add_child(pose)
	_act_n = 1
	var att := BoneAttachment3D.new()
	att.bone_name = "wrist.R"
	sk.add_child(att)
	tool_holder = Node3D.new()
	tool_holder.position = Vector3(0, 0.08, 0.02)
	att.add_child(tool_holder)
	if model_key != "boy":   # Hand der neuen Figuren anders gedreht: Werkzeug wie beim Jungen halten
		tool_holder.basis = _hand_fix(sk, "wrist.R")
	pose.tool = tool_holder
	var wood := Color(0.42, 0.28, 0.14)
	var stone := Color(0.5, 0.5, 0.52)
	tools["wood"] = _item_tool("axe", Vector3(0, 0.14, 0), 0.0, 0.8)
	tools["stone"] = _item_tool("pickaxe", Vector3(0, 0.14, 0), 0.0, 0.8)
	tools["farm"] = _item_tool("hoe", Vector3(0.03, 0.14, 0), -0.1, 1.3)
	tools["ballista"] = Node3D.new()
	tool_holder.add_child(tools["ballista"])
	# Angel: langer Stock schräg nach vorn, Schnur hängt herab
	tools["fish"] = _tool([[Vector3(0.006, 0.9, 0.006), Color(0.9, 0.9, 0.85), Vector3(0, 0.66, 0.92)]])
	var rod := AnimUtil.rod()
	rod.transform = Transform3D(Basis(Vector3.RIGHT, 0.55) * Basis(Vector3.UP, PI), Vector3.ZERO) * rod.transform   # Ringe nach vorn unten
	tools["fish"].add_child(rod)
	tools["fish"].get_child(0).rotation.x = -0.52   # hängt von der Rutenspitze senkrecht herab
	# Pechsammler: Holzeimer mit Henkel, innen schwarz
	tools["pitch"] = _tool([])
	tools["pitch"].add_child(AnimUtil.bucket("pitch"))
	# Koch: Kochlöffel
	tools["cook"] = _tool([[Vector3(0.03, 0.45, 0.03), wood, Vector3(0, 0.15, 0)], [Vector3(0.09, 0.03, 0.12), wood.lightened(0.1), Vector3(0, 0.38, 0.03)]])
	# Werkstätten: Werkzeug nur während der Arbeit in der Hand
	var iron := Color(0.45, 0.45, 0.48)
	tools["mason"] = _tool([[Vector3(0.03, 0.36, 0.03), wood, Vector3(0, 0.1, 0)], [Vector3(0.06, 0.07, 0.15), iron, Vector3(0, 0.27, 0)]])
	tools["smelt"] = _tool([[Vector3(0.03, 0.36, 0.03), wood, Vector3(0, 0.1, 0)], [Vector3(0.07, 0.08, 0.17), iron.darkened(0.2), Vector3(0, 0.27, 0)]])
	tools["craft"] = _tool([[Vector3(0.03, 0.36, 0.03), wood, Vector3(0, 0.1, 0)], [Vector3(0.06, 0.07, 0.15), iron, Vector3(0, 0.27, 0)]])
	tools["saw"] = _tool([[Vector3(0.03, 0.12, 0.12), wood, Vector3(0, 0, 0)], [Vector3(0.008, 0.5, 0.1), iron.lightened(0.25), Vector3(0, 0.3, 0.01)]])
	tools["fletch"] = _tool([[Vector3(0.025, 0.11, 0.03), wood, Vector3(0, 0, 0)], [Vector3(0.007, 0.13, 0.025), iron.lightened(0.25), Vector3(0, 0.12, 0)]])
	tools["coal"] = _item_tool("shovel", Vector3(0, 0.22, 0), 0.0, 1.1)
	# Bogen in der linken Hand (nur am Bogenturm sichtbar)
	var att_l := BoneAttachment3D.new()
	att_l.bone_name = "wrist.L"
	sk.add_child(att_l)
	bow_node = Node3D.new()
	bow_node.position = Vector3(0, 0.08, 0.02)
	bow_node.rotation.x = PI / 2   # Bogen steht senkrecht vor der Faust
	if model_key != "boy":
		bow_node.basis = _hand_fix(sk, "wrist.L") * bow_node.basis
	bow_node.visible = false
	att_l.add_child(bow_node)
	pose.bow = bow_node
	bow_node.add_child(AnimUtil.bow_model())
	bow_arrow = preload("res://scripts/projectile.gd").arrow_model(0.5, true)   # dein Pfeilmodell, Spitze nach vorn
	bow_arrow.position = Vector3(0.021, 0.07, 0.1)
	bow_node.add_child(bow_arrow)
	_bow_string()
	# Bauer: Holzeimer in der linken Hand (Henkel in der Faust)
	farm_bucket = Node3D.new()
	farm_bucket.position = Vector3(0, 0.08, 0.02)
	if model_key != "boy":
		farm_bucket.basis = _hand_fix(sk, "wrist.L")
	farm_bucket.scale = Vector3.ONE * 0.5   # Hand der Figur ist groß skaliert: Eimer sonst wie eine Kiste
	farm_bucket.visible = false
	att_l.add_child(farm_bucket)
	farm_bucket.add_child(AnimUtil.bucket("water"))
	torch_node = Node3D.new()
	torch_node.visible = false
	att_l.add_child(torch_node)
	var stick := _part(Vector3(0.05, 0.55, 0.05), Color(0.36, 0.24, 0.12), Vector3(0, 0.12, 0))
	torch_node.add_child(stick)
	torch_node.add_child(_part(Vector3(0.08, 0.08, 0.08), Color(0.2, 0.14, 0.08), Vector3(0, 0.4, 0)))
	var flame: Node3D = load("res://scripts/torch_flame.gd").new()
	flame.size = 0.55
	flame.light_range = 7.0
	flame.light_energy = 1.2
	flame.position.y = 0.44
	torch_node.add_child(flame)
	if bundle == null:
		bundle = Node3D.new()
		bundle.position = Vector3(0, 1.15, -0.22)
		bundle.visible = false
		add_child(bundle)


static var _boy_hands := {}


## Drehung, die eine Hand der Figur so ausrichtet wie die Hand des Jungen (Ruhehaltung).
func _hand_fix(sk: Skeleton3D, bone: String) -> Basis:
	if _boy_hands.is_empty():
		var b: Node3D = load("res://assets/models/boy.glb").instantiate()
		var bs: Skeleton3D = b.find_children("*", "Skeleton3D", true, false)[0]
		for n in ["wrist.R", "wrist.L"]:
			_boy_hands[n] = _rest_basis(bs, b, n)
		b.free()
	return _rest_basis(sk, model, bone).inverse() * _boy_hands[bone]


func _rest_basis(sk: Skeleton3D, root: Node, bone: String) -> Basis:
	var t := sk.get_bone_global_rest(sk.find_bone(bone))
	var n: Node = sk
	while n != root and n is Node3D:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t.basis.orthonormalized()


func _part(size: Vector3, col: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	return mi


## Werkzeug aus assets/models/items an die Hand (Stiel entlang +Y, Kopf nach vorn).
func _item_tool(item: String, grip: Vector3, tilt: float, size: float) -> Node3D:
	var n := Node3D.new()
	n.add_child(AnimUtil.item_model(item, grip, tilt, -PI / 2 if item == "hoe" else (0.0 if item == "shovel" else PI / 2), size))   # Schneide nach vorn
	tool_holder.add_child(n)
	return n


func _tool(parts: Array) -> Node3D:
	var n := Node3D.new()
	var w := get_parent()
	for p in parts:
		var sz: Vector3 = p[0]
		if sz.x < 0.01 and sz.z < 0.01 or not w.has_method("_part_box"):   # Angelschnur
			n.add_child(_part(sz, p[1], p[2]))
		else:   # runder Stiel oder Kasten mit gebrochenen Kanten, Holz und Eisen mit Oberfläche
			n.add_child(w._part_cyl(sz.x * 0.5, sz.x * 0.62, sz.y, p[1], p[2]) if is_equal_approx(sz.x, sz.z) and sz.y > sz.x * 3.0 else w._part_box(sz, p[1], p[2]))
	if parts.size() > 1 and w.has_method("merge_parts"):
		w.merge_parts(n)
	tool_holder.add_child(n)
	return n


var _bundle_look := ""


## Last auf dem Rücken: Holz und Bretter als Bündel mit Riemen, alles andere im Weidenkorb.
func _refresh_bundle() -> void:
	var n := _carried()
	var kind := ""
	for k in carry:
		if carry[k] > 0 and (kind == "" or carry[k] > carry[kind]):
			kind = k
	bundle.visible = kind != ""
	var look := "%s%d" % [kind, clampi(ceili(n / 3.0), 1, 3)]
	if kind == "" or look == _bundle_look:
		return
	_bundle_look = look
	for c in bundle.get_children():
		c.queue_free()
	var w := get_parent()
	var big := 0.62 + 0.13 * clampi(ceili(n / 3.0), 1, 3)
	if kind in ["wood", "plank", "stick"]:
		for q in w._pile(kind, Vector3.ZERO, big):
			q.transform = Transform3D(Basis(Vector3.UP, PI / 2 if kind != "plank" else 0.0) * q.transform.basis, Vector3(0, -0.12, -0.12))
			bundle.add_child(q)
		for x in [-0.12, 0.12]:
			bundle.add_child(w._part_box(Vector3(0.035, 0.34, 0.025), Color(0.28, 0.17, 0.09), Vector3(x, 0.05, 0.03)))
		return
	if _basket == null:
		_basket = _make_basket()
	var b := MeshInstance3D.new()
	b.mesh = _basket
	b.position = Vector3(0, -0.2, -0.1)
	bundle.add_child(b)
	for q in w._pile(kind, Vector3(0, 0.02 + 0.03 * big, -0.1), big * 0.85):
		bundle.add_child(q)


static var _basket: Mesh


## Weidenkorb: geflochtene Bänder um stehende Ruten, oben ein dicker Rand.
static func _make_basket() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 28
	var rows := 9
	for y in rows:
		for i in seg:
			var q := []
			for c in [[i, y], [i + 1, y], [i + 1, y + 1], [i, y + 1]]:
				var a: float = c[0] * TAU / seg
				var h: float = c[1] / float(rows)
				q.append([a, h])
			var out := 0.012 if (i / 2 + y) % 2 == 0 else -0.004   # Geflecht: abwechselnd vor und hinter der Rute
			var col := Color(0.6, 0.43, 0.24).darkened(0.32 if out < 0.0 else 0.08 * (y % 2)) if y < rows - 1 else Color(0.42, 0.28, 0.15)
			if y == rows - 1:
				out = 0.02
			for j in [0, 1, 2, 0, 2, 3]:
				var a: float = q[j][0]
				var h: float = q[j][1]
				var rr := lerpf(0.13, 0.185, h) + out
				var n := Vector3(cos(a), 0.0, sin(a))
				st.set_color(col)
				st.set_normal((n + Vector3(0, 0.5 if j in [2, 3, 5] else -0.5, 0)).normalized())
				st.add_vertex(n * rr + Vector3(0, h * 0.3, 0))
	for i in seg:   # Boden
		for v in [Vector3.ZERO, Vector3(cos((i + 1) * TAU / seg), 0, sin((i + 1) * TAU / seg)) * 0.14, Vector3(cos(i * TAU / seg), 0, sin(i * TAU / seg)) * 0.14]:
			st.set_color(Color(0.4, 0.28, 0.16))
			st.set_normal(Vector3.DOWN)
			st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	st.set_material(m)
	return st.commit()


## Hat er das Werkzeug, das sein Beruf braucht? (Berufe ohne Werkzeug: immer ja)
func _share_state() -> void:
	if not Net.hosting or net_id == 0:
		return
	var a := activity()
	var r := idle_reason()
	_say_n += 1
	if a + r == _say_sent and _say_n < 10:   # ab und zu wiederholen: für später Beigetretene
		return
	_say_n = 0
	_say_sent = a + r
	Net.world_event("wsay", [net_id, a, r])


## Bestes passendes Werkzeug im Munitions- oder Werkstofflager: [Lager, Gegenstand] oder [].
func _spare_tool() -> Array:
	var list: Array = JOB_TOOLS.get(job, []).duplicate()
	list.reverse()   # das beste zuerst
	for id in list:
		for st in get_tree().get_nodes_in_group("ammo_depots") + get_tree().get_nodes_in_group("storages"):
			if st.spare(id) > 0:
				return [st, id]
	return []


func _has_tool() -> bool:
	return not JOB_TOOLS.has(job) or gear.tool in JOB_TOOLS[job]


## Werkzeug einmal benutzt: nutzt sich ab wie beim Spieler; zerbrochen wartet er am Feuer auf ein neues.
func _wear_tool() -> void:
	if gear.tool == "" or not Game.DURABILITY.has(gear.tool):
		return
	tool_wear += 1
	if tool_wear < Game.max_wear(gear.tool) * TOOL_LIFE:
		return
	var broken: String = gear.tool
	tool_wear = 0
	gear.tool = ""
	_refresh_gear()
	_drop_target.call_deferred()   # erst nach diesem Arbeitsschritt: der Aufrufer benutzt target noch (sonst Absturz "chop in base Nil")
	Game.notify_all("%s: %s worn out – %s" % [worker_name, Game.item_name(broken), "I'll wait at the campfire for a new tool." if _spare_tool().is_empty() else "I'll get a new one from the storage."])


## Passendes Werkzeug aus der Ausrüstung (Axt fürs Holz, Spitzhacke für Stein), sonst "".
func _job_tool() -> String:
	if job == "wood" and gear.tool in ["hand_axe", "wood_axe", "axe", "iron_axe"]:
		return gear.tool
	if job == "stone" and gear.tool in ["hand_axe", "wood_pickaxe", "pickaxe", "iron_pickaxe"]:
		return gear.tool
	if job == "fish" and gear.tool == "fishing_rod":
		return gear.tool
	return ""


## Gegenstand aus dem Vorrat des Spielers anlegen (alter Gegenstand kommt zurück).
## Ausrüstungsplätze, die für seinen Beruf Sinn ergeben (Rüstung immer, Werkzeug nur wenn er eins braucht).
func gear_slots() -> Array:
	# Rüstung hat jeder; Werkzeug nur, wenn der Beruf eins braucht; Schwert nur der Krieger
	return ARMOR_SLOTS + (["tool"] if JOB_TOOLS.has(job) else []) + (["weapon"] if job in ["warrior", "healer"] else [])


func can_equip(id: String) -> bool:
	var slot := Game.gear_slot(id)
	if slot in ARMOR_SLOTS:
		return true
	if slot == "weapon":
		return id in Game.WORKER_STAFFS if job == "healer" else job == "warrior" and id not in Game.WORKER_STAFFS
	return slot == "tool" and id in JOB_TOOLS.get(job, [])


func equip(id: String) -> bool:
	var slot := Game.gear_slot(id)
	if slot == "" or Game.count(id) <= 0 or not can_equip(id):
		return false
	if puppet:   # Mitspieler: Gegenstand aus dem eigenen Rucksack, der Host legt ihn an
		Game.remove_items({id: 1})
		Net.send("wgear", [net_id, slot, id, multiplayer.get_unique_id()])
		gear[slot] = id
		_refresh_gear()
		return true
	Game.remove_items({id: 1})
	if gear[slot] != "":
		_return_tool(slot)
		Game.add_item(gear[slot], 1)
	if slot == "tool":   # er nimmt das angebrauchte Stück aus dem Vorrat, der Rest des Stapels ist neu
		tool_wear = int(Game.wear.get(id, 0)) * TOOL_LIFE
		Game.wear[id] = 0
	gear[slot] = id
	_refresh_gear()
	_drop_target()
	return true


## Platz leeren: Gegenstand zurück in den Vorrat.
func unequip(slot: String) -> void:
	if gear[slot] == "":
		return
	if puppet:   # der Host schickt den Gegenstand in unseren Rucksack
		Net.send("wgear", [net_id, slot, "", multiplayer.get_unique_id()])
		gear[slot] = ""
		_refresh_gear()
		return
	_return_tool(slot)
	Game.add_item(gear[slot], 1)
	gear[slot] = ""
	_refresh_gear()
	_drop_target()


## Werkzeug zurück in den Vorrat: seine Abnutzung geht mit (als das angebrauchte Stück des Stapels).
## shortcut: mit einem schon angebrauchten Stück im Vorrat zählt das stärker abgenutzte; im Mehrspieler nur beim Host
func _return_tool(slot: String) -> void:
	if slot != "tool" or tool_wear <= 0:
		return
	Game.wear[gear.tool] = maxi(int(Game.wear.get(gear.tool, 0)), tool_wear / TOOL_LIFE)
	tool_wear = 0


## Ausrüstungsplatz durchschalten: nächster passender Gegenstand aus dem Vorrat (oder leer).
func cycle_gear(slot: String) -> String:
	var options: Array = [""] + Game.GEAR[slot]
	var i := options.find(gear[slot])
	for k in range(1, options.size() + 1):
		var cand: String = options[(i + k) % options.size()]
		if cand == "":
			unequip(slot)
			break
		if Game.count(cand) > 0 and equip(cand):
			break
	return gear[slot]


var moving_to_spot := false


# ---------------------------------------------------------------- Heilerin
const HEAL_AT := 0.4        # Truppen laufen zu ihr, wenn sie weniger Leben haben (Anteil)
const HEAL_RATE := 8.0      # Leben je Sekunde bei Arbeitern und Truppen
const HEAL_PLAYER := 3.0    # ... beim Spieler
const HEAL_REACH := 11.0    # so weit reicht der Heilstrahl
const MEND_MAX := 60.0      # kommt er so lange nicht bei ihr an, gibt er es für eine Weile auf
var mending := false        # Truppe: auf dem Weg zur Heilerin oder in Behandlung
var _mend_t := 0.0
var _heal_fx := 0.0


## Verletzte Truppen (Krieger, Schützen) laufen zur nächsten Heilerin und bleiben, bis sie fast gesund sind.
func _mend(delta: float) -> bool:
	_mend_t -= delta
	if not (job == "ballista" or job in ["warrior", "archer"] and hold) or (not mending and (hp > MAX_HP * HEAL_AT or _mend_t > 0.0)):   # wer mitläuft, hat die Heilerin bei sich
		mending = false
		return false
	var h: Node3D = null
	for w in get_tree().get_nodes_in_group("workers"):
		if w.job == "healer" and w.is_alive() and w.gear.weapon != "" and _flat(w.global_position) < 70.0 and (h == null or _flat(w.global_position) < _flat(h.global_position)):
			h = w
	if h == null or hp >= MAX_HP * 0.95:
		mending = false
		_mend_t = 0.0
		return false
	if not mending:
		mending = true
		_mend_t = MEND_MAX
		errand = {}
		if manning and is_instance_valid(manning):
			var mt := manning
			_release()
			global_position = mt.exit_pos()
		_drop_target()
		target = null
		_pat_foe = null
	fighting = false
	fleeing = false
	moving = false
	no_way = false
	if _go(h.global_position, HEAL_REACH - 5.0, delta, 3.0):
		_mend_t = MEND_MAX
		rotation.y = lerp_angle(rotation.y, atan2(h.global_position.x - global_position.x, h.global_position.z - global_position.z), 8 * delta)
	elif _mend_t <= 0.0:   # kommt nicht hin
		mending = false
		_mend_t = MEND_MAX
	return true


## Zieht mit dem Trupp: hält sich hinter den Kriegern und heilt mit dem Stab den am schwersten Verletzten in Reichweite.
func _healer(delta: float) -> void:
	var foe := _squad_foe(24.0)
	fighting = foe != null
	var best: Node3D = null
	var far: Node3D = null   # verletzt, aber noch zu weit weg
	var bk := 0.97
	if gear.weapon != "":
		for w in get_tree().get_nodes_in_group("workers"):
			var k: float = w.hp / w.MAX_HP
			if w == self or not w.is_alive() or k >= bk:
				continue
			var d: float = w.global_position.distance_to(global_position)
			if d < HEAL_REACH:
				best = w
				bk = k
			elif d < 25.0 and w.job in SQUAD and far == null:
				far = w
	var pl: Node3D = get_parent().player
	if _treat_player(delta) and pl.hp / Game.hp_max() < bk:
		best = pl
	elif best == null and gear.weapon != "":
		for r in Net.remotes.values():   # Mitspieler rechnen ihr Leben selbst, hier nur Strahl und Haltung
			if is_instance_valid(r) and r.hp > 0 and r.hp < 97.0 and r.global_position.distance_to(global_position) < HEAL_REACH:
				best = r
	target = best
	if best != null and best.is_in_group("workers"):
		best.hp = minf(best.MAX_HP, best.hp + HEAL_RATE * delta)
		best._update_label()
	heal_at = best.global_position + Vector3.UP * 1.1 if best else Vector3.INF
	if best:
		work_t = fmod(work_t + delta / ACT_TIME.heal, 1.0)
		_heal_fx -= delta
		if _heal_fx <= 0.0:
			_heal_fx = 0.9
			FxLib.burst(get_parent(), heal_at, Color(0.55, 0.95, 0.5), 7, 0.7, 0.03)
	# Wohin? Weg vom nahen Gegner, sonst hinter die eigenen Leute, sonst dem Spieler nach
	if foe and _flat(foe.global_position) < 6.0:
		_go(global_position + _away(foe) * 5.0, 0.4, delta, 3.0)
	elif best:
		_halt()
	elif foe or far:
		var spot := _behind(foe, 5.5) if foe else far.global_position
		if _flat(spot) > (1.8 if foe else HEAL_REACH - 2.0):
			_go(spot, 1.0, delta, 3.0)
		else:
			_halt()
	else:
		_follow(delta)
		return
	var look: Node3D = best if best else (foe if foe else far)
	if look and not moving:
		rotation.y = lerp_angle(rotation.y, atan2(look.global_position.x - global_position.x, look.global_position.z - global_position.z), 8 * delta)


# ---------------------------------------------------------------- Trupp: Krieger vorn, Bogenschützen und Heilerin dahinter
const SQUAD := ["warrior", "archer", "healer"]
var attack_t := 0.0     # > 0: Befehl "Angriff", sucht Gegner auch weiter weg
var boss_peer := 1      # Spieler, dem er folgt (wer zuletzt befohlen hat)


## Befehl an den ganzen Trupp: "follow", "hold" oder "attack".
func squad_order(o: String, peer: int) -> void:
	if _forward("squad_order", [o, peer]):
		hold = o == "hold"
		return
	boss_peer = peer
	hold = o == "hold"
	hold_pos = global_position
	attack_t = 40.0 if o == "attack" else 0.0


func _lead() -> Node3D:
	var r = Net.remotes.get(boss_peer) if Net.active and boss_peer != multiplayer.get_unique_id() else null
	return r if r != null and is_instance_valid(r) else get_parent().player


func _away(foe: Node3D) -> Vector3:
	var v: Vector3 = global_position - foe.global_position
	v.y = 0.0
	return v.normalized() if v.length() > 0.05 else Vector3.RIGHT


## Platz hinter der eigenen Reihe, vom Gegner aus gesehen.
func _behind(foe: Node3D, back: float) -> Vector3:
	var mid := Vector3.ZERO
	var n := 0
	for w in get_tree().get_nodes_in_group("workers"):
		if w.job == "warrior" and w.is_alive() and w.global_position.distance_to(global_position) < 30.0:
			mid += w.global_position
			n += 1
	if n == 0:
		var pl := _lead()
		mid = pl.global_position if pl else global_position
		n = 1
	mid /= n
	var v: Vector3 = mid - foe.global_position
	v.y = 0.0
	v = v.normalized() if v.length() > 0.3 else _away(foe)
	return mid + v * back + v.cross(Vector3.UP) * (float(net_id % 5) - 2.0) * 0.9   # nebeneinander statt übereinander


## Nächster Gegner bei ihm oder beim Spieler; in Stellung nur nahe am Posten, beim Angriff viel weiter.
func _squad_foe(reach: float) -> Node3D:
	var pl := _lead()
	var foe: Node3D = null
	var fd := INF
	var r := 45.0 if attack_t > 0.0 else reach
	for e in preload("res://scripts/foes.gd").awake(get_tree()):
		if e.hp <= 0 or absf(e.global_position.y - global_position.y) > (9.0 if job != "warrior" else 4.0):
			continue
		var d := global_position.distance_to(e.global_position)
		var dp: float = pl.global_position.distance_to(e.global_position) if pl else INF
		if hold:
			dp = INF
			if e.global_position.distance_to(hold_pos) > r:
				continue
		if (d < r or dp < r * 0.8) and d < fd:
			fd = d
			foe = e
	return foe


## Bogenschütze im Trupp: schießt aus der zweiten Reihe und weicht zurück, wenn ihm einer zu nahe kommt.
func _archer(delta: float) -> void:
	if bag.count("arrow") <= 0 and clock > restock_t:
		restock_t = clock + 4.0
		var depot = _depot_with("arrow")
		if depot and _flat(depot.global_position) < 60.0:
			errand = {"kind": "fetch", "from": depot, "to": null, "id": "arrow", "n": 40, "stage": 0}
	var foe := _squad_foe(PATROL_RANGE)
	fighting = foe != null
	_pat_scan -= delta
	if _pat_scan <= 0.0:
		_pat_scan = 0.3
		_pat_foe = _patrol_foe(attack_t > 0.0) if foe and bag.count("arrow") > 0 else null
	if not is_instance_valid(_pat_foe) or _pat_foe.hp <= 0:
		_pat_foe = null
	var near := foe != null and _flat(foe.global_position) < 3.2
	var aiming := _pat_foe != null and not near
	bow_node.visible = aiming
	pose.aim = move_toward(pose.aim, 1.0 if aiming else 0.0, delta * 4.0)
	if near:
		work_t = 0.0
		_go(global_position + _away(foe) * 5.0, 0.4, delta, 3.0)
	elif aiming:
		_halt()
		var to := _pat_foe.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 10 * delta)
		work_t += delta * (0.55 + stats.accuracy * 0.04)
		pose.draw = clampf(work_t * 1.2, 0.0, 1.0)
		bow_arrow.visible = work_t > 0.1
		_bow_string()
		if work_t >= 1.0:
			work_t = 0.0
			_patrol_shot(_pat_foe)
	elif foe:
		work_t = 0.0
		var spot := _behind(foe, 4.0)
		if attack_t > 0.0 and _flat(foe.global_position) > 20.0:
			spot = foe.global_position + _away(foe) * 15.0
		if _flat(spot) > 1.8:
			_go(spot, 1.0, delta, 3.0)
		elif bag.count("arrow") > 0:   # hinten angekommen, aber keine freie Schussbahn: näher heran
			_go(foe.global_position, 6.0, delta, 3.0)
		else:
			_halt()
	else:
		work_t = 0.0
		_follow(delta)


# ---------------------------------------------------------------- Rang: jeder überstandene Kampf zählt
const RANKS := [2, 5, 10, 17, 26]   # so viele Kämpfe für Rang 1..5
const RANK_HP := 12.0
var fights := 0
var _battle := 0.0
var _calm := 0.0
var _battle_scan := 0.0
var rank_label: Label3D


func rank() -> int:
	return RANKS.filter(func(n): return fights >= n).size() if job in SQUAD or job == "ballista" else 0


## Ein Kampf zählt, wenn er mindestens 3 s im Gefecht war und danach 8 s Ruhe ist.
func _count_fight(delta: float) -> void:
	if job not in SQUAD and job != "ballista":
		return
	_battle_scan -= delta
	if _battle_scan > 0.0:
		return
	_battle_scan = 0.5
	if fighting or _pat_foe != null or threat_t > 0.0 or manning != null and is_instance_valid(manning) and manning._nearest_enemy() != null:
		_battle += 0.5
		_calm = 0.0
	elif _battle > 0.0:
		_calm += 0.5
		if _calm >= 8.0:
			var before := rank()
			if _battle >= 3.0:
				fights += 1
			_battle = 0.0
			if rank() > before:
				hp += RANK_HP
				_update_label()
				Game.notify_all("%s is now rank %d" % [worker_name, rank()])


func _show_rank() -> void:
	var r := rank()
	if rank_label == null:
		if r == 0:
			return
		rank_label = Label3D.new()
		rank_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		rank_label.font_size = 56
		rank_label.outline_size = 12
		rank_label.pixel_size = 0.0036
		rank_label.modulate = Color(1.0, 0.84, 0.42)
		rank_label.position.y = 2.5
		rank_label.visibility_range_end = 28.0
		add_child(rank_label)
	rank_label.text = str(r)
	rank_label.visible = r > 0


# ---------------------------------------------------------------- Heilstrahl vom Stab zum Verletzten
var heal_at := Vector3.INF   # wohin sie gerade heilt (INF = nirgends)
var _beam: MeshInstance3D


func _beam_tick() -> void:
	var on := heal_at != Vector3.INF and job == "healer" and visible and is_alive()
	if _beam == null:
		if not on:
			return
		_beam = MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.035
		cy.bottom_radius = 0.02
		cy.height = 1.0
		cy.radial_segments = 8
		cy.rings = 0
		cy.cap_top = false
		cy.cap_bottom = false
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.4, 0.95, 0.45, 0.55)
		cy.material = m
		_beam.mesh = cy
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.top_level = true
		add_child(_beam)
	_beam.visible = on
	if not on:
		return
	var staff: Node3D = tool_holder.get_node_or_null("Sword/Tip") if tool_holder else null
	var from: Vector3 = staff.global_position if staff else global_position + Vector3.UP * 1.6
	var v := heal_at - from
	if v.length() < 0.1:
		_beam.visible = false
		return
	var w := 1.0 + 0.35 * sin(Time.get_ticks_msec() * 0.012)
	_beam.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, v.normalized())) * Basis.from_scale(Vector3(w, v.length(), w)), from + v * 0.5)


## Der Spieler an diesem Rechner (jeder rechnet sein eigenes Leben, auch neben dem Abbild der Heilerin).
func _treat_player(delta: float) -> bool:
	var p = get_parent().player
	if p == null or gear.weapon == "" or sleeping != 0 or p.hp <= 0.0 or p.downed > 0.0 or p.hp >= Game.hp_max() or p.global_position.distance_to(global_position) > HEAL_REACH:
		return false
	p.hp = minf(Game.hp_max(), p.hp + HEAL_PLAYER * delta)
	p.set_meta("tended_until", Time.get_ticks_msec() / 1000.0 + 0.3)
	Game.set_player_hp(p.hp)
	return true


## Krieger: folgt dem Spieler; sieht er (oder der Spieler) einen Gegner, geht er drauf los.
func _warrior(delta: float) -> void:
	var foe := _squad_foe(WARRIOR_AGGRO)
	fleeing = false
	if foe:
		fighting = true
		if _flat(foe.global_position) > 1.6:
			_go(foe.global_position, 1.5, delta, 3.0)
		else:
			_halt()
		rotation.y = lerp_angle(rotation.y, atan2(foe.global_position.x - global_position.x, foe.global_position.z - global_position.z), 10 * delta)
		return
	fighting = false
	_follow(delta)


## Kein Gegner da: Stellung halten oder dem Spieler nachlaufen (Bogenschützen und Heilerin weiter hinten).
func _follow(delta: float) -> void:
	var pl := _lead()
	if hold:   # zurück auf den Posten und stehen bleiben
		if _flat(hold_pos) > 0.6:
			_go(hold_pos, 0.4, delta, 3.0)
		else:
			_halt()
		return
	if pl == null:
		return
	var d := _flat(pl.global_position)
	if d > 60.0:   # zu weit zurückgefallen: holt auf
		global_position = pl.global_position + pl.global_transform.basis.z * (2.0 if pl == get_parent().player else -2.0) + Vector3.UP * 0.5
		velocity = Vector3.ZERO
		return
	# Mit Abstand nachlaufen wie eine Leibwache: erst losgehen, wenn der Spieler sich ein Stück entfernt hat,
	# dann bis auf etwa 3–5 m heran (jeder Krieger hält einen eigenen Abstand). Die Blickrichtung des
	# Spielers zählt nicht: Umschauen lässt die Krieger nicht um ihn herumlaufen.
	var n := 0
	var me := 0
	var push := Vector3.ZERO   # Abstand zu den anderen Kriegern halten
	for w in get_tree().get_nodes_in_group("workers"):
		if w.job not in SQUAD:
			continue
		if w == self:
			me = n
		else:
			var off: Vector3 = global_position - w.global_position
			off.y = 0
			if off.length() < 1.6:
				push += off.normalized() * (1.6 - off.length()) if off.length() > 0.05 else Vector3(randf() - 0.5, 0, randf() - 0.5)
		n += 1
	var follow_d := 3.2 + (me % 3) * 1.1 + (0.0 if job == "warrior" else 3.0)
	var away: Vector3 = global_position - pl.global_position
	away.y = 0
	if away.length() < 0.1:
		away = pl.global_transform.basis.z
		away.y = 0
	away = away.normalized()
	if d > follow_d + 2.5 or (moving_to_spot and d > follow_d + 0.3):
		var spot: Vector3 = pl.global_position + away * follow_d + push
		moving_to_spot = not _go(spot, 0.5, delta, 3.0)
	elif push.length() > 0.25:   # zu dicht an einem anderen Krieger: kurz zur Seite
		moving_to_spot = false
		_go(global_position + push.normalized(), 0.3, delta, 3.0)
	else:
		moving_to_spot = false
		_halt()
		var to_pl: Vector3 = pl.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(to_pl.x, to_pl.z), 3 * delta)


## Stehen bleiben (sonst rutscht er mit der alten Geschwindigkeit weiter).
func _halt() -> void:
	velocity.x = 0
	velocity.z = 0
	path.clear()


const STRIKE_TIME := 0.45
var _strike_t := 0.0


## Mit Waffe wehrt sich der Arbeiter gegen Gegner in Reichweite (Krieger auch mit Fäusten).
## Der Wert "Kampf" macht Schläge härter und schneller, er steigt mit jedem Treffer.
func _fight(delta: float) -> void:
	fight_cd -= delta
	if job in ["healer", "archer"] or (gear.weapon == "" and job != "warrior") or fight_cd > 0.0:
		return
	var fight: int = stats.get("fight", 5)
	for e in preload("res://scripts/foes.gd").awake(get_tree()):
		if e.hp > 0 and e.global_position.distance_to(global_position) < 2.0:
			fight_cd = 1.0 - fight * 0.04
			_strike_t = STRIKE_TIME   # Hieb ausholen und zuschlagen (Arm/Werkzeug-Schwung)
			rotation.y = atan2(e.global_position.x - global_position.x, e.global_position.z - global_position.z)
			if "provoker" in e:
				e.provoker = self   # der Getroffene wendet sich gegen diesen Arbeiter
			var base := 20.0 if gear.weapon == "iron_sword" else (17.0 if gear.weapon == "silver_sword" else (11.0 if gear.weapon == "sword" else 5.0))
			if gear.weapon == "silver_sword":
				base *= Game.silver_mult(e)
			e.take_damage(base * (0.7 + fight * 0.06) * (1.15 if Game.team_has("warcraft") else 1.0))
			_train("fight", 1.0)
			Sfx.play("hit", e.global_position + Vector3.UP, -6.0)
			FxLib.burst(e, e.global_position + Vector3.UP * 1.0, Color(0.9, 0.9, 0.85), 5, 1.5, 0.04)
			return
	fight_cd = 0.1   # niemand da: gleich noch einmal schauen, nicht in jedem Schritt


## Sichtbare Ausrüstung: Helm, Brustpanzer, Beinschienen, Stiefel (an den Knochen) und Schwert.
var _armor_parts: Array = []


## Gewölbtes Blech an einem Knochen (dome = nur die obere Hälfte, für den Helm).
func _bone_part(bone: String, size: Vector3, col: Color, pos: Vector3, dome := false) -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.is_hemisphere = dome
	sm.height = 0.5 if dome else 1.0
	sm.radial_segments = 24
	sm.rings = 10
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.6
	m.roughness = 0.6
	sm.material = m
	mi.mesh = sm
	mi.scale = size
	mi.position = pos
	att.add_child(mi)
	_armor_parts.append(att)


func _refresh_gear() -> void:
	if gear_vis == null:
		gear_vis = Node3D.new()
		add_child(gear_vis)
	for c in gear_vis.get_children():
		c.queue_free()
	for a in _armor_parts:
		a.queue_free()
	_armor_parts.clear()
	var metal := func(id: String) -> Color: return Color(0.8, 0.48, 0.25) if id.begins_with("copper") else (Color(0.25, 0.24, 0.26) if id == "chief_helmet" else Color(0.55, 0.56, 0.59))
	if gear.head != "":
		var c: Color = metal.call(gear.head)
		_bone_part("head", Vector3(0.27, 0.32, 0.31), c, Vector3(0, 0.14, 0.02), true)
		_bone_part("head", Vector3(0.3, 0.04, 0.35), c.darkened(0.2), Vector3(0, 0.145, 0.025))
		if gear.head == "chief_helmet":   # Hörner
			for sx in [-1, 1]:
				_bone_part("head", Vector3(0.05, 0.18, 0.05), Color(0.9, 0.85, 0.7), Vector3(sx * 0.15, 0.27, 0.0))
	for n in get_children():
		if n.has_meta("hat"):
			n.visible = gear.head == "" and model_key == "boy"   # Helm statt Mütze; eigene Figuren ohne
	if gear.chest != "":
		var c: Color = metal.call(gear.chest)
		_bone_part("spine03", Vector3(0.42, 0.52, 0.29), c, Vector3(0, -0.01, 0.0))
		for side in ["L", "R"]:   # Schulterstücke
			_bone_part("upperarm01." + side, Vector3(0.17, 0.2, 0.18), c.darkened(0.15), Vector3(0, 0.03, 0))
	if gear.legs != "":
		var c: Color = metal.call(gear.legs)
		for side in ["L", "R"]:
			_bone_part("upperleg01." + side, Vector3(0.22, 0.44, 0.23), c, Vector3(0, 0.2, 0))
	if gear.feet != "":
		var c: Color = metal.call(gear.feet).darkened(0.25)
		for side in ["L", "R"]:
			_bone_part("lowerleg01." + side, Vector3(0.17, 0.42, 0.18), c, Vector3(0, 0.22, 0))
	# Schwert in der rechten Hand (dasselbe Modell wie beim Spieler)
	if tool_holder:
		var old := tool_holder.get_node_or_null("Sword")
		if old:
			old.free()
	if gear.weapon != "" and tool_holder:
		var sw := Node3D.new()
		sw.name = "Sword"
		if gear.weapon in Game.WORKER_STAFFS:   # Heilerin: der Stab, untere Hälfte in der Faust
			var st := AnimUtil.staff_model(gear.weapon)
			st.position.y = 0.3
			sw.add_child(st)
			var tip := Node3D.new()
			tip.name = "Tip"
			tip.position.y = 1.0
			sw.add_child(tip)
			tool_holder.add_child(sw)
			return
		sw.add_child(AnimUtil.hand_model({"iron_sword": "sword_iron", "silver_sword": "sword_silver"}.get(gear.weapon, "sword_wood")))
		tool_holder.add_child(sw)


## Schütze am Geschütz: zum Ziel drehen; am Bogenturm Bogen spannen und loslassen,
## an Armbrüsten und Kanonen die Hände am Geschütz und beim Nachladen kurbeln.
func _shoot_pose(delta: float) -> void:
	var d: Vector3 = manning.aim_dir
	if Vector2(d.x, d.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 10 * delta)
	var reload := clampf(manning.cd / manning.w.cd, 0.0, 1.0)
	var archer: bool = manning.id == "archer_tower"
	bow_node.visible = archer
	pose.aim = move_toward(pose.aim, 1.0, delta * 4.0)
	if archer:
		# direkt nach dem Schuss Hand vorn (losgelassen), dann langsam wieder voll gespannt
		pose.draw = 1.0 - reload
		bow_arrow.visible = reload < 0.85
		_bow_string()
	else:
		pose.draw = (0.35 + 0.35 * sin(clock * 14.0)) if reload > 0.1 else 0.2


# ---------------------------------------------------------------- Bedürfnisse, Zufriedenheit, Schlaf
## Die vier Teile der Zufriedenheit (je 0..1).
func mood_parts() -> Dictionary:
	var w := get_parent()
	var housed := _has_home()
	var wx: float = {"clear": 1.0, "rain": 0.45, "storm": 0.15}.get(w.weather if w and "weather" in w else "clear", 1.0)
	if housed:   # mit Dach über dem Kopf stört schlechtes Wetter weniger
		wx = 1.0 - (1.0 - wx) * 0.4
	return {"Housing": 0.7 + 0.3 * home.furn_points() / (4.0 * Game.FURN_TIER[home.id]) if housed else 0.0,   # leere Stube: nur ein Dach über dem Kopf
		 "Food": minf(1.0, hunger / UNHAPPY_AT), "Water": minf(1.0, thirst / UNHAPPY_AT) * water_q, "Weather": wx}


func mood_target() -> float:
	if hunger <= 0.0 or thirst <= 0.0:   # verhungert/verdurstet: Zufriedenheit sinkt allmählich bis 0
		return 0.0
	var hz = get_parent().get("heating")
	if hz and hz.freezing():   # Winter ohne Holz und Kohle
		return 0.0
	var parts := mood_parts()
	var m := 0.0
	for k in MOOD_W:
		m += parts[k] * MOOD_W[k]
	for k in mood_extras():
		m += mood_extras()[k] / 100.0
	return clampf(m * 100.0 + (Game.camp_level - 1) * 4.0, 0.0, 100.0)   # größeres Lager: man lebt lieber hier


## Kleine Zusatzpunkte (Prozentpunkte): abwechslungsreiches und gekochtes Essen, ein gemütlich
## beleuchtetes Lager, Gesellschaft und ein Wachturm, der Sicherheit gibt. Alle 5 s neu berechnet.
func mood_extras() -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _extras_t < 5.0 and not _extras.is_empty():
		return _extras
	_extras_t = now
	var ex := {}
	var kinds := {}
	var cooked := 0
	for f in recent_food:
		kinds[f] = true
		if f in ["cooked_fish", "cooked_meat", "baked_potato", "bread", "smoked_meat", "smoked_fish"]:
			cooked += 1
	if kinds.size() >= 2:
		ex["Variety"] = mini(6, (kinds.size() - 1) * 2)
	if cooked >= 2:
		ex["Warm meals"] = 3
	var w := get_parent()
	if _has_home():
		var cozy: int = home.furn_mood()
		if cozy != 0:
			ex["Furniture" if cozy > 0 else "Too little furniture"] = cozy
		var spot: int = w.hood.score(home.global_position)
		if spot != 0:
			ex["Neighbourhood"] = spot
	if w and w.has_method("winter_store") and w.winter_store():
		ex["Winter stores"] = 4
	if w and "structures" in w:
		var torches := 0
		for c in w.structures:
			var st = w.structures[c]
			if is_instance_valid(st) and st.get("id") == "torch" and Vector2(c.x, c.z).length() < 22.0:
				torches += 1
		if torches > 0:
			ex["Cozy light"] = mini(5, torches)
	if w and w.get("heating"):
		var warm: int = w.heating.mood()
		if warm != 0:
			ex["Heating" if warm > 0 else "No heating"] = warm
	var mates := get_tree().get_nodes_in_group("workers").size() - 1
	if mates >= 2:
		ex["Company"] = 3 if mates < 5 else 5
	if not get_tree().get_nodes_in_group("watchtowers").is_empty():
		ex["Safety (watchtower)"] = 4
	if w and w.get("weather") == "clear" and w.get("hour") != null and w.hour > 18.0 and w.hour < 21.5:
		ex["Time off"] = 2
	_extras = ex
	return ex


## Zufriedene arbeiten schneller, unzufriedene langsamer.
func mood_mult() -> float:
	if mood < 25.0:
		return 0.6
	if mood < 50.0:
		return 0.85
	if mood > 80.0:
		return 1.15
	return 1.0


## Für den Hinweis an der Maus: ein Wert je Zeile, schon übersetzt.
func mood_lines() -> String:
	return tr(mood_text()).replace(": ", "\n").replace(", ", "\n")


func mood_text() -> String:
	var parts := mood_parts()
	var bits := []
	for k in MOOD_W:
		bits.append("%s %d %%" % [k, int(parts[k] * 100.0)])
	for k in mood_extras():
		bits.append("%s %+d" % [k, mood_extras()[k]])
	return "Happiness %d %%: %s" % [int(mood), ", ".join(PackedStringArray(bits))]


# ---------------------------------------------------------------- Lagerleben: Sprechblasen
var _talk_t := randf_range(15.0, 60.0)
const TALK := {
	"hungry": ["My stomach is growling...", "Is there anything to eat today?", "I'm hungry!"],
	"thirsty": ["I need water.", "My throat is bone dry.", "Is the well far?"],
	"sad": ["This can't go on.", "I'm thinking about leaving...", "No roof over my head..."],
	"happy": ["Nice day today!", "Good camp here.", "I like it here.", "Things are going well today!"],
	"rain": ["Rain again.", "I'm soaking wet.", "Hopefully the roof holds."],
	"night": ["I hear wolves...", "Stay alert tonight.", "The fire is nice and warm."],
	"wood": ["One more tree...", "Plenty of wood here.", "Watch out, it's about to fall!"],
	"stone": ["Stone by stone.", "My back...", "This rock is tough."],
	"farm": ["The seeds are coming up nicely.", "Harvest soon.", "Things are growing here."],
	"fish": ["Anything biting?", "Fish for dinner today!", "Nice and calm..."],
	"cook": ["Do you smell that?", "Food's almost ready!", "More salt..."],
	"warrior": ["Let them come!", "My sword is ready.", "I'm keeping watch."],
	"ballista": ["I have them in my sights.", "Bolts are loaded."],
	"archer": ["I have your back.", "One arrow, one foe."],
	"healer": ["Hold still.", "Who is hurt?", "Fresh herbs, clean bandages."],
}


## Ab und zu sagt ein Arbeiter etwas (nur zu sehen, wenn man in der Nähe ist).
var _greet_cd := randf_range(5.0, 20.0)
var _wave_t := 0.0
const GREET := ["Hello!", "Hi there!", "All good?", "Good to see you!", "Morning!"]


## Kommt der Spieler nah vorbei, winkt der Arbeiter kurz (höchstens alle ein, zwei Minuten).
func _greet_tick(delta: float) -> void:
	_greet_cd -= delta
	if _wave_t > 0.0:
		_wave_t -= delta
		if pose:
			pose.wave = clampf(minf(_wave_t, 1.8 - _wave_t) * 4.0, 0.0, 1.0)
		if _wave_t <= 0.0 and pose:
			pose.wave = 0.0
		return
	if _greet_cd > 0.0 or sleeping > 0 or not is_alive() or not visible or pose == null:
		return
	if pose.aim > 0.01 or absf(pose.swing) > 0.05 or manning or pose.act != "":
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(global_position + Vector3.UP * 1.5)
	if d > 5.0 or d < 1.2:
		return
	_greet_cd = randf_range(90.0, 160.0)
	_wave_t = 1.8
	if randf() < 0.5:
		say(GREET.pick_random())


## Heimweg im Dunkeln mit Fackel (auch beim Mitspieler, daher nur aus Uhrzeit, Beruf und Bewegung).
func _going_home(w: Node) -> bool:
	return w.hour >= 19.2 and w.hour < 22.0 and job not in DEFENDER_JOBS and job not in SQUAD and (pose == null or pose.act == "") \
			and (_p_speed > 0.4 if puppet else _sleep_walk > 0.0)


## Krieger: nachts (wach, draußen) Fackel in der linken Hand, immer aufrecht gehalten.
func _torch_tick() -> void:
	if torch_node == null:
		return
	var w := get_parent()
	var on: bool = sleeping == 0 and is_alive() and visible and w != null and bool(w.get("is_night") if job == "warrior" else _going_home(w))
	if torch_node.visible != on:
		torch_node.visible = on
	if on:
		var gt := torch_node.global_transform
		torch_node.global_transform = Transform3D(Basis.from_euler(Vector3(0.25, rotation.y, 0)), gt.origin)


func _talk_tick(delta: float) -> void:
	_talk_t -= delta
	if _talk_t > 0.0:
		return
	_talk_t = randf_range(40.0, 110.0)
	if sleeping > 0 or not is_alive() or not visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(global_position) > 22.0:
		return
	var w := get_parent()
	var pool := []
	if hunger < 30.0:
		pool += TALK.hungry
	if thirst < 30.0:
		pool += TALK.thirsty
	if mood < 40.0:
		pool += TALK.sad
	if pool.is_empty():
		if w and w.get("weather_k") != null and w.weather_k > 0.5:
			pool += TALK.rain
		elif w and w.get("is_night"):
			pool += TALK.night
		if mood > 70.0:
			pool += TALK.happy
		pool += TALK.get(job, [])
	if pool.is_empty():
		return
	say(pool[randi() % pool.size()])


func say(text: String) -> void:
	var old := get_node_or_null("Bubble")
	if old:
		old.free()
	var b := Label3D.new()
	b.name = "Bubble"
	b.text = text
	b.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	b.font_size = 44
	b.pixel_size = 0.004
	b.outline_size = 12
	b.modulate = Color(1, 0.97, 0.85)
	b.position.y = 2.55
	b.no_depth_test = false
	add_child(b)
	var tw := b.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(b, "modulate:a", 0.0, 0.8)
	tw.tween_callback(b.queue_free)


## Lange sehr unzufrieden: erst eine Warnung, dann packt er seine Sachen und geht.
func _check_leave() -> void:
	if mood < LEAVE_MOOD:
		unhappy_t += 1.0
	else:
		unhappy_t = maxf(0.0, unhappy_t - 3.0)
	if unhappy_t >= LEAVE_AFTER * 0.5 and unhappy_t < LEAVE_AFTER * 0.5 + 1.0:
		Game.alert_all("⚠ %s is very unhappy and wants to leave the camp!" % worker_name)
	if unhappy_t >= LEAVE_AFTER:
		leave_camp()


## Alles, was er bei sich hat (Tasche, Last auf dem Rücken, Ausrüstung), zum Hinlegen; danach hat er nichts mehr.
func _belongings() -> Dictionary:
	var left := bag.contents()
	for k in carry:
		if carry[k] > 0:
			left[k] = left.get(k, 0) + carry[k]
	carry = {}
	_refresh_bundle()
	for slot in gear:
		if gear[slot] != "":
			left[gear[slot]] = left.get(gear[slot], 0) + 1
			gear[slot] = ""
	return left


func leave_camp(why := "") -> void:
	if guest() > 0:
		gear.weapon = ""   # sein Schwert gehört dem König
	if sleeping > 0:
		_wake()
	get_parent().drop_items(idle_spot + Vector3.UP * 0.6, _belongings())   # lässt er am Lagerfeuer liegen
	_refresh_gear()
	for i in bag.slots.size():
		bag.slots[i] = {}
	bag.changed.emit()
	_release()
	_drop_target()
	target = null
	errand = {}
	remove_from_group("workers")
	add_to_group("leaving")   # Mitspieler sehen ihn noch weggehen
	collision_layer = 0
	leaving = 25.0
	home = null
	if guest() == 0 or why != "":   # die Soldaten des Königs melden sich gemeinsam ab (tax.gd)
		Game.announce_all(why if why != "" else "%s is unhappy and leaves the camp!\nTheir belongings lie at the campfire." % worker_name)


func _walk_away(delta: float) -> void:
	leaving -= delta
	var away := Vector3(global_position.x, 0, global_position.z)
	away = away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	velocity.x = away.x * 3.0
	velocity.z = away.z * 3.0
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif is_on_wall():
		velocity.y = 6.0
	move_and_slide()
	rotation.y = lerp_angle(rotation.y, atan2(away.x, away.z), 6.0 * delta)
	AnimUtil.loop(anim, "walk")
	_update_pose(delta, true)
	if leaving <= 0.0:
		queue_free()


func _has_home() -> bool:
	return home != null and is_instance_valid(home) and home.hp > 0


## Freie Hütte suchen (eine Hütte = ein Arbeiter).
func _find_home() -> void:
	if _has_home():
		return
	home = null
	var best: Node = null
	var bd := INF
	for h in get_tree().get_nodes_in_group("huts"):
		if h.hp <= 0:
			continue
		var n := 0
		for o in get_tree().get_nodes_in_group("workers"):
			if o != self and o.get("home") == h:
				n += 1
		if n >= Game.HOUSE_BEDS.get(h.id, 1):
			continue
		var d: float = h.global_position.distance_to(idle_spot)
		if d < bd:
			bd = d
			best = h
	if best:
		home = best
		best.hut_refresh()


## Schlafenszeit? Arbeiter schlafen nachts, Schützen tagsüber; Krieger schlafen nie.
func _sleep_time(ignore_threat := false) -> bool:
	var w := get_parent()
	if job in SQUAD:   # der Trupp schläft nie
		return false
	if w == null or not "hour" in w or (threat_t > 0.0 and not ignore_threat) or _wake_t > clock:
		return false
	var h: float = w.hour
	if job in DEFENDER_JOBS:
		return h >= 9.5 and h < 16.5 and not w.wave_near   # 30 min Puffer: vor Einbruch der Nacht schon wach, morgens noch eine halbe Stunde länger
	return h >= 19.2 + 0.7 * fposmod(worker_name.hash() * 0.001, 1.0) or h < 6.5   # Feierabend zwischen 19:12 und 19:54: sie gehen nach und nach heim


const HouseYard := preload("res://scripts/house_yard.gd")


func _bed_spot() -> Vector3:
	if _has_home():
		return home.global_transform * (Vector3(0, 0, 1.9) if home.has_meta("small") else Vector3(HouseYard.PLACE[home.id].x + HouseYard.DOOR[home.id], 0, 2.25))   # vor Tür oder Gartentor
	return idle_spot


## Schlafen gehen / schlafen / aufwachen. true = mehr ist gerade nicht zu tun.
func _sleep(delta: float) -> bool:
	var want := _sleep_time() and errand.is_empty() and not fighting and not fleeing and (not delivering or store_full)
	if want and sleeping == 0 and not carry.is_empty() and not store_full:   # erst die letzte Lieferung ablegen, dann ins Bett
		_drop_target()
		target = null
		delivering = true
		return false
	if sleeping > 0:
		# Wer schläft, bleibt liegen, auch wenn Gegner kommen (nur ein Treffer weckt ihn)
		if not (_sleep_time(true) and errand.is_empty()) or (sleeping == 1 and not _has_home()):
			_wake()
			return false
		if sleeping == 2 and _has_home():   # Hütte frei geworden: umziehen
			_wake()
			return false
		velocity = Vector3.ZERO
		return true
	if not want:
		_sleep_walk = 0.0
		return false
	if manning:
		var mt := manning
		_release()
		global_position = mt.exit_pos()
		target = null
	_drop_target()
	if job == "ballista" and _want_water():   # nach der Schicht erst trinken
		return false
	moving = false
	no_way = false
	_sleep_walk += delta
	if _go(_bed_spot(), 0.6, delta, 2.0) or _sleep_walk > 40.0:
		_lie_down()
	else:
		move_and_slide()
		AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * 0.8)
		_update_pose(delta, moving)
	return true


## Zuflucht: greift jemand das Dorf an, rennen unbewaffnete Bewohner ins Stadthaus und schießen aus den Fenstern
## (sleeping = 3). Wer dort schon schläft, steht auf und schießt mit. true = damit beschäftigt.
func _take_shelter(delta: float) -> bool:
	var w := get_parent()
	if job in SQUAD or not _has_home() or home.id != "big_house" or not "wave_near" in w:
		if sleeping == 3:
			_wake()
		return false
	_shelter_t -= delta
	if _shelter_t <= 0.0:
		_shelter_t = 0.7
		_shelter = _danger()
	if sleeping == 3:
		if not _shelter:
			_wake()
			_wake_t = 0.0   # nachts gleich wieder ins Bett
			return false
		velocity = Vector3.ZERO
		home.window_shots(delta)
		return true
	if not _shelter:
		return false
	if sleeping == 0:
		if manning or gear.weapon != "" or job in DEFENDER_JOBS or _flat(home.global_position) > 60.0:
			return false
		_drop_target()
		target = null
		moving = false
		no_way = false
		fleeing = true
		if not (_go(_bed_spot(), 0.8, delta, 3.2) or _flat(home.global_position) < 2.6):
			if no_way:
				return false   # kommt nicht hin: läuft davon wie sonst
			move_and_slide()
			AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * 1.35)
			_update_pose(delta, moving)
			return true
	fleeing = false
	if sleeping != 1:
		_lie_down()
	if sleeping == 1:
		sleeping = 3
		home.hut_refresh()
		_update_label()
	return sleeping == 3


var _shelter := false
var _shelter_t := randf() * 0.7


## Gegner beim Stadthaus oder gleich bei ihm selbst (bleibt noch etwas weiter wachsam, solange er drin ist).
func _danger() -> bool:
	var r := 34.0 if sleeping == 3 else 26.0
	for e in preload("res://scripts/foes.gd").awake(get_tree()):
		if e.hp > 0 and (e.global_position.distance_squared_to(home.global_position) < r * r or sleeping == 0 and e.global_position.distance_squared_to(global_position) < 144.0):
			return true
	return false


func _foe_near(r: float) -> bool:
	for e in preload("res://scripts/foes.gd").awake(get_tree()):
		if e.hp > 0 and e.global_position.distance_squared_to(global_position) < r * r:
			threat_t = 5.0
			return true
	return false


func _lie_down() -> void:
	velocity = Vector3.ZERO
	_sleep_walk = 0.0
	if _has_home():
		sleeping = 1
		global_position = home.global_transform * (Vector3.ZERO if home.has_meta("small") else HouseYard.PLACE[home.id]) + Vector3.UP * 0.1
		visible = false
		collision_layer = 0
		home.hut_refresh()
	else:
		sleeping = 2
		_lie_pose(true)
	_update_label()


func _lie_pose(on: bool) -> void:
	if model:
		model.rotation.x = -PI / 2 if on else 0.0
		model.position.y = 0.25 if on else 0.0
	if anim:
		if on:
			anim.pause()
		else:
			anim.play()


func _wake() -> void:
	if sleeping in [1, 3]:
		visible = true
		collision_layer = 2
		if _has_home():
			global_position = _bed_spot() + Vector3.UP * 0.2
			home.hut_refresh()
	elif sleeping == 2:
		_lie_pose(false)
	sleeping = 0
	_wake_t = clock + 20.0   # nicht gleich wieder hinlegen
	_update_label()


## Schützen verlassen ihren Posten nicht zum Trinken: sie trinken nach der Schicht, bevor sie schlafen gehen.
func _on_watch() -> bool:
	var w := get_parent()
	return job == "ballista" and w != null and "hour" in w and (w.hour < 9.5 or w.hour >= 16.5)


## Durstig? Zum Brunnen oder Wasserfass, sonst an einen Graben oder Bach in der Nähe, sonst an den See.
func _want_water() -> bool:
	if thirst >= (90.0 if job == "ballista" else _need_at()) or not errand.is_empty() or clock < drink_check or _on_watch():
		return false
	drink_check = clock + 5.0
	var best: Node = null
	var bd := 90.0
	for s in get_tree().get_nodes_in_group("water_sources"):
		if s.hp <= 0 or (s.id == "water_barrel" and s.get_meta("water", 0) <= 0):
			continue
		if ignore.get(s.get_instance_id(), 0.0) > clock:
			continue
		var d: float = s.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = s
	var w := get_parent()
	# Bach, See oder umgeleitetes Wasser: sobald es näher ist als ein Brunnen (bei etwa gleichem Weg lieber der Brunnen)
	var ditch: Vector3 = w.ditch_spot(global_position, minf(45.0, bd - 4.0)) if clock > ditch_check else Vector3.INF
	if ditch != Vector3.INF:
		errand = {"kind": "drink", "to": ditch, "id": "water", "n": 1, "stage": 0, "ditch": true}
		return true
	if best:
		errand = {"kind": "drink", "to": best, "id": "water", "n": 1, "stage": 0}
		return true
	var spot: Dictionary = w.fishing_spot(w.nearest_explored_lake(global_position), global_position, self)
	if spot.is_empty():   # der See ist ausgetrocknet: weiter weg nach Wasser suchen
		ditch = w.ditch_spot(global_position, 90.0) if clock > ditch_check else Vector3.INF
		if ditch == Vector3.INF:
			drink_check = clock + 15.0
			return false
		errand = {"kind": "drink", "to": ditch, "id": "water", "n": 1, "stage": 0, "ditch": true}
		return true
	errand = {"kind": "drink", "to": spot.pos, "id": "water", "n": 1, "stage": 0}
	return true


const DRINK_SECS := 3.2   # zweimal schöpfen


func _drink_errand(delta: float) -> void:
	var to = errand.to
	var spot: Vector3
	if to is Vector3:
		spot = to
	elif is_instance_valid(to):
		spot = to.global_position
	else:
		errand = {}
		return
	if not _go(spot, 0.7 if to is Vector3 else (2.1 if to.id == "well" else 1.4), delta):
		return
	if not errand.has("t"):   # angekommen: zum Wasser drehen und trinken
		errand.t = 0.0
		var at := spot
		if to is Vector3:
			for q in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				if get_parent().water_level(spot.x + q.x, spot.z + q.z) > -INF:
					at = spot + q
		errand.face = atan2(at.x - global_position.x, at.z - global_position.z)
	errand.t += delta
	rotation.y = lerp_angle(rotation.y, errand.face, minf(1.0, delta * 8.0))
	if errand.t < DRINK_SECS:
		return
	if to is Node:
		if to.id == "water_barrel":
			if to.get_meta("water", 0) <= 0:
				errand = {}
				return
			to.set_barrel(to.get_meta("water", 0) - 1)
			Net.send("meta", [to.cells[0], "water", to.get_meta("water")])
		water_q = 1.0
	else:
		water_q = 0.7   # Seewasser ist nicht so gut
	thirst = 100.0
	Sfx.play("drink", global_position + Vector3.UP, -10.0)
	errand = {}


# ---------------------------------------------------------------- Mehrspieler
## Abbild: Befehl an den Host schicken (true = weitergeleitet, nicht selbst ausführen).
func _forward(method: String, args: Array) -> bool:
	if not puppet:
		return false
	Net.send("wcmd", [net_id, method, args])
	return true


## Tasche befüllen (aus dem eigenen Rucksack). Gibt zurück, was nicht hineinpasst.
func bag_put(id: String, n: int) -> int:
	var left: int = bag.add(id, n)
	Game.remove_items({id: n - left})
	if puppet and n - left > 0:
		Net.send("wbag", [net_id, id, n - left, multiplayer.get_unique_id()])
	return left


## Aus der Tasche in den eigenen Rucksack.
func bag_take(id: String, n: int) -> void:
	if puppet:   # der Host nimmt es heraus und schickt es uns
		bag.take(id, n)
		Net.send("wtake", [net_id, id, n, multiplayer.get_unique_id()])
		return
	Game.add_item(id, bag.take(id, n))


## Host: ein Mitspieler tauscht Ausrüstung (das Alte geht an ihn zurück).
func net_gear(slot: String, id: String, peer: int) -> void:
	var old: String = gear.get(slot, "")
	gear[slot] = id
	if slot == "tool":
		tool_wear = 0
	_refresh_gear()
	_drop_target()
	Net.give_to(peer, old, 1)


func net_bag_put(id: String, n: int, peer: int) -> void:
	Net.give_to(peer, id, bag.add(id, n))


func net_bag_take(id: String, n: int, peer: int) -> void:
	Net.give_to(peer, id, bag.take(id, n))


## Zustand für Mitspieler.
var _snap_n := 0


func snap() -> Array:
	_snap_n += 1
	return [net_id, worker_name, global_position, rotation.y, job, hp, gear, carry, pose.swing if pose else 0.0,
		pose.bend if pose else 0.0, hat_hue, hold, area if not area.has("patrol") or _snap_n % 15 == 1 else 0, stats, sleeping, mood, thirst, hunger, water_q,
		home.cells[0] if _has_home() and not home.cells.is_empty() else null, bag.slots, job_t,
		[pose.act, pose.phase, _act_rate * _act_n] if pose and pose.act != "" else (["aim", pose.draw, 0.0] if _bowman() and bow_node.visible else []), fights, heal_at]


func puppet_apply(s: Array) -> void:
	if _p_pos == Vector3.ZERO:
		global_position = s[2]
		rotation.y = s[3]
		collision_mask = 0
	_p_pos = s[2]
	_p_rot = s[3]
	var was_name := worker_name
	worker_name = s[1]
	var was := guest()
	stats = s[13]
	if was != guest():   # Abbild eines geliehenen Soldaten: jetzt erst bekannt
		model_key = ""
		_build_model()
	elif was_name != worker_name:
		_build_model()
	if s[12] is Dictionary:   # Streifenweg kommt nur ab und zu mit (0 = unverändert)
		area = s[12]
	if s.size() > 21:
		job_t = s[21]
	hold = s[11]
	var relabel := false
	if s.size() > 24:
		heal_at = s[24]
		if fights != s[23]:
			fights = s[23]
			relabel = true
	if job != s[4] or not is_equal_approx(hp, s[5]):
		job = s[4]
		hp = s[5]
		relabel = true
	if str(s[6]) != _p_gear:
		_p_gear = str(s[6])
		gear = s[6].duplicate()
		_refresh_gear()
		relabel = true
	if str(s[7]) != _p_carry:
		_p_carry = str(s[7])
		carry = s[7].duplicate()
		_refresh_bundle()
	if pose:
		pose.swing = s[8]
		pose.bend = s[9]
		var ac: Array = s[22] if s.size() > 22 else []
		if _bowman():
			bow_node.visible = not ac.is_empty() and ac[0] == "aim"
			_p_draw = ac[1] if bow_node.visible else 0.0
		if ac.is_empty() or ac[0] == "aim":
			pose.act = ""
		else:
			if pose.act != ac[0]:
				pose.phase = ac[1]
			pose.act = ac[0]
			var off := wrapf(ac[1] - pose.phase, -0.5, 0.5)
			if absf(off) > 0.3:
				pose.phase = ac[1]
				off = 0.0
			_p_act_speed = maxf(0.0, ac[2] + off * 3.0)   # Abstand durchs Tempo aufholen, nie rückwärts
		_show_craft_tool(pose.act not in ["", "drink"])
		_hide_tool(pose.act == "drink")
	if not is_equal_approx(hat_hue, s[10]):
		dye_hat(s[10])
	if s.size() > 20 and str(s[20]) != _p_bag:
		_p_bag = str(s[20])
		bag.slots = s[20].duplicate(true)
		bag.changed.emit()
	if s.size() > 18:
		mood = s[15]
		thirst = s[16]
		hunger = s[17]
		water_q = s[18]
		var hm = get_parent().structures.get(s[19]) if s[19] != null else null
		home = hm if hm and is_instance_valid(hm) else null
		if sleeping != s[14]:
			if sleeping == 2:
				_lie_pose(false)
			sleeping = s[14]
			visible = not sleeping in [1, 3]
			if sleeping == 2:
				_lie_pose(true)
			if home:
				home.hut_refresh()
			relabel = true
	if relabel:
		_update_label()


func _puppet(delta: float) -> void:
	var before := global_position
	global_position = global_position.lerp(_p_pos, minf(1.0, delta * 10.0))
	if global_position.distance_to(_p_pos) > 6.0:
		global_position = _p_pos
	rotation.y = lerp_angle(rotation.y, _p_rot, minf(1.0, delta * 10.0))
	var sp := Vector2(global_position.x - before.x, global_position.z - before.z).length() / maxf(delta, 0.001)
	_p_speed = lerpf(_p_speed, sp, minf(1.0, delta * 6.0))
	if job == "healer":
		_treat_player(delta)
	_beam_tick()
	if sleeping == 0:
		AnimUtil.loop(anim, "walk" if _p_speed > 0.4 else "idle")
	if pose and pose.act != "":
		pose.phase = fposmod(pose.phase + _p_act_speed * delta, 1.0)
	if _bowman():   # Bogen spannen wie beim Host; nach dem Schuss schnell wieder nach vorn
		pose.aim = move_toward(pose.aim, 1.0 if bow_node.visible else 0.0, delta * 4.0)
		pose.draw = move_toward(pose.draw, _p_draw, delta * (1.5 if _p_draw > pose.draw else 8.0))
		bow_arrow.visible = pose.draw > 0.13
		_bow_string()


func remote_die() -> void:
	if hp <= 0 and not is_physics_processing():
		return
	hp = 0
	remove_from_group("workers")
	collision_layer = 0
	set_physics_process(false)
	Game.announce("%s has fallen!" % worker_name)
	var tw := create_tween()
	if anim and anim.has_animation("dead2") and randf() < 0.5:   # zweite Todesart: nach hinten umfallen
		AnimUtil.once(anim, "dead2")
	else:
		if anim:
			anim.stop()
		tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
	tw.tween_interval(20.0)
	tw.tween_callback(queue_free)


## Der Pfeil folgt der rechten Hand (Bogen und Sehne biegt work_pose.gd).
func _bow_string() -> void:
	bow_arrow.position.z = 0.16 - pose.draw * 0.3


## Wo der Pfeil den Bogen verlässt (für den Bogenturm).
func bow_tip() -> Vector3:
	return bow_node.global_position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * 0.35 + Vector3.UP * 0.05


## Ausholen und Zuschlagen im Takt der Arbeit.
func _update_pose(delta: float, moving: bool) -> void:
	var working := target != null and not moving and not delivering and manning == null and job != "ballista" and velocity.length() < 0.1
	var act := _work_act() if working and _strike_t <= 0.0 else ""
	if errand.has("t"):
		pose.act = "drink"
		pose.phase = fposmod(errand.t / (DRINK_SECS * 0.5) - 0.1, 1.0)
		_act_rate = 2.0 / DRINK_SECS / _act_n
		_act_last = work_t
		_show_craft_tool(false)
		_hide_tool(true)
		return
	_hide_tool(false)
	if job == "hunt":   # Jäger spannt den Bogen und lässt los
		var aiming: bool = working and is_instance_valid(target) and target.hp > 0
		bow_node.visible = aiming
		pose.aim = move_toward(pose.aim, 1.0 if aiming else 0.0, delta * 4.0)
		pose.draw = clampf(work_t * 1.3, 0.0, 1.0)
		bow_arrow.visible = work_t > 0.1
		_bow_string()
	if act != "":
		var step := work_t - _act_last
		var fresh: bool = step < 0.0 or pose.act != act or _act_rate <= 0.0
		if step > 0.0:
			_act_rate = step / maxf(delta, 0.001)
		if fresh and _act_rate > 0.0:   # neuer Arbeitsgang: wie viele Schläge passen hinein?
			_act_n = maxi(1, roundi(1.0 / (_act_rate * ACT_TIME.get(act, 1.6))))
		var ph := fposmod(work_t * _act_n, 1.0)
		if ph < pose.phase - 0.5 and work_t > 0.02:   # Zwischenschlag (der letzte macht sein eigenes Geräusch)
			_act_sound(act)
		pose.phase = ph
	_act_last = work_t
	pose.act = act
	_show_craft_tool(act != "")
	if _strike_t > 0.0:   # Kampfhieb: kurz ausholen, dann kräftig nach vorn schlagen
		_strike_t -= delta
		var k := 1.0 - _strike_t / STRIKE_TIME
		pose.swing = lerpf(0.0, 1.0, k / 0.45) if k < 0.45 else lerpf(1.0, -0.45, (k - 0.45) / 0.55)
		pose.bend = move_toward(pose.bend, 0.15, delta * 3.0)
		return
	pose.swing = move_toward(pose.swing, 0.0, delta * 3.0)
	pose.bend = move_toward(pose.bend, 0.0, delta * 3.0)


# ---------------------------------------------------------------- Arbeitsbewegungen (scripts/work_pose.gd, ACTS)
const ACT_TIME := {"chop": 2.1, "mine": 1.8, "hoe": 1.6, "pick": 1.5, "sow": 1.4, "angle": 9.0, "stir": 1.6, "scoop": 2.6,
	"hammer": 0.9, "saw": 1.1, "carve": 0.9, "shovel": 2.0, "heal": 1.6}   # so lange dauert ein Schlag ungefähr (Sekunden)
const CRAFT_TOOLS := ["mason", "smelt", "saw", "fletch", "coal", "craft"]
var _act_n := 1          # sichtbare Schläge je Arbeitsgang
var _act_last := 0.0
var _act_rate := 0.0     # Arbeitsgänge je Sekunde
var _p_draw := 0.0       # Mitspieler: wie weit der Bogen beim Host gespannt ist
var _p_act_speed := 0.0  # Mitspieler: Schläge je Sekunde, dazwischen weitergerechnet


func _work_act() -> String:
	match job:
		"bake", "smoke", "bees":
			return "stir" if target.is_in_group("ovens") else "pick"
		"farm":
			if target.is_in_group("crops") or target.is_in_group("pens"):
				return "pick"
			return "sow" if target.is_in_group("farmland") else "hoe"
		"hunt":
			return "pick" if target.hp <= 0 else ""
	return {"wood": "chop", "stone": "mine", "fish": "angle", "cook": "stir", "pitch": "scoop", "mason": "hammer", "smelt": "hammer",
		"saw": "saw", "fletch": "carve", "coal": "shovel", "craft": "hammer", "healer": "heal"}.get(job, "")


func _act_sound(act: String) -> void:
	var at := global_position + Vector3.UP
	match act:
		"chop": Sfx.play("chop", at, -13.0)
		"saw": Sfx.play("hit_wood", at, -16.0)
		"mine", "hammer": Sfx.play("mine", at, -14.0 if act == "mine" else -18.0)


## Zum Trinken sind beide Hände frei.
func _hide_tool(on: bool) -> void:
	tool_holder.visible = not on
	farm_bucket.visible = job == "farm" and not on


func _show_craft_tool(on: bool) -> void:
	if job in CRAFT_TOOLS and tools.has(job) and tools[job].visible != on:
		tools[job].visible = on


## Ziel aufgeben; ein geplanter Acker wird dabei wieder freigegeben.
func _drop_target() -> void:
	if target and is_instance_valid(target) and target.is_in_group("till_marks"):
		get_parent().till_marks.erase(target.get_meta("cell"))
		target.queue_free()
	if target and is_instance_valid(target) and target.is_in_group("fish_spots"):
		get_parent().fish_taken.erase(target.get_meta("cell"))
		target.queue_free()
	target = null
	_at_work = false


## Samen aus der Tasche (die häufigste Sorte).
func _best_seed() -> String:
	var best := ""
	for sid in SEEDS:
		if bag.count(sid) > 0 and (best == "" or bag.count(sid) > bag.count(best)):
			best = sid
	return best


func _can_sow() -> bool:
	return _best_seed() != ""


## Neue Felder anlegen geht nur mit Hacke. Ohne Samen gräbt er ein paar Felder auf Vorrat um, statt gleich
## wildes Gemüse in der Gegend zu suchen.
const TILL_AHEAD := 6
func _can_till() -> bool:
	return gear.tool == "hoe" and (_can_sow() or get_parent().empty_plots().size() < TILL_AHEAD)


## Teich, an dem dieser Bauer Felder anlegt: zugewiesen oder der nächste erkundete.
## Bauer mit zugewiesenem See bearbeitet nur Äcker und Pflanzen an diesem See.
func _my_field(n: Node3D) -> bool:
	if not area.has("lake"):
		return true
	var l: Dictionary = get_parent().lakes[area.lake]
	return Vector2(n.global_position.x - l.center.x, n.global_position.z - l.center.y).length() < l.r + 14.0


func farm_lake() -> int:
	if area.has("lake"):
		return area.lake
	return get_parent().nearest_explored_lake(Vector3.ZERO)


func _target_ok() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	match job:
		"farm":
			if target.is_in_group("crops"):
				return target.ripe
			if target.is_in_group("pens"):
				return target.get_meta("stock").needs_care(bag.count("wheat"))
			if target.is_in_group("farmland"):
				return _can_sow() and not get_parent().planted.has(target.get_meta("cell"))
			return target.is_in_group("till_marks") and _can_till()
		"ballista":
			return target.is_in_group("ballistas") and (target.operator == null or target.operator == self)
		"hunt":
			if target.hp <= 0:
				return not target.loot_left.is_empty()   # erlegt: Beute abholen
			return target.is_in_group("animals") and bag.count("arrow") > 0 and gear.tool == "bow"   # angeschossen: weiter verfolgen
		"fish":
			return target.is_in_group("fish_spots") and gear.tool == "fishing_rod"
		"pitch":
			return target.is_in_group("pitch_pits") and target.charges > 0 and gear.tool == "bucket"
		"cook":
			return target.is_in_group("ovens") and _raw_in_bag() != ""
		"saw", "mason", "fletch", "coal", "smelt":
			return target.get("id") == PROD[job] and _site_has(target, recipe_of(target))
		"bake", "smoke", "bees":
			return target == _prod_site() or target.is_in_group("ovens") and bag.count("flour") >= Game.COOK.flour[1]
		"":
			return false
		"stone":   # in Kupfer- und Eisenhöhlen geben die Quellen Erz statt Stein
			return (target.is_in_group(GROUPS[job]) or target.is_in_group("mine_veins") or target.is_in_group("harvest_iron_ore") or target.is_in_group("harvest_copper_ore")) and target.hp > 0
		_:
			return target.is_in_group(GROUPS[job]) and target.hp > 0


func _nearest(nodes: Array) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in nodes:
		if ignore.get(n.get_instance_id(), 0.0) > clock:
			continue
		var flat := Vector2(n.global_position.x, n.global_position.z)
		if area.has("circle") and job in ["wood", "stone", "hunt"]:
			if flat.distance_to(area.circle) > area.r:
				continue   # nur im zugewiesenen Kreis
		elif area.has("mine") and job == "stone":
			if n.get_meta("mine", -1) != area.mine:
				continue   # nur die zugewiesene Höhle
		elif area.has("quarry") and job == "stone":
			if n.get_meta("quarry", -1) != area.quarry:
				continue   # nur der zugewiesene Steinbruch
		elif flat.length() > WORK_RADIUS[job]:
			continue   # nicht zu weit vom Lager weg
		var d := global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func _find_target() -> Node3D:
	var world := get_parent()
	if _no_store() or not _has_tool() or (job in FARM_JOBS and get_tree().get_nodes_in_group("farmhouses").is_empty()):
		return null   # ohne Werkzeug (oder Bauernhof) wartet er am Lagerfeuer
	match job:
		"":
			return null
		"hunt":
			if bag.count("arrow") <= 0 or not area.has("circle"):
				return null   # Jäger jagen nur in ihrem Kreis (Karte M), wie die Holzfäller
			return _nearest(get_tree().get_nodes_in_group("animals").filter(func(a): return a.hp > 0))
		"farm":
			# 1. reife Pflanzen auf den Äckern, 2. freie Äcker besäen,
			# 3. neuen Acker anlegen, 4. wildes Gemüse ernten
			var pen := _nearest(get_tree().get_nodes_in_group("pens").filter(func(g): return g.get_meta("stock").needs_care(bag.count("wheat"))))
			if pen:   # 0. das Vieh: füttern, Eier und Wolle holen
				return pen
			var ripe_plots: Array = world.planted.values().filter(func(c): return is_instance_valid(c) and c.ripe and _my_field(c))
			var t := _nearest(ripe_plots)
			if t:
				return t
			if _can_sow():
				t = _nearest(world.empty_plots().filter(_my_field))
				if t:
					return t
			if _can_till():
				var cell: Vector2i = world.next_plot_cell(global_position)
				if cell.x != 99999:
					var mark := Node3D.new()
					mark.add_to_group("till_marks")
					mark.set_meta("cell", cell)
					mark.position = Vector3(cell.x + 0.5, world.h_at(cell.x, cell.y), cell.y + 0.5)
					world.add_child(mark)
					world.till_marks[cell] = mark
					return mark
			return _nearest(get_tree().get_nodes_in_group("crops").filter(func(c): return c.ripe and _my_field(c)))
		"ballista":
			var ag := _assigned_gun()
			if ag and (ag.operator == null or ag.operator == self):
				return ag
			return _nearest(get_tree().get_nodes_in_group("ballistas").filter(func(b): return b.operator == null))
		"pitch":
			if gear.tool != "bucket":
				return null
			return _nearest(_known_pits().filter(func(p): return p.charges > 0))
		"fish":
			if gear.tool != "fishing_rod":
				return null
			var spot: Dictionary = world.fishing_spot(fish_lake(), global_position, self)
			if spot.is_empty():
				return null
			var mark := Node3D.new()
			mark.add_to_group("fish_spots")
			mark.set_meta("cell", spot.cell)
			mark.set_meta("look", spot.water)
			mark.position = spot.pos
			world.add_child(mark)
			world.fish_taken[spot.cell] = self
			return mark
		"cook":
			var oven := _nearest_oven()
			if oven == null or _food_store() == null:
				return null
			if _raw_in_bag() != "":
				return oven
			var raw := _raw_in_store()
			if raw != "":   # erst Rohes aus dem Lebensmittellager holen
				errand = {"kind": "fetch", "from": _store_with("food_storages", raw, Game.COOK[raw][1]), "to": null, "id": raw, "n": 6 if raw in ["wheat", "flour"] else 4, "stage": 0}
			return null
		"saw", "mason", "fletch", "coal", "smelt":   # Zutaten der eingestellten Produktionsart aus dem Werkstofflager holen
			var site := _prod_site()
			if site == null or (job == "fletch" and get_tree().get_nodes_in_group("ammo_depots").is_empty()):
				return null
			var rc := recipe_of(site)
			if _site_has(site, rc):
				return site
			for k in rc[2]:
				var need: int = rc[2][k]
				var got: int = bag.count(k) + site.inv.count(k)
				var st: Node3D = _store_with("storages", k) if got < need and _in_stores("storages", k) >= need - got else null
				if st:
					errand = {"kind": "fetch", "from": st, "to": null, "id": k, "n": need * 5, "stage": 0}
					return null
			return null
		"bake", "smoke", "bees":
			return _haul()
		"wood":
			if not area.has("circle") or _job_tool() == "":
				return null   # Holzfäller arbeiten nur in ihrem Bereich und nur mit Axt
			return _nearest(get_tree().get_nodes_in_group(GROUPS[job]).filter(func(n): return n.hp > 0))
		"stone":
			if area.has("quarry"):
				return _nearest(get_tree().get_nodes_in_group("harvest_stone"))
			if not area.has("circle") and not area.has("mine"):
				return null   # Steinhauer arbeiten nur in ihrem Bereich
			# Steinquellen bekannter Höhlen zuerst: die werden nie leer
			var known := get_tree().get_nodes_in_group("mine_veins").filter(func(n): return area.has("mine") or world.mines[n.get_meta("mine")].discovered)
			var vein := _nearest(known)
			if vein or area.has("mine"):
				return vein
			var rocks: Array = get_tree().get_nodes_in_group(GROUPS[job]) if job != "stone" else \
				get_tree().get_nodes_in_group("harvest_stone") + get_tree().get_nodes_in_group("harvest_iron_ore") + get_tree().get_nodes_in_group("harvest_copper_ore")   # Minenarbeiter: auch Erz
			return _nearest(rocks.filter(func(n): return n.hp > 0))
		_:
			return _nearest(get_tree().get_nodes_in_group(GROUPS[job]).filter(func(n): return n.hp > 0))


## Bäcker, Räucherer, Imker: Rohware ins Gebäude bringen, fertige Ware holen; der Bäcker backt dazwischen Brot am Ofen.
func _haul() -> Node3D:
	var site := _prod_site()
	if site == null:
		return null
	var wk: Node = site.get_node("Works")
	if _haul_raw(site).any(func(k): return site.inv.room(k) > 0):
		return site
	var oven := _nearest_oven() if job == "bake" else null
	var per: int = Game.COOK.flour[1]
	if oven and bag.count("flour") >= per:
		return oven
	if _sum(wk.goods()) >= HAUL_MIN[job]:
		return site
	var want: Array = wk.wants()
	if not want.is_empty():
		errand = {"kind": "fetch", "from": _store_with(want[0], want[1]), "to": null, "id": want[1], "n": want[2], "stage": 0}
		return null
	if oven and _store_with("food_storages", "flour", per):
		errand = {"kind": "fetch", "from": _store_with("food_storages", "flour", per), "to": null, "id": "flour", "n": per * 6, "stage": 0}
		return null
	return site


func _haul_raw(site: Node) -> Array:
	return bag.contents().keys().filter(func(k): return k == "wood" and site.id == "smokehouse" or site.get_node("Works").GOODS[site.id].has(k))


func _sum(d: Dictionary) -> int:
	return d.values().reduce(func(a, b): return a + b, 0)


## Liegen alle Zutaten dieser Produktionsart in den Fächern der Werkstatt oder in der Tasche?
func _site_has(site: Node, rc: Array) -> bool:
	if rc.is_empty():
		return false
	for k in rc[2]:
		if bag.count(k) + site.inv.count(k) < rc[2][k]:
			return false
	return true


func _prod_site() -> Node3D:
	if job not in PROD:
		return null
	var sid: String = PROD[job]
	var best: Node3D = null
	if area.has("site"):   # auf der Karte einer bestimmten Werkstatt zugewiesen
		for s in get_tree().get_nodes_in_group("prod_sites"):
			if (s.id == sid or job_for(s.id) == job) and not s.cells.is_empty() and s.cells[0] == Vector3i(area.site[0], area.site[1], area.site[2]):
				return s
	for s in get_tree().get_nodes_in_group("prod_sites"):
		if (s.id == sid or job_for(s.id) == job) and (best == null or s.global_position.distance_to(global_position) < best.global_position.distance_to(global_position)):
			best = s
	return best


func _known_pits() -> Array:
	return get_tree().get_nodes_in_group("pitch_pits").filter(func(p): return p.spot.get("found", false))


func _work(delta: float) -> void:
	match "cook" if job == "bake" and target.is_in_group("ovens") else job:
		"bake", "smoke", "bees":   # am Gebäude: Rohware hinein, fertige Ware heraus, sonst nach dem Rechten sehen
			work_t += delta
			if work_t < 1.5:
				return
			var raw := _haul_raw(target)
			for k in raw:
				var n: int = bag.count(k)
				bag.take(k, n - target.inv.add(k, n))
			var goods: Dictionary = target.get_node("Works").goods()
			if _sum(goods) >= HAUL_MIN[job] or not goods.is_empty() and not target.get_node("Works").work().get("on", false):
				for k in goods:
					carry[k] = carry.get(k, 0) + target.inv.take(k, goods[k])
				_train("cook" if job == "bake" else "craft")
				_refresh_bundle()
				delivering = true
				target = null
			elif not raw.is_empty() or work_t > 6.0:
				work_t = 0.0
				target = null
		"pitch":
			work_t += delta * (0.3 + stats.speed * 0.04)
			if work_t >= 1.0:
				work_t = 0.0
				if target.charges > 0:
					target.charges -= 1
					carry["pitch"] = carry.get("pitch", 0) + (2 if randf() < 0.4 else 1)
					Sfx.play("pitch_pour", target.global_position, -6.0)
					_refresh_bundle()
				if _carried() >= PITCH_CARRY or target.charges <= 0:
					delivering = true
					target = null
		"ballista":
			target.operator = self
			manning = target
			return
		"hunt":   # Pfeil auf das Wild (geht ihm nach, bis es fällt); dann die Beute am Tier einsammeln
			if target.hp <= 0:
				for k in target.loot_left:   # der Jäger bringt gut die Hälfte des Fleischs heim (tests/check_supply)
					carry[k] = carry.get(k, 0) + (ceili(target.loot_left[k] * 0.6) if k == "meat" else target.loot_left[k])
				target.collect()
				_refresh_bundle()
				delivering = true
				_drop_target()
				return
			work_t += delta * 0.6
			if work_t >= 1.0:
				work_t = 0.0
				_train("accuracy")
				bag.take("arrow", 1)
				_wear_tool()
				var from := global_position + Vector3.UP * 1.4
				var to: Vector3 = target.global_position + Vector3.UP * 0.4
				var pr := Area3D.new()
				pr.set_script(preload("res://scripts/projectile.gd"))
				pr.visual = true
				get_parent().add_child(pr)
				pr.setup(from, to, 30.0, 0.0, Color(0.45, 0.3, 0.15), 0.06, false)
				if randf() < 0.45 + stats.accuracy * 0.05:
					target.take_damage(18.0 + stats.accuracy * 2.5, global_position, true)   # Reh (30) meist mit einem Treffer
		"fish":
			work_t += delta * (0.05 + stats.fish * 0.0125)   # ein Fischer nährt rund 9 Bewohner (tests/check_supply)
			if work_t >= 1.0:
				work_t = 0.0
				_train(job)
				var look: Vector3 = target.get_meta("look")
				FxLib.burst(get_parent(), look + Vector3.UP * 0.1, Color(0.7, 0.85, 1.0), 8, 1.5, 0.05)
				_wear_tool()
				if randf() < 0.75:   # nicht jeder Biss hängt
					carry["fish"] = carry.get("fish", 0) + 1
					_refresh_bundle()
					if _carried() >= CARRY_MAX:
						delivering = true
						_drop_target()
		"saw", "mason", "fletch", "coal", "smelt":
			var rc := recipe_of(target)
			var box = target.inv   # Material und Ware liegen in den Fächern der Werkstatt
			for k in rc[2]:
				var n: int = bag.count(k)
				if n > 0:
					bag.take(k, n - box.add(k, n))
			work_t += delta * (0.8 + stats.get("craft", 5) * 0.04) * Game.workshop_speed(target.id) / CYCLE_S   # Forschungstisch-Verbesserungen
			if work_t >= 1.0:
				work_t = 0.0
				_train("craft")
				if _site_has(target, rc):
					for k in rc[2]:
						bag.take(k, rc[2][k] - box.take(k, rc[2][k]))
					for k in rc[3]:
						var left: int = box.add(k, rc[3][k])
						if left > 0:
							carry[k] = carry.get(k, 0) + left
					_refresh_bundle()
					var stone_work: bool = job in ["mason", "smelt"]
					FxLib.burst(get_parent(), target.global_position + Vector3(0, 1.0, 0), Color(0.7, 0.7, 0.7) if stone_work else Color(0.8, 0.65, 0.4), 10, 1.5, 0.05)
					Sfx.play("mine" if stone_work else "hit_wood", target.global_position, -8.0)
			var made := {}
			for q in RECIPES[target.id]:
				for k in q[3]:
					made[k] = box.count(k)
			if not _site_has(target, rc) or _carried() + _sum(made) >= CARRY_MAX:
				for k in made:   # fertige Ware mitnehmen, wenn irgendwo Platz dafür ist (sonst bleibt sie hier)
					if made[k] > 0 and get_tree().get_nodes_in_group("ammo_depots" if k in AMMO else "storages").any(func(st): return st.inv.room(k) > 0):
						carry[k] = carry.get(k, 0) + box.take(k, made[k])
				_refresh_bundle()
				for k in bag.contents():   # was nicht mehr gebraucht wird (andere Produktionsart), zurück ins Lager
					if not rc[2].has(k):
						carry[k] = carry.get(k, 0) + bag.take(k, bag.count(k))
				if not carry.is_empty():
					delivering = true
				target = null
		"cook":
			var fire: Node = target.get_node_or_null("OvenFire")
			if fire:
				fire.light_energy = 1.6 + sin(clock * 9.0) * 0.25
			var glow: Node = target.get_node_or_null("Glow")
			if glow:
				glow.set_meta("lit", clock)
			work_t += delta * (0.12 + stats.cook * 0.03)
			if work_t >= 1.0:
				work_t = 0.0
				_train("cook")
				var raw := _raw_in_bag()
				if raw != "":
					var r: Array = Game.COOK[raw]
					bag.take(raw, r[1])
					carry[r[0]] = carry.get(r[0], 0) + 1
					_refresh_bundle()
					FxLib.burst(get_parent(), target.global_position + Vector3(0, 1.4, 0), Color(0.8, 0.8, 0.8), 6, 1.0, 0.06)
				if _raw_in_bag() == "" or _carried() >= CARRY_MAX:
					for k in Game.COOK:   # Reste (z. B. 2 Weizen) wieder zurückbringen
						var left: int = bag.count(k)
						if left > 0:
							bag.take(k, left)
							carry[k] = carry.get(k, 0) + left
					delivering = true
					target = null
		"farm":
			work_t += delta * (0.25 + stats.farm * 0.08)
			if work_t >= 1.0:
				work_t = 0.0
				_train(job)
				var world := get_parent()
				var field = null
				var kind := ""
				_wear_tool()
				if target.is_in_group("crops"):
					var got := {}
					field = world.farmland.get(Vector2i(floori(target.global_position.x), floori(target.global_position.z))) if target.planted else null
					kind = "seed_" + target.item
					target.harvest(true, 4 + (1 if stats.farm >= 7 else 0), got)   # ein Bauer nährt so viele wie Jäger und Fischer
					for k in got:   # ein paar Samen in die Tasche (zum Nachsäen), der Rest geht ins Lager
						var left: int = got[k]
						if k in SEEDS:
							var keep := clampi(SEED_KEEP - bag.count(k), 0, got[k])
							left = got[k] - keep + (bag.add(k, keep) if keep > 0 else 0)
						if left > 0:
							carry[k] = carry.get(k, 0) + left
					_refresh_bundle()
					if _carried() >= CARRY_MAX:
						delivering = true
				elif target.is_in_group("farmland"):
					var sid := _resow if bag.count(_resow) > 0 else _best_seed()
					var pb: int = Game.PERK_BITS.farming if Game.team_has("farming") else 0
					if sid != "" and world.plant_crop(sid.trim_prefix("seed_"), target.global_position, pb):
						world.net_send("crop", [sid.trim_prefix("seed_"), target.global_position, pb])   # sonst sieht der Mitspieler ein leeres Beet
						bag.take(sid, 1)
				elif target.is_in_group("pens"):
					var st: Node = target.get_meta("stock")
					if st.hungry():
						bag.take("wheat", st.add_feed(bag.count("wheat")))
					var goods: Dictionary = st.collect()
					for k in goods:
						carry[k] = carry.get(k, 0) + goods[k]
					_refresh_bundle()
					if not carry.is_empty():
						delivering = true
				elif target.is_in_group("till_marks"):
					world.till_marks.erase(target.get_meta("cell"))
					world.till(target.global_position)
					target.queue_free()
				target = null
				if field and is_instance_valid(field) and _can_sow():   # abgeerntet: gleich wieder dieselbe Sorte säen
					_resow = kind
					target = field
		_:
			var skill: int = stats[job]
			var tool := _job_tool()
			work_t += delta * (0.35 if job == "wood" else 1.0) * (0.25 + skill * 0.08) * (1.0 if tool == "" else (1.8 if tool.begins_with("iron") else (1.2 if tool == "hand_axe" else (1.1 if tool.begins_with("wood") else 1.4))))
			if work_t >= 1.0:
				work_t = 0.0
				_train(job)
				_wear_tool()
				var sap0: int = carry.get("sapling", 0)
				target.chop(tool if tool != "" else ("axe" if job == "wood" else "pickaxe"), true, carry)
				var got_sap: bool = carry.get("sapling", 0) > sap0
				# Setzlinge kommen in die Tasche, die braucht er zum Nachpflanzen
				if carry.has("sapling"):
					var left: int = bag.add("sapling", carry["sapling"])
					if left > 0:
						carry["sapling"] = left
					else:
						carry.erase("sapling")
				# gefällter Baum: Setzling nachpflanzen
				if job == "wood" and target.hp <= 0 and got_sap and bag.count("sapling") > 0:   # nur, wenn der Baum Setzlinge gab
					if get_parent().plant_sapling(target.global_position):
						bag.take("sapling", 1)
				_refresh_bundle()
				if _carried() >= CARRY_MAX:
					delivering = true
					target = null


func dye_hat(hue: float) -> void:
	hat_hue = hue
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.from_hsv(hat_hue, 0.6, 0.7)
	for c in get_children():
		if c is MeshInstance3D and c.has_meta("hat"):
			c.material_override = m
