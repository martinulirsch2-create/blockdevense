extends Node3D
## Baut die Welt beim Start: Blockgelände, Bäume, Felsen, Sammelobjekte,
## Ruinen mit Truhen und Wächtern, Lagerfeuer mit Bewohnern, Licht/Himmel,
## Spieler, HUD, Bausystem und Gegnerwellen.

const SIZE := 528           # Weltgröße in Blöcken (SIZE x SIZE)
const CHUNK := 48           # Gelände wird in CHUNK x CHUNK Stücken gebaut
const FAR := 140.0          # Bäume und Felsen weiter weg werden nicht gezeichnet
const HALF := SIZE / 2
const CAMP_H := 4           # Bodenhöhe am Lager
const CAMP_FLAT := 9.0      # Radius der flachen Lagerfläche
const SAFE_ZONE := 7       # Schutzzone ums Lager: Zellen -7..6 in x und z, dort darf nichts gebaut werden
const TRICKLE_MIN := 70.0      # dazwischen kommen ständig ein paar Gegner
const TRICKLE_MAX := 120.0
const TRICKLE_CAP := 3

const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/hud.gd")
const PickupScript := preload("res://scripts/pickup.gd")
const NpcScript := preload("res://scripts/npc.gd")
const ScholarScript := preload("res://scripts/scholar.gd")
const CastleGunScript := preload("res://scripts/castle_gun.gd")
const TorchFlame := preload("res://scripts/torch_flame.gd")
const DropScript := preload("res://scripts/drop.gd")
var _drop_seq := 0


## Gegenstände fallen lassen (statt sie gleich gutzuschreiben): je Sorte ein Häufchen, das herausspringt.
## items: {Gegenstand: Menge}, "gold" = Goldmünzen. Mehrspieler: alle sehen es, wer es aufhebt, bekommt es.
func drop_items(pos: Vector3, items: Dictionary) -> void:
	for id in items:
		var n: int = items[id]
		if n <= 0:
			continue
		_drop_seq += 1
		var uid := (multiplayer.get_unique_id() if Net.active else 1) * 1000000 + _drop_seq
		var a := randf() * TAU
		var vel := Vector3(cos(a) * randf_range(0.8, 2.0), randf_range(3.5, 5.0), sin(a) * randf_range(0.8, 2.0))
		_spawn_drop(uid, pos, id, n, vel)
		net_send("drop", [uid, pos, id, n, vel])


func _spawn_drop(uid: int, pos: Vector3, id: String, n: int, vel: Vector3) -> void:
	var d := Node3D.new()
	d.set_script(DropScript)
	d.uid = uid
	d.item = id
	d.amount = n
	d.vel = vel
	d.position = pos
	add_child(d)
var castle_guns: Array = []   # Verteidigungsgeschütze der Burgen (Reihenfolge gleich bei allen Spielern)
const TreeScript := preload("res://scripts/tree.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const StructureScript := preload("res://scripts/structure.gd")
const BallistaScript := preload("res://scripts/ballista.gd")
const Inv := preload("res://scripts/inv.gd")
const ChestScript := preload("res://scripts/chest.gd")
const SpikeTrapScript := preload("res://scripts/spike_trap.gd")
const CropScript := preload("res://scripts/crop.gd")
const MerchantScript := preload("res://scripts/merchant.gd")
const TraderScript := preload("res://scripts/trader.gd")
var castles_won: Array = []   # [{"i": Burg, "pos": Platz des Händlers}]
var kill_count := 0           # Statistik: besiegte Gegner (alle zusammen)
# ---------------------------------------------------------------- Lagerstufen
## Wächst das Lager, kommen bessere Arbeiter (mehr Angebote, höhere Werte), sie sind zufriedener
## und es gibt eine Belohnung. Stufen gehen nie verloren.
const CAMP_LEVELS := [
	{"name": "Lager"},
	{"name": "Siedlung", "need": {"hut": 3, "well": 1, "workers": 3}, "gold": 50},
	{"name": "Dorf", "need": {"hut": 6, "storage": 1, "food_storage": 1, "oven": 1, "workers": 6, "mood": 60}, "gold": 120},
	{"name": "Burgdorf", "need": {"hut": 9, "workbench": 1, "watchtower": 1, "workers": 9, "mood": 70}, "gold": 250},
]
const CAMP_NEED_NAMES := {"hut": "Hütten", "well": "Brunnen", "workers": "Arbeiter", "storage": "Werkstofflager",
	"food_storage": "Lebensmittellager", "oven": "Ofen", "workbench": "Werkbank", "watchtower": "Wachturm", "mood": "Ø Zufriedenheit %"}
var camp_level := 1
var _camp_t := 0.0


## Fortschritt zur nächsten Stufe: [[Name, hat, braucht], ...] (leer = höchste Stufe).
func camp_progress() -> Array:
	if camp_level >= CAMP_LEVELS.size():
		return []
	var need: Dictionary = CAMP_LEVELS[camp_level].need
	var have := {}
	for s in get_tree().get_nodes_in_group("structures"):
		if s.hp > 0:
			have[s.id] = have.get(s.id, 0) + 1
	var ws := get_tree().get_nodes_in_group("workers").filter(func(w): return w.is_alive())
	have.workers = ws.size()
	var m := 0.0
	for w in ws:
		m += w.mood
	have.mood = int(m / ws.size()) if not ws.is_empty() else 0
	var out := []
	for k in need:
		out.append([CAMP_NEED_NAMES.get(k, k), have.get(k, 0), need[k]])
	return out


func _check_camp_level(delta: float) -> void:
	_camp_t -= delta
	if _camp_t > 0.0 or Net.is_client() or game_over:
		return
	_camp_t = 3.0
	var prog := camp_progress()
	if prog.is_empty() or prog.any(func(p): return p[1] < p[2]):
		return
	set_camp_level(camp_level + 1)
	var gold: int = CAMP_LEVELS[camp_level - 1].get("gold", 0)
	Game.add_money(gold)
	Game.announce("Euer Lager ist jetzt ein %s! +%d Gold
Der Händler bringt mehr und bessere Arbeiter." % [CAMP_LEVELS[camp_level - 1].name, gold])
	Sfx.ui("levelup", 0.0)


func set_camp_level(lv: int) -> void:
	camp_level = clampi(lv, 1, CAMP_LEVELS.size())
	Game.camp_level = camp_level
	Game.camp_name = "%s (Stufe %d)" % [CAMP_LEVELS[camp_level - 1].name, camp_level]
	net_send("camplvl", [camp_level])
var _life_t := 0.0
var _bell_day := -1


## Lagerleben: Hütten rauchen/leuchten, mittags läutet die Glocke am Wachturm.
func _camp_life(delta: float) -> void:
	_life_t -= delta
	if _life_t > 0.0:
		return
	_life_t = 4.0
	_grow_grass()
	for hut in get_tree().get_nodes_in_group("huts"):
		hut.hut_refresh()
	if int(hour) == 12 and _bell_day != day_count:
		_bell_day = day_count
		for t in get_tree().get_nodes_in_group("watchtowers"):
			for i in 3:
				get_tree().create_timer(i * 1.3).timeout.connect(func(): if is_instance_valid(t): Sfx.play("bell", t.global_position + Vector3.UP * 3.0, -3.0, 0.02, 0.5))
			break


var autosave_t := 0.0
const AUTOSAVE_EVERY := 240.0   # Sekunden
var trade_sold := {}          # Ware -> wie viel schon an Rohstoffhändler verkauft (Inflation)
const WorkerScript := preload("res://scripts/worker.gd")
const CROPS := ["wheat", "potato", "carrot"]

const C_GRASS := Color(0.24, 0.4, 0.14)
const C_DIRT := Color(0.42, 0.3, 0.18)
const C_STONE := Color(0.45, 0.45, 0.47)
const C_RUIN := Color(0.4, 0.42, 0.38)
const C_MOSS := Color(0.28, 0.38, 0.2)
const C_BARK := Color(0.3, 0.2, 0.11)
const C_LEAF := Color(0.18, 0.4, 0.14)
# Texturatlas: Kacheln nebeneinander, je TILE_PX Pixel. 0 = weiß (nur Vertexfarbe).
enum Tex { PLAIN, GRASS_TOP, GRASS_SIDE, DIRT, STONE, LEAVES, BARK, IRON_ORE, CAVE_STONE, GRAVEL, COPPER_ORE,
	DEAD_GRASS_TOP, DEAD_GRASS_SIDE, BARREN_TOP, BARREN_SIDE, TAR_SOIL, PLANKS, MOSSY_STONE, CRACKED_BRICK, COBBLE }
const TILES := 20
const TILE_PX := 16
var block_mat: ShaderMaterial
# Wolken: blockige Haufen hoch oben, ziehen langsam vorbei
const CLOUD_H := 46.0
const CLOUD_CELL := 4.0
const CLOUD_SPEED := 1.5
const CLOUD_LIMIT := 330.0
var clouds: Array[Node3D] = []
var cloud_mat: StandardMaterial3D

const BOY_QUESTS := [
	{
		"intro": "Hallo! Ohne Werkzeug kommst du hier nicht weit. Bring mir 3 Stöcke und 2 Kieselsteine, dann baue ich dir eine Holzaxt!",
		"need": {"stick": 3, "pebble": 2},
		"reward": {"axe": true, "blueprint": "axe"},
		"thanks": "Fertig! Eine primitive Holzaxt. Nur mit einer Axt fällst du Bäume, und gegen die Orks wehrt sie dich auch. Wie man eine schnitzt, zeig ich dir gleich mit – für dich oder einen Holzfäller.",
	},
	{
		"intro": "Wir brauchen Holz für die Nacht. Fäll ein paar Bäume und bring mir 10 Holz!",
		"need": {"wood": 10},
		"reward": {"item": "pickaxe"},
		"thanks": "Super, danke! Hier, meine alte Steinspitzhacke. Mit der Axt kommst du nicht durch Fels, mit der Spitzhacke schlägst du Würfel für Würfel Stein heraus. Frag mal den alten Mann, der weiß viel über das Bauen.",
	},
	{
		"intro": "Draußen im Wald gibt es alte Ruinen. Man sagt, dort liegen Truhen... aber auch Orks. Bring mir 5 Stein, dann weiß ich, dass du dich hinaustraust.",
		"need": {"stone": 5},
		"reward": {"gold": 30},
		"thanks": "Du bist mutig! Hier, 30 Gold.",
	},
	{
		"intro": "Falls dir die Spitzhacke mal abhandenkommt: Bring mir 4 Stein und 3 Stöcke, dann zeige ich dir, wie man selbst eine baut.",
		"need": {"stone": 4, "stick": 3},
		"reward": {"blueprint": "pickaxe"},
		"thanks": "Spitzer Stein, fest an den Stiel geschnürt! Bau sie an einer Werkbank. Aus Felsen holst du damit manchmal sogar Eisen.",
	},
	{
		"intro": "Die Kultisten schießen aus der Ferne. Wir sollten zurückschießen! Bring mir 6 Holz und 5 Stöcke.",
		"need": {"wood": 6, "stick": 5},
		"reward": {"blueprint": ["bow", "arrows"]},
		"thanks": "So baut man einen Bogen und Pfeile! Den Bogen an der Werkbank, Pfeile kannst du überall schnitzen.",
	},
	{
		"intro": "An den Seen wächst wildes Gemüse. Bring mir 3 Kartoffeln und 3 Weizen, dann zeige ich dir, wie Mama Brot und Ofenkartoffeln gemacht hat.",
		"need": {"potato": 3, "wheat": 3},
		"reward": {"blueprint": ["bread", "baked_potato"]},
		"thanks": "Lecker! Essen heilt dich: nimm es in die Hand und klicke links. Karotten und Kartoffeln kann man auch roh essen.",
	},
]
const OLD_MAN_QUESTS := [
	{
		"intro": "Hmm... ein junger Krieger. Weisheit hat ihren Preis. Bring mir 5 Holz, und ich lehre dich, Holzblöcke zu zimmern.",
		"need": {"wood": 5},
		"reward": {"blueprint": "wood_block"},
		"thanks": "Gerade Balken, fest verzapft. So fängt jede Festung an.",
		"requires_axe": true,
	},
	{
		"intro": "Mit einer Holzaxt kämpft es sich schlecht. Bring mir 4 Holz und 2 Stöcke, und ich zeige dir, wie man ein Holzschwert schnitzt.",
		"need": {"wood": 4, "stick": 2},
		"reward": {"blueprint": "sword"},
		"thanks": "Hartes Eichenholz, gut ausbalanciert. Schnitz es dir im Baumenü (F) unter Waffen.",
	},
	{
		"intro": "Bring mir 8 Holz, und ich zeige dir, wie man eine Palisade errichtet.",
		"need": {"wood": 8},
		"reward": {"blueprint": "palisade"},
		"thanks": "Spitze Pfähle, tief in die Erde, dicht an dicht. Das hält die Orks auf. Mit R kannst du sie drehen. Und baue ein Holztor ein: dich und deine Leute lässt es durch, die Gegner nicht.",
	},
	{
		"intro": "Wer Werkzeug will, braucht eine Werkbank. Bring mir 10 Holz und 4 Stein, dann verrate ich dir, wie man eine zimmert.",
		"need": {"wood": 10, "stone": 4},
		"reward": {"blueprint": "workbench"},
		"thanks": "Eine feste Platte, vier starke Beine. An ihr stellst du Spitzhacke und Bogen her.",
	},
	{
		"intro": "Draußen gibt es Höhlen, tief im Fels glänzt Eisenerz. Aber sie sind voller Gezücht. Bring mir 4 Eisen, und ich lehre dich, Eisenwerkzeug zu schmieden.",
		"need": {"iron": 4},
		"reward": {"blueprint": ["iron_axe", "iron_pickaxe"]},
		"thanks": "Eisen, gehärtet im Feuer! Eisenaxt und Eisenspitzhacke arbeiten doppelt so schnell. Ich spüre, dass bald ein seltsamer Fremder unser Lager besucht ... und komm wieder zu mir, wenn ihr ein paar Nächte überstanden habt.",
		"merchant": true,
	},
	{
		"intro": "Ihr habt zwei Nächte überlebt – nicht schlecht. Aber eure Haut ist dünn. Schmelze mir 4 Kupferbarren und bring 4 Felle, dann fertige ich dir einen Brustpanzer.",
		"need": {"copper_bar": 4, "hide": 4},
		"reward": {"item": "copper_armor", "gold": 40},
		"thanks": "Kupfer auf Leder genietet – trag ihn, er fängt manchen Keulenschlag ab. Und hör: Ich habe nach einem alten Freund geschickt, einem Gelehrten. Er kann vieles erforschen, was selbst ich nicht weiß.",
		"requires_waves": 2,
		"scholar": true,
	},
	{
		"intro": "Holzpalisaden brennen, Steine nicht. Bring mir 30 Stein und 6 Eisen, und ich zeige dir einen Turm, aus dem Armbrüste die Orks auf Abstand halten.",
		"need": {"stone": 30, "iron": 6},
		"reward": {"blueprint": "crossbow_tower"},
		"thanks": "Dicke Mauern unten, Schießscharten oben. Der Armbrustturm schießt von selbst, wenn er Bolzen hat.",
		"requires_waves": 3,
	},
	{
		"intro": "Mein Großvater erzählte von schwarzem Pech, das weit draußen aus der Erde quillt – fast am Rand der Welt. Schöpfe mir 6 Pech an einer Pechquelle, dann lehre ich dich das alte Burgwissen.",
		"need": {"pitch": 6},
		"reward": {"blueprint": "pitch_nose"},
		"thanks": "Heißes Pech von der Mauer – das hat schon ganze Heere aufgehalten! Wie man Brandpfeile macht, weiß der Gelehrte.",
		"requires_waves": 3,
	},
	{
		"intro": "Bald kommt eine Welle, die wir nicht mit Pfeilen allein aufhalten. Ein Heer marschiert auf vollem Magen: Bring mir 6 gebratenes Fleisch, 4 Brot und 10 Brandpfeile.",
		"need": {"cooked_meat": 6, "bread": 4, "fire_arrow": 10},
		"reward": {"blueprint": "catapult", "gold": 60},
		"thanks": "Damit seid ihr gerüstet. Hier der Plan für ein Katapult – es schleudert Steinkugeln weit über eure Mauern.",
		"requires_waves": 4,
	},
	{
		"intro": "Der Häuptling der Orks ist gefallen ... doch sein Stamm wird wiederkommen, stärker als je zuvor. Für das letzte Geheimnis brauche ich 15 Eisen, 8 Kupferbarren und 10 Pech.",
		"need": {"iron": 15, "copper_bar": 8, "pitch": 10},
		"reward": {"blueprint": "cannon", "gold": 250},
		"thanks": "Eisen, gegossen um Pulver und Feuer – eine Kanone! Mehr weiß ich nicht. Du bist jetzt der Meister dieses Lagers.",
		"requires_waves": 5,
	},
]

var heights := PackedInt32Array()
var rng := RandomNumberGenerator.new()
var fire_light: OmniLight3D
var player
var t := 0.0
const DAY_LENGTH := 1200.0  # Sekunden für einen ganzen Tag (24 Stunden)
const FIRST_DAY := 1800.0   # Tag 1 von 8 Uhr bis zur ersten Welle um Mitternacht: 30 Minuten
var hour := 8.0
var day_count := 1
var is_night := false
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var ruins: Array = []
var caves: Array = []   # Burgen (hießen früher Kristallhöhlen)
var camps: Array = []   # Feindlager mit Holzpalisade
const CAMP_RING := 8.0  # Größe des Lagers (Abstand für Einebnen usw.)
const CAMP_HALF := 7    # halbe Seitenlänge der viereckigen Palisade
const PITCH_R := 2.7
var pitch_spots: Array = []   # Pechquellen: [{"center": Vector2i, "found": bool}]
## Höhlen wie in Minecraft: ein rauer, unzerstörbarer Gang, der mit 45° nach unten führt
## und dabei mal links, mal rechts abbiegt; ganz unten eine Halle mit einer Steinquelle
## aus Blöcken, die nie leer werden. Je Höhle: path = Mittellinie (Zellen, oben -> unten,
## letzte = Hallenmitte), cells = Zelle -> Vector2i(Boden, Decke) relativ zu h0,
## index = Zelle -> Wegstück, zone = Zelle -> Abstand zur Höhle (für ebenen Boden darüber),
## h0 = Bodenhöhe am Eingang, discovered = Eingang gefunden (erst dann auf der Karte).
var mines: Array = []
## Erkundete Karte (M): je Zelle zwei Bytes (Grauwert, Deckkraft des Nebels).
const REVEAL_R := 28
var fog := PackedByteArray()
var last_reveal := Vector3(INF, 0, INF)
const MINE_COUNT := 4
const MINE_ORES := ["stone", "stone", "copper", "iron"]   # was unten in der Halle abgebaut wird
const MINE_NAMES := {"stone": "Steinhöhle", "copper": "Kupferhöhle", "iron": "Eisenhöhle"}
const MINE_DEPTH := 32.0  # so tief windet sich die Höhlenspirale hinab
const SPIRAL_R0 := 16.5   # Radius der Spirale am Eingang
const SPIRAL_R1 := 6.5    # Radius am Ende (vor der Halle) – Windungen liegen weit genug auseinander, keine Klippen
const SPIRAL_TURNS := 1.8 # Umdrehungen
const TUBE_R := 1.5       # Röhre: 3 Blöcke Durchmesser
const MINE_HALF := 2      # Höhlenende: Halbmesser der runden Ausbuchtung am Gangende
var lakes: Array = []
var water_mat: ShaderMaterial
var structures: Dictionary = {}   # Vector3i -> Bauwerk
# Wellen
var wave := 0
var next_wave_angle := -1.0   # Richtung der nächsten Welle (der Wachturm verrät sie)
var wave_alive := 0
var trickle_timer := 90.0
var trickle_alive := 0
var game_over := false
var veg_noise: FastNoiseLite
var pause_menu: CanvasLayer


func _ready() -> void:
	var save := {}
	if Game.load_pending:   # "Spiel fortsetzen": gleiche Welt aus dem gespeicherten Seed
		Game.load_pending = false
		save = Game.load_data if not Game.load_data.is_empty() else Game.read_save(Game.load_path)
		Game.load_data = {}
		Game.load_path = ""
	if save.is_empty() and OS.get_environment("BD_SEED") != "":
		rng.seed = int(OS.get_environment("BD_SEED"))   # Tests: immer dieselbe Welt
	elif save.is_empty():
		rng.randomize()   # jede Partie eine neue, prozedural erzeugte Welt
	else:
		rng.seed = save.seed
	world_seed = rng.seed
	print("Welt-Seed: ", rng.seed)
	_plan_ruins()
	_plan_pitch()
	_plan_dungeons()
	_make_environment()
	var amb := Node3D.new()   # fallende Blätter, Glühwürmchen (nur Optik)
	amb.name = "AmbientFx"
	amb.set_script(preload("res://scripts/ambient_fx.gd"))
	add_child(amb)
	_make_clouds()
	_make_heights()
	if not save.is_empty():   # abgegrabene Erde wieder abtragen, bevor das Gelände gebaut wird
		dig_log = save.get("dig_log", {})
		for c in dig_log:
			heights[(c.x + HALF) + (c.y + HALF) * SIZE] = dig_log[c]
		dug = save.get("dug", {})
	_flatten_pitch()
	_make_terrain()
	_make_lakes()
	_make_trees_and_rocks()
	_make_meadows()
	_make_border()
	_make_pickups()
	for i in ANIMAL_COUNT:
		_spawn_animal()
	_make_camp()
	_make_safe_zone_marker()
	_make_plots()
	_make_player()
	_make_ruins()   # nach dem Spieler: Wächter brauchen ihn als Ziel
	_make_caves()
	_make_camps()
	_make_pitch_pits()
	for i in mines.size():
		_make_mine(mines[i], i)
	_make_dungeons()
	var ach := Timer.new()   # Erfolge prüfen (alle paar Sekunden)
	ach.wait_time = 3.0
	ach.autostart = true
	ach.timeout.connect(_check_achievements)
	add_child(ach)
	pause_menu = CanvasLayer.new()
	pause_menu.set_script(preload("res://scripts/pause_menu.gd"))
	add_child(pause_menu)
	if not save.is_empty():
		_load_rest(save)
	if Net.hosting:
		var ips: Array = Net.local_ips()
		get_tree().create_timer(2.5).timeout.connect(func(): Game.announce("Dein Spiel ist offen für Mitspieler!\nAdresse: %s" % (", ".join(ips) if not ips.is_empty() else "127.0.0.1")))


# ---------------------------------------------------------------- Umgebung
func _make_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	var sm := sky_mat
	sm.sky_top_color = Color(0.35, 0.55, 0.85)
	sm.sky_horizon_color = Color(0.75, 0.8, 0.85)
	sm.ground_horizon_color = Color(0.5, 0.5, 0.45)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.55, 0.55, 0.55)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.75, 0.8)
	env.fog_density = 0.006
	# leichtes Glühen um Feuer, Fackeln, Glut und Glühwürmchen
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.95
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true   # Farbstimmung je Tageszeit (Sättigung/Kontrast in _update_daylight)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1, 0.95, 0.85)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	# ruhige Schatten: 4 Stufen, etwas Abstand zur Fläche (kein Flimmern auf Blöcken), weiche Kanten
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.4
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.0
	moon.rotation_degrees = Vector3(-60, 150, 0)
	add_child(moon)
	_update_daylight()


# ---------------------------------------------------------------- Tag und Nacht
## Ein ganzer Tag dauert DAY_LENGTH Sekunden; nachts kommen mehr Gegner.
func _update_daylight() -> void:
	var elev := sin((hour - 6.0) / 12.0 * PI)      # >0 tagsüber, Höhepunkt 12 Uhr
	var day := smoothstep(-0.12, 0.25, elev)         # 0 Nacht ... 1 Tag (weiche Dämmerung)
	var dusk := clampf(1.0 - absf(elev) * 4.0, 0.0, 1.0)   # rötlich bei Sonnenauf/-untergang
	# Die Sonne rückt nur in kleinen Sprüngen weiter: dreht sie sich jedes Bild ein Stückchen,
	# wird der Schatten ständig neu gerastert und die Kanten flimmern. Flach steht sie nie (Streifen).
	var sun_rot := Vector3(-maxf(elev, 0.2) * PI / 2.2, (hour - 12.0) / 12.0 * PI * 0.9 - 0.5, 0)
	if sun.rotation.distance_to(sun_rot) > 0.012:
		sun.rotation = sun_rot
	sun.light_energy = 1.1 * day
	sun.visible = day > 0.01
	sun.light_color = Color(1, 0.95, 0.85).lerp(Color(1, 0.55, 0.3), dusk)
	moon.light_energy = 0.22 * (1.0 - day)
	moon.visible = day < 0.99
	sky_mat.sky_top_color = Color(0.02, 0.03, 0.08).lerp(Color(0.35, 0.55, 0.85), day)
	var horizon := Color(0.05, 0.06, 0.13).lerp(Color(0.75, 0.8, 0.85), day)
	sky_mat.sky_horizon_color = horizon.lerp(Color(0.95, 0.5, 0.3), dusk * 0.7)
	sky_mat.ground_horizon_color = Color(0.04, 0.04, 0.05).lerp(Color(0.5, 0.5, 0.45), day)
	if cloud_mat:
		cloud_mat.albedo_color = Color(0.16, 0.18, 0.26).lerp(Color.WHITE, day).lerp(Color(1, 0.7, 0.55), dusk * 0.5)
	# in der Höhle kaum Himmelslicht: dunkel und grau statt bläulich
	env.ambient_light_energy = lerpf(0.12, 0.45, day) * (1.0 - 0.7 * cave_dim)
	env.ambient_light_sky_contribution = 1.0 - 0.85 * cave_dim
	env.fog_light_color = Color(0.04, 0.05, 0.1).lerp(Color(0.7, 0.75, 0.8), day)
	if water_mat:   # Wasser spiegelt den Himmel und wird nachts dunkel
		water_mat.set_shader_parameter("sky_color", sky_mat.sky_horizon_color.lerp(sky_mat.sky_top_color, 0.4))
		water_mat.set_shader_parameter("night", 1.0 - day)
	# Wetter: Regen und Sturm verdunkeln und vergrauen den Himmel
	var wk := weather_k
	var gloom := wk * lerpf(0.5, 0.8, weather_storm_k)
	sun.light_energy *= 1.0 - gloom
	env.ambient_light_energy *= 1.0 - gloom * 0.7
	env.ambient_light_energy += flash * 2.5
	var grey := Color(0.06, 0.07, 0.09).lerp(Color(0.42, 0.44, 0.48), day).lerp(Color(0.2, 0.21, 0.25), weather_storm_k * day)
	sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(grey * 0.85, wk * 0.9)
	sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(grey, wk * 0.85)
	if cloud_mat:
		cloud_mat.albedo_color = cloud_mat.albedo_color.lerp(grey * 1.1, wk * 0.8)
	env.fog_density = 0.006 + 0.012 * wk + 0.016 * morning_mist()
	_color_mood(day, dusk, wk)
	for gm in grass_mats:
		gm.set_shader_parameter("wind", 0.25 + wk * (0.5 + 0.25 * weather_storm_k))
	is_night = day < 0.3
	var camp_smoke := get_node_or_null("Camp/CampSmoke") as CPUParticles3D
	if camp_smoke:
		camp_smoke.visible = day > 0.4   # nachts sieht man ihn ohnehin kaum
		var sm := (camp_smoke.mesh as QuadMesh).material as StandardMaterial3D
		sm.albedo_color = Color(1, 1, 1).lerp(Color(0.12, 0.12, 0.15), 1.0 - day)
	Game.clock_text = "Tag %d · %02d:%02d%s" % [day_count, int(hour), int(fmod(hour, 1.0) * 60.0), "  ☾" if is_night else ""]


## Morgennebel: an etwa jedem zweiten Tag liegt früh Dunst über dem Land (4:30–8:30 Uhr,
## am dichtesten gegen 6 Uhr). Hängt nur von Weltsaat und Tag ab, also bei allen Spielern gleich.
func morning_mist() -> float:
	if day_count < 2 or absi(hash(world_seed * 31 + day_count)) % 2 == 1:
		return 0.0
	var k := 1.0 - absf(hour - 6.2) / 2.2
	return smoothstep(0.0, 0.5, clampf(k, 0.0, 1.0)) * (1.0 - cave_dim)


## Farbstimmung: morgens warm-golden, mittags klar, abends orange-violett, nachts kühl blau.
## Färbt Sonne, Umgebungslicht und Dunst ein und regelt Sättigung und Kontrast.
func _color_mood(day: float, dusk: float, wk: float) -> void:
	var morning := clampf(1.0 - absf(hour - 6.6) / 2.2, 0.0, 1.0)
	var evening := clampf(1.0 - absf(hour - 17.2) / 2.2, 0.0, 1.0)
	var sun_col := Color(1, 0.96, 0.88)
	sun_col = sun_col.lerp(Color(1, 0.8, 0.5), morning * 0.75)
	sun_col = sun_col.lerp(Color(1, 0.55, 0.32), evening * 0.8)
	sun.light_color = sun_col
	# Umgebungslicht: nachts bläulich, abends ein Hauch Violett, morgens warm
	var amb := Color(0.85, 0.85, 0.85).lerp(Color(1, 0.88, 0.7), morning * 0.6).lerp(Color(0.85, 0.65, 0.85), evening * 0.5)
	amb = amb.lerp(Color(0.35, 0.45, 0.85), 1.0 - day)
	env.ambient_light_color = amb
	env.ambient_light_sky_contribution = lerpf(0.55, 1.0, day) * (1.0 - 0.85 * cave_dim)
	var fog := env.fog_light_color
	fog = fog.lerp(Color(0.95, 0.8, 0.6), morning * day * 0.45).lerp(Color(0.85, 0.55, 0.6), evening * day * 0.5)
	env.fog_light_color = fog
	# Sättigung: tagsüber kräftig, bei Regen und nachts blasser; Kontrast leicht erhöht
	env.adjustment_saturation = lerpf(0.72, 1.14, day) + 0.08 * (morning + evening) - 0.2 * wk
	env.adjustment_contrast = 1.05 + 0.04 * day
	env.adjustment_brightness = 1.0


# ---------------------------------------------------------------- Wetter
## Klar, Regen oder Sturm; wechselt alle paar Minuten. Regen lässt Pflanzen
## schneller wachsen und füllt Wasserfässer, Sturm ist dunkel und blitzt.
var weather := "clear"
var weather_t := 200.0
var weather_k := 0.0        # 0 = klar ... 1 = voller Regen (weich überblendet)
var weather_storm_k := 0.0
var flash := 0.0
var flash_t := 8.0
var barrel_t := 0.0
var rain: GPUParticles3D


func set_weather(w: String) -> void:
	if w == weather:
		return
	weather = w
	match w:
		"rain":
			Game.notify("Es regnet.")
		"storm":
			Game.notify("Ein Sturm zieht auf!")
		_:
			Game.notify("Es klart auf.")


func _make_rain() -> void:
	rain = GPUParticles3D.new()
	rain.amount = 1800
	rain.lifetime = 1.1
	rain.visibility_aabb = AABB(Vector3(-25, -25, -25), Vector3(50, 50, 50))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1, 16)
	pm.direction = Vector3(0.1, -1, 0)
	pm.spread = 3.0
	pm.initial_velocity_min = 22.0
	pm.initial_velocity_max = 26.0
	pm.gravity = Vector3(0, -10, 0)
	rain.process_material = pm
	var drop := BoxMesh.new()
	drop.size = Vector3(0.035, 0.7, 0.035)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.62, 0.68, 0.8, 0.6)
	drop.material = dm
	rain.draw_pass_1 = drop
	rain.emitting = false
	add_child(rain)


func _update_weather(delta: float) -> void:
	weather_t -= delta
	if weather_t <= 0.0:
		var r := rng.randf()
		if weather == "clear":
			set_weather("storm" if r < 0.25 else ("rain" if r < 0.7 else "clear"))
		else:
			set_weather("clear" if r < 0.65 else ("rain" if weather == "storm" else "storm"))
		weather_t = rng.randf_range(150.0, 260.0) if weather == "clear" else rng.randf_range(80.0, 160.0)
	var wet := 0.0 if weather == "clear" else 1.0
	weather_k = move_toward(weather_k, wet, delta * 0.1)
	weather_storm_k = move_toward(weather_storm_k, 1.0 if weather == "storm" else 0.0, delta * 0.1)
	Game.growth_mult = 1.0 + weather_k * 1.5
	if rain == null:
		_make_rain()
	rain.emitting = weather_k > 0.3
	rain.amount_ratio = clampf(weather_k * (1.0 + weather_storm_k), 0.05, 1.0) if rain.emitting else 0.0
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p:
		rain.global_position = p.global_position + Vector3(0, 16, 0)
	(rain.process_material as ParticleProcessMaterial).direction = Vector3(0.1 + 0.5 * weather_storm_k, -1, 0)
	# Blitze im Sturm
	flash = maxf(0.0, flash - delta * 4.0)
	if weather_storm_k > 0.7:
		flash_t -= delta
		if flash_t <= 0.0:
			flash_t = rng.randf_range(5.0, 14.0)
			flash = 1.0
			get_tree().create_timer(0.18).timeout.connect(func(): flash = 0.8)
	# Regen füllt die Wasserfässer
	if weather_k > 0.5:
		barrel_t -= delta
		if barrel_t <= 0.0:
			barrel_t = 12.0
			for s in get_tree().get_nodes_in_group("water_sources"):
				if s.has_meta("water") and s.get_meta("water") < s.BARREL_MAX:
					s.set_barrel(s.get_meta("water") + 1)


# ---------------------------------------------------------------- Spielstand
var world_seed := 0
var dig_log := {}   # Zelle -> neue Höhe (abgegrabene Erde)


## Alles Wichtige in user://save.dat schreiben: Welt-Seed, Zeit, Gelände, Bauwerke,
## Äcker, Arbeiter, Spieler. Gegner, Ruinen und Bäume entstehen beim Laden neu.
func save_game(auto := false, path := "") -> bool:
	if Net.is_client():
		Game.notify("Im Mehrspieler speichert nur der Host.")
		return false
	var d := save_data()
	if d.is_empty():
		return false
	var ok := Game.write_save(d, Game.AUTO_SAVE if auto else path)
	if ok:
		var slot := Game.SAVE_SLOTS.find(path)
		Game.notify("Automatisch gespeichert." if auto else ("Spiel gespeichert (Platz %d)." % (slot + 1) if slot >= 0 else "Spiel gespeichert."))
	return ok


# ---------------------------------------------------------------- Mehrspieler: Welt-Ereignisse
var net_quiet := false   # true, während ein Ereignis eines Mitspielers nachgemacht wird


## Eigene Veränderung an die Mitspieler weitergeben (nicht beim Nachmachen fremder).
func net_send(kind: String, args: Array) -> void:
	if not net_quiet and Net.active:
		Net.world_event(kind, args)


func net_store(s: Node) -> void:
	if s and not s.cells.is_empty() and s.inv:
		net_send("store", [s.cells[0], s.inv.slots.duplicate(true), s.level])


## Ernten, Fällen usw. finden das Ding beim Mitspieler über seinen Platz.
func _find_near(group: String, p: Vector3, r := 0.6) -> Node:
	var best: Node = null
	var bd := r
	for n in get_tree().get_nodes_in_group(group):
		if n is Node3D and not n.is_queued_for_deletion():
			var d: float = Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length() + absf(n.global_position.y - p.y) * 0.3
			if d < bd:
				bd = d
				best = n
	return best


func net_apply(kind: String, a: Array) -> void:
	net_quiet = true
	match kind:
		"report":
			Game.notify(a[0])
		"dgdoor":
			if a[0] >= 0 and a[0] < dungeon_doors.size():
				dungeon_doors[a[0]].open_door(true)
		"place":
			if not structures.has(a[1]):
				place_structure(a[0], a[1], a[2])
		"remove":
			var s = structures.get(a[0])
			if s and is_instance_valid(s):
				Sfx.play("demolish", s.global_position, -8.0)
				remove_structure(s)
		"hp":
			var s = structures.get(a[0])
			if s and is_instance_valid(s):
				s.hp = a[1]
				s._shade()
		"meta":
			var s = structures.get(a[0])
			if s and is_instance_valid(s):
				if a[1] == "water":
					s.set_barrel(a[2])
				else:
					s.set_meta(a[1], a[2])
		"store":
			var s = structures.get(a[0])
			if s and is_instance_valid(s) and s.inv:
				if s.id == "storage" and a[2] != s.level:
					s.level = a[2]
					s.inv.resize(STORAGE_LEVELS[s.level - 1])
				s.inv.slots = a[1]
				s.inv.changed.emit()
				refresh_store(s)
		"hit":
			var n := _find_near("harvest_" + a[0], a[1])
			if n:
				n.remote_hit(a[2])
		"dig":
			if h_at(a[0], a[1]) != a[2]:
				_dig_apply(a[0], a[1], a[2])
		"grass":
			cut_grass(a[0])
		"till":
			till(a[0])
		"crop":
			plant_crop(a[0], a[1])
		"sapling":
			plant_sapling(a[0])
		"harvest":
			var c := _find_near("crops", a[0])
			if c and c.ripe:
				c.harvest(true, 1, {})
		"pickup":
			var p := _find_near("pickups", a[0])
			if p:
				p.queue_free()
		# ---- Schritt 4: Gegner und Arbeiter (denken beim Host)
		"edie":   # Gegner gefallen: Abbild fällt um
			var e = net_nodes.get(a[0])
			if e and is_instance_valid(e) and e.puppet:
				e.remote_die()
		"wdie":
			var w = net_nodes.get(a[0])
			if w and is_instance_valid(w) and w.puppet:
				w.remote_die()
		"gone":   # beim Host verschwunden (z. B. Burg erobert, Leiche weggeräumt)
			var g = net_nodes.get(a[0])
			if g and is_instance_valid(g) and g.puppet and not g.is_queued_for_deletion():
				if g.hp > 0:
					g.queue_free()
		"ehit":   # Mitspieler hat einen Gegner getroffen [id, Schaden, von Peer]
			var e = net_nodes.get(a[0])
			if Net.hosting and e and is_instance_valid(e) and not e.puppet and e.hp > 0:
				var r = Net.remotes.get(a[2])
				e.provoker = r.hitbox if r and is_instance_valid(r) and r.hitbox else null
				e.take_damage(a[1])
		"bp":
			Game.unlock_blueprint(a[0])
		"camplvl":
			set_camp_level(a[0])
		"gameover":
			if not game_over:
				_show_end(a[0], a[1])
		"wgear":   # Mitspieler legt einem Arbeiter etwas an / nimmt es ab [id, Platz, Gegenstand, Peer]
			var w = net_nodes.get(a[0])
			if Net.hosting and w and is_instance_valid(w) and not w.puppet:
				w.net_gear(a[1], a[2], a[3])
		"wbag":   # ... legt etwas in die Tasche [id, Gegenstand, Anzahl, Peer]
			var w = net_nodes.get(a[0])
			if Net.hosting and w and is_instance_valid(w) and not w.puppet:
				w.net_bag_put(a[1], a[2], a[3])
			elif Net.hosting:
				Net.give_to(a[3], a[1], a[2])   # Arbeiter weg: zurück an den Mitspieler
		"wtake":   # ... nimmt etwas aus der Tasche [id, Gegenstand, Anzahl, Peer]
			var w = net_nodes.get(a[0])
			if Net.hosting and w and is_instance_valid(w) and not w.puppet:
				w.net_bag_take(a[1], a[2], a[3])
		"wcmd":   # Befehl an einen Arbeiter (nur der Host führt aus)
			var w = net_nodes.get(a[0])
			if Net.hosting and w and is_instance_valid(w) and not w.puppet and w.has_method(a[1]):
				w.callv(a[1], a[2])
		"buyw":   # Mitspieler kauft einen Arbeiter: Host zahlt aus der gemeinsamen Kasse
			if Net.hosting and Game.money >= a[2] and free_huts() > 0:
				Game.add_money(-a[2])
				hire_worker(a[0], a[1])
		"castle_won":
			var best := -1
			for i in caves.size():
				if Vector2(caves[i].center).distance_to(Vector2(a[0].x, a[0].z)) < 40.0:
					best = i
			if best >= 0:
				_win_castle(best, a[0])
				if caves[best].get("style", "") == "royal":
					_royal_won()
				else:
					Game.announce("Ein Rohstoffhändler zieht in die Burg")
		"mine_clear":
			mines[a[0]].cleared = true
		"eladder":   # Ork lehnt eine Leiter an [Standort, Mauerzelle]
			var wall = structures.get(a[1])
			if wall and is_instance_valid(wall):
				place_enemy_ladder(a[0], wall)
		"ladgone":
			var lad = enemy_ladders.get(a[0])
			if lad and is_instance_valid(lad) and lad.hp > 0:
				lad.hp = 0
				lad._break()
		"ladhit":   # Mitspieler hackt an einer Ork-Leiter [Fuß, Schaden]
			var lad = enemy_ladders.get(a[0])
			if Net.hosting and lad and is_instance_valid(lad):
				lad.chop_hit(a[1])
		"proj":   # Geschoss nur zum Ansehen (Schaden rechnet der, der geschossen hat)
			var p := Area3D.new()
			p.set_script(preload("res://scripts/projectile.gd"))
			p.visual = true
			get_tree().current_scene.add_child(p)
			p.setup(a[0], a[1], a[2], 0.0, a[3], a[4], a[5], a[6])
			p.fall = a[7]
			if a[8]:
				p.make_burning()
		"bslam":
			EnemyScript.slam_fx(a[0])
		"rstart":
			start_research(a[0], true)
		"scholar":
			spawn_scholar(true)
		"drop":
			_spawn_drop(a[0], a[1], a[2], a[3], a[4])
		"dpick":
			for d in get_tree().get_nodes_in_group("drops"):
				if d.uid == a[0]:
					d.queue_free()
		"bgrass":
			var gs = structures.get(a[0])
			if gs and is_instance_valid(gs) and gs.id == "dirt_block":
				set_block_grass(gs, a[1])
		"cgun_hp":
			if a[0] >= 0 and a[0] < castle_guns.size() and is_instance_valid(castle_guns[a[0]]):
				var g = castle_guns[a[0]]
				g.hp = minf(g.hp, a[1])
				if g.hp <= 0:
					g.destroyed(false)
		"fb":
			var fb := Area3D.new()
			fb.set_script(preload("res://scripts/fireball.gd"))
			fb.visual = true
			add_child(fb)
			fb.setup(a[0], a[1], a[2], 0.0)
	net_quiet = false


# ---------------------------------------------------------------- Mehrspieler: Gegner und Arbeiter
var net_nodes := {}        # Netz-ID -> Gegner/Arbeiter (beim Host echt, beim Mitspieler Abbild)
var _net_next := 0
var _puppet_spawn := false


func net_register(n: Node) -> void:
	if n.net_id == 0:
		_net_next += 1
		n.net_id = _net_next
	net_nodes[n.net_id] = n
	var id: int = n.net_id
	n.tree_exiting.connect(func():
		if net_nodes.get(id) == n:
			net_nodes.erase(id)
		if Net.hosting and not n.puppet:
			net_send("gone", [id]))


## Alle Spieler, auf die Gegner losgehen können (eigener Spieler + Mitspieler beim Host).
func players() -> Array:
	var out: Array = [player] if player and player.hp > 0 else []
	if Net.hosting:
		for r in Net.remotes.values():
			if is_instance_valid(r) and r.hitbox and r.hp > 0:
				out.append(r.hitbox)
	return out


## Host: Zustand der Gegner in der Nähe von at und aller Arbeiter (für einen Mitspieler).
func snap_for(at: Vector3) -> Array:
	var foes := []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.puppet or e.hp <= 0 or e.net_id == 0:
			continue
		if e.global_position.distance_squared_to(at) > 115.0 * 115.0:
			continue
		foes.append(e.snap())
	var ws := []
	for w in get_tree().get_nodes_in_group("workers") + get_tree().get_nodes_in_group("leaving"):
		if not w.puppet and w.net_id != 0:
			ws.append(w.snap())
	return [foes, ws]


## Mitspieler: Zustand vom Host anwenden, fehlende Abbilder anlegen.
func apply_snap(foes: Array, ws: Array) -> void:
	for s in foes:
		var e = net_nodes.get(s[0])
		if e == null or not is_instance_valid(e):
			_puppet_spawn = true
			e = _spawn_enemy(s[1], s[2])
			_puppet_spawn = false
			e.puppet = true
			e.net_id = s[0]
			net_register(e)
			e.puppet_start(s)
		e.puppet_apply(s)
	for s in ws:
		var w = net_nodes.get(s[0])
		if w == null or not is_instance_valid(w):
			_puppet_spawn = true
			w = spawn_worker(s[1], {}, true)
			_puppet_spawn = false
			w.net_id = s[0]
			net_register(w)
		w.puppet_apply(s)


## Alles für einen Spielstand (auch das Welt-Paket für Mitspieler). {} = geht gerade nicht.
func save_data() -> Dictionary:
	if game_over or player == null:
		return {}
	var d := {"version": 1, "rules": Game.rules.duplicate(), "seed": world_seed, "hour": hour, "day": day_count, "wave": wave, "weather": weather,
		"dig_log": dig_log, "dug": dug, "fog": fog, "game": Game.save_state(),
		"player": {"pos": player.global_position, "rot": player.rotation.y, "hp": player.hp},
		"merchant": has_node("Haendler"), "castles_won": castles_won, "trade_sold": trade_sold, "kills": kill_count, "camp_level": camp_level,
		"research": Game.research, "research_active": Game.research_active, "research_left": Game.research_left,
		"guests": Net.guest_saves.duplicate(true)}
	d.mines = mines.map(func(m): return m.discovered)
	d.mines_cleared = mines.map(func(m): return m.get("cleared", false))
	d.dg_doors = dungeon_doors.filter(func(o): return o.opened).map(func(o): return o.idx)
	d.dg_cleared = dungeons.map(func(o): return o.get("cleared", false))
	d.pitch_found = pitch_spots.map(func(ps): return ps.found)
	d.scholar = has_node("Camp/Gelehrter")
	var gd := []
	for i in castle_guns.size():
		if not is_instance_valid(castle_guns[i]) or castle_guns[i].hp <= 0:
			gd.append(i)
	d.guns_down = gd
	var npcs := {}
	for n in get_tree().get_nodes_in_group("inhabitants"):
		npcs[n.npc_name] = {"stage": n.stage, "talked": n.talked, "hp": n.hp}
	d.npcs = npcs
	var sts := []
	for s in get_children():
		if not s.is_in_group("structures") or s.hp <= 0 or s.cells.is_empty():
			continue
		var e := {"id": s.id, "cell": s.cells[0], "hp": s.hp, "level": s.level}
		e.rot = s.get_meta("axis", 0) + (2 if s.get_meta("axis", 0) >= 2 else 0) + (2 if s.get_meta("inner", 1) < 0 else 0) if s.id == "palisade" else posmod(roundi(s.rotation.y / (PI / 2)), 4)
		if s.inv:
			e.slots = s.inv.slots.duplicate(true)
		if s.has_meta("water"):
			e.water = s.get_meta("water")
		if s.has_meta("pitch"):
			e.pitch = s.get_meta("pitch")
		if s.get_meta("grass", false):
			e.grass = true
		sts.append(e)
	d.structures = sts
	var crops := []
	for c in farmland:
		var e := {"cell": c}
		var p = planted.get(c)
		if p and is_instance_valid(p):
			e.item = p.item
			e.ripe = p.ripe
			e.left = p.grow_left
		crops.append(e)
	d.farmland = crops
	var ws := []
	for w in get_tree().get_nodes_in_group("workers"):
		if not w.is_alive():
			continue
		ws.append({"name": w.worker_name, "stats": w.stats.duplicate(), "job": w.job, "area": w.area.duplicate(),
			"gear": w.gear.duplicate(), "bag": w.bag.slots.duplicate(true), "hp": w.hp, "pos": w.global_position,
			"idle": w.idle_spot, "hunger": w.hunger, "xp": w.xp.duplicate(), "thirst": w.thirst, "mood": w.mood, "water_q": w.water_q, "bought": w.bought})
	d.workers = ws
	return d


## Nach dem Erzeugen der Welt: Bauwerke, Arbeiter und Spieler wiederherstellen.
func _load_rest(d: Dictionary) -> void:
	net_quiet = true
	_load_rest_inner(d)
	net_quiet = false


func _load_rest_inner(d: Dictionary) -> void:
	Game.load_state(d.get("game", {}))
	if not Net.is_client():
		Net.guest_saves = d.get("guests", {}).duplicate(true)
	if Net.is_client():   # Rucksack, Leiste, Fähigkeiten sind pro Spieler: Mitspieler fangen leer an
		var axe := Game.has_axe
		var bps := Game.blueprints.duplicate()
		var gold := Game.money
		var quests := Game.quests.duplicate(true)
		var waves := Game.waves_done
		var mine = d.get("guests", {}).get(Net.my_name)   # schon einmal mitgespielt: eigener Stand zurück
		Game.reset()
		if mine is Dictionary and mine.has("game"):
			Game.load_state(mine.game)
			for b in bps:
				if b not in Game.blueprints:
					Game.blueprints.append(b)
			d.player = mine.get("player", {})
		else:
			if axe:
				Game.give_axe()
			d.erase("player")
		Game.money = gold
		Game.quests = quests
		Game.waves_done = waves
		Game.inventory_changed.emit()
		Game.quest_changed.emit()
	hour = d.get("hour", 8.0)
	kill_count = d.get("kills", 0)
	set_camp_level(d.get("camp_level", 1))
	Game.research = d.get("research", {})
	Game.research_active = d.get("research_active", "")
	Game.research_left = d.get("research_left", 0.0)
	if Game.research.has("scouting"):
		_reveal_map()
	day_count = d.get("day", 1)
	Game.rules = Game.default_rules()
	Game.rules.merge(d.get("rules", {}), true)   # Spielregeln der Welt (Mitspieler bekommen die des Hosts)
	wave = d.get("wave", 0)
	Game.waves_done = maxi(Game.waves_done, wave)
	weather = d.get("weather", "clear")
	weather_k = 0.0 if weather == "clear" else 1.0
	for c in dug:
		_remove_grass(c)
	var f: PackedByteArray = d.get("fog", PackedByteArray())
	if f.size() == fog.size():
		fog = f
	var md: Array = d.get("mines", [])
	for i in mini(md.size(), mines.size()):
		mines[i].discovered = md[i]
	for di in d.get("dg_doors", []):
		if di >= 0 and di < dungeon_doors.size():
			dungeon_doors[di].open_door(false, true)
	var dgc: Array = d.get("dg_cleared", [])
	for i in mini(dgc.size(), dungeons.size()):
		dungeons[i].cleared = dgc[i]
	var mc: Array = d.get("mines_cleared", [])
	for i in mini(mc.size(), mines.size()):
		mines[i].cleared = mc[i]
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_meta("mine") and mines[e.get_meta("mine")].get("cleared", false):
			e.queue_free()
		elif e.has_meta("dungeon") and dungeons[e.get_meta("dungeon")].get("cleared", false):
			e.queue_free()   # bezwungener Dungeon bleibt leer
	var pf: Array = d.get("pitch_found", [])
	for i in mini(pf.size(), pitch_spots.size()):
		pitch_spots[i].found = pf[i]
	if d.get("merchant", false):
		_spawn_merchant(true)
	trade_sold = d.get("trade_sold", {})
	for cw in d.get("castles_won", []):
		_win_castle(cw.i, cw.pos)
		if cw.i < caves.size() and caves[cw.i].get("style", "") == "royal":
			royal_done = true
	for i in d.get("guns_down", []):
		if i < castle_guns.size() and is_instance_valid(castle_guns[i]):
			castle_guns[i].queue_free()
	var npcs: Dictionary = d.get("npcs", {})
	if d.get("scholar", npcs.has("Gelehrter")):
		spawn_scholar(true)
	for n in get_tree().get_nodes_in_group("inhabitants"):
		if npcs.has(n.npc_name):
			n.stage = npcs[n.npc_name].stage
			n.talked = npcs[n.npc_name].talked
			n.hp = npcs[n.npc_name].hp
			if n.has_method("_update_label"):
				n._update_label()
	for e in d.get("structures", []):
		if e.id == "pit_trap":   # Fallgrube gibt es nicht mehr
			continue
		place_structure(e.id, e.cell, e.rot)
		var s = structures.get(e.cell)
		if s == null:
			continue
		s.hp = e.hp
		if s.id == "storage" and e.level > 1:
			s.level = e.level
			s.inv.resize(STORAGE_LEVELS[s.level - 1])
		if e.has("slots") and s.inv:
			s.inv.slots = e.slots
			s.inv.changed.emit()
		if e.has("water"):
			s.set_barrel(e.water)
		if e.has("pitch"):
			s.set_meta("pitch", e.pitch)
		if e.get("grass", false):
			set_block_grass(s, true)
	for e in d.get("farmland", []):
		_make_plot(e.cell)
		if e.has("item"):
			var h := h_at(e.cell.x, e.cell.y)
			if plant_crop(e.item, Vector3(e.cell.x + 0.5, h, e.cell.y + 0.5)):
				var c = planted[e.cell]
				c.grow_left = e.left
				if e.ripe:
					c._regrow()
	for e in ([] if Net.is_client() else d.get("workers", [])):   # Mitspieler: Arbeiter kommen als Abbilder vom Host
		var w = spawn_worker(e.name, e.stats, true)
		w.idle_spot = e.idle
		w.global_position = e.pos + Vector3.UP * 0.2
		w.hp = e.hp
		w.hunger = e.hunger
		w.thirst = e.get("thirst", 100.0)
		w.mood = e.get("mood", 70.0)
		w.water_q = e.get("water_q", 1.0)
		w.bought = e.get("bought", 0)
		w.xp = e.xp
		w.bag.slots = e.bag
		w.set_job(e.job, true)
		if not e.area.is_empty():
			w.set_area(e.area)
		w.gear = e.gear   # erst nach dem Beruf: sonst legt set_job das Werkzeug ab
		w._refresh_gear()
		w._update_label()
	var p: Dictionary = d.get("player", {})
	if p.has("pos"):
		player.global_position = p.pos + Vector3.UP * 0.2
		player.rotation.y = p.rot
		player.hp = p.hp
		Game.player_hp = p.hp
	_update_daylight()
	if Net.is_client():
		Game.announce("Mitspielen bei %s – Tag %d" % [Net.last_ip, day_count])
	else:
		Game.announce("Spielstand geladen – Tag %d" % day_count)


func _advance_time(delta: float) -> void:
	var before := hour
	hour += delta * Game.rule("tempo") * ((24.0 - 8.0) / FIRST_DAY if day_count == 1 else 24.0 / DAY_LENGTH)
	if hour >= 24.0:
		hour -= 24.0
		if not game_over and Game.has_axe and not Net.is_client():
			_start_wave()   # Punkt Mitternacht: große Welle (im Mehrspieler nur beim Host)
	if before < 20.0 and hour >= 20.0:
		Game.announce("Die Nacht bricht herein")
	if before < 22.0 and hour >= 22.0 and not game_over and Game.has_axe:
		_ring_bell()
	if before < 6.0 and hour >= 6.0:
		day_count += 1
		Game.announce("Tag %d bricht an" % day_count)
		if not Net.is_client():
			_day_report()
		if day_count >= 2 and not has_node("Haendler") and not game_over:
			_spawn_merchant()
		if not game_over and Game.has_axe and get_tree().current_scene == self and not Net.is_client():
			save_game(true)   # Morgens wird automatisch gespeichert (nicht in Tests)
	_update_daylight()


## Was die Arbeiter seit dem letzten Morgen ins Lager gebracht haben (nur beim Host gezählt).
var day_yield := {}


func count_yield(items: Dictionary) -> void:
	for k in items:
		day_yield[k] = day_yield.get(k, 0) + items[k]


## Morgens: kurzer Bericht über die Ernte des Vortags (geht auch an die Mitspieler).
func _day_report() -> void:
	if day_yield.is_empty():
		return
	var ks := day_yield.keys()
	ks.sort_custom(func(a, b): return day_yield[a] > day_yield[b])
	var parts := []
	for k in ks.slice(0, 6):
		parts.append("%d %s" % [day_yield[k], Game.item_name(k)])
	if ks.size() > 6:
		parts.append("…")
	var text := "Bericht von Tag %d – die Arbeiter brachten: %s" % [day_count - 1, ", ".join(PackedStringArray(parts))]
	day_yield.clear()
	Game.notify(text)
	net_send("report", [text])


# ---------------------------------------------------------------- Gelände
func _plan_ruins() -> void:
	# Ruinen: zufällige Richtungen (mit Abstand zueinander) und Entfernungen
	ruins = [
		{"r": rng.randf_range(75, 95), "blueprint": "torch", "loot": {"wood": 6, "stone": 4, "stick": 4}, "guards": ["skeleton", "skeleton", "rat", "rat", "orc"]},
		{"r": rng.randf_range(105, 125), "blueprint": "spikes", "loot": {"stone": 8, "iron": 2}, "guards": ["cultist", "cultist", "orc_archer", "skeleton", "orc", "spider", "wolf"]},
		{"r": rng.randf_range(140, 165), "blueprint": "stone_block", "loot": {"stone": 12, "iron": 4, "ring_life": 1}, "guards": ["dwarf", "cultist", "skeleton", "wraith", "dwarf", "wraith", "troll"]},
	]
	var a0 := rng.randf() * TAU
	var order := [0, 1, 2]
	_shuffle(order)
	for i in ruins.size():
		var r: Dictionary = ruins[i]
		r.angle = a0 + order[i] * TAU / 3.0 + rng.randf_range(-0.5, 0.5)
		r.center = Vector2i(roundi(cos(r.angle) * r.r), roundi(sin(r.angle) * r.r))
	# Höhlen: weit draußen, mit Abstand zu den Ruinen
	# Burgen: Schatztruhe mit zwei Bauplänen, dazu eine Vorratstruhe
	var cave_loot := [
		{"blueprint": "ballista,crossbow_tower", "loot": {"iron": 10, "gold": 60, "stone": 30, "ring_strength": 1}, "supply": {"wood": 25, "stone": 25, "arrow": 20, "bread": 4}},
		{"blueprint": "armor,catapult", "loot": {"iron": 14, "gold": 90, "copper_bar": 6, "ring_guard": 1}, "supply": {"wood": 30, "stone": 30, "arrow": 25, "cooked_meat": 5}},
		{"blueprint": "iron_sword", "loot": {"iron": 20, "gold": 130, "stone": 40, "ring_archer": 1}, "supply": {"wood": 35, "stone": 35, "fire_arrow": 15, "cooked_meat": 6}},
	]
	for c in cave_loot:
		var spot := _free_spot(100.0, 172.0, 40.0)
		c.center = Vector2i(roundi(spot.x), roundi(spot.y))
		caves.append(c)
	# je weiter weg, desto stärker die Burg (und desto besser die Beute)
	var cs: Array = caves.map(func(c): return c.center)
	cs.sort_custom(func(a, b): return Vector2(a).length() < Vector2(b).length())
	for i in caves.size():
		caves[i].center = cs[i]
		caves[i].style = ["keep", "stone", "fortress"][mini(i, 2)]
	# Ziel: die Königsburg ganz weit draußen (eigener Zufall, damit der Rest der Welt gleich bleibt)
	var rr := RandomNumberGenerator.new()
	rr.seed = hash(rng.seed) + 9157
	var rp := Vector2.ZERO
	for tries in 60:
		var ra := rr.randf() * TAU
		rp = Vector2(cos(ra), sin(ra)) * rr.randf_range(198.0, 222.0)
		if caves.all(func(c): return rp.distance_to(Vector2(c.center)) > 75.0) and ruins.all(func(r): return rp.distance_to(Vector2(r.center)) > 45.0):
			break
	caves.append({"style": "royal", "center": Vector2i(roundi(rp.x), roundi(rp.y)), "blueprint": "",
		"loot": {"gold": 300, "iron": 30, "copper_bar": 12}, "supply": {"wood": 50, "stone": 50, "arrow": 40, "cooked_meat": 10, "fire_arrow": 20}})
	# Feindlager: je weiter draußen, desto mehr und stärkere Gegner
	var camp_plan := [
		{"ring": Vector2(60.0, 90.0), "blueprint": "watchtower", "loot": {"wood": 20, "arrow": 15, "gold": 25, "cooked_meat": 4},
			"guards": ["orc", "orc", "orc", "orc_archer", "wolf", "wolf", "rat", "rat"]},
		{"ring": Vector2(85.0, 125.0), "blueprint": "ballista", "loot": {"iron": 6, "wood": 20, "gold": 35, "ring_stamina": 1},
			"guards": ["orc", "orc", "orc", "orc", "orc_archer", "orc_archer", "wolf", "wolf", "cultist"]},
		{"ring": Vector2(115.0, 155.0), "blueprint": "iron_sword", "loot": {"iron": 8, "stone": 20, "gold": 45},
			"guards": ["orc", "orc", "orc", "orc", "orc_archer", "orc_archer", "wolf", "wolf", "dwarf", "cultist", "troll"]},
		{"ring": Vector2(140.0, 175.0), "blueprint": "fire_arrows", "loot": {"pitch": 4, "fire_arrow": 10, "iron": 8, "gold": 60, "ring_swift": 1},
			"guards": ["orc", "orc", "orc", "orc", "orc", "orc_archer", "orc_archer", "orc_archer", "wolf", "wolf", "wolf", "cultist", "troll", "troll"]},
	]
	for c in camp_plan:
		var spot := _free_spot(c.ring.x, c.ring.y, 34.0)
		c.center = Vector2i(roundi(spot.x), roundi(spot.y))
		camps.append(c)
	# Höhlen: zwei Steinhöhlen (eine nah am Lager), weiter draußen eine Kupfer-
	# und ganz weit draußen eine Eisenhöhle
	for i in MINE_COUNT:
		var ore: String = MINE_ORES[i]
		var ring: Vector2 = {"stone": Vector2(60.0, 120.0), "copper": Vector2(120.0, 150.0), "iron": Vector2(150.0, 175.0)}[ore]
		var m := {}
		for attempt in 60:
			var spot := _free_spot(42.0, 55.0, 45.0) if i == 0 else _free_spot(ring.x, ring.y, 45.0)   # eine nah am Lager
			m = _gen_mine(Vector2i(roundi(spot.x), roundi(spot.y)))
			if not m.is_empty() and m.cells.keys().all(func(q): return Vector2(q).length() > 17.0):
				break   # nicht unter dem Lager hindurch
			m = {}
		if m.is_empty():
			continue
		m.discovered = false
		m.ore = ore
		m.name = MINE_NAMES[ore]
		mines.append(m)
	# Seen
	for i in 7:
		var spot := _free_spot(50.0, 50.0, 30.0) if i == 0 else _free_spot(85.0, 225.0, 40.0)
		lakes.append({"center": spot, "r": rng.randf_range(9.0, 16.0) if i > 0 else 9.0, "name": "See %d" % (i + 1)})


## Zufälliger Punkt im Ring rmin..rmax, mit Abstand zu Ruinen, Höhlen und Seen.
## Pechquellen: 3 Stück ganz weit draußen. Eigener Zufall, damit der Rest der Welt gleich bleibt.
func _plan_pitch() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + 4711
	pitch_spots = []
	var a0 := r.randf() * TAU
	for i in 3:
		var a := a0 + i * TAU / 3.0 + r.randf_range(-0.4, 0.4)
		var d := r.randf_range(150.0, 185.0)
		pitch_spots.append({"center": Vector2i(roundi(cos(a) * d), roundi(sin(a) * d)), "found": false, "a": a, "d": d})


func _free_spot(rmin: float, rmax: float, gap: float) -> Vector2:
	var best := Vector2.ZERO
	for t in 200:
		var a := rng.randf() * TAU
		var r := rng.randf_range(rmin, rmax)
		var p := Vector2(cos(a) * r, sin(a) * r)
		best = p
		var ok := true
		for o in ruins + caves + camps + lakes + mines:
			var extra := 16.0 if o in mines else (14.0 if o in caves else (6.0 if o in camps else 0.0))
			if o.has("center") and Vector2(o.center).distance_to(p) < gap + extra:
				ok = false
				break
		if ok:
			return p
	return best


## Wasserspiegel an dieser Stelle (oder -INF, wenn kein See).
func water_level(x: float, z: float) -> float:
	for l in lakes:
		if Vector2(x - l.center.x, z - l.center.y).length() < l.r:
			return l.h - 0.15
	return -INF


var mount_noise: FastNoiseLite
var near_mount := Vector2(INF, INF)   # Mitte des Bergmassivs nahe am Lager
var ripple_noise: FastNoiseLite
var size_noise: FastNoiseLite   # wie hoch die Berge einer Gegend werden: hier Hügel, dort Gipfel


## Bodenhöhe: sanfte, weite Wellen + kleine Unruhe; Berge nur in großen Bergregionen (nicht am Lager).
func _noise_h(noise: FastNoiseLite, x: float, z: float, mountains := true) -> float:
	var h := 4.0 + noise.get_noise_2d(x, z) * 2.6 + ripple_noise.get_noise_2d(x, z) * 0.9
	if mountains:
		var m := mount_noise.get_noise_2d(x, z)
		# ein Bergmassiv liegt sicher in Sichtweite des Lagers (nicht zu nah)
		m += 0.55 * exp(-Vector2(x, z).distance_squared_to(near_mount) / (2.0 * 20.0 * 20.0))
		var away := clampf((Vector2(x, z).length() - 30.0) / 25.0, 0.0, 1.0)
		# jede Burg thront auf einem eigenen Berg
		var castle_bump := 0.0
		for c in caves:
			castle_bump = maxf(castle_bump, exp(-Vector2(x, z).distance_squared_to(Vector2(c.center)) / (2.0 * 32.0 * 32.0)))
		m += 0.5 * castle_bump
		if m > 0.14:
			# manche Gegenden nur sanfte Hügel, andere hohe Gipfel (Burgberge und das Massiv am Lager immer hoch)
			var big := smoothstep(-0.2, 0.25, size_noise.get_noise_2d(x, z)) if size_noise else 1.0
			big = maxf(big, maxf(castle_bump, exp(-Vector2(x, z).distance_squared_to(near_mount) / (2.0 * 24.0 * 24.0))) * 1.3)
			var amp := lerpf(6.0, 20.0, clampf(big, 0.0, 1.0))
			# weiche Form: flacher Fuß, gerundete Kuppe (keine spitzen Nadeln)
			var t := clampf((m - 0.14) / 0.5, 0.0, 1.0)
			h += t * t * (3.0 - 2.0 * t) * amp * away
	return h


## Mischen mit dem Welt-Zufall, damit ein geladener Spielstand dieselbe Welt bekommt.
func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _make_heights() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = rng.randf_range(0.008, 0.012)   # weite Wellen
	noise.fractal_octaves = 3
	mount_noise = FastNoiseLite.new()
	mount_noise.seed = noise.seed + 101
	mount_noise.frequency = 0.0055
	mount_noise.fractal_octaves = 4
	var ma := fposmod(noise.seed * 0.61803, 1.0) * TAU   # aus dem Seed, ohne den Welt-Zufall zu verstellen
	near_mount = Vector2(cos(ma), sin(ma)) * 70.0
	size_noise = FastNoiseLite.new()
	size_noise.seed = noise.seed + 303
	size_noise.frequency = 0.0045
	size_noise.fractal_octaves = 2
	ripple_noise = FastNoiseLite.new()
	ripple_noise.seed = noise.seed + 202
	ripple_noise.frequency = 0.09
	ripple_noise.fractal_octaves = 1
	for r in ruins + caves + camps:
		r.h = roundi(_noise_h(noise, r.center.x, r.center.y))
	for m in mines:
		m.h0 = maxi(CAMP_H, roundi(_noise_h(noise, m.start.x, m.start.y)))
	for l in lakes:
		l.h = maxi(3, roundi(_noise_h(noise, l.center.x, l.center.y, false)))
	for dg in dungeons:
		dg.h = maxi(9, roundi(_noise_h(noise, dg.center.x, dg.center.y)))
	heights.resize(SIZE * SIZE)
	for z in range(-HALF, HALF):
		for x in range(-HALF, HALF):
			var h := _noise_h(noise, x, z)
			var d := Vector2(x + 0.5, z + 0.5).length()
			if d < CAMP_FLAT:
				h = CAMP_H
			elif d < CAMP_FLAT + 8:
				h = lerpf(CAMP_H, h, (d - CAMP_FLAT) / 8.0)
			for r in ruins:   # Ruinen stehen auf ebenem Grund
				var rd := Vector2(x + 0.5 - r.center.x, z + 0.5 - r.center.y).length()
				if rd < 7:
					h = r.h
				elif rd < 11:
					h = lerpf(r.h, h, (rd - 7) / 4.0)
			for r in caves:   # Burgen: große ebene Fläche (quadratisch), drumherum ein Bergfuß
				var half: float = castle_style(r).r + 5.0
				var qx := absf(x + 0.5 - r.center.x) - half
				var qz := absf(z + 0.5 - r.center.y) - half
				if qx < 0.0 and qz < 0.0:
					h = r.h
				else:
					# sanfter, runder Bergfuß (Abstand zur Fläche mit runden Ecken), etwas unregelmäßig
					var rd := Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length()
					var out := rd * (0.8 + 0.2 * ripple_noise.get_noise_2d(x * 0.5, z * 0.5))   # höchstens ~1 Block pro Feld: begehbar
					if h < r.h - out:
						h = r.h - out
					elif h > r.h + out:
						h = r.h + out
			for r in camps:   # Feindlager: ebene Fläche
				var rd := maxf(absf(x + 0.5 - r.center.x - 0.5), absf(z + 0.5 - r.center.y - 0.5))
				if rd < CAMP_RING + 2:
					h = r.h
				elif rd < CAMP_RING + 6:
					h = lerpf(r.h, h, (rd - CAMP_RING - 2) / 4.0)
			for l in lakes:   # Mulde mit flachem Ufer
				var ld := Vector2(x + 0.5 - l.center.x, z + 0.5 - l.center.y).length()
				if ld < l.r:
					h = l.h - (2 if ld < l.r * 0.55 else 1)
				elif ld < l.r + 3:
					h = l.h
				elif ld < l.r + 14:
					h = lerpf(l.h, h, (ld - l.r - 3) / 11.0)
			for m in mines:
				h = _mine_height(m, x, z, h)
			h = _dungeon_height(x, z, h)
			var edge := maxf(absf(x + 0.5), absf(z + 0.5))
			if edge > HALF - 8:
				h += (edge - (HALF - 8)) * 1.6   # Hügelrand als Weltgrenze
			var lowest := -99 if not mine_at(x, z).is_empty() else 1   # nur Höhlen dürfen tiefer liegen
			heights[(x + HALF) + (z + HALF) * SIZE] = maxi(lowest, roundi(h))


## Gang planen: Schritt für Schritt vorwärts und eine Stufe tiefer, alle 2-4 Schritte
## links oder rechts abbiegen, stellenweise doppelt breit. Der Gang darf sich selbst
## nicht berühren. Gibt {} zurück, wenn es nicht passt (dann neuer Versuch).
## Raue Decke: 0, 1 oder 2 Blöcke höher.
func _rough(p1: float, p2: float) -> int:
	var r := rng.randf()
	return 2 if r < p2 else (1 if r < p1 else 0)


## Höhle als Spirale: Eine gedachte Röhre (3 Blöcke Durchmesser) windet sich leicht
## gekrümmt von außen nach innen in die Tiefe. Jeder Block, den die Röhre berührt oder
## der in ihr liegt, wird entfernt. Unten in der Mitte liegt die Halle mit den Quellsteinen.
## Rückgabe wie früher: cells (Zelle -> Boden/Decke relativ zum Eingang), path (Mittellinie
## Zelle für Zelle), index (Zelle -> Wegstück) usw.
func _gen_mine(c: Vector2i) -> Dictionary:
	var cells := {}
	var index := {}
	var best_d := {}
	var path: Array = []
	var spin := 1.0 if rng.randf() < 0.5 else -1.0
	var a0 := rng.randf() * TAU
	var ph := rng.randf() * TAU
	var th_max := TAU * SPIRAL_TURNS
	var touch := func(pc: Vector2, yc: float) -> void:
		var q0 := Vector2i(floori(pc.x), floori(pc.y))
		if path.is_empty() or path[-1] != q0:
			path.append(q0)
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var q := q0 + Vector2i(dx, dz)
				var ex := maxf(maxf(q.x - pc.x, 0.0), pc.x - (q.x + 1))
				var ez := maxf(maxf(q.y - pc.y, 0.0), pc.y - (q.y + 1))
				var d := sqrt(ex * ex + ez * ez)
				if d >= TUBE_R:
					continue
				var hv := sqrt(TUBE_R * TUBE_R - d * d)
				var lo_y := floori(yc - hv)
				var hi_y := ceili(yc + hv)   # erster fester Block darüber
				if cells.has(q):
					cells[q] = Vector2i(mini(cells[q].x, lo_y), maxi(cells[q].y, hi_y))
				else:
					cells[q] = Vector2i(lo_y, hi_y)
				if d < best_d.get(q, 99.0):
					best_d[q] = d
					index[q] = path.size() - 1
	var th := 0.0
	var pc := Vector2.ZERO
	var yc := 0.0
	while th <= th_max:
		var u := th / th_max
		var r := SPIRAL_R0 - (SPIRAL_R0 - SPIRAL_R1) * u + 0.25 * sin(th * 2.3 + ph)
		pc = Vector2(c) + Vector2(0.5, 0.5) + Vector2(cos(a0 + spin * th), sin(a0 + spin * th)) * r
		yc = 0.8 - MINE_DEPTH * u + 0.4 * sin(th * 3.1 + ph)
		touch.call(pc, yc)
		th += 0.2 / r
	# Verbindung geradeaus in die Halle
	var hc := Vector2(c) + Vector2(0.5, 0.5)
	while pc.distance_to(hc) > MINE_HALF + 0.5:
		pc = pc.move_toward(hc, 0.2)
		touch.call(pc, yc)
	var floor_rel := floori(yc - TUBE_R)
	var hall: Array = []
	# kein eigener Raum: der Gang endet in einer kleinen runden Ausbuchtung, kaum höher als der Gang
	for dz in range(-MINE_HALF, MINE_HALF + 1):
		for dx in range(-MINE_HALF, MINE_HALF + 1):
			if Vector2(dx, dz).length() > MINE_HALF + 0.45:
				continue
			var q := c + Vector2i(dx, dz)
			hall.append(q)
			var top := floor_rel + 4 + _rough(0.4, 0.0)
			cells[q] = Vector2i(mini(cells[q].x, floor_rel), maxi(cells[q].y, top)) if cells.has(q) else Vector2i(floor_rel, top)
	if path[-1] != c:
		path.append(c)
	for q in hall:
		index[q] = path.size() - 1
	var t0 := Vector2(path[mini(3, path.size() - 1)] - path[0])
	var dir := Vector2i(signi(roundi(t0.x)), 0) if absf(t0.x) >= absf(t0.y) else Vector2i(0, signi(roundi(t0.y)))
	# Umgebung: Abstand jeder Zelle zur Höhle (bis 8), damit der Boden darüber eben ist
	var zone := {}
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := -lo
	for q in cells:
		lo = Vector2i(mini(lo.x, q.x), mini(lo.y, q.y))
		hi = Vector2i(maxi(hi.x, q.x), maxi(hi.y, q.y))
		for dz in range(-8, 9):
			for dx in range(-8, 9):
				var r2 := Vector2i(q.x + dx, q.y + dz)
				var dist := maxi(absi(dx), absi(dz))
				if dist < zone.get(r2, 99):
					zone[r2] = dist
	var mid := Vector2(lo + hi) / 2.0
	return {"start": path[0], "dir": dir, "path": path, "cells": cells, "index": index, "zone": zone,
		"hall": hall, "center": mid, "lo": lo - Vector2i(8, 8), "hi": hi + Vector2i(8, 8)}


## Höhle, deren Gang/Halle diese Zelle enthält (oder {}).
func mine_at(x: int, z: int) -> Dictionary:
	var q := Vector2i(x, z)
	for m in mines:
		if m.cells.has(q):
			return m
	return {}


## Gelände um die Höhle: eben auf Eingangshöhe, Gang und Halle ausgehoben.
func _mine_height(m: Dictionary, x: int, z: int, h: float) -> float:
	if x < m.lo.x or x > m.hi.x or z < m.lo.y or z > m.hi.y:
		return h
	var q := Vector2i(x, z)
	if m.cells.has(q):
		return m.h0 + m.cells[q].x
	if not m.zone.has(q):
		return h
	var d: int = m.zone[q]
	if d <= 2:
		return m.h0
	return lerpf(m.h0, h, (d - 2) / 6.0)


## Höhle, in deren Gang/Halle der Punkt unten steht (oder {}).
func in_mine(p: Vector3) -> Dictionary:
	var m := mine_at(floori(p.x), floori(p.z))
	if not m.is_empty() and p.y < m.h0 - 0.4:
		return m
	return {}


func _cell_point(m: Dictionary, q: Vector2i) -> Vector3:
	var f: int = m.h0 + m.cells[q].x if m.cells.has(q) else m.h0
	return Vector3(q.x + 0.5, f, q.y + 0.5)


## Vor dem Höhleneingang (oben, eine Zelle vor dem ersten Gangstück).
func mine_door(m: Dictionary) -> Vector3:
	return _cell_point(m, m.path[0] - m.dir)


## Nächster Wegpunkt von from nach to: in Höhlen hinein und heraus geht es nur den Gang entlang.
func route(from: Vector3, to: Vector3) -> Vector3:
	var fm := in_mine(from)
	var tm := in_mine(to)
	if fm.is_empty() and tm.is_empty():
		return to
	if not fm.is_empty() and fm != tm:
		# erst hinauf und hinaus
		var fi: int = fm.index[Vector2i(floori(from.x), floori(from.z))]
		return mine_door(fm) - Vector3(fm.dir.x, 0, fm.dir.y) if fi <= 1 else _cell_point(fm, fm.path[mini(fi - 2, fm.path.size() - 1)])
	var m := tm
	var last: int = m.path.size() - 1
	var ti: int = m.index[Vector2i(floori(to.x), floori(to.z))]
	if fm.is_empty():
		var door := mine_door(m)
		if Vector2(from.x - door.x, from.z - door.z).length() < 1.3 or m.index.get(Vector2i(floori(from.x), floori(from.z)), 99) <= 1:
			return _cell_point(m, m.path[1])   # am Eingang: hinab
		return door
	var fi: int = m.index[Vector2i(floori(from.x), floori(from.z))]
	if fi < ti - 1:
		return _cell_point(m, m.path[mini(fi + 2, last)])
	if fi > ti + 1:
		return _cell_point(m, m.path[maxi(fi - 2, 0)])
	return to


# ---------------------------------------------------------------- Wegfindung (A*)
## Arbeiter planen ihren Weg über ein Raster: Stufen bis 1 Block hinauf (springen),
## bis 3 hinab, Mauern nur über Leitern. Bäume, Felsen, Geschütze usw. sind Hindernisse.
const NAV_BLOCK := -9999
const WALK_TOP := ["rampart", "stone_wall", "stone_block", "wood_block", "dirt_block"]
const NAV_PASS := ["gate", "spikes", "torch", "pit_trap", "ladder", "storage", "ammo_box", "pitch_bucket"]
var nav_cache := {}    # Vector2i -> Standhöhe (oder NAV_BLOCK)
var nav_obst := {}     # Vector2i -> true (Bäume, Felsen, Leute)
var nav_people := {}   # Vector2i -> true: nur Leute (für Gegner kein Hindernis, sie wollen ja zu ihnen)
var nav_obst_t := -100.0


func _nav_obstacles() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - nav_obst_t < 4.0:
		return
	nav_obst_t = now
	nav_obst.clear()
	nav_people.clear()
	nav_cache.clear()
	enemy_nav.clear()
	for g in ["harvest_wood", "harvest_stone", "inhabitants"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and (not "hp" in n or n.hp > 0):
				var c := Vector2i(floori(n.global_position.x), floori(n.global_position.z))
				if g == "inhabitants" and not nav_obst.has(c):
					nav_people[c] = true
				nav_obst[c] = true
	for c in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:   # Lagerfeuer
		nav_obst[c] = true
		nav_people.erase(c)
	var merchant := get_node_or_null("Haendler")
	if merchant:
		var mp: Vector3 = merchant.global_position
		for dx in [-1, 0]:
			for dz in [-1, 0]:
				nav_obst[Vector2i(floori(mp.x) + dx, floori(mp.z) + dz)] = true
				nav_people.erase(Vector2i(floori(mp.x) + dx, floori(mp.z) + dz))


## Standhöhe einer Säule (Boden oder Oberkante begehbarer Bauwerke), NAV_BLOCK = nicht begehbar.
func nav_h(c: Vector2i) -> int:
	if nav_cache.has(c):
		return nav_cache[c]
	var h := h_at(c.x, c.y)
	var out := h
	if c.x < -HALF or c.x >= HALF or c.y < -HALF or c.y >= HALF or nav_obst.has(c):
		out = NAV_BLOCK
	else:
		for k in range(-2, 8):
			var n = structures.get(Vector3i(c.x, h + k, c.y))
			if n == null or not is_instance_valid(n):
				continue
			if n.id in NAV_PASS:
				continue
			if n.id in WALK_TOP:
				out = maxi(out, h + k + 1)
			else:
				out = NAV_BLOCK
				break
	nav_cache[c] = out
	return out


## Leiter in dieser Säule: {"dir": Richtung zur Mauer, "top": Höhe oben} oder {}.
func _nav_ladder(c: Vector2i, h: int) -> Dictionary:
	for k in [0, 1, -1]:
		var n = structures.get(Vector3i(c.x, h + k, c.y))
		if n != null and is_instance_valid(n) and n.id == "ladder" and n.has_meta("dir"):
			return {"dir": n.get_meta("dir"), "top": n.cells[0].y + n.cells.size()}
	return {}


const NAV_DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


## Kann man von Säule a (Höhe ha) nach b gehen? Gibt die Höhe von b zurück oder NAV_BLOCK.
func _nav_step(a: Vector2i, ha: int, b: Vector2i) -> int:
	var hb := nav_h(b)
	if hb == NAV_BLOCK:
		return NAV_BLOCK
	var d := b - a
	if d.x != 0 and d.y != 0:   # schräg: nicht über Ecken schneiden, nur auf ebener Strecke
		var h1 := nav_h(Vector2i(a.x + d.x, a.y))
		var h2 := nav_h(Vector2i(a.x, a.y + d.y))
		if h1 != ha or h2 != ha or hb != ha:
			return NAV_BLOCK
		return hb
	if hb - ha <= 1 and ha - hb <= 3:
		return hb
	# Leiter hinauf / hinunter
	var la := _nav_ladder(a, ha)
	if not la.is_empty() and Vector2i(la.dir.x, la.dir.z) == d and hb <= la.top and hb > ha:
		return hb
	var lb := _nav_ladder(b, hb)
	if not lb.is_empty() and Vector2i(lb.dir.x, lb.dir.z) == -d and ha <= lb.top and ha > hb:
		return hb
	return NAV_BLOCK


## Weg von from nach to (bis auf reach heran). Liefert Wegpunkte (Blockmitten in Standhöhe);
## ist das Ziel unerreichbar, führt der Weg so nah wie möglich heran.
func find_path(from: Vector3, to: Vector3, reach := 1.2) -> Array:
	_nav_obstacles()
	var start := Vector2i(floori(from.x), floori(from.z))
	var goal2 := Vector2(to.x, to.z)
	var sh := nav_h(start)
	if sh == NAV_BLOCK:   # steht gerade auf einem Hindernis (z. B. neben einem Baum)
		sh = maxi(h_at(start.x, start.y), roundi(from.y))
	var key := func(c: Vector2i) -> int: return (c.x + HALF) + (c.y + HALF) * SIZE
	var open_c: Array = [start]
	var open_f: Array = [0.0]
	var g := {key.call(start): 0.0}
	var came := {}
	var hts := {key.call(start): sh}
	var best := start
	var best_d := INF
	var found := false
	var iters := 0
	var stall := 0   # lange keine Annäherung: Ziel unerreichbar, der beste Punkt reicht
	while not open_c.is_empty() and iters < 14000 and stall < 2500:
		iters += 1
		# kleinster f-Wert aus dem Haufen
		var cur: Vector2i = open_c[0]
		var last_c: Vector2i = open_c.pop_back()
		var last_f: float = open_f.pop_back()
		if not open_c.is_empty():
			open_c[0] = last_c
			open_f[0] = last_f
			_heap_down(open_c, open_f)
		var ck: int = (cur.x + HALF) + (cur.y + HALF) * SIZE
		var ch: int = hts[ck]
		var dd := Vector2(cur.x + 0.5, cur.y + 0.5).distance_to(goal2)
		stall += 1
		if dd < best_d - 0.01:
			best_d = dd
			best = cur
			stall = 0
		if dd <= reach and absf(ch - to.y) < 1.6:
			best = cur
			found = true
			break
		for d in NAV_DIRS:
			var nb: Vector2i = cur + d
			var nh := _nav_step(cur, ch, nb)
			if nh == NAV_BLOCK:
				continue
			var nk: int = (nb.x + HALF) + (nb.y + HALF) * SIZE
			var cost: float = g[ck] + (1.414 if d.x != 0 and d.y != 0 else 1.0) + (0.4 if nh != ch else 0.0)
			if cost < g.get(nk, INF):
				g[nk] = cost
				came[nk] = cur
				hts[nk] = nh
				var f: float = cost + Vector2(nb.x + 0.5, nb.y + 0.5).distance_to(goal2) * 1.3
				open_c.append(nb)
				open_f.append(f)
				_heap_up(open_c, open_f)
	# Weg zurückverfolgen
	var cells: Array = []
	var c := best
	while c != start:
		cells.push_front(c)
		c = came[key.call(c)]
	# Weg glätten: vom letzten Punkt so weit wie möglich geradeaus (freie Sicht, gleiche Höhe)
	var pts: Array = []
	var anchor := Vector2(from.x, from.z)
	var ah: int = sh
	var i := 0
	while i < cells.size():
		var j := i
		while j + 1 < cells.size() and j - i < 24 and hts[key.call(cells[j + 1])] == ah and hts[key.call(cells[j])] == ah \
				and _nav_clear(anchor, Vector2(cells[j + 1]) + Vector2(0.5, 0.5), ah, false):
			j += 1
		var q: Vector2i = cells[j]
		pts.append(Vector3(q.x + 0.5, hts[key.call(q)], q.y + 0.5))
		anchor = Vector2(q) + Vector2(0.5, 0.5)
		ah = hts[key.call(q)]
		i = j + 1
	return pts


## Gerade Linie von a nach b frei begehbar auf Höhe h? (prüft auch etwas Breite links und rechts)
func _nav_clear(a: Vector2, b: Vector2, h: int, enemy: bool) -> bool:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return true
	var side := Vector2(-d.y, d.x) / l * 0.3
	var n := ceili(l / 0.3)
	for s in n + 1:
		var p := a + d * (float(s) / n)
		for o in [Vector2.ZERO, side, -side]:
			var q: Vector2 = p + o
			var c := Vector2i(floori(q.x), floori(q.y))
			if enemy:
				var col := _enemy_col(c)
				if col[0] != h or col[1] != null:
					return false
			elif nav_h(c) != h:
				return false
	return true


# ---------------------------------------------------------------- Wegfindung der Gegner
## Gegner wägen ab: um eine Mauer herumlaufen oder sie zerschlagen. Ein Bauwerk im Weg kostet
## so viele Felder, wie der Gegner in der Zeit laufen könnte, die er zum Zerschlagen braucht.
const ENEMY_PASS := ["spikes", "torch", "pit_trap", "ladder"]
var enemy_nav := {}   # Vector2i -> [Standhöhe oder NAV_BLOCK, Bauwerk im Weg oder null]
var path_frame := -1  # pro Physik-Bild rechnet nur ein Gegner einen Weg
var path_next_ms := 0  # Zeitbudget: nach einer teuren Wegsuche wartet der nächste Gegner kurz


## Darf jetzt ein Gegner einen Weg suchen? (höchstens einer pro Bild und nicht mehr als ~1/4 der Rechenzeit)
func path_ready() -> bool:
	return path_frame != Engine.get_physics_frames() and Time.get_ticks_msec() >= path_next_ms


func _enemy_col(c: Vector2i) -> Array:
	if enemy_nav.has(c):
		return enemy_nav[c]
	var out := [NAV_BLOCK, null]
	if c.x >= -HALF and c.x < HALF and c.y >= -HALF and c.y < HALF and (not nav_obst.has(c) or nav_people.has(c)):
		var h := h_at(c.x, c.y)
		out = [h, null]
		var top := h
		for k in range(0, 4):
			var n = structures.get(Vector3i(c.x, h + k, c.y))
			if n == null or not is_instance_valid(n) or n.id in ENEMY_PASS:
				continue
			if k == 0 and n.id in WALK_TOP and n.cells.size() == 1:
				top = h + 1   # einzelner Block: draufsteigen
				continue
			out[1] = n
			break
		out[0] = top
	enemy_nav[c] = out
	return out


## Weg für Gegner: {"pts": [Vector3...], "walls": [Bauwerk oder null je Punkt]}.
## break_cost: Felder pro Lebenspunkt eines Bauwerks (Tempo / Schaden pro Sekunde).
func enemy_path(from: Vector3, to: Vector3, reach: float, break_cost: float) -> Dictionary:
	path_frame = Engine.get_physics_frames()
	var t0 := Time.get_ticks_msec()
	var r := _enemy_path(from, to, reach, break_cost)
	var now := Time.get_ticks_msec()
	path_next_ms = now + (now - t0) * 3
	return r


func _enemy_path(from: Vector3, to: Vector3, reach: float, break_cost: float) -> Dictionary:
	_nav_obstacles()
	var start := Vector2i(floori(from.x), floori(from.z))
	var goal2 := Vector2(to.x, to.z)
	var key := func(c: Vector2i) -> int: return (c.x + HALF) + (c.y + HALF) * SIZE
	var open_c: Array = [start]
	var open_f: Array = [0.0]
	var g := {key.call(start): 0.0}
	var came := {}
	var hts := {key.call(start): maxi(h_at(start.x, start.y), roundi(from.y))}
	var best := start
	var best_d := INF
	var iters := 0
	var via := {}   # Zielfeld -> Ork-Leiter, über die man dorthin kommt
	var stall := 0   # Schritte ohne Annäherung: Ziel ist so nicht erreichbar, dann reicht der beste Punkt
	while not open_c.is_empty() and iters < 9000 and stall < 900:
		iters += 1
		var cur: Vector2i = open_c[0]
		var last_c: Vector2i = open_c.pop_back()
		var last_f: float = open_f.pop_back()
		if not open_c.is_empty():
			open_c[0] = last_c
			open_f[0] = last_f
			_heap_down(open_c, open_f)
		var ck: int = (cur.x + HALF) + (cur.y + HALF) * SIZE
		var ch: int = hts[ck]
		var dd := Vector2(cur.x + 0.5, cur.y + 0.5).distance_to(goal2)
		stall += 1
		if dd < best_d - 0.01:
			best_d = dd
			best = cur
			stall = 0
		if dd <= reach:
			best = cur
			break
		for d in NAV_DIRS:
			var nb: Vector2i = cur + d
			var col = enemy_nav.get(nb)
			if col == null:
				col = _enemy_col(nb)
			var nh: int = col[0]
			if nh == NAV_BLOCK or nh - ch > 1 or ch - nh > 4:
				continue
			var step := 1.0
			if d.x != 0 and d.y != 0:   # schräg nicht durch Ecken
				var sa = enemy_nav.get(Vector2i(cur.x + d.x, cur.y))
				var sb = enemy_nav.get(Vector2i(cur.x, cur.y + d.y))
				if sa == null:
					sa = _enemy_col(Vector2i(cur.x + d.x, cur.y))
				if sb == null:
					sb = _enemy_col(Vector2i(cur.x, cur.y + d.y))
				if sa[1] != null or sb[1] != null:
					continue
				step = 1.414
			if col[1] != null:
				step += 1.0 + col[1].hp * break_cost
			var nk: int = (nb.x + HALF) + (nb.y + HALF) * SIZE
			var cost: float = g[ck] + step
			if cost < g.get(nk, INF):
				g[nk] = cost
				came[nk] = cur
				hts[nk] = nh
				via.erase(nk)
				open_c.append(nb)
				open_f.append(cost + Vector2(nb.x + 0.5, nb.y + 0.5).distance_to(goal2) * 1.2)
				_heap_up(open_c, open_f)
		# Ork-Leiter: hinauf, über die Mauer und auf der anderen Seite hinunter
		var lad = enemy_ladders.get(cur)
		if lad != null and is_instance_valid(lad) and lad.hp > 0:
			var lcol := _enemy_col(lad.land)
			if lcol[0] != NAV_BLOCK and lcol[1] == null:
				var lk: int = key.call(lad.land)
				var lcost: float = g[ck] + 3.0 + (lad.top - ch) * 0.5
				if lcost < g.get(lk, INF):
					g[lk] = lcost
					came[lk] = cur
					hts[lk] = lcol[0]
					via[lk] = lad
					open_c.append(lad.land)
					open_f.append(lcost + Vector2(lad.land.x + 0.5, lad.land.y + 0.5).distance_to(goal2) * 1.2)
					_heap_up(open_c, open_f)
	var cells: Array = []
	var c := best
	while c != start:
		cells.push_front(c)
		c = came[key.call(c)]
	var pts: Array = []
	var walls: Array = []
	var anchor := Vector2(from.x, from.z)
	var ah: int = hts[key.call(start)]
	var i := 0
	while i < cells.size():
		var j := i
		while j + 1 < cells.size() and j - i < 24 and not via.has(key.call(cells[j])) and not via.has(key.call(cells[j + 1])) \
				and _enemy_col(cells[j])[1] == null and hts[key.call(cells[j + 1])] == ah \
				and hts[key.call(cells[j])] == ah and _nav_clear(anchor, Vector2(cells[j + 1]) + Vector2(0.5, 0.5), ah, true):
			j += 1
		var q: Vector2i = cells[j]
		pts.append(Vector3(q.x + 0.5, hts[key.call(q)], q.y + 0.5))
		walls.append(via.get(key.call(q), _enemy_col(q)[1]))
		anchor = Vector2(q) + Vector2(0.5, 0.5)
		ah = hts[key.call(q)]
		i = j + 1
	return {"pts": pts, "walls": walls}


# ---------------------------------------------------------------- Ork-Leitern
const SiegeLadderScript := preload("res://scripts/siege_ladder.gd")
const LADDER_WALLS := ["palisade", "stone_wall", "rampart"]
var enemy_ladders := {}   # Vector2i (Säule vor der Mauer) -> Ork-Leiter


## Höchste Mauerkrone in dieser Säule (Welt-y) oder -1.
func _wall_top(c: Vector2i) -> int:
	var h := h_at(c.x, c.y)
	var top := -1
	for k in range(-2, 10):
		var n = structures.get(Vector3i(c.x, h + k, c.y))
		if n != null and is_instance_valid(n) and n.id in CLIMBABLE:
			top = h + k + 1
	return top


## Leiterträger steht vor einer Mauer: Leiter an die nächste passende Stelle lehnen.
## Gibt die Leiter zurück (oder null, wenn es dort nicht geht).
func place_enemy_ladder(from: Vector3, wall: Node) -> Node:
	if wall == null or not is_instance_valid(wall) or not wall.id in LADDER_WALLS:
		return null
	_nav_obstacles()
	var best := {}
	var best_d := 3.2
	var seen := {}
	for wc in wall.cells:
		var w := Vector2i(wc.x, wc.z)
		if seen.has(w):
			continue
		seen[w] = true
		for d3 in PAL_DIRS:
			var d := Vector2i(d3.x, d3.z)
			var foot := w - d
			if enemy_ladders.has(foot):
				continue
			var fc := _enemy_col(foot)
			if fc[0] == NAV_BLOCK or fc[1] != null:
				continue
			var dist := Vector2(from.x, from.z).distance_to(Vector2(foot) + Vector2(0.5, 0.5))
			if dist >= best_d:
				continue
			# hinter der Mauer (höchstens 3 Felder dick) muss man landen können
			var land := Vector2i(999999, 0)
			for k in range(1, 4):
				var lc := _enemy_col(w + d * k)
				if lc[0] != NAV_BLOCK and lc[1] == null:
					land = w + d * k
					break
			if land.x == 999999:
				continue
			var top := _wall_top(w)
			if top < 0:
				continue
			best_d = dist
			best = {"foot": foot, "d": d, "top": top, "land": land, "ground": fc[0]}
	if best.is_empty():
		return null
	net_send("eladder", [from, wall.cells[0]])
	var lad := StaticBody3D.new()
	lad.set_script(SiegeLadderScript)
	lad.setup(self, best.foot, best.d, best.ground, best.top, best.land)
	add_child(lad)
	enemy_ladders[best.foot] = lad
	nav_obst_t = -100.0   # Wege neu rechnen lassen
	for e in get_tree().get_nodes_in_group("enemies"):
		e.path_t = minf(e.path_t, randf_range(0.0, 1.5))
	Sfx.play("hit_wood", lad.global_position + Vector3.UP * 2.0, 0.0)
	Game.notify("Orks haben eine Leiter an deine Mauer gelehnt! Zerhacke sie mit der Axt!")
	return lad


func ladder_gone(lad: Node) -> void:
	net_send("ladgone", [lad.cell])
	if enemy_ladders.get(lad.cell) == lad:
		enemy_ladders.erase(lad.cell)
	nav_obst_t = -100.0


func _heap_up(c: Array, f: Array) -> void:
	var i := f.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if f[p] <= f[i]:
			break
		var tf = f[p]; f[p] = f[i]; f[i] = tf
		var tc = c[p]; c[p] = c[i]; c[i] = tc
		i = p


func _heap_down(c: Array, f: Array) -> void:
	var i := 0
	var n := f.size()
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < n and f[l] < f[m]:
			m = l
		if r < n and f[r] < f[m]:
			m = r
		if m == i:
			break
		var tf = f[m]; f[m] = f[i]; f[i] = tf
		var tc = c[m]; c[m] = c[i]; c[i] = tc
		i = m


## Umgebung des Spielers auf der Karte aufdecken und Höhlen dort als entdeckt markieren.
var cave_dim := 0.0   # 0 = draußen, 1 = tief in der Höhle


func _discover_mines() -> void:
	if player == null:
		return
	var pp: Vector3 = player.global_position
	var im := in_mine(pp)
	var want := 0.0 if im.is_empty() else clampf((im.h0 - pp.y) / 5.0, 0.0, 1.0)
	if im.is_empty() and not in_dungeon(pp).is_empty():
		want = 0.85
	if absf(want - cave_dim) > 0.01:
		cave_dim = move_toward(cave_dim, want, get_process_delta_time() * 1.5)
		_update_daylight()
	if Vector2(pp.x - last_reveal.x, pp.z - last_reveal.z).length() > 3.0:
		last_reveal = pp
		reveal(floori(pp.x), floori(pp.z), REVEAL_R)
	# Höhlen erscheinen erst auf der Karte, wenn man den Eingang gefunden hat
	for m in mines:
		if not m.discovered and _found(pp, mine_door(m), 7.0):
			m.discovered = true
			Game.announce("%s gefunden! Auf der Karte (M) kannst du Arbeiter dorthin schicken." % m.name)
	for ps in pitch_spots:
		if not ps.found and _found(pp, Vector3(ps.center.x + 0.5, h_at(ps.center.x, ps.center.y), ps.center.y + 0.5), 12.0):
			ps.found = true
			Game.notify("Pechquelle auf der Karte eingetragen")
	for c in caves:
		var door := Vector3(c.center.x + 0.5, c.h, c.center.y + 0.5)
		if not c.get("found", false) and _found(pp, door, 24.0):
			c.found = true
			Game.notify("Feindliche Burg auf der Karte eingetragen")
	for c in camps:
		var door := Vector3(c.center.x + 0.5, c.h, c.center.y + 0.5)
		if not c.get("found", false) and _found(pp, door, 16.0):
			c.found = true
			Game.notify("Feindlager auf der Karte eingetragen")


func _found(pp: Vector3, door: Vector3, r: float) -> bool:
	return Vector2(pp.x - door.x, pp.z - door.z).length() < r and absf(pp.y - door.y) < 6.0


func reveal(cx: int, cz: int, r: int) -> void:
	if fog.is_empty():
		fog.resize(SIZE * SIZE * 2)
		for i in SIZE * SIZE:
			fog[i * 2] = 28
			fog[i * 2 + 1] = 255
	for z in range(maxi(cz - r, -HALF), mini(cz + r + 1, HALF)):
		for x in range(maxi(cx - r, -HALF), mini(cx + r + 1, HALF)):
			var d := Vector2(x - cx, z - cz).length()
			if d <= r:
				var i := ((x + HALF) + (z + HALF) * SIZE) * 2 + 1
				var a := 0 if d < r - 4 else int((d - (r - 4)) / 4.0 * 255)   # weicher Rand
				if a < fog[i]:
					fog[i] = a


func is_explored(x: int, z: int) -> bool:
	if fog.is_empty() or x < -HALF or x >= HALF or z < -HALF or z >= HALF:
		return false
	return fog[((x + HALF) + (z + HALF) * SIZE) * 2 + 1] < 128


func h_at(x: int, z: int) -> int:
	if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
		return 0
	return heights[(x + HALF) + (z + HALF) * SIZE]


## tex: Kachel im Atlas. Texturierte Flächen bekommen eine graue Vertexfarbe (nur Helligkeit).
## ao: optional vier Helligkeiten für die Ecken a, b, c, d (Umgebungsverdeckung).
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, tex := Tex.PLAIN, ao := PackedFloat32Array()) -> void:
	st.set_normal(n)
	st.set_color(col)
	var lo := a.min(b).min(c).min(d)
	var ext := a.max(b).max(c).max(d) - lo
	var sz := maxf(ext.x, maxf(ext.y, ext.z))
	var corner := [0, 1, 2, 0, 2, 3]
	var vi := 0
	for v in [a, b, c, a, c, d]:
		if ao.size() == 4:
			var k: float = ao[corner[vi]]
			st.set_color(Color(col.r * k, col.g * k, col.b * k, col.a))
		vi += 1
		var uv := Vector2(0.5, 0.5)
		if tex != Tex.PLAIN:
			var r: Vector3 = (v - lo) / sz
			if absf(n.y) > 0.5:
				uv = Vector2(r.x, r.z)
			elif absf(n.x) > 0.5:
				uv = Vector2(r.z, 1.0 - r.y)
			else:
				uv = Vector2(r.x, 1.0 - r.y)
		st.set_uv(Vector2((tex + clampf(uv.x, 0.001, 0.999)) / TILES, clampf(uv.y, 0.001, 0.999)))
		st.add_vertex(v)


func _shade(c: Color, x: int, y: int, z: int) -> Color:
	# leichte Farbvariation pro Block, damit es nicht flach wirkt
	var k := 0.9 + 0.2 * fposmod(sin(x * 12.9898 + y * 4.1 + z * 78.233) * 43758.5453, 1.0)
	return Color(c.r * k, c.g * k, c.b * k)


func _block_tex(y: int, top: int) -> int:
	if y == top - 1:
		return Tex.GRASS_SIDE
	if y < top - 3:
		return Tex.STONE
	return Tex.DIRT


## Höhlenwand: meist grauer Stein, dazwischen Flecken aus Erde und Kies (in Klumpen).
func _cave_tex(x: int, y: int, z: int) -> int:
	var k := fposmod(sin(floori(x / 2.0) * 31.7 + floori(y / 2.0) * 17.3 + floori(z / 2.0) * 57.1) * 43758.5453, 1.0)
	if k < 0.1:
		return Tex.DIRT
	if k < 0.17:
		return Tex.GRAVEL
	return Tex.CAVE_STONE


## Wand-/Bodenkachel: im Höhlenbereich (unter der Erdschicht) Höhlenstein, sonst normal.
func _side_tex(x: int, y: int, z: int, top: int, mm: Dictionary) -> int:
	if not mm.is_empty() and y < mm.h0 - 3:
		return _cave_tex(x, y, z)
	if dug.has(Vector2i(x, z)) and y == top - 1:
		return Tex.DIRT   # abgegraben: kein Grasrand mehr
	if y == top - 1 and mm.is_empty():
		var ps := pitch_soil(x, z)
		if ps > 0:
			return [Tex.GRASS_SIDE, Tex.DEAD_GRASS_SIDE, Tex.BARREN_SIDE, Tex.TAR_SOIL][ps]
	return _block_tex(y, top)


## Boden rund um eine Pechquelle: 0 = normal, 1 = absterbendes Gras,
## 2 = kahle, rissige Erde, 3 = pechgetränkter schwarzer Boden. Ränder ausgefranst.
func pitch_soil(x: int, z: int) -> int:
	var best := 0
	for ps in pitch_spots:
		var dx: float = x + 0.5 - (ps.center.x + 0.5)
		var dz: float = z + 0.5 - (ps.center.y + 0.5)
		if absf(dx) > PITCH_R + 13 or absf(dz) > PITCH_R + 13:
			continue
		var a := atan2(dz, dx)
		var hsh := fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0)
		var d := sqrt(dx * dx + dz * dz) + sin(a * 5.0 + ps.center.x) * 1.1 + sin(a * 3.0 - ps.center.y) * 0.8 + hsh * 1.2
		var lv := 0
		if d < PITCH_R + 2.5:
			lv = 3
		elif d < PITCH_R + 6.5:
			lv = 2 if hsh > 0.08 else 3   # vereinzelt Pechflecken weiter draußen
		elif d < PITCH_R + 10.5:
			lv = 1 if hsh > 0.25 else 2
		elif d < PITCH_R + 12.5 and hsh > 0.6:
			lv = 1
		best = maxi(best, lv)
	return best


## Helligkeitsvariation für texturierte Blöcke (Farbe kommt aus der Textur).
func _grey(x: int, y: int, z: int, dark := 0.0) -> Color:
	return _shade(Color.WHITE, x, y, z).darkened(dark)


func _make_terrain() -> void:
	var holder := Node3D.new()
	holder.name = "Terrain"
	add_child(holder)
	for cz in range(-HALF, HALF, CHUNK):
		for cx in range(-HALF, HALF, CHUNK):
			_make_chunk(holder, cx, cz)


var chunks := {}   # Vector2i(x0, z0) -> MeshInstance3D eines Geländestücks


## Schaufel: oberste Erdschicht an dieser Zelle abgraben. Gibt "" oder einen Grund zurück.
func dig(x: int, z: int) -> String:
	var h := h_at(x, z)
	if h <= 1:
		return "Darunter ist fester Fels."
	if in_safe_zone(Vector3i(x, h, z)):
		return "Im Lager wird nicht gegraben."
	if _near_site(x + 0.5, z + 0.5):
		return "Hier ist der Boden zu hart (Höhle oder See)."
	if structures.has(Vector3i(x, h, z)) or farmland.has(Vector2i(x, z)):
		return "Da steht etwas drauf."
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 0.7, 0.8)
	q.shape = box
	q.transform = Transform3D(Basis(), Vector3(x + 0.5, h + 0.4, z + 0.5))
	q.collision_mask = 1 | 2
	for r in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var c: Node = r.collider
		if c.get_parent() is MeshInstance3D and c.get_parent().get_parent() and c.get_parent().get_parent().name == "Terrain":
			continue   # das Gelände selbst
		if c.is_in_group("player") or c.is_in_group("workers"):
			continue
		return "Da steht etwas drauf."
	net_send("dig", [x, z, h - 1])
	_dig_apply(x, z, h - 1)
	return ""


func _dig_apply(x: int, z: int, new_h: int) -> void:
	heights[(x + HALF) + (z + HALF) * SIZE] = new_h
	dig_log[Vector2i(x, z)] = new_h
	# oberste Schicht war Gras (noch nie gegraben, keine Steinhöhe): Gras verschwindet
	var had_tufts := _remove_grass(Vector2i(x, z))
	last_dig_grass = had_tufts or not dug.has(Vector2i(x, z))
	dug[Vector2i(x, z)] = true
	var done := {}
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var key := Vector2i(floori(float(x + d.x + HALF) / CHUNK) * CHUNK - HALF, floori(float(z + d.y + HALF) / CHUNK) * CHUNK - HALF)
		if not done.has(key) and chunks.has(key):
			done[key] = true
			chunks[key].queue_free()
			_make_chunk(chunks[key].get_parent(), key.x, key.y)


func _make_chunk(holder: Node3D, x0: int, z0: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(z0, z0 + CHUNK):
		for x in range(x0, x0 + CHUNK):
			var h := h_at(x, z)
			var mm := mine_at(x, z)
			var cave: bool = not mm.is_empty() and h < mm.h0 - 1
			var top_tex := _cave_tex(x, h, z) if cave else (Tex.DIRT if dug.has(Vector2i(x, z)) else Tex.GRASS_TOP)   # Höhlenboden aus Stein, abgegraben: Erde
			var dgc := dungeon_cell(x, z)
			if not dgc.is_empty() and h < dgc.d.h:   # Dungeon: Boden aus Pflaster bzw. Kies
				cave = true
				top_tex = DG_INFO[dgc.d.kind].floor if dgc.d.kind == "temple" or _hash01(x, h, z) < 0.6 else Tex.CAVE_STONE
			elif not cave and not dug.has(Vector2i(x, z)):
				var ps := pitch_soil(x, z)
				if ps > 0:
					top_tex = [Tex.GRASS_TOP, Tex.DEAD_GRASS_TOP, Tex.BARREN_TOP, Tex.TAR_SOIL][ps]
			_quad(st, Vector3(x, h, z), Vector3(x + 1, h, z), Vector3(x + 1, h, z + 1), Vector3(x, h, z + 1), Vector3.UP, _grey(x, h, z, 0.25 if cave else 0.0), top_tex, _top_ao(x, z, h))
			if mm.is_empty():   # Nachbarzellen einer Höhle zählen für die Wandfarbe mit
				for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					mm = mine_at(x + nb.x, z + nb.y)
					if not mm.is_empty():
						break
			var wd := 0.2 if not mm.is_empty() else (0.12 if not dgc.is_empty() else 0.0)   # Höhlenwände etwas dunkler
			# Seitenflächen nur wo der Nachbar niedriger ist
			# Seitenwände: unten am Fuß (wo sie auf den tieferen Boden treffen) dunkler, die Kante oben normal
			var hn := h_at(x + 1, z)
			for y in range(hn, h):
				var lo_k := 0.7 if y == hn else 1.0
				_quad(st, Vector3(x + 1, y, z), Vector3(x + 1, y + 1, z), Vector3(x + 1, y + 1, z + 1), Vector3(x + 1, y, z + 1), Vector3.RIGHT, _grey(x, y, z, 0.1 + wd), _wall_tex(dgc, x, y, z, h, mm), PackedFloat32Array([lo_k, 1.0, 1.0, lo_k]))
			hn = h_at(x - 1, z)
			for y in range(hn, h):
				var lo_k := 0.7 if y == hn else 1.0
				_quad(st, Vector3(x, y, z + 1), Vector3(x, y + 1, z + 1), Vector3(x, y + 1, z), Vector3(x, y, z), Vector3.LEFT, _grey(x, y, z, 0.1 + wd), _wall_tex(dgc, x, y, z, h, mm), PackedFloat32Array([lo_k, 1.0, 1.0, lo_k]))
			hn = h_at(x, z + 1)
			for y in range(hn, h):
				var lo_k := 0.7 if y == hn else 1.0
				_quad(st, Vector3(x + 1, y, z + 1), Vector3(x + 1, y + 1, z + 1), Vector3(x, y + 1, z + 1), Vector3(x, y, z + 1), Vector3.BACK, _grey(x, y, z, 0.2 + wd), _wall_tex(dgc, x, y, z, h, mm), PackedFloat32Array([lo_k, 1.0, 1.0, lo_k]))
			hn = h_at(x, z - 1)
			for y in range(hn, h):
				var lo_k := 0.7 if y == hn else 1.0
				_quad(st, Vector3(x, y, z), Vector3(x, y + 1, z), Vector3(x + 1, y + 1, z), Vector3(x + 1, y, z), Vector3.FORWARD, _grey(x, y, z, 0.2 + wd), _wall_tex(dgc, x, y, z, h, mm), PackedFloat32Array([lo_k, 1.0, 1.0, lo_k]))
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _block_material()
	holder.add_child(mi)
	chunks[Vector2i(x0, z0)] = mi
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true   # Seitenflächen von beiden Seiten fest
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)


## Umgebungsverdeckung der Oberseite: jede Ecke wird dunkler, je mehr der drei Nachbarzellen
## an dieser Ecke höher sind (wie in Voxelspielen). Reihenfolge der Ecken wie in _quad: a, b, c, d.
const AO_K := [1.0, 0.8, 0.66, 0.55]


func _top_ao(x: int, z: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for cr in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		var s1 := 1 if h_at(x + cr.x, z) > h else 0
		var s2 := 1 if h_at(x, z + cr.y) > h else 0
		var dg := 1 if h_at(x + cr.x, z + cr.y) > h else 0
		out.append(AO_K[3] if s1 + s2 == 2 else AO_K[s1 + s2 + dg])
	return out


## Blockmaterial: Atlas-Farben mal Vertexfarbe, dazu PBR (Höhe/Rauheit/Metall) mit Parallax (shaders/block.gdshader).
func _block_material() -> ShaderMaterial:
	if block_mat:
		return block_mat
	block_mat = ShaderMaterial.new()
	block_mat.shader = preload("res://shaders/block.gdshader")
	var atlas := _make_atlas()
	block_mat.set_shader_parameter("atlas", atlas)
	block_mat.set_shader_parameter("pbr", _make_pbr_atlas(atlas.get_image()))
	block_mat.set_shader_parameter("tiles", float(TILES))
	block_mat.set_shader_parameter("texel", float(TILE_PX))
	return block_mat


## Je Kachel: [Höhen-Kontrast, Grundrauheit, Erz-Metall]. Höhe kommt aus der Helligkeit des Pixels
## gegenüber dem Kachelmittel: dunkle Fugen, Risse und Lücken liegen tiefer, helle Steine höher.
const PBR_TILE := {
	Tex.PLAIN: [0.0, 1.0, 0.0], Tex.GRASS_TOP: [1.4, 0.92, 0.0], Tex.GRASS_SIDE: [1.6, 0.9, 0.0], Tex.DIRT: [1.8, 0.95, 0.0],
	Tex.STONE: [2.6, 0.78, 0.0], Tex.LEAVES: [2.2, 0.8, 0.0], Tex.BARK: [2.4, 0.9, 0.0], Tex.IRON_ORE: [2.2, 0.75, 0.75],
	Tex.CAVE_STONE: [2.4, 0.82, 0.0], Tex.GRAVEL: [2.6, 0.88, 0.0], Tex.COPPER_ORE: [2.2, 0.75, 0.8],
	Tex.DEAD_GRASS_TOP: [1.4, 0.95, 0.0], Tex.DEAD_GRASS_SIDE: [1.6, 0.93, 0.0], Tex.BARREN_TOP: [1.8, 0.95, 0.0],
	Tex.BARREN_SIDE: [1.8, 0.95, 0.0], Tex.TAR_SOIL: [1.6, 0.45, 0.0], Tex.PLANKS: [2.2, 0.82, 0.0],
	Tex.MOSSY_STONE: [2.4, 0.85, 0.0], Tex.CRACKED_BRICK: [2.6, 0.8, 0.0], Tex.COBBLE: [2.8, 0.72, 0.0],
}


func _make_pbr_atlas(img: Image) -> ImageTexture:
	var out := Image.create(TILE_PX * TILES, TILE_PX, false, Image.FORMAT_RGB8)
	for t in TILES:
		var cfg: Array = PBR_TILE.get(t, [2.0, 0.9, 0.0])
		var mean := 0.0
		for py in TILE_PX:
			for px in TILE_PX:
				mean += img.get_pixel(t * TILE_PX + px, py).get_luminance()
		mean /= TILE_PX * TILE_PX
		for py in TILE_PX:
			for px in TILE_PX:
				var c := img.get_pixel(t * TILE_PX + px, py)
				var dl := c.get_luminance() - mean
				var h := clampf(0.62 + dl * cfg[0], 0.0, 1.0)
				var rough: float = clampf(cfg[1] - dl * 0.4, 0.3, 1.0)
				var metal := 0.0
				if cfg[2] > 0.0 and c.s > 0.3:   # farbige Erzbrocken: erhaben, glatt, metallisch
					h = minf(1.0, h + 0.3)
					rough = 0.4
					metal = cfg[2]
				if t == Tex.PLAIN:
					h = 1.0
				out.set_pixel(t * TILE_PX + px, py, Color(h, rough, metal))
	return ImageTexture.create_from_image(out)


## Fester Pseudo-Zufall je Blockposition (verbraucht keine Zufallszahlen der Weltgenerierung).
func _hash01(x: int, y: int, z: int) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233 + z * 37.719) * 43758.5453, 1.0)


## Ziegelmuster: Reihen von 4 Pixeln, versetzte Stoßfugen, dunkle Fugen.
func _brick_px(n: float, px: int, py: int, base: Color) -> Color:
	var row := py / 4
	var joint := py % 4 == 3 or (px + (4 if row % 2 == 1 else 0)) % 8 == 7
	if joint:
		return Color(0.22, 0.21, 0.2).lightened(n * 0.05)
	return base.darkened(n * 0.2 + float(row % 3) * 0.04)


## Vom Spieler gesetzter Block mit Textur: Holzblock = Bretter, Erdblock = Erde (bewachsen: Gras oben, Grasrand an den Seiten).
func block_cube(id: String, grassy: bool) -> MeshInstance3D:
	var side := Tex.PLANKS if id == "wood_block" else (Tex.GRASS_SIDE if grassy else Tex.DIRT)
	var top := Tex.PLANKS if id == "wood_block" else (Tex.GRASS_TOP if grassy else Tex.DIRT)
	var bottom := Tex.PLANKS if id == "wood_block" else Tex.DIRT
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := Color(0.92, 0.92, 0.92)
	var a := Vector3(-0.5, 0, -0.5)
	var b := Vector3(0.5, 1, 0.5)
	_quad(st, Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.UP, Color.WHITE, top)
	_quad(st, Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3.DOWN, g * 0.6, bottom)
	_quad(st, Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3.BACK, g, side)
	_quad(st, Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3.FORWARD, g * 0.85, side)
	_quad(st, Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3.RIGHT, g * 0.9, side)
	_quad(st, Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(a.x, a.y, b.z), Vector3(a.x, a.y, a.z), Vector3.LEFT, g * 0.8, side)
	var mi := MeshInstance3D.new()
	mi.name = "Block"
	mi.mesh = st.commit()
	var m: ShaderMaterial = _block_material().duplicate()
	mi.material_override = m
	mi.set_meta("base", Color.WHITE)
	return mi


## Erde wird zu Gras, wenn daneben Gras wächst (Gelände oder schon bewachsene Erdblöcke) und oben frei ist.
## Der Host entscheidet, alle anderen bekommen es per Netz.
func _grow_grass() -> void:
	if Net.is_client():
		return
	for s in get_tree().get_nodes_in_group("dirt_blocks"):
		if s.get_meta("grass", false) or s.hp <= 0 or s.cells.is_empty() or randf() > 0.25:
			continue
		var c: Vector3i = s.cells[0]
		if structures.has(c + Vector3i.UP):
			continue   # zugedeckt: kein Licht
		if _grass_near(c):
			set_block_grass(s, true)


func _grass_near(c: Vector3i) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var nx := c.x + dx
			var nz := c.z + dz
			# Gelände: oberster Block der Säule ist Gras (nicht abgegraben, kein Höhlenboden) und liegt höchstens 1 höher oder tiefer
			var top := h_at(nx, nz) - 1
			if absi(top - c.y) <= 1 and not dug.has(Vector2i(nx, nz)) and mine_at(nx, nz).is_empty() and pitch_soil(nx, nz) == 0:
				return true
			for dy in range(-1, 2):
				var n = structures.get(Vector3i(nx, c.y + dy, nz))
				if n != null and is_instance_valid(n) and n.id == "dirt_block" and n.get_meta("grass", false) and n.cells[0] == Vector3i(nx, c.y + dy, nz):
					return true
	return false


func set_block_grass(s: Node, on: bool) -> void:
	if s.get_meta("grass", false) == on:
		return
	s.set_meta("grass", on)
	var old := s.get_node_or_null("Block")
	if old:
		s.remove_child(old)
		old.queue_free()
	s.add_child(block_cube("dirt_block", on))
	s._shade()
	net_send("bgrass", [s.cells[0], on])


## Pixel-Texturen für die Blöcke, prozedural erzeugt (keine Bilddateien nötig).
func _make_atlas() -> ImageTexture:
	var img := Image.create(TILE_PX * TILES, TILE_PX, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 1234
	for t in TILES:
		for py in TILE_PX:
			for px in TILE_PX:
				var n := r.randf()
				var c := Color.WHITE
				match t:
					Tex.GRASS_TOP:
						c = C_GRASS.darkened(n * 0.25)
						if n > 0.9:
							c = C_GRASS.lightened(0.15)
					Tex.GRASS_SIDE:
						# grüne Kante oben mit ausgefransten Halmen, darunter Erde
						var edge := 3 + int(r.randf() * 3.0) if px % 2 == 0 else 3 + int(n * 2.0)
						if py < edge:
							c = C_GRASS.darkened(n * 0.25)
						else:
							c = _dirt_px(n, px, py)
					Tex.DIRT:
						c = _dirt_px(n, px, py)
					Tex.MOSSY_STONE:
						# Steinquader mit Moos, das von unten und aus den Fugen wächst
						c = _brick_px(n, px, py, C_STONE.lightened(0.05))
						var moss := (15 - py) / 15.0 * 0.55 + 0.35 * sin(px * 0.9 + py * 0.4) + (0.4 if (py % 5 == 4 or (px + (py / 5) * 4) % 8 == 0) else 0.0)
						if moss + n * 0.35 > 0.75:
							c = Color(0.3, 0.46, 0.2).darkened(n * 0.3).lightened(0.1 if n > 0.85 else 0.0)
					Tex.CRACKED_BRICK:
						# alte Ziegel mit Rissen und abgeplatzten Ecken
						c = _brick_px(n, px, py, Color(0.58, 0.55, 0.5))
						var crack := absi(px - (4 + py / 2)) == 0 and py > 1 and py < 12 or absi(px - (13 - py / 3)) == 0 and py > 6
						if crack:
							c = Color(0.16, 0.15, 0.14)
						elif (px + py) % 11 == 0 and n > 0.6:
							c = c.darkened(0.25)
					Tex.COBBLE:
						# Kopfsteinpflaster: runde Steine in dunklem Mörtel
						var cx := (px + (py / 4 % 2) * 2) % 4 - 1.5
						var cy := py % 4 - 1.5
						var d := Vector2(cx, cy).length()
						var stone := C_STONE.lightened(0.08).darkened(n * 0.25 + float((px / 4 + py / 4) % 3) * 0.06)
						c = stone if d < 1.75 else Color(0.25, 0.24, 0.22).darkened(n * 0.2)
						if d < 0.8 and n > 0.7:
							c = c.lightened(0.15)
					Tex.STONE:
						c = C_STONE.lightened(0.12).darkened(n * 0.22)
						# Fugen / Risse
						if (py == 5 and px < 10) or (py == 11 and px > 4) or (px == 9 and py < 5) or (px == 3 and py > 11):
							c = C_STONE.darkened(0.4)
						elif n > 0.93:
							c = C_STONE.lightened(0.3)
					Tex.LEAVES:
						c = C_LEAF.lightened(0.15).darkened(n * 0.35)
						if n > 0.86:
							c = C_LEAF.darkened(0.6)   # Lücken zwischen den Blättern
						elif n < 0.08:
							c = C_LEAF.lightened(0.35)
					Tex.IRON_ORE:
						c = C_STONE.darkened(0.1 + n * 0.2)
						# rostbraune Erzbrocken
						var ox := px % 6
						var oy := (py + (px / 6) * 3) % 6
						if (ox == 2 or ox == 3) and (oy == 2 or oy == 3) or n > 0.9:
							c = Color(0.72, 0.42, 0.25).darkened(n * 0.3)
					Tex.COPPER_ORE:
						c = C_STONE.darkened(0.1 + n * 0.2)
						# orange Kupferflecken mit grünlicher Patina
						var cx2 := (px + 1) % 5
						var cy2 := (py + (px / 5) * 2) % 5
						if (cx2 <= 1 and cy2 <= 1) or n > 0.92:
							c = Color(0.85, 0.5, 0.25).darkened(n * 0.25)
						elif n < 0.06:
							c = Color(0.35, 0.65, 0.5)
					Tex.CAVE_STONE:
						# Höhlenstein wie in Minecraft: grobes graues Rauschen, keine Fugen
						var blob := 0.5 + 0.5 * sin(px * 1.7 + py * 0.9) * cos(py * 1.3 - px * 0.6)
						c = Color(0.5, 0.5, 0.5).darkened(n * 0.18 + blob * 0.12)
						if n > 0.9:
							c = Color(0.62, 0.62, 0.62)
						elif n < 0.07:
							c = Color(0.3, 0.3, 0.31)
					Tex.GRAVEL:
						c = Color(0.48, 0.45, 0.43).darkened(n * 0.35)
						if n > 0.8:
							c = Color(0.62, 0.58, 0.55).darkened(n * 0.1)
						elif n < 0.15:
							c = Color(0.25, 0.24, 0.24)
					Tex.BARK:
						var stripe := 0.25 if px % 4 == 0 else 0.0
						c = C_BARK.lightened(0.1).darkened(n * 0.2 + stripe)
					Tex.DEAD_GRASS_TOP:
						c = _dead_grass_px(n, px, py)
					Tex.DEAD_GRASS_SIDE:
						var dedge := 2 + int(r.randf() * 3.0) if px % 2 == 0 else 2 + int(n * 2.0)
						c = _dead_grass_px(n, px, py) if py < dedge else _dirt_px(n, px, py).darkened(0.08)
					Tex.BARREN_TOP:
						c = _barren_px(n, px, py)
					Tex.BARREN_SIDE:
						# dünne, harte Kruste oben, darunter ausgelaugte graubraune Erde
						if py < 2:
							c = _barren_px(n, px, py).darkened(0.12)
						else:
							c = _dirt_px(n, px, py).darkened(0.2).lerp(Color(0.28, 0.23, 0.18), 0.5)
					Tex.TAR_SOIL:
						c = _tar_px(n, px, py)
					Tex.PLANKS:
						# vier waagrechte Bretter mit dunklen Fugen, versetzten Stößen und Nägeln
						var board := py / 4
						var wood := Color(0.62, 0.45, 0.26).darkened(0.06 * (board % 2))
						c = wood.darkened(n * 0.12 + 0.06 * sin(px * 0.8 + board * 2.0))
						var joint := (px == (5 + board * 6) % 16)
						if py % 4 == 3 or joint:
							c = Color(0.3, 0.2, 0.11)
						elif (px == 1 or px == 14) and py % 4 == 1:
							c = Color(0.25, 0.25, 0.27)   # Nagel
				img.set_pixel(t * TILE_PX + px, py, c)
	return ImageTexture.create_from_image(img)


## Absterbendes Gras: strohgelb bis olivbraun, mit kahlen Stellen.
func _dead_grass_px(n: float, px: int, py: int) -> Color:
	var c := Color(0.4, 0.37, 0.19).lerp(Color(0.3, 0.32, 0.15), fposmod(sin(px * 0.9 + py * 1.7) * 3.1, 1.0) * 0.6).darkened(n * 0.25)
	if n > 0.88:
		c = Color(0.5, 0.45, 0.25)          # vertrocknete Halme
	elif n < 0.12:
		c = C_DIRT.darkened(0.1 + n)         # nackte Erde
	return c


## Kahle Erde: graubraun, rissig, ein paar Kiesel und schwarze Pechtropfen.
func _barren_px(n: float, px: int, py: int) -> Color:
	var c := Color(0.31, 0.25, 0.19).darkened(n * 0.15)
	# Trockenrisse: krumme Linien
	var crack := (px == (py * 3 / 4 + 5) % 16 and py < 9) or (py == 10 and px > 6 and px < 15) or (px == 12 - py / 3 and py > 10) or (py == 4 and px < 5)
	if crack:
		c = Color(0.14, 0.11, 0.09)
	elif n > 0.97:
		c = Color(0.42, 0.38, 0.34)          # Kiesel
	elif n < 0.05:
		c = Color(0.06, 0.05, 0.04)          # Pechtropfen
	return c


## Pechgetränkter Boden: fast schwarz, glänzende Flecken, durchscheinende Erde.
func _tar_px(n: float, px: int, py: int) -> Color:
	var blob := 0.5 + 0.5 * sin(px * 0.8 + py * 1.1) * cos(py * 0.7 - px * 0.5)
	var c := Color(0.06, 0.05, 0.04).lerp(Color(0.2, 0.15, 0.1), clampf(blob - 0.55, 0.0, 1.0) * 1.6).darkened(n * 0.3)
	if n > 0.97:
		c = Color(0.2, 0.19, 0.18)           # Glanzpunkt
	return c


func _dirt_px(n: float, px: int, py: int) -> Color:
	var c := C_DIRT.lightened(0.05).darkened(n * 0.25)
	if n > 0.94:
		c = C_STONE.lightened(0.1)   # Kieselsteinchen
	elif (px * 7 + py * 3) % 11 == 0:
		c = C_DIRT.darkened(0.35)
	return c


## top_tex: eigene Kachel für die Oberseite (-1 = wie der Rest).
func _cube(st: SurfaceTool, p: Vector3, col: Color, s := 1.0, tex := Tex.PLAIN, top_tex := -1) -> void:
	var o := p + Vector3.ONE * (1.0 - s) * 0.5
	var a := o
	var b := o + Vector3(s, 0, 0)
	var c := o + Vector3(s, 0, s)
	var d := o + Vector3(0, 0, s)
	var up := Vector3(0, s, 0)
	_quad(st, a + up, b + up, c + up, d + up, Vector3.UP, col, tex if top_tex < 0 else top_tex)
	_quad(st, a, d, c, b, Vector3.DOWN, col.darkened(0.3), tex)
	_quad(st, b, b + up, c + up, c, Vector3.RIGHT, col.darkened(0.1), tex)
	_quad(st, d, d + up, a + up, a, Vector3.LEFT, col.darkened(0.1), tex)
	_quad(st, c, c + up, d + up, d, Vector3.BACK, col.darkened(0.15), tex)
	_quad(st, a, a + up, b + up, b, Vector3.FORWARD, col.darkened(0.15), tex)


## Liegt der Punkt in einem See (mit Ufer) oder an einer Höhle?
func _near_site(x: float, z: float) -> bool:
	for m in mines:
		if m.zone.has(Vector2i(floori(x), floori(z))):
			return true
	for l in lakes:
		if Vector2(x - l.center.x, z - l.center.y).length() < l.r + 4:
			return true
	for c in caves:
		if maxf(absf(x - c.center.x), absf(z - c.center.y)) < castle_style(c).r + 8:
			return true
	for c in camps:
		if maxf(absf(x - c.center.x), absf(z - c.center.y)) < CAMP_RING + 3:
			return true
	for p in pitch_spots:
		if Vector2(x - p.center.x, z - p.center.y).length() < 6:
			return true
	for dg in dungeons:
		var l := _dg_local(dg, floori(x), floori(z))
		if l.x >= -DG_RAMP - 7 and l.x <= DG_LEN + 6 and absi(l.y) <= 11:
			return true
	return false


# ---------------------------------------------------------------- Seen
func _make_lakes() -> void:
	water_mat = ShaderMaterial.new()   # Wellen, Lichtreflexe, Uferschaum (shaders/water.gdshader)
	water_mat.shader = preload("res://shaders/water.gdshader")
	for l in lakes:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var y: float = l.h - 0.15
		var rr := ceili(l.r)
		for z in range(floori(l.center.y) - rr, floori(l.center.y) + rr + 1):
			for x in range(floori(l.center.x) - rr, floori(l.center.x) + rr + 1):
				if Vector2(x + 0.5 - l.center.x, z + 0.5 - l.center.y).length() < l.r:
					var edge := clampf((Vector2(x + 0.5 - l.center.x, z + 0.5 - l.center.y).length() - (l.r - 1.6)) / 1.6, 0.0, 1.0)
					_quad(st, Vector3(x, y, z), Vector3(x + 1, y, z), Vector3(x + 1, y, z + 1), Vector3(x, y, z + 1), Vector3.UP, Color(edge, edge, edge))   # rot = Ufernähe (Schaum)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = water_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_make_fish(l)
		# ein paar wilde Gemüsepflanzen am Ufer
		for i in rng.randi_range(3, 5):
			var a := rng.randf() * TAU
			var d: float = l.r + rng.randf_range(0.6, 2.6)
			var cx := floori(l.center.x + cos(a) * d)
			var cz := floori(l.center.y + sin(a) * d)
			var crop := StaticBody3D.new()
			crop.set_script(CropScript)
			crop.item = CROPS[rng.randi() % CROPS.size()]
			crop.position = Vector3(cx + 0.5, h_at(cx, cz), cz + 0.5)
			crop.rotation.y = rng.randf() * TAU
			add_child(crop)
			far_cull(crop, 70.0)


func _near_ruin(x: float, z: float, r: float) -> bool:
	for ru in ruins:
		if Vector2(x - ru.center.x, z - ru.center.y).length() < r:
			return true
	return false


# ---------------------------------------------------------------- Bäume & Felsen
## Vegetation: > FOREST = dichter Wald, < MEADOW = offene Wiese, dazwischen vereinzelte Bäume.
const FOREST := 0.2
const MEADOW := -0.12


## Ein fällbarer Baum (eigener Körper) auf Feld x/z.
func spawn_tree(x: int, z: int) -> StaticBody3D:
	var h := h_at(x, z)
	var th := rng.randi_range(4, 6)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in th:
		_cube(st, Vector3(-0.5, y, -0.5), _grey(x, y, z), 1.0, Tex.BARK)
	for ly in range(th - 2, th + 2):
		var r := 2 if ly < th else 1
		for lx in range(-r, r + 1):
			for lz in range(-r, r + 1):
				if abs(lx) == r and abs(lz) == r and rng.randf() < 0.7:
					continue
				if lx == 0 and lz == 0 and ly < th:
					continue
				_cube(st, Vector3(lx - 0.5, ly, lz - 0.5), _grey(x + lx, ly, z + lz), 1.0, Tex.LEAVES)
	return _make_harvestable(st, _block_material(), Vector3(x + 0.5, h, z + 0.5), Vector3(1, th, 1), "wood", 8, 3)   # 8 Schläge, insgesamt 6 Holz


# ---------------------------------------------------------------- Äcker & Setzlinge
var farmland := {}     # Vector2i -> Ackerfeld (Node3D)
var planted := {}      # Vector2i -> gesätes Gemüse auf diesem Acker
var till_marks := {}   # Vector2i -> geplanter Acker eines Bauern
const MAX_PLOTS := 40  # so viele Äcker legen Bauern höchstens an


## Freier, ebener Grasboden ohne Wasser, Bauwerk, Baum oder Stein?
func _ground_free(cx: int, cz: int, clearance := 0.9) -> bool:
	var h := h_at(cx, cz)
	if water_level(cx + 0.5, cz + 0.5) > -INF or structures.has(Vector3i(cx, h, cz)):
		return false
	if Vector2(cx + 0.5, cz + 0.5).length() < 2.5:
		return false   # nicht am Lagerfeuer
	var c := Vector2(cx + 0.5, cz + 0.5)
	for g in ["harvest_wood", "harvest_stone", "harvest_iron", "harvest_copper_ore", "saplings"]:
		for t in get_tree().get_nodes_in_group(g):
			if g != "saplings" and t.hp <= 0:
				continue
			if Vector2(t.global_position.x, t.global_position.z).distance_to(c) < clearance:
				return false
	return true


func can_till(cx: int, cz: int) -> bool:
	return not farmland.has(Vector2i(cx, cz)) and _ground_free(cx, cz) and near_water(cx, cz) >= 0


const WATER_REACH := 2.0   # so weit vom Teichufer dürfen Felder höchstens liegen


## Index des Teichs, an dessen Ufer (bis WATER_REACH Blöcke) diese Zelle liegt, sonst -1.
func near_water(cx: int, cz: int) -> int:
	var c := Vector2(cx + 0.5, cz + 0.5)
	for i in lakes.size():
		if c.distance_to(Vector2(lakes[i].center)) < lakes[i].r + WATER_REACH:
			return i
	return -1


## Nächster erkundeter Teich (für Bauern ohne zugewiesenen Teich), sonst -1.
func nearest_explored_lake(from: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in lakes.size():
		var l: Dictionary = lakes[i]
		if not is_explored(floori(l.center.x), floori(l.center.y)):
			continue
		var d := Vector2(from.x, from.z).distance_to(Vector2(l.center))
		if d < best_d:
			best_d = d
			best = i
	return best


# ---------------------------------------------------------------- Fische und Angelplätze
var fishes: Array = []   # {"node", "lake", "a", "r", "spd", "y"}


## Ein paar Fische, die im Teich ihre Kreise ziehen.
func _make_fish(l: Dictionary) -> void:
	var colors := [Color(0.55, 0.6, 0.68), Color(0.85, 0.5, 0.2), Color(0.45, 0.5, 0.35)]
	for i in rng.randi_range(3, 6):
		var f := Node3D.new()
		var col: Color = colors[rng.randi() % colors.size()]
		f.add_child(_mesh_box(Vector3(0.1, 0.12, 0.34), _part_mat_plain(col), Vector3.ZERO))
		f.add_child(_mesh_box(Vector3(0.03, 0.14, 0.1), _part_mat_plain(col.darkened(0.25)), Vector3(0, 0, -0.2)))
		add_child(f)
		fishes.append({"node": f, "lake": l, "a": rng.randf() * TAU, "r": rng.randf_range(1.0, maxf(1.5, l.r - 1.5)),
			"spd": rng.randf_range(0.25, 0.6) * (1 if rng.randf() < 0.5 else -1), "y": rng.randf_range(0.35, 0.8)})


func _swim_fish(delta: float) -> void:
	for f in fishes:
		f.a += f.spd * delta / f.r
		var l: Dictionary = f.lake
		var n: Node3D = f.node
		n.position = Vector3(l.center.x + cos(f.a) * f.r, l.h - 0.15 - f.y + sin(t * 2.0 + f.r) * 0.05, l.center.y + sin(f.a) * f.r)
		var tangent := Vector3(-sin(f.a), 0, cos(f.a)) * signf(f.spd)
		n.rotation.y = atan2(tangent.x, tangent.z)


var fish_taken := {}   # Zelle -> Angler, damit nicht zwei auf einem Platz stehen


## Ein Platz am Ufer (Land direkt neben Wasser) für einen Angler, möglichst nahe an from.
## Gibt {"pos": Stehplatz, "water": Punkt auf dem Wasser} oder {} zurück.
func fishing_spot(lake: int, from: Vector3, who: Node = null) -> Dictionary:
	if lake < 0 or lake >= lakes.size():
		return {}
	var l: Dictionary = lakes[lake]
	var best := {}
	var best_d := INF
	var rr := ceili(l.r) + 2
	for z in range(floori(l.center.y) - rr, floori(l.center.y) + rr + 1):
		for x in range(floori(l.center.x) - rr, floori(l.center.x) + rr + 1):
			var c := Vector2i(x, z)
			if water_level(x + 0.5, z + 0.5) > -INF or farmland.has(c) or structures.has(Vector3i(x, h_at(x, z), z)):
				continue
			var taken = fish_taken.get(c)
			if taken != null and taken != who and is_instance_valid(taken):
				continue
			var wet := Vector2i(999999, 0)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if water_level(x + d.x + 0.5, z + d.y + 0.5) > -INF:
					wet = c + d
			if wet.x == 999999 or absf(h_at(x, z) - (l.h - 0.15)) > 2.0:
				continue
			var d2 := Vector2(x + 0.5 - from.x, z + 0.5 - from.z).length()
			if d2 < best_d:
				best_d = d2
				var into := Vector2(wet - c).normalized() * 2.2
				best = {"cell": c, "pos": Vector3(x + 0.5, h_at(x, z), z + 0.5), "water": Vector3(wet.x + 0.5 + into.x, l.h - 0.15, wet.y + 0.5 + into.y)}
	return best


## Hacke: Acker auf dem Feld unter p anlegen.
func till(p: Vector3) -> bool:
	var cx := floori(p.x)
	var cz := floori(p.z)
	if absf(p.y - h_at(cx, cz)) > 0.3 or not can_till(cx, cz):
		return false
	var cell := Vector2i(cx, cz)
	_make_plot(cell)
	return true


func _make_plot(cell: Vector2i) -> void:
	var cx := cell.x
	var cz := cell.y
	var plot := Node3D.new()
	plot.position = Vector3(cx + 0.5, h_at(cx, cz), cz + 0.5)
	plot.add_to_group("farmland")
	plot.set_meta("cell", cell)
	plot.add_child(_part_box(Vector3(1.0, 0.05, 1.0), Color(0.2, 0.13, 0.07), Vector3(0, 0.025, 0)))
	for i in 4:   # aufgehäufte Erdreihen
		plot.add_child(_part_box(Vector3(0.92, 0.07, 0.13), Color(0.33, 0.22, 0.12), Vector3(0, 0.06, -0.36 + i * 0.24)))
	add_child(plot)
	farmland[cell] = plot
	preload("res://scripts/fx.gd").burst(self, plot.position + Vector3.UP * 0.2, Color(0.35, 0.24, 0.12), 8, 2.0, 0.05)


## Äcker ohne Pflanze.
func empty_plots() -> Array:
	var out := []
	for cell in farmland:
		if not planted.has(cell):
			out.append(farmland[cell])
	return out


## Wo ein Bauer den nächsten Acker anlegen soll: neben einem vorhandenen,
## sonst ein neues Feld in Lagernähe. Vector2i(99999, 0) = kein Platz.
func next_plot_cell(lake := 0) -> Vector2i:
	var none := Vector2i(99999, 0)
	if lake < 0 or lake >= lakes.size() or farmland.size() + till_marks.size() >= MAX_PLOTS:
		return none
	var l: Dictionary = lakes[lake]
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cell in farmland:
		if near_water(cell.x, cell.y) != lake:
			continue
		for d in dirs:
			var n: Vector2i = cell + d
			if not till_marks.has(n) and can_till(n.x, n.y) and near_water(n.x, n.y) == lake:
				return n
	# neues Feld am Ufer dieses Teichs
	for i in 60:
		var a := randf() * TAU
		var r := randf_range(l.r + 0.5, l.r + WATER_REACH - 0.5)
		var n := Vector2i(floori(l.center.x + cos(a) * r), floori(l.center.y + sin(a) * r))
		if not till_marks.has(n) and can_till(n.x, n.y) and near_water(n.x, n.y) == lake:
			return n
	return none


## Gesätes Gemüse auf einen Acker setzen. Gibt false zurück, wenn der Platz nicht passt.
func plant_crop(item: String, p: Vector3) -> bool:
	var cell := Vector2i(floori(p.x), floori(p.z))
	if not farmland.has(cell) or planted.has(cell):
		return false   # nur auf freien Äckern
	var crop := StaticBody3D.new()
	crop.set_script(CropScript)
	crop.item = item
	crop.planted = true
	crop.position = Vector3(cell.x + 0.5, h_at(cell.x, cell.y) + 0.05, cell.y + 0.5)
	crop.rotation.y = randf() * TAU
	add_child(crop)
	planted[cell] = crop
	crop.tree_exiting.connect(func(): planted.erase(cell))
	return true


## Setzling pflanzen; wächst nach einer Weile zu einem Baum heran.
## Grasboden: keine Höhle, nicht abgegraben, kein Pechboden, nicht im Wasser.
func is_grass(x: int, z: int) -> bool:
	if not mine_at(x, z).is_empty() or dug.has(Vector2i(x, z)) or pitch_soil(x, z) > 0:
		return false
	for l in lakes:
		if Vector2(x + 0.5 - l.center.x, z + 0.5 - l.center.y).length() < l.r + 1.0:
			return false
	return true


func plant_sapling(p: Vector3) -> bool:
	var cx := floori(p.x)
	var cz := floori(p.z)
	if absf(p.y - h_at(cx, cz)) > 0.3 or farmland.has(Vector2i(cx, cz)) or not is_grass(cx, cz) or not _ground_free(cx, cz, 2.2):
		return false
	var s := StaticBody3D.new()
	s.set_script(preload("res://scripts/sapling.gd"))
	s.position = Vector3(cx + 0.5, h_at(cx, cz), cz + 0.5)
	s.cell = Vector2i(cx, cz)
	add_child(s)
	return true


func _make_trees_and_rocks() -> void:
	var mat := _block_material()
	veg_noise = FastNoiseLite.new()
	veg_noise.seed = rng.randi()
	veg_noise.frequency = 0.008
	var taken := {}   # Stammpositionen, damit sich Baumkronen im Wald nicht durchdringen
	var placed := 0
	var tries := 0
	while placed < 2200 and tries < 90000:
		tries += 1
		var x := rng.randi_range(-HALF + 6, HALF - 7)
		var z := rng.randi_range(-HALF + 6, HALF - 7)
		if Vector2(x, z).length() < CAMP_FLAT + 3 or _near_ruin(x, z, 10) or _near_site(x, z) or not is_grass(x, z):
			continue
		var v := veg_noise.get_noise_2d(x, z)
		if rng.randf() >= (1.0 if v > FOREST else (0.0 if v < MEADOW else 0.1)):
			continue
		var crowded := false
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				if taken.has(Vector2i(x + dx, z + dz)):
					crowded = true
		if crowded:
			continue
		taken[Vector2i(x, z)] = true
		spawn_tree(x, z)
		placed += 1
	# Felsbrocken: jeder Steinwürfel ist einzeln mit der Spitzhacke abbaubar
	var rocks := 0
	tries = 0
	while rocks < 300 and tries < 8000:
		tries += 1
		var x := rng.randi_range(-HALF + 6, HALF - 7)
		var z := rng.randi_range(-HALF + 6, HALF - 7)
		if Vector2(x, z).length() < CAMP_FLAT + 2 or _near_ruin(x, z, 9) or _near_site(x, z):
			continue
		# unten 2-4 Würfel im 2x2-Feld, oben 0-2 Würfel auf vorhandenen unteren
		var base := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]
		_shuffle(base)
		base.resize(rng.randi_range(2, 4))
		for c: Vector2i in base:
			var gh := h_at(x + c.x, z + c.y)
			var low := _rock_cube(mat, x + c.x, gh, z + c.y, false, rng.randf() < 0.12)   # manchmal Kupfererz
			if rng.randf() < 0.45:
				low.set_meta("above", _rock_cube(mat, x + c.x, gh + 1, z + c.y))
		rocks += 1


## Wiesen: hohes Gras und bunte Blumen (nur Deko, MultiMesh = billig zu zeichnen).
## Weltrand: unsichtbare, hohe Wände – niemand fällt aus der Welt.
func _make_border() -> void:
	var body := StaticBody3D.new()
	body.name = "Weltrand"
	add_child(body)
	for i in 4:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(SIZE + 8.0, 400.0, 4.0) if i < 2 else Vector3(4.0, 400.0, SIZE + 8.0)
		cs.shape = box
		var o := HALF - 6.0   # etwas innerhalb, auf dem Hügelrand
		cs.position = [Vector3(0, 100, -o - 2.0), Vector3(0, 100, o + 2.0), Vector3(-o - 2.0, 100, 0), Vector3(o + 2.0, 100, 0)][i]
		body.add_child(cs)


func _make_meadows() -> void:
	var tufts: Array[Transform3D] = []
	var tuft_cols: Array[Color] = []
	var flowers: Array[Transform3D] = []
	var flower_cols: Array[Color] = []
	var petals := [Color(0.95, 0.9, 0.3), Color(0.95, 0.95, 0.95), Color(0.85, 0.3, 0.35), Color(0.65, 0.45, 0.9), Color(0.4, 0.6, 1.0)]
	var tries := 0
	while tufts.size() < 10400 and tries < 90000:
		tries += 1
		var px := rng.randf_range(-HALF + 3, HALF - 3)
		var pz := rng.randf_range(-HALF + 3, HALF - 3)
		var v := veg_noise.get_noise_2d(px, pz)
		if v > MEADOW + 0.06 or Vector2(px, pz).length() < CAMP_FLAT + 2 or _near_ruin(px, pz, 9) or _near_site(px, pz) or pitch_soil(floori(px), floori(pz)) > 0:
			continue
		if water_level(px, pz) > -INF:
			continue
		var y := float(h_at(floori(px), floori(pz)))
		var tr := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3)), Vector3(px, y, pz))
		var gc := Vector2i(floori(px), floori(pz))
		if not grass_at.has(gc):
			grass_at[gc] = []
		grass_at[gc].append(["t", tufts.size()])
		tufts.append(tr)
		tuft_cols.append(Color(0.3, 0.55, 0.2).lerp(Color(0.5, 0.65, 0.25), rng.randf()))
		if rng.randf() < 0.3:
			grass_at[gc].append(["f", flowers.size()])
			flowers.append(tr)
			flower_cols.append(petals[rng.randi() % petals.size()])
	# Grasbüschel: sieben spitz zulaufende, leicht gebogene Halme verschiedener Länge
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brng := RandomNumberGenerator.new()
	brng.seed = 4242   # eigene Zufallsfolge: die Welt bleibt gleich
	for i in 7:
		var a := i * TAU / 7.0 + brng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var base := out * brng.randf_range(0.02, 0.1)
		var hgt := brng.randf_range(0.3, 0.5)
		var lean := brng.randf_range(0.06, 0.16)
		var w := brng.randf_range(0.035, 0.05)
		# zwei Abschnitte: unten breit, oben spitz, nach außen geneigt
		var p0 := base
		var p1 := base + out * lean * 0.4 + Vector3.UP * hgt * 0.55
		var p2 := base + out * lean + Vector3.UP * hgt
		var quads := [[p0 - side * w, p0 + side * w, p1 + side * w * 0.6, p1 - side * w * 0.6]]
		st.set_normal(Vector3.UP)
		for q in quads:
			for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				st.add_vertex(v)
		for v in [p1 - side * w * 0.6, p1 + side * w * 0.6, p2]:
			st.add_vertex(v)
	grass_mm["t"] = [_add_multimesh(st.commit(), tufts, tuft_cols, Vector3.ZERO, {"height": 0.45})]
	# Blumen: Stiel + Blüte; die Blütenfarbe kommt pro Exemplar
	var stem := BoxMesh.new()
	stem.size = Vector3(0.03, 0.4, 0.03)
	var green: Array[Color] = []
	green.resize(flowers.size())
	green.fill(Color(0.3, 0.55, 0.2))
	var up := Transform3D(Basis(), Vector3(0.12, 0, 0.05))
	var moved: Array[Transform3D] = []
	for t in flowers:
		moved.append(t * up)
	grass_mm["f"] = [_add_multimesh(stem, moved, green, Vector3(0, 0.2, 0), {"lift": 0.2, "height": 0.42})]
	var head := BoxMesh.new()
	head.size = Vector3(0.12, 0.06, 0.12)
	grass_mm["f"].append(_add_multimesh(head, moved, flower_cols, Vector3(0, 0.42, 0), {"lift": 0.42, "height": 0.42, "shade": 0.0}))


var grass_at := {}   # Zelle -> [["t"|"f", Index], ...]: Grasbüschel und Blumen darauf
var grass_mm := {}   # "t" -> [Büschel], "f" -> [Stiele, Blüten]
var dug := {}        # Zellen, deren Grasschicht schon abgegraben ist
var last_dig_grass := false   # letzter Spatenstich nahm Gras mit


## Gras und Blumen auf dieser Zelle verschwinden (beim Abgraben).
## Grasbüschel an dieser Stelle (oder direkt daneben) abmähen. true = es war Gras da.
func cut_grass(p: Vector3) -> bool:
	var ok := _cut_grass(p)
	if ok:
		net_send("grass", [p])
	return ok


func _cut_grass(p: Vector3) -> bool:
	var c := Vector2i(floori(p.x), floori(p.z))
	if _remove_grass(c):
		return true
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = c + d
		if Vector2(p.x - n.x - 0.5, p.z - n.y - 0.5).length() < 0.9 and _remove_grass(n):
			return true
	return false


func _remove_grass(c: Vector2i) -> bool:
	if not grass_at.has(c):
		return false
	for g in grass_at[c]:
		for mmi in grass_mm.get(g[0], []):
			mmi.multimesh.set_instance_transform(g[1], Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -1000, 0)))
	grass_at.erase(c)
	return true


var grass_mats: Array = []   # Wind-Shader der Wiesen (Stärke folgt dem Wetter)


## wind: Werte für den Gras-Wind-Shader (lift/height/shade); leer = einfaches Material ohne Wiegen.
func _add_multimesh(mesh: Mesh, xforms: Array[Transform3D], cols: Array[Color], offset := Vector3.ZERO, wind := {}) -> MultiMeshInstance3D:
	var mat: Material
	if wind.is_empty():
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 1.0
		mat = sm
	else:
		var gm := ShaderMaterial.new()
		gm.shader = preload("res://shaders/grass.gdshader")
		for k in wind:
			gm.set_shader_parameter(k, wind[k])
		grass_mats.append(gm)
		mat = gm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i].translated_local(offset))
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


## Ein abbaubarer Stein- oder Eisenerzwürfel mit genau passender Hitbox.
func _rock_cube(mat: Material, x: int, y: int, z: int, ore := false, copper := false) -> StaticBody3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cube(st, Vector3(-0.5, 0, -0.5), _grey(x, y, z), 1.0, Tex.COPPER_ORE if copper else (Tex.IRON_ORE if ore else Tex.STONE))
	var b: StaticBody3D
	if copper:   # 5 Schläge, insgesamt 3 Kupfererz
		b = _make_harvestable(st, mat, Vector3(x + 0.5, y, z + 0.5), Vector3(1, 1, 1), "copper_ore", 5, 1)
		b.every = 2
	elif ore:   # 6 Schläge, insgesamt 2 Eisen
		b = _make_harvestable(st, mat, Vector3(x + 0.5, y, z + 0.5), Vector3(1, 1, 1), "iron", 6, 1)
		b.every = 3
	else:     # 4 Schläge, insgesamt 2 Stein
		b = _make_harvestable(st, mat, Vector3(x + 0.5, y, z + 0.5), Vector3(1, 1, 1), "stone", 4, 1)
	b.chip_h = 0.5
	return b


## Steinklumpen für den Haufen im Höhlenende: kleiner, schief liegend, dunkel wie Höhlengestein.
func _rock_lump(mat: Material, pos: Vector3, s: float, ore: String, turn: float) -> StaticBody3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tex := Tex.COPPER_ORE if ore == "copper" else (Tex.IRON_ORE if ore == "iron" else Tex.STONE)
	var col := Color(0.42, 0.41, 0.43) if ore == "stone" else Color(0.6, 0.58, 0.58)
	_cube(st, Vector3(-s / 2.0, 0, -s / 2.0), col, s, tex)
	var item := "copper_ore" if ore == "copper" else ("iron" if ore == "iron" else "stone")
	var b := _make_harvestable(st, mat, pos, Vector3(s, s, s), item, {"copper": 5, "iron": 6}.get(ore, 4), 1)
	b.every = {"copper": 2, "iron": 3}.get(ore, 2)
	b.chip_h = s * 0.5
	b.rotation = Vector3(0.12 * sin(turn), turn, 0.1 * cos(turn * 1.3))
	return b


func _make_harvestable(st: SurfaceTool, mat: Material, pos: Vector3, box_size: Vector3, item: String, hp: int, bonus: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_script(TreeScript)
	body.item = item
	body.hp = hp
	body.bonus = bonus
	body.position = pos
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.visibility_range_end = FAR
	mi.visibility_range_end_margin = 10.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	cs.shape = box
	cs.position.y = box_size.y * 0.5
	body.add_child(cs)
	add_child(body)
	return body


# ---------------------------------------------------------------- Ruinen
func _make_ruins() -> void:
	var mat := _block_material()
	for r in ruins:
		var cx: int = r.center.x
		var cz: int = r.center.y
		var h: int = r.h
		var body := StaticBody3D.new()
		body.name = "Ruin"
		add_child(body)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# zerfallene Mauer um einen 9x9-Hof
		for i in range(-4, 5):
			for side in 4:
				var x := cx + (i if side < 2 else (-4 if side == 2 else 4))
				var z := cz + ((-4 if side == 0 else 4) if side < 2 else i)
				if rng.randf() < 0.25:
					continue   # Lücke
				var wh := rng.randi_range(1, 3)
				if abs(i) == 4:
					wh = rng.randi_range(3, 4)   # Ecktürme
				for y in wh:
					# alte Mauer: unten oft bemoost, sonst rissige Ziegel oder Bruchstein
					var roll := rng.randf()   # genau ein Zufallswert je Block, wie vorher (Welt bleibt gleich)
					var mossy := roll < (0.55 if y == 0 else 0.25)
					var tex := Tex.MOSSY_STONE if mossy else (Tex.CRACKED_BRICK if _hash01(x, y, z) < 0.6 else Tex.CAVE_STONE)
					_ruin_block(st, body, Vector3(x, h + y, z), _grey(x, y, z, 0.05), tex)
		# Bodenplatten im Hof
		for i in 14:
			var x := cx + rng.randi_range(-3, 3)
			var z := cz + rng.randi_range(-3, 3)
			_cube(st, Vector3(x, h - 0.85, z), _grey(x, 0, z, 0.1), 1.0, Tex.COBBLE)   # Pflastersteine im Hof
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		body.add_child(mi)
		_make_chest(Vector3(cx + 0.5, h, cz + 0.5), r.loot, r.blueprint)
		for i in r.guards.size():
			var a: float = TAU * i / r.guards.size()
			var pos := Vector3(cx + cos(a) * 2.5, h + 0.3, cz + sin(a) * 2.5)
			var e = _spawn_enemy(r.guards[i], pos)
			e.guard = true
			e.home = Vector3(cx + 0.5, h, cz + 0.5)   # Ruinenmitte: dort wandern sie herum


## Pechquellen bauen. Liegt eine im Wasser oder in Höhlen/Ruinen, rückt sie ein Stück weiter.
func _flatten_pitch() -> void:
	for ps in pitch_spots:
		var c: Vector2i = ps.center
		for k in 14:   # nicht in Ruinen, Höhlen oder Bergwerken
			var bad: bool = _near_ruin(c.x, c.y, 12)
			for m in mines:
				if m.zone.has(c):
					bad = true
			for cv in caves + camps:
				if Vector2(c).distance_to(Vector2(cv.center)) < (castle_style(cv).r + 16 if cv in caves else 28):
					bad = true
			for l in lakes:
				if Vector2(c).distance_to(Vector2(l.center)) < l.r + 5:
					bad = true
			if not bad:
				break
			var a: float = ps.a + (k + 1) * 0.12 * (1 if k % 2 == 0 else -1)
			c = Vector2i(roundi(cos(a) * ps.d), roundi(sin(a) * ps.d))
		ps.center = c
		# Mulde wie ein kleiner Teich: innen 1 tiefer, flaches Ufer, sanft ins Gelände
		var h := h_at(c.x, c.y)
		ps.h = h
		var mid := Vector2(c.x + 0.5, c.y + 0.5)
		for dx in range(-8, 9):
			for dz in range(-8, 9):
				var x := c.x + dx
				var z := c.y + dz
				if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
					continue
				var d := Vector2(x + 0.5, z + 0.5).distance_to(mid)
				var i := (x + HALF) + (z + HALF) * SIZE
				if d < PITCH_R:
					heights[i] = h - 1
				elif d < PITCH_R + 2.0:
					heights[i] = h
				elif d < PITCH_R + 7.0:
					heights[i] = roundi(lerpf(h, heights[i], (d - PITCH_R - 2.0) / 5.0))


## Pechquellen bauen (Mulde ist schon gegraben). Die fernste hat eine bewachte Truhe
## mit dem Bauplan der Pechnase.
func _make_pitch_pits() -> void:
	var far := -1
	var far_d := 0.0
	for k in pitch_spots.size():
		var d: float = Vector2(pitch_spots[k].center).length()
		if d > far_d:
			far_d = d
			far = k
	for k in pitch_spots.size():
		var ps: Dictionary = pitch_spots[k]
		var c: Vector2i = ps.center
		var mid := Vector2(c.x + 0.5, c.y + 0.5)
		var cells := []
		for dx in range(-4, 5):
			for dz in range(-4, 5):
				if Vector2(c.x + dx + 0.5, c.y + dz + 0.5).distance_to(mid) < PITCH_R:
					cells.append(Vector2i(c.x + dx, c.y + dz))
		preload("res://scripts/pitch.gd").make_pit(self, Vector3(mid.x, ps.h, mid.y), cells, ps.h - 0.15, ps)
		preload("res://scripts/pitch_deco.gd").decorate(self, ps, k == far)
		if k == far:
			var out := mid.normalized()
			var cp := mid + out * (PITCH_R + 1.2)
			_make_chest(Vector3(floori(cp.x) + 0.5, ps.h, floori(cp.y) + 0.5), {"pitch": 3, "gold": 25}, "pitch_nose")
			for g in ["cultist", "wraith", "orc"]:
				var a := rng.randf() * TAU
				var e = _spawn_enemy(g, Vector3(mid.x + cos(a) * 5.0, ps.h + 0.3, mid.y + sin(a) * 5.0))
				e.guard = true
				e.home = Vector3(mid.x, ps.h, mid.y)


# ---------------------------------------------------------------- Burgen und Feindlager
## Burgen (frühere Kristallhöhlen): Ringmauer mit Wehrgang und Zinnen, vier Ecktürme,
## Torhaus, seitliche Treppen auf den Wehrgang, großer Bergfried mit Halle und Schießscharten,
## Spitzpfähle davor. Schützen auf Mauern und Türmen, viele Wächter im Hof, Endgegner in der Halle.
const CASTLE_YARD := [
	["orc", "orc", "orc", "skeleton", "skeleton", "dwarf", "spider", "wolf", "wolf", "cultist"],
	["orc", "orc", "orc", "skeleton", "dwarf", "dwarf", "spider", "spider", "wolf", "wolf", "cultist", "wraith", "troll"],
	["orc", "orc", "orc", "orc", "skeleton", "skeleton", "dwarf", "dwarf", "spider", "wolf", "wolf", "wolf", "cultist", "wraith", "wraith", "troll", "troll"],
]
const CASTLE_HALL := [["dwarf", "dwarf", "troll"], ["dwarf", "wraith", "troll", "dark_knight"], ["wraith", "troll", "troll", "chief"]]


## Block-Ansammlung als ein Mesh bauen: nur sichtbare Seiten, Kollision je Blocksäule.
func _build_blocks(blocks: Dictionary, name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := {}
	for b: Vector3i in blocks:
		var info: Array = blocks[b]
		var col: Color = info[0]
		var tex: int = info[1]
		var o := Vector3(b)
		var a := o
		var bb := o + Vector3(1, 0, 0)
		var c := o + Vector3(1, 0, 1)
		var d := o + Vector3(0, 0, 1)
		var up := Vector3.UP
		if not blocks.has(b + Vector3i.UP):
			_quad(st, a + up, bb + up, c + up, d + up, Vector3.UP, col, tex)
		if not blocks.has(b + Vector3i.DOWN):
			_quad(st, a, d, c, bb, Vector3.DOWN, col.darkened(0.3), tex)
		if not blocks.has(b + Vector3i.RIGHT):
			_quad(st, bb, bb + up, c + up, c, Vector3.RIGHT, col.darkened(0.1), tex)
		if not blocks.has(b + Vector3i.LEFT):
			_quad(st, d, d + up, a + up, a, Vector3.LEFT, col.darkened(0.1), tex)
		if not blocks.has(b + Vector3i.BACK):
			_quad(st, c, c + up, d + up, d, Vector3.BACK, col.darkened(0.15), tex)
		if not blocks.has(b + Vector3i.FORWARD):
			_quad(st, a, a + up, bb + up, bb, Vector3.FORWARD, col.darkened(0.15), tex)
		var k := Vector2i(b.x, b.z)
		if not cols.has(k):
			cols[k] = []
		cols[k].append(b.y)
	for k: Vector2i in cols:
		var ys: Array = cols[k]
		ys.sort()
		var y0: int = ys[0]
		var prev: int = ys[0]
		for n in range(1, ys.size() + 1):
			if n < ys.size() and ys[n] == prev + 1:
				prev = ys[n]
				continue
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1, prev - y0 + 1, 1)
			cs.shape = box
			cs.position = Vector3(k.x + 0.5, (y0 + prev + 1) / 2.0, k.y + 0.5)
			body.add_child(cs)
			if n < ys.size():
				y0 = ys[n]
				prev = ys[n]
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _block_material()
	body.add_child(mi)
	return body


func _torch_light(pos: Vector3, col := Color(1, 0.65, 0.3), rng_m := 8.0) -> void:
	# kleine Eisenschale mit Pechtuch, darüber die Flamme mit flackerndem Licht
	add_child(_mesh_box(Vector3(0.22, 0.12, 0.22), _part_mat_plain(Color(0.22, 0.21, 0.2)), pos + Vector3.DOWN * 0.06))
	add_child(_mesh_box(Vector3(0.16, 0.1, 0.16), _part_mat_plain(Color(0.15, 0.1, 0.06)), pos + Vector3.UP * 0.04))
	var fl := Node3D.new()
	fl.set_script(TorchFlame)
	fl.color = col.lerp(Color(1, 0.5, 0.15), 0.4) if col.b < 0.5 else col
	fl.light_range = rng_m
	fl.position = pos + Vector3.UP * 0.1
	add_child(fl)


func _guard_at(kind: String, pos: Vector3, sentry := false) -> Node:
	var e = _spawn_enemy(kind, pos)
	e.guard = true
	e.home = pos
	e.sentry = sentry
	return e


## Bauarten der Burgen: r = Ringmauer (halbe Breite), wh = Mauerhöhe, thick = Mauerdicke,
## corner = [Radius, Höhe] der Ecktürme, mid = Türme mitten in den Mauern, keep = [halbe Breite, Höhe] des Bergfrieds,
## turrets = Ecktürmchen am Bergfried (Zusatzhöhe), inner = innerer Mauerring (0 = keiner), dark/tex = Steinfarbe und -art.
const CASTLE_STYLES := {
	"keep": {"name": "Wehrburg", "r": 9, "wh": 4, "thick": 2, "corner": [1, 7], "gatehouse": false, "mid": false,
		"keep": [3, 12], "turrets": 0, "inner": 0, "dark": 0.2, "tex": Tex.CAVE_STONE},
	"stone": {"name": "Steinburg", "r": 12, "wh": 5, "thick": 2, "corner": [2, 9], "gatehouse": true, "mid": false,
		"keep": [4, 16], "turrets": 0, "inner": 0, "dark": 0.1, "tex": Tex.STONE},
	"fortress": {"name": "Festung", "r": 14, "wh": 6, "thick": 2, "corner": [3, 11], "gatehouse": true, "mid": true,
		"keep": [5, 18], "turrets": 3, "inner": 0, "dark": 0.0, "tex": Tex.STONE},
	"royal": {"name": "Königsburg", "r": 21, "wh": 7, "thick": 3, "corner": [3, 14], "gatehouse": true, "mid": true,
		"keep": [6, 24], "turrets": 5, "inner": 14, "dark": -0.08, "tex": Tex.STONE},
}
const ROYAL_YARD := ["orc", "orc", "orc", "orc", "orc", "skeleton", "skeleton", "dwarf", "dwarf", "dwarf", "spider", "spider",
	"wolf", "wolf", "wolf", "cultist", "cultist", "wraith", "wraith", "troll", "troll", "troll"]
const ROYAL_INNER := ["dwarf", "dwarf", "troll", "troll", "wraith", "cultist", "chief"]
const ROYAL_HALL := ["troll", "wraith", "chief", "troll", "king"]


func castle_style(c: Dictionary) -> Dictionary:
	return CASTLE_STYLES.get(c.get("style", "stone"), CASTLE_STYLES.stone)


func _make_caves() -> void:
	for ci in caves.size():
		var cave: Dictionary = caves[ci]
		var st: Dictionary = castle_style(cave)
		var royal: bool = cave.get("style", "") == "royal"
		var tier := mini(ci, 2)
		var cx: int = cave.center.x
		var cz: int = cave.center.y
		var h: int = cave.h
		var R: int = st.r
		var WH: int = st.wh
		var TH: int = st.thick
		var KH: int = st.keep[0]
		var KT: int = st.keep[1]
		var INNER: int = st.inner
		# Ecken der Ringmauer schräg abgeschnitten (achteckige Burg); Ecktürme sitzen mitten auf der Schräge
		var CH: int = maxi(6, R / 2)
		var TC: int = (R + CH - 1) / 2
		var kcz: int = -KH if royal else -(KH + 1)   # Mitte des Bergfrieds (hinten im Hof)
		# Drehung so wählen, dass das Tor (+z lokal) zum Lager zeigt
		var k := 0
		if absf(cx) > absf(cz):
			k = 1 if cx > 0 else 3
		else:
			k = 2 if cz > 0 else 0
		var to_world := func(lx: int, lz: int) -> Vector2i:
			var v := Vector2i(lx, lz)
			for i in k:
				v = Vector2i(-v.y, v.x)
			return Vector2i(cx, cz) + v
		var wpos := func(lx: float, y: float, lz: float) -> Vector3:
			var v := Vector2(lx, lz)
			for i in k:
				v = Vector2(-v.y, v.x)
			return Vector3(cx + 0.5 + v.x, h + y, cz + 0.5 + v.y)
		var local := {}   # Vector3i lokal -> Abdunklung
		var put := func(lx: int, y: int, lz: int, dark := 0.0) -> void:
			local[Vector3i(lx, y, lz)] = dark
		var tower := func(tx: int, tz: int, r: int, top: int) -> void:
			for dx in range(-r, r + 1):
				for dz in range(-r, r + 1):
					for y in top:
						put.call(tx + dx, y, tz + dz, 0.05)
					if maxi(absi(dx), absi(dz)) == r and posmod(dx + dz, 2) == 0:
						put.call(tx + dx, top, tz + dz, 0.05)   # Zinnen
		# Ringmauer mit Wehrgang und Zinnen; Tor vorn (3 breit, 3 hoch)
		var ring := func(rr: int, thick: int, wh: int, cut: int) -> void:
			for lx in range(-rr, rr + 1):
				for lz in range(-rr, rr + 1):
					var sq := maxi(absi(lx), absi(lz))
					var dg := absi(lx) + absi(lz) - cut if cut > 0 else 0
					var m := maxi(sq, dg)
					if m <= rr - thick or m > rr:
						continue
					var gate: bool = lz > rr - thick and absi(lx) <= 1
					for y in wh:
						if not (gate and y <= 2):
							put.call(lx, y, lz)
					# Zinnen an der Außenkante; auf der Schräge jede zweite Treppenstufe
					if m == rr and posmod(lx if dg == rr and sq < rr else lx + lz, 2) == 0:
						put.call(lx, wh, lz)
		ring.call(R, TH, WH, CH)
		if INNER > 0:   # Königsburg: zweiter, höherer Mauerring um den Bergfried
			ring.call(INNER, 2, WH + 2, 0)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					tower.call(sx * INNER, sz * INNER, 2, WH + 6)
			tower.call(-3, INNER, 1, WH + 4)
			tower.call(3, INNER, 1, WH + 4)
		# Ecktürme, Torhaus, Mauertürme
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				tower.call(sx * TC, sz * TC, st.corner[0], st.corner[1])
		if st.gatehouse:
			tower.call(-3, R, 1, WH + 2)
			tower.call(3, R, 1, WH + 2)
		else:   # Wehrburg: nur ein Turm über dem Tor
			for dx in range(-2, 3):
				for y in range(WH, WH + 3):
					if absi(dx) == 2 or y == WH + 2:
						put.call(dx, y, R, 0.05)
		if st.mid:
			for p in [Vector2i(-R, 0), Vector2i(R, 0), Vector2i(0, -R)]:
				tower.call(p.x, p.y, 2, WH + 3)
		# seitliche Treppen auf den Wehrgang (2 breit)
		for side in [-1, 1]:
			for w in [R - TH - 1, R - TH]:
				for i in WH:
					for y in i + 1:
						put.call(side * w, y, 6 - i, 0.12)
		# Bergfried: Halle unten, Böden alle 5 Blöcke, Schießscharten, Zinnen
		for dx in range(-KH, KH + 1):
			for dz in range(-KH, KH + 1):
				var kring := maxi(absi(dx), absi(dz)) == KH
				for y in KT:
					if kring:
						if dz == KH and absi(dx) <= 1 and y <= 2:
							continue   # Tür
						if (dx == 0 or dz == 0) and y > 5 and posmod(y, 5) in [2, 3]:
							continue   # Schießscharten
						put.call(dx, y, kcz + dz, 0.1)
					elif y > 0 and posmod(y, 5) == 0:
						put.call(dx, y, kcz + dz, 0.1)
				if kring and posmod(dx + dz, 2) == 0:
					put.call(dx, KT, kcz + dz, 0.1)
		if st.turrets > 0:
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					tower.call(sx * KH, kcz + sz * KH, 1, KT + st.turrets)
		var blocks := {}
		for b: Vector3i in local:
			var w: Vector2i = to_world.call(b.x, b.z)
			# Burgmauern: unten Moos, hier und da rissige Ziegel, sonst der Stein der Burg
			var bt: int = st.tex
			var roll := _hash01(w.x, b.y, w.y)
			if b.y <= 1 and roll < 0.45:
				bt = Tex.MOSSY_STONE
			elif roll < 0.1:
				bt = Tex.CRACKED_BRICK
			elif b.y == 0 and roll < 0.2:
				bt = Tex.COBBLE
			blocks[Vector3i(w.x, h + b.y, w.y)] = [_grey(w.x, b.y, w.y, st.dark + local[b]), bt]
		_build_blocks(blocks, "Burg%d" % (ci + 1))
		if royal:   # Banner der Königsburg auf dem Bergfried und den Ecktürmen
			for bp in [Vector3(0, KT + 1, kcz), Vector3(-TC, st.corner[1] + 1, -TC), Vector3(TC, st.corner[1] + 1, -TC)]:
				var base: Vector3 = wpos.call(bp.x, bp.y, bp.z)
				add_child(_mesh_box(Vector3(0.15, 4.0, 0.15), _part_mat_plain(Color(0.3, 0.22, 0.12)), base + Vector3(0, 2.0, 0)))
				add_child(_mesh_box(Vector3(0.08, 1.4, 2.0), _part_mat_plain(Color(0.6, 0.08, 0.08)), base + Vector3(0, 3.2, 1.0)))
				add_child(_mesh_box(Vector3(0.1, 0.5, 0.5), _glow_mat(Color(1, 0.8, 0.2)), base + Vector3(0, 3.3, 1.0)))
		# Spitzpfähle vor der Mauer (außer vor dem Tor): verletzen und bremsen, brechen mit der Zeit
		for side in 4:
			for i in range(-R - 1, R + 2, 2):
				var lp := Vector2(i, R + 2.0)
				if (side == 0 and absi(i) <= 3) or absi(i) > CH + 1:
					continue   # vor dem Tor und an den schrägen Ecken keine
				for r in side:
					lp = Vector2(-lp.y, lp.x)
				var pos: Vector3 = wpos.call(lp.x, 0.0, lp.y)
				var out := Vector2(0, 1)   # Außenrichtung dieser Mauerseite
				for r in side:
					out = Vector2(-out.y, out.x)
				var od: Vector3 = wpos.call(out.x * 20.0, 0.0, out.y * 20.0) - wpos.call(0.0, 0.0, 0.0)
				var trap := Node3D.new()
				trap.set_script(SpikeTrapScript)
				trap.position = pos
				trap.rotation.y = atan2(-od.x, -od.z)   # Spitze (-z) zeigt vom Burghof weg
				trap.add_child(make_visual("spikes"))
				add_child(trap)
				far_cull(trap, 70.0)
		# Licht: Feuerschalen am Tor, Fackeln im Hof, Halle
		for p in [Vector2(-2.5, R + 2.0), Vector2(2.5, R + 2.0)]:
			_torch_light(wpos.call(p.x, 0.2, p.y))
		for p in [Vector2(-(R - 5), 3), Vector2(R - 5, 3), Vector2(0, R - 4)]:
			_torch_light(wpos.call(p.x, 2.5, p.y))
		_torch_light(wpos.call(0.0, 3.5, kcz), Color(1, 0.55, 0.25), 7.0)
		# Truhen: Schatz (Baupläne) hinten in der Halle, Vorräte im Hof
		var cw: Vector2i = to_world.call(0, kcz - KH + 1)
		_make_chest(Vector3(cw.x + 0.5, h, cw.y + 0.5), cave.loot, cave.blueprint)
		var yard := R - TH - 2
		var ylim := R + CH - TH - 2   # Hof innerhalb der schrägen Ecken: |x| + |z| <= ylim
		var yc := mini(yard, ylim / 2)
		var sw: Vector2i = to_world.call(-yc, -yc)
		_make_chest(Vector3(sw.x + 0.5, h, sw.y + 0.5), cave.supply, "")
		# Wächter: Hof (bei der Königsburg auch im inneren Ring)
		var yard_list: Array = ROYAL_YARD if royal else CASTLE_YARD[tier]
		for kind in yard_list:
			var lx := rng.randi_range(-yard, yard)
			var lz := rng.randi_range(1, yard) if absi(lx) <= KH + 1 else rng.randi_range(-yard, yard)
			if royal and maxi(absi(lx), lz) <= INNER:   # äußerer Hof der Königsburg
				lz = INNER + 2
			while absi(lx) + absi(lz) > ylim:
				lx -= signi(lx)
			_guard_at(kind, wpos.call(lx, 0.3, lz))
		if royal:
			for n in ROYAL_INNER.size():
				_guard_at(ROYAL_INNER[n], wpos.call(-8 + n * 16.0 / (ROYAL_INNER.size() - 1), 0.3, 5.0))
		# Schützen auf Wehrgang, Ecktürmen und Bergfried (bleiben auf ihrem Posten)
		var q := int(R / 3.0)
		for p in [Vector2(-(R - 1), -q), Vector2(R - 1, -q), Vector2(-(R - 1), q), Vector2(R - 1, q), Vector2(-(R / 2), R - 1), Vector2(R / 2, R - 1), Vector2(0, -(R - 1))]:
			_guard_at("orc_archer", wpos.call(p.x, WH + 0.3, p.y), true)
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				_guard_at("orc_archer" if sz > 0 else "cultist", wpos.call(sx * TC, st.corner[1] + 0.3, sz * TC), true)
				if INNER > 0:
					_guard_at("cultist", wpos.call(sx * INNER, WH + 6.3, sz * INNER), true)
		for p in [Vector2(-2, kcz - 2), Vector2(2, kcz + 2)]:
			_guard_at("cultist" if tier > 0 else "orc_archer", wpos.call(p.x, KT + 0.3, p.y), true)
		# Verteidigungsgeschütze auf Türmen und Mauern (je größer die Burg, desto mehr)
		var guns := []   # [x, y, z, Art] lokal
		var style_id: String = cave.get("style", "stone")
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				var corner_kind := "ballista"
				if style_id == "keep" and sz < 0:
					continue
				if (style_id == "fortress" and sz > 0) or royal:
					corner_kind = "cannon"
				guns.append([sx * (TC - 1), st.corner[1], sz * (TC - 1), corner_kind])
				if royal:
					guns.append([sx * (INNER - 1), WH + 6, sz * (INNER - 1), "ballista"])
					guns.append([sx * KH, KT + st.turrets, kcz + sz * KH, "cannon"])
		if st.mid and style_id in ["fortress", "royal"]:
			for p in [Vector2i(-R, 0), Vector2i(R, 0), Vector2i(0, -R)]:
				guns.append([p.x, WH + 3, p.y, "catapult"])
		if royal:
			guns.append([-3, WH + 2, R, "ballista"])
			guns.append([3, WH + 2, R, "ballista"])
		for g in guns:
			var gun := StaticBody3D.new()
			gun.set_script(CastleGunScript)
			gun.kind = g[3]
			gun.castle = ci
			gun.idx = castle_guns.size()
			gun.position = wpos.call(float(g[0]), float(g[1]), float(g[2]))
			var out: Vector3 = gun.position - wpos.call(0.0, float(g[1]), 0.0)
			gun.rotation.y = atan2(-out.x, -out.z) if out.length() > 0.1 else 0.0
			add_child(gun)
			gun.setup(make_visual(g[3]))
			far_cull(gun, 140.0)
			castle_guns.append(gun)
		# Halle des Bergfrieds: der Letzte ist der Burgherr (bei der Königsburg der König)
		var hall: Array = ROYAL_HALL if royal else CASTLE_HALL[tier]
		var span := float(KH - 1)
		for n in hall.size():
			var g = _guard_at(hall[n], wpos.call(-span + n * 2.0 * span / maxf(1, hall.size() - 1), 0.3, kcz - 1.0))
			if n == hall.size() - 1:
				g.set_meta("castle", ci)   # Burgherr: fällt er, ist die Burg erobert
				g.make_castle_boss()


## Feindlager: runde Holzpalisade mit Tor zum Lager hin, Zelte, Lagerfeuer,
## Wachpodest mit Schütze, viele Gegner und eine Beutetruhe.
func _make_camps() -> void:
	var cloth := [Color(0.45, 0.3, 0.2), Color(0.35, 0.33, 0.25), Color(0.5, 0.2, 0.15)]
	for ci in camps.size():
		var camp: Dictionary = camps[ci]
		var c := Vector2(camp.center) + Vector2(0.5, 0.5)
		var h: int = camp.h
		var gate_a := atan2(-c.y, -c.x)   # Tor zeigt zum Lager
		var cc: Vector2i = camp.center
		var gd := Vector2i(signi(-cc.x), 0) if absi(cc.x) >= absi(cc.y) else Vector2i(0, signi(-cc.y))
		gate_a = atan2(gd.y, gd.x)
		var R := CAMP_HALF
		var variant := ci % 3   # 0 Jagdlager, 1 Kriegslager (achteckig), 2 Räuberlager
		camp.variant = variant
		var ring := {}
		for dx in range(-R, R + 1):
			for dz in range(-R, R + 1):
				var cheb := maxi(absi(dx), absi(dz))
				var manh := absi(dx) + absi(dz)
				if variant == 1:   # Ecken abgeschrägt
					if not ((cheb == R and manh <= 2 * R - 4) or (manh == 2 * R - 4 and cheb < R)):
						continue
				elif cheb != R:
					continue
				var d := Vector2i(dx, dz)
				var along: int = dz if gd.x != 0 else dx   # Lage entlang der Torseite
				if (d.x * gd.x + d.y * gd.y) == R and absi(along) <= 1:
					continue   # Tor
				ring[cc + d] = true
		var logs := StaticBody3D.new()
		logs.name = "Feindlager%d" % (ci + 1)
		add_child(logs)
		var col: Color = Game.BLUEPRINTS.palisade.color
		for q: Vector2i in ring:
			var arms := []
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if ring.has(q + d):
					arms.append(d)
			var base := Vector3(q.x + 0.5, h, q.y + 0.5)
			var posts := [Vector3.ZERO]
			for d in arms:
				posts.append(Vector3(d.x, 0, d.y) * 0.33)
			for d in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:   # schräge Kanten dicht machen
				if ring.has(q + d) and not ring.has(q + Vector2i(d.x, 0)) and not ring.has(q + Vector2i(0, d.y)):
					posts.append(Vector3(d.x, 0, d.y) * 0.25)
					posts.append(Vector3(d.x, 0, d.y) * 0.5)
			for pp in posts:
				logs.add_child(_part_cyl(0.16, 0.16, 1.75, col, base + pp + Vector3(0, 0.875, 0)))
				logs.add_child(_part_cyl(0.0, 0.16, 0.3, col.lightened(0.15), base + pp + Vector3(0, 1.9, 0)))
			var inner := (Vector2(cc) - Vector2(q)).normalized() * 0.17
			for d in arms:
				var dv := Vector3(d.x, 0, d.y)
				var size := Vector3(absf(dv.x) * 0.5 + 0.12 * absf(dv.z), 0.12, absf(dv.z) * 0.5 + 0.12 * absf(dv.x))
				for y in [1.2, 0.5]:
					logs.add_child(_part_box(size, col.darkened(0.3), base + dv * 0.25 + Vector3(inner.x, y, inner.y)))
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1, 2, 1)
			cs.shape = box
			cs.position = base + Vector3.UP
			logs.add_child(cs)
		merge_parts(logs)
		# Bogentürme (wie der baubare) mit Ork-Schützen, die oben stehen bleiben
		var side := Vector2i(-gd.y, gd.x)
		var towers := [cc + gd * (R - 1) + side * 3, cc + gd * (R - 1) - side * 3]
		if camp.guards.size() >= 11:
			towers += [cc - gd * (R - 1) + side * (R - 1), cc - gd * (R - 1) - side * (R - 1)]
		for tq: Vector2i in towers:
			var tw := StaticBody3D.new()
			tw.position = Vector3(tq.x + 0.5, h, tq.y + 0.5)
			tw.add_child(make_visual("archer_tower"))
			var tcs := CollisionShape3D.new()
			var tbox := BoxShape3D.new()
			tbox.size = Vector3(1.4, 2.28, 1.4)
			tcs.shape = tbox
			tcs.position.y = 1.14
			tw.add_child(tcs)
			tw.rotation.y = atan2(float(-gd.x), float(-gd.y))   # offene Seite zur Lagermitte
			add_child(tw)
			merge_parts(tw)
			_guard_at("orc_archer", Vector3(tq.x + 0.5, h + 2.35, tq.y + 0.5), true)
		# Geschützpodeste an den Seitenwänden: ein Armbrustgeschütz schießt über die Palisade
		# (große Lager zwei). Kommen hinter die Burggeschütze in castle_guns, Nummern bleiben gleich.
		var gun_spots := [cc + side * (R - 1)]
		if camp.guards.size() >= 8:
			gun_spots.append(cc - side * (R - 1))
		for gq: Vector2i in gun_spots:
			var pod := StaticBody3D.new()
			pod.position = Vector3(gq.x + 0.5, h, gq.y + 0.5)
			var plank := Color(0.4, 0.28, 0.15)
			for lx in [-0.5, 0.5]:
				for lz in [-0.5, 0.5]:
					pod.add_child(_part_box(Vector3(0.16, 1.9, 0.16), plank.darkened(0.25), Vector3(lx, 0.95, lz)))
			pod.add_child(_part_box(Vector3(1.3, 0.14, 1.3), plank, Vector3(0, 1.93, 0)))
			pod.add_child(_part_box(Vector3(1.1, 0.08, 0.08), plank.darkened(0.15), Vector3(0, 0.9, 0.5)))
			pod.add_child(_part_box(Vector3(1.1, 0.08, 0.08), plank.darkened(0.15), Vector3(0, 0.9, -0.5)))
			var pcs := CollisionShape3D.new()
			var pbox := BoxShape3D.new()
			pbox.size = Vector3(1.3, 2.0, 1.3)
			pcs.shape = pbox
			pcs.position.y = 1.0
			pod.add_child(pcs)
			add_child(pod)
			merge_parts(pod)
			var gun := StaticBody3D.new()
			gun.set_script(CastleGunScript)
			gun.kind = "ballista"
			gun.castle = -1
			gun.display_name = "Lager-Armbrustgeschütz"
			gun.idx = castle_guns.size()
			gun.position = Vector3(gq.x + 0.5, h + 2.0, gq.y + 0.5)
			var out := Vector3(gq.x - cc.x, 0, gq.y - cc.y)
			gun.rotation.y = atan2(-out.x, -out.z)
			add_child(gun)
			gun.setup(make_visual("ballista"))
			far_cull(gun, 140.0)
			castle_guns.append(gun)
		# Zelte: Jagdlager 3, Kriegslager 5 im Kreis, Räuberlager 4 dunkle
		var n_tents: int = [3, 5, 4][variant]
		if variant == 2:
			cloth = [Color(0.22, 0.2, 0.18), Color(0.3, 0.25, 0.2), Color(0.18, 0.18, 0.2)]
		elif variant == 1:
			cloth = [Color(0.55, 0.15, 0.12), Color(0.45, 0.35, 0.25), Color(0.55, 0.15, 0.12)]
		for t in n_tents:
			var a := gate_a + PI + (t - (n_tents - 1) / 2.0) * (1.15 if n_tents <= 3 else 4.4 / n_tents)
			var p := c + Vector2(cos(a), sin(a)) * 4.6
			var tent := Node3D.new()
			tent.position = Vector3(p.x, h, p.y)
			tent.rotation.y = -a + PI / 2
			var mat := _part_mat_plain(cloth[t % cloth.size()])
			for sgn in [-1, 1]:
				var cloth_side := _mesh_box(Vector3(0.06, 2.0, 2.6), mat, Vector3(sgn * 0.62, 0.8, 0))
				cloth_side.rotation.z = sgn * 0.62
				tent.add_child(cloth_side)
			tent.add_child(_mesh_box(Vector3(0.12, 1.75, 0.12), _part_mat_plain(Color(0.35, 0.24, 0.12)), Vector3(0, 0.87, 1.25)))
			add_child(tent)
		_camp_decor(variant, c, h, gate_a, R)
		# Lagerfeuer in der Mitte
		var fire := Node3D.new()
		fire.position = Vector3(c.x, h, c.y)
		add_child(fire)
		var wood := _part_mat_plain(Color(0.3, 0.2, 0.1))
		for l in 4:
			var lg := _mesh_box(Vector3(0.9, 0.14, 0.14), wood, Vector3(0, 0.1, 0))
			lg.rotation.y = l * PI / 4
			fire.add_child(lg)
		fire.add_child(_mesh_box(Vector3(0.35, 0.45, 0.35), _glow_mat(Color(1, 0.5, 0.12)), Vector3(0, 0.3, 0)))
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.55, 0.2)
		light.light_energy = 1.8
		light.omni_range = 10.0
		light.position = Vector3(0, 1.0, 0)
		fire.add_child(light)
		Sfx.loop(fire, "fire_loop", -10.0, 4.0)
		# Truhe hinten, gegenüber vom Tor
		var bp := c + Vector2(cos(gate_a + PI), sin(gate_a + PI)) * 6.3
		_make_chest(Vector3(floori(bp.x) + 0.5, h, floori(bp.y) + 0.5), camp.loot, camp.blueprint)
		# Besatzung
		for kind in camp.guards:
			var a := rng.randf() * TAU
			var r := rng.randf_range(1.5, CAMP_RING - 1.5)
			var e = _spawn_enemy(kind, Vector3(c.x + cos(a) * r, h + 0.3, c.y + sin(a) * r))
			e.guard = true
			e.home = Vector3(c.x, h, c.y)


## Je nach Lagerart: Trockengestelle mit Fellen, Banner und Waffenständer oder Holzstapel, Käfig und Totempfahl.
func _camp_decor(variant: int, c: Vector2, h: int, gate_a: float, R: int) -> void:
	var wood := Color(0.42, 0.29, 0.15)
	var side := Vector2(cos(gate_a + PI / 2), sin(gate_a + PI / 2))
	var fwd := Vector2(cos(gate_a), sin(gate_a))
	var at := func(v: Vector2, y: float) -> Vector3:
		return Vector3(v.x, h + y, v.y)
	match variant:
		0:   # Jagdlager: zwei Trockengestelle mit Fellen
			for sgn in [-1, 1]:
				var p: Vector2 = c + side * sgn * 4.0 + fwd * 1.5
				for e in [-0.8, 0.8]:
					add_child(_part_cyl(0.06, 0.06, 1.6, wood, at.call(p + side * e, 0.8)))
				var bar := _part_box(Vector3(0.08, 0.08, 1.8), wood, at.call(p, 1.55))
				bar.rotation.y = -atan2(side.y, side.x) + PI / 2
				add_child(bar)
				for e in [-0.45, 0.35]:
					var hide := _part_box(Vector3(0.05, 0.9, 0.6), Color(0.55, 0.4, 0.25), at.call(p + side * e, 1.05))
					hide.rotation.y = bar.rotation.y + PI / 2
					add_child(hide)
		1:   # Kriegslager: Banner am Tor, Waffenständer
			for sgn in [-1, 1]:
				var p: Vector2 = c + fwd * (R - 1.5) + side * sgn * 2.4
				add_child(_part_cyl(0.07, 0.07, 3.6, wood, at.call(p, 1.8)))
				var flag := _part_box(Vector3(0.05, 1.2, 0.8), Color(0.6, 0.08, 0.06), at.call(p - fwd * 0.4, 2.9))
				flag.rotation.y = -atan2(fwd.y, fwd.x)
				add_child(flag)
			for sgn in [-1, 1]:
				var p: Vector2 = c - side * sgn * 3.5 - fwd * 1.0
				var rack := _part_box(Vector3(1.4, 0.1, 0.1), wood, at.call(p, 1.0))
				rack.rotation.y = -atan2(fwd.y, fwd.x)
				add_child(rack)
				for e in [-0.5, 0.0, 0.5]:
					var spear := _part_cyl(0.03, 0.03, 1.9, Color(0.5, 0.36, 0.2), at.call(p + fwd * e, 0.95))
					spear.rotation.z = 0.15
					add_child(spear)
					add_child(_part_cyl(0.0, 0.06, 0.25, Color(0.6, 0.6, 0.62), at.call(p + fwd * e, 2.0)))
		2:   # Räuberlager: Holzstapel, Käfig, Totempfahl mit Schädel
			for i in 3:
				var p: Vector2 = c + side * 4.2 + fwd * (i * 0.0 + 1.0)
				var lg := _part_cyl(0.18, 0.18, 2.0, wood.darkened(0.1), at.call(p + fwd * 0.0, 0.2 + i * 0.32))
				lg.rotation = Vector3(PI / 2, -atan2(fwd.y, fwd.x), 0)
				lg.position += Vector3(side.x, 0, side.y) * (i % 2) * 0.18
				add_child(lg)
			var cage_p: Vector2 = c - side * 4.0 + fwd * 1.0
			for e in [Vector2(-0.6, -0.6), Vector2(0.6, -0.6), Vector2(-0.6, 0.6), Vector2(0.6, 0.6), Vector2(0, -0.6), Vector2(0, 0.6), Vector2(-0.6, 0), Vector2(0.6, 0)]:
				add_child(_part_cyl(0.04, 0.04, 1.6, wood.darkened(0.3), at.call(cage_p + e, 0.8)))
			add_child(_part_box(Vector3(1.4, 0.1, 1.4), wood.darkened(0.2), at.call(cage_p, 1.62)))
			var tp: Vector2 = c + fwd * (R - 2.0)
			add_child(_part_cyl(0.16, 0.2, 3.0, Color(0.35, 0.24, 0.12), at.call(tp, 1.5)))
			for y in [1.0, 2.0]:
				add_child(_part_box(Vector3(0.5, 0.25, 0.5), Color(0.55, 0.15, 0.1), at.call(tp, y)))
			add_child(_part_box(Vector3(0.35, 0.35, 0.35), Color(0.9, 0.88, 0.8), at.call(tp, 3.15)))


func _make_mine(mine: Dictionary, index: int) -> void:
	var mat := _block_material()
	var h0: int = mine.h0
	var body := StaticBody3D.new()
	body.name = "Mine%d" % (index + 1)
	add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Vector2i in mine.cells:
		var ceil_y: int = h0 + mine.cells[q].y
		if ceil_y >= h0:
			continue   # Eingang: oben offen
		for y in range(ceil_y, h0):
			# oberste Schicht Gras, darunter Erde, dann rauer Stein
			var top := Tex.GRASS_TOP if y == h0 - 1 else -1
			var tex := Tex.GRASS_SIDE if y == h0 - 1 else (Tex.DIRT if y >= h0 - 3 else _cave_tex(q.x, y, q.y))
			_cube(st, Vector3(q.x, y, q.y), _grey(q.x, y, q.y, 0.05 if y >= h0 - 3 else 0.25), 1.0, tex, top)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1, h0 - ceil_y, 1)
		cs.shape = box
		cs.position = Vector3(q.x + 0.5, (ceil_y + h0) / 2.0, q.y + 0.5)
		body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	body.add_child(mi)
	# Dunkel (keine Lampen). In der Halle bewachen Gegner das Erz – sie kommen nur einmal.
	var hc: Vector2i = mine.path[-1]
	var crew: Array = {"stone": ["skeleton", "rat", "rat"], "copper": ["skeleton", "spider", "spider", "rat"],
		"iron": ["troll", "skeleton", "skeleton", "spider"]}.get(mine.get("ore", "stone"), ["skeleton", "rat"])
	for gi in crew.size():
		var goff := Vector2i([-1, 1, 1, -1][gi % 4], [-1, -1, 1, 1][gi % 4])
		var g = _guard_at(crew[gi], _cell_point(mine, hc + goff) + Vector3.UP * 0.3)
		g.set_meta("mine", index)
		g.aggro_range = 11.0
	# Steinquelle: ein Haufen aus Klumpen hinten im Höhlenende (vom Gang aus gesehen)
	var entry: Vector2i = mine.path[-2]
	for pi in mine.path.size():   # erstes Gangstück außerhalb der Ausbuchtung = Zugang
		if not mine.hall.has(mine.path[-1 - pi]):
			entry = mine.path[-1 - pi]
			break
	var back := Vector2(hc - entry).normalized()
	var mid := Vector2(hc) + Vector2(0.5, 0.5) + back * 0.9
	var ore: String = mine.get("ore", "stone")
	var floor_y: int = h0 + mine.cells[hc].x
	var lumps := [Vector3(0, 0, 0), Vector3(0.62, 0, 0.1), Vector3(-0.58, 0, 0.15), Vector3(0.1, 0, 0.6), Vector3(-0.1, 0, -0.55),
		Vector3(0.05, 0.5, 0.05)]
	for li in lumps.size():
		var o: Vector3 = lumps[li]
		var side := Vector2(o.x, o.z).rotated(back.angle())
		var sz := 0.62 if o.y == 0.0 else 0.5
		var vein := _rock_lump(mat, Vector3(mid.x + side.x, floor_y + o.y, mid.y + side.y), sz, ore, li * 1.7)
		vein.endless = true
		vein.hp = 1000
		vein.add_to_group("mine_veins")
		vein.set_meta("mine", index)


func _part_mat_plain(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	return m


func _glow_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 2.5
	return m


func _ruin_block(st: SurfaceTool, body: StaticBody3D, p: Vector3, col: Color, tex := Tex.PLAIN) -> void:
	_cube(st, p, col, 1.0, tex)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE
	cs.shape = box
	cs.position = p + Vector3.ONE * 0.5
	body.add_child(cs)


func _make_chest(pos: Vector3, loot: Dictionary, blueprint: String) -> void:
	var chest := StaticBody3D.new()
	chest.set_script(ChestScript)
	chest.loot = loot
	chest.blueprint = blueprint
	chest.position = pos
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.4, 0.24, 0.1)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.6, 0.5, 0.2)
	metal.metallic = 0.6
	chest.add_child(_mesh_box(Vector3(0.9, 0.5, 0.6), wood, Vector3(0, 0.25, 0)))
	chest.add_child(_mesh_box(Vector3(0.92, 0.08, 0.62), metal, Vector3(0, 0.3, 0)))
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.5, 0.3)   # Scharnier hinten
	lid.add_child(_mesh_box(Vector3(0.9, 0.15, 0.6), wood, Vector3(0, 0.075, -0.3)))
	chest.add_child(lid)
	chest.lid = lid
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.9, 0.65, 0.6)
	cs.shape = box
	cs.position.y = 0.33
	chest.add_child(cs)
	add_child(chest)


func _mesh_box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	return mi


# ---------------------------------------------------------------- Sammelobjekte
# ---------------------------------------------------------------- Wild (Rehe, Hasen)
const AnimalScript := preload("res://scripts/animal.gd")
const ANIMAL_COUNT := 36
var animal_t := 0.0


## Ein Tier auf freier Wiese, weit genug vom Lager.
func _spawn_animal() -> void:
	for tries in 40:
		var a := rng.randf() * TAU
		var r := rng.randf_range(25.0, HALF - 10.0)
		var x := floori(cos(a) * r)
		var z := floori(sin(a) * r)
		if water_level(x + 0.5, z + 0.5) > -INF or _near_site(x + 0.5, z + 0.5) or _near_ruin(x + 0.5, z + 0.5, 10):
			continue
		var an := CharacterBody3D.new()
		an.set_script(AnimalScript)
		var roll := rng.randf()
		an.setup("deer" if roll < 0.35 else ("rabbit" if roll < 0.62 else ("sheep" if roll < 0.84 else "chicken")))
		an.position = Vector3(x + 0.5, h_at(x, z) + 0.3, z + 0.5)
		an.rotation.y = rng.randf() * TAU
		add_child(an)
		far_cull(an, 90.0)
		return


func _make_pickups() -> void:
	var stick_mesh := CylinderMesh.new()
	stick_mesh.top_radius = 0.035
	stick_mesh.bottom_radius = 0.045
	stick_mesh.height = 0.7
	stick_mesh.radial_segments = 6
	var stick_mat := StandardMaterial3D.new()
	stick_mat.albedo_color = Color(0.45, 0.3, 0.15)
	stick_mesh.material = stick_mat
	var pebble_mesh := SphereMesh.new()
	pebble_mesh.radius = 0.12
	pebble_mesh.height = 0.16
	pebble_mesh.radial_segments = 8
	pebble_mesh.rings = 4
	var pebble_mat := StandardMaterial3D.new()
	pebble_mat.albedo_color = Color(0.62, 0.6, 0.56)
	pebble_mesh.material = pebble_mat
	# eigener Zufall: Stöcke/Steine liegen beim Mitspieler am selben Platz wie beim Host
	_pick_rng.seed = world_seed + 7
	for i in 300:
		_spawn_pickup("stick", stick_mesh, true, 4.0, 130.0)
	for i in 230:
		_spawn_pickup("pebble", pebble_mesh, false, 4.0, 130.0)


var _pick_rng := RandomNumberGenerator.new()


func _spawn_pickup(id: String, mesh: Mesh, lying: bool, rmin: float, rmax: float) -> void:
	var a := _pick_rng.randf() * TAU
	var r := sqrt(_pick_rng.randf_range(rmin * rmin, rmax * rmax))
	var px := cos(a) * r
	var pz := sin(a) * r
	var body = StaticBody3D.new()
	body.set_script(PickupScript)
	body.item_id = id
	body.collision_layer = 2   # Spieler läuft nicht dagegen, Ray trifft trotzdem
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if lying:
		mi.rotation = Vector3(PI / 2, 0, 0)
	mi.visibility_range_end = 45.0   # Leistung: kleine Dinge nur aus der Nähe zeichnen
	mi.visibility_range_end_margin = 3.0
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.35
	cs.shape = sph
	body.add_child(cs)
	body.position = Vector3(px, h_at(floori(px), floori(pz)) + 0.06, pz)
	body.rotation.y = _pick_rng.randf() * TAU
	add_child(body)


# ---------------------------------------------------------------- Lager
func _make_camp() -> void:
	var camp := Node3D.new()
	camp.name = "Camp"
	camp.position = Vector3(0, CAMP_H, 0)
	add_child(camp)

	var fire: Node3D = load("res://assets/models/campfire.glb").instantiate()
	fire.name = "Campfire"
	camp.add_child(fire)
	Sfx.loop(fire, "fire_loop", -6.0, 3.0)
	var fire_body := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.65
	cyl.height = 0.4
	fcs.shape = cyl
	fcs.position.y = 0.2
	fire_body.add_child(fcs)
	camp.add_child(fire_body)

	fire_light = OmniLight3D.new()
	fire_light.light_color = Color(1, 0.6, 0.25)
	fire_light.light_energy = 2.5
	fire_light.omni_range = 11
	fire_light.position.y = 0.8
	camp.add_child(fire_light)
	camp.add_child(_make_flames(0.18, 28))
	_campfire_fx(camp)

	# Modelle schauen nach +Z und werden zum Feuer gedreht
	var old_man = _make_npc(camp, "Alter Mann", "res://assets/models/old_man.glb", 1.2, Vector3(0, 0, -2.2), Vector3(0.9, 1.4, 0.9), 1.75)
	old_man.quests = OLD_MAN_QUESTS
	old_man.done_text = "Ich habe dich alles gelehrt, was ich weiß. Suche in Ruinen und Höhlen, dort liegt noch mehr vergessenes Wissen."
	old_man.summon_merchant.connect(func(_n): _spawn_merchant())
	var boy = _make_npc(camp, "Junge", "res://assets/models/camp_boy.glb", 1.0, Vector3(2.2, 0, -1.0), Vector3(0.8, 1.0, 0.8), 1.3)   # sitzt im Schneidersitz
	boy.quests = BOY_QUESTS
	old_man.summon_scholar.connect(func(_n): spawn_scholar())
	boy.done_text = "Mehr Aufgaben habe ich gerade nicht. Pass auf uns auf!"


## Rand der Schutzzone: nur eine feine, helle Linie am Boden.
## Innerhalb darf nichts gebaut werden (außer auf den festen Plätzen für Lager und Werkstätten).
func _make_safe_zone_marker() -> void:
	var zone := Node3D.new()
	zone.name = "SafeZone"
	add_child(zone)
	var e := float(SAFE_ZONE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.92, 0.75, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(-SAFE_ZONE, SAFE_ZONE):
		var t := i + 0.5
		for p in [Vector2(t, -e), Vector2(t, e), Vector2(-e, t), Vector2(e, t)]:
			var cx := clampi(floori(p.x), -SAFE_ZONE, SAFE_ZONE - 1)
			var cz := clampi(floori(p.y), -SAFE_ZONE, SAFE_ZONE - 1)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.0, 0.01, 0.05)
			bm.material = mat
			mi.mesh = bm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(p.x, h_at(cx, cz) + 0.015, p.y)
			if absf(p.x) == e:
				mi.rotation.y = PI / 2
			zone.add_child(mi)


## Der seltsame Händler taucht am Lager auf (nach dem letzten Auftrag des alten Mannes).
## Ein Höhlenwächter ist gefallen: Sind alle tot, bleibt die Höhle leer.
func mine_guard_down(i: int) -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and e.get_meta("mine", -1) == i:
			return
	mines[i].cleared = true
	net_send("mine_clear", [i])


## Burgherr besiegt: alle Gegner dieser Burg verschwinden, ein Rohstoffhändler zieht ein.
func castle_won(pos: Vector3) -> void:
	var best := -1
	for i in caves.size():
		if Vector2(caves[i].center).distance_to(Vector2(pos.x, pos.z)) < 40.0 and (best < 0 or Vector2(caves[i].center).distance_to(Vector2(pos.x, pos.z)) < Vector2(caves[best].center).distance_to(Vector2(pos.x, pos.z))):
			best = i
	if best < 0:
		return
	net_send("castle_won", [pos])
	_win_castle(best, pos)
	if caves[best].get("style", "") == "royal":
		_royal_won()
	else:
		Game.announce("Ein Rohstoffhändler zieht in die Burg")


## Ziel erreicht: der Orkkönig ist besiegt. Siegesbild mit Statistik, danach geht es weiter.
var royal_done := false
func _royal_won() -> void:
	if royal_done:
		return
	royal_done = true
	Game.announce("Der Orkkönig ist besiegt!
Das Land ist frei – ihr seid die neuen Herrscher!")
	Sfx.ui("victory", 0.0)
	if player and player.hud:
		player.hud.show_end("Sieg! Das Land ist befreit", end_stats(), func(): player.hud.close_end(), "Weiterspielen")
		player.hud.add_end_row(Net.my_name if Net.active else "Du", Game.stats)
	Net.share_stats()


func _win_castle(ci: int, pos: Vector3) -> void:
	for cw in castles_won:
		if cw.i == ci and has_node("Rohstoffhaendler%d" % ci):
			return
	if not castles_won.any(func(cw): return cw.i == ci):
		castles_won.append({"i": ci, "pos": pos})
	var c: Vector2 = Vector2(caves[ci].center)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and Vector2(e.global_position.x, e.global_position.z).distance_to(c) < 26.0:
			e.queue_free()
	for g in castle_guns:   # erobert: die Geschütze schweigen
		if is_instance_valid(g) and g.castle == ci:
			g.queue_free()
	var t := StaticBody3D.new()
	t.name = "Rohstoffhaendler%d" % ci
	t.set_script(TraderScript)
	t.position = pos
	t.rotation.y = atan2(c.x - pos.x, c.y - pos.z)
	add_child(t)


func _spawn_merchant(quiet := false) -> void:
	if has_node("Haendler"):
		return
	var m := StaticBody3D.new()
	m.name = "Haendler"
	m.set_script(MerchantScript)
	m.position = Vector3(-4.6, CAMP_H, 2.2)
	m.rotation.y = atan2(-m.position.x, -m.position.z)   # Ladentheke zeigt zum Lagerfeuer
	add_child(m)
	preload("res://scripts/fx.gd").burst(self, m.position + Vector3.UP, Color(0.8, 0.65, 0.4), 40, 3.0, 0.08)
	Game.unlock_blueprint("storage")
	for bp in ["food_storage", "oven", "fishing_rod", "cooked_fish", "cooked_meat", "copper_bar", "well", "hut"]:
		Game.unlock_blueprint(bp)
	if quiet:
		return
	Game.announce("Ein Sklavenhändler hat am Lager seinen Stand aufgebaut – er verkauft Arbeiter!
Neue Baupläne: Werkstofflager, Lebensmittellager, Ofen, Angel, Brunnen und Hütte")


func spawn_worker(wname: String, wstats: Dictionary, quiet := false) -> Node:
	var w := CharacterBody3D.new()
	w.set_script(WorkerScript)
	w.puppet = _puppet_spawn
	w.worker_name = wname
	w.stats = wstats.duplicate()
	for k in ["accuracy", "speed", "wood", "stone", "farm", "cook", "fish", "fight"]:
		if not w.stats.has(k):
			w.stats[k] = randi_range(2, 5)
	w.idle_spot = free_idle_spot()
	w.position = w.idle_spot + Vector3.UP * 0.3
	add_child(w)
	if not _puppet_spawn:   # Abbilder bekommen die Nummer vom Host
		net_register(w)
	if not quiet:
		Game.announce("%s wartet jetzt am Lagerfeuer auf Arbeit (G)" % wname)
	return w


## Gekaufter Arbeiter: bekommt eine fortlaufende Nummer (wer zuletzt kam, geht zuerst, wenn Hütten fehlen).
func hire_worker(wname: String, wstats: Dictionary) -> Node:
	var w := spawn_worker(wname, wstats)
	var top := 0
	for o in get_tree().get_nodes_in_group("workers"):
		top = maxi(top, o.bought)
	w.bought = top + 1
	return w


## Freie Hütten: stehende Hütten minus Arbeiter (eine Hütte = ein Arbeiter). Ohne freie Hütte kann man keinen kaufen.
func free_huts(except: Node = null) -> int:
	var huts := 0
	for h in get_tree().get_nodes_in_group("huts"):
		if h != except and h.hp > 0 and not h.is_queued_for_deletion():
			huts += 1
	return huts - get_tree().get_nodes_in_group("workers").size()


## Hütte abgerissen und jetzt fehlt eine: der zuletzt gekaufte Arbeiter packt und geht (nur der Host entscheidet).
func _hut_demolished(hut: Node) -> void:
	if Net.is_client() or free_huts(hut) >= 0:
		return
	var last: Node = null
	for w in get_tree().get_nodes_in_group("workers"):
		if w.bought > 0 and (last == null or w.bought > last.bought):
			last = w
	if last:
		last.leave_camp("%s hat keine Hütte mehr und verlässt das Lager!\nSeine Sachen liegen am Lagerfeuer." % last.worker_name)


## Freier Warteplatz im Halbkreis vor dem Lagerfeuer (jeder Arbeiter hat seinen eigenen).
func free_idle_spot() -> Vector3:
	var taken: Array = []
	for w in get_tree().get_nodes_in_group("workers"):
		taken.append(w.idle_spot)
	for ring in 4:
		var r := 2.4 + ring * 0.7
		var n := 5 + ring
		for i in n:
			var a := PI * 0.3 + PI * 0.4 * i / float(n - 1)   # Bogen auf der Südseite des Feuers
			var p := Vector3(cos(a) * r, CAMP_H, sin(a) * r)
			var free := true
			for t in taken:
				if t.distance_to(p) < 0.7:
					free = false
			if free:
				return p
	return Vector3(randf_range(-2, 2), CAMP_H, 4.0)


func _make_npc(parent: Node3D, npc_name: String, scene: String, model_scale: float, pos: Vector3, box_size: Vector3, label_h: float, script: Script = NpcScript) -> StaticBody3D:
	var npc = StaticBody3D.new()
	npc.name = npc_name.replace(" ", "")
	npc.set_script(script)
	npc.npc_name = npc_name
	npc.position = pos
	npc.rotation.y = atan2(-pos.x, -pos.z)   # zum Feuer drehen
	var model: Node3D = load(scene).instantiate()
	model.scale = Vector3.ONE * model_scale
	npc.add_child(model)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	cs.shape = box
	cs.position.y = box_size.y / 2
	npc.add_child(cs)
	parent.add_child(npc)
	npc.set_label_height(label_h)
	if script == NpcScript:   # der Gelehrte erholt sich wieder, sein Fall beendet das Spiel nicht
		npc.died.connect(_on_inhabitant_died)
	return npc


## Der Gelehrte zieht ans Lagerfeuer (nach dem Auftrag des alten Mannes nach der zweiten Welle).
func spawn_scholar(quiet := false) -> void:
	var camp := get_node_or_null("Camp")
	if camp == null or camp.has_node("Gelehrter"):
		return
	var scholar = _make_npc(camp, "Gelehrter", "res://assets/models/old_man.glb", 1.15, Vector3(-2.2, 0, -1.0), Vector3(0.9, 1.4, 0.9), 1.75, ScholarScript)
	_scholar_look(scholar)
	net_send("scholar", [])
	if quiet:
		return
	preload("res://scripts/fx.gd").burst(self, scholar.global_position + Vector3.UP, Color(0.5, 0.6, 1.0), 40, 3.0, 0.08)
	Game.announce("Ein Gelehrter ist ans Lagerfeuer gekommen!
Bring ihm Rohstoffe, dann erforscht er Neues für euch.")


## Gelehrter: blaue Robe, spitzer Hut, Buch unterm Arm.
func _scholar_look(npc: Node3D) -> void:
	for mi in npc.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			if m is BaseMaterial3D:
				m = m.duplicate()
				m.albedo_color = m.albedo_color * Color(0.6, 0.7, 1.15)
				mi.set_surface_override_material(s, m)
	var hat := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 0.55
	cone.material = _part_mat_plain(Color(0.2, 0.22, 0.55))
	hat.mesh = cone
	hat.position = Vector3(0, 1.95, 0)
	npc.add_child(hat)
	npc.add_child(_part_box(Vector3(0.32, 0.4, 0.1), Color(0.5, 0.15, 0.1), Vector3(0.3, 1.0, 0.12)))


## Forschung: läuft auf allen Rechnern mit (Start und Ende kommen per Netz).
func start_research(id: String, quiet := false) -> void:
	if Game.research_active != "" or Game.research.has(id):
		return
	Game.research_active = id
	Game.research_left = Game.RESEARCH[id].time
	if not quiet:
		net_send("rstart", [id])
	Game.notify("Der Gelehrte forscht: %s" % Game.RESEARCH[id].name)


func _research_tick(delta: float) -> void:
	if Game.research_active == "":
		return
	var sch := get_node_or_null("Camp/Gelehrter")
	if sch and not sch.is_alive():
		return   # verwundet: Forschung ruht
	Game.research_left -= delta
	if Game.research_left <= 0.0:
		finish_research(Game.research_active)


func finish_research(id: String) -> void:
	if not Game.RESEARCH.has(id):   # alter Spielstand mit einer Forschung, die es nicht mehr gibt
		Game.research_active = ""
		return
	if Game.research.has(id):
		return
	Game.research[id] = true
	if Game.research_active == id:
		Game.research_active = ""
		Game.research_left = 0.0
	var r: Dictionary = Game.RESEARCH[id]
	for bp in r.get("blueprint", []):
		Game.unlock_blueprint(bp)
	if id == "scouting":
		_reveal_map()
	Game.announce("Erforscht: %s\n%s" % [r.name, r.desc])
	Sfx.ui("levelup", -2.0)


func _reveal_map() -> void:
	for c in caves + camps:
		c.found = true


## Lagerfeuer lebendiger: weiche, leuchtende Flammen, aufstiebende Funken und eine Rauchsäule.
func _campfire_fx(camp: Node3D) -> void:
	var flame: Node3D = TorchFlame.new()
	flame.size = 2.4
	flame.with_light = false
	flame.position.y = 0.12
	camp.add_child(flame)
	var soft: Texture2D = TorchFlame.soft_dot()
	# Funken: steigen hoch und tanzen im Wind
	var sp := CPUParticles3D.new()
	sp.name = "CampSparks"
	sp.amount = 16
	sp.lifetime = 2.0
	sp.position.y = 0.4
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.25
	sp.direction = Vector3.UP
	sp.spread = 25.0
	sp.gravity = Vector3(0.25, 0.6, 0.1)
	sp.initial_velocity_min = 1.0
	sp.initial_velocity_max = 2.4
	sp.tangential_accel_min = -0.6
	sp.tangential_accel_max = 0.6
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.0
	var sg := Gradient.new()
	sg.set_color(0, Color(1, 0.9, 0.5, 1))
	sg.set_color(1, Color(1, 0.3, 0.05, 0))
	sp.color_ramp = sg
	var sq := QuadMesh.new()
	sq.size = Vector2(0.05, 0.05)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = soft
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sq.material = sm
	sp.mesh = sq
	camp.add_child(sp)
	# Rauch: dünne, graue Säule, die breiter wird und verweht
	var sk := CPUParticles3D.new()
	sk.name = "CampSmoke"
	sk.amount = 14
	sk.lifetime = 5.0
	sk.position.y = 1.5
	sk.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sk.emission_sphere_radius = 0.15
	sk.direction = Vector3.UP
	sk.spread = 8.0
	sk.gravity = Vector3(0.18, 0.25, 0.06)
	sk.initial_velocity_min = 0.5
	sk.initial_velocity_max = 0.8
	sk.scale_amount_min = 1.0
	sk.scale_amount_max = 1.8   # (eine Größenkurve ließ hier dunkle Flecken entstehen)
	var kg := Gradient.new()
	kg.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	kg.colors = PackedColorArray([Color(0.45, 0.43, 0.42, 0.0), Color(0.42, 0.41, 0.4, 0.2), Color(0.6, 0.6, 0.62, 0.0)])
	sk.color_ramp = kg
	var kq := QuadMesh.new()
	kq.size = Vector2(0.9, 0.9)
	var km := StandardMaterial3D.new()
	km.albedo_texture = soft
	km.vertex_color_use_as_albedo = true
	km.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	km.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	km.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # Helligkeit folgt dem Tageslicht (_update_daylight)
	kq.material = km
	sk.mesh = kq
	# schon fertig aufgestiegen starten: noch nicht geborene Teilchen malte die Grafik sonst in den ersten
	# Sekunden als schwarze Scheibe an die Startstelle über dem Feuer
	sk.preprocess = sk.lifetime
	camp.add_child(sk)


func _make_flames(radius: float, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.position.y = 0.15
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 12
	p.gravity = Vector3(0, 1.2, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.9
	p.scale_amount_min = 0.2
	p.scale_amount_max = 0.35
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0.1))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 0.75, 0.25, 0.8))
	grad.set_color(1, Color(0.8, 0.1, 0.0, 0))
	grad.add_point(0.4, Color(0.95, 0.35, 0.05, 0.6))
	p.color_ramp = grad
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.8, radius * 2.8)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = m
	p.mesh = quad
	return p


# ---------------------------------------------------------------- Spieler
func _make_player() -> void:
	var hud = CanvasLayer.new()
	hud.set_script(HudScript)
	add_child(hud)
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PlayerScript)
	player.position = Vector3(0.5, CAMP_H + 0.2, 6)
	player.world = self
	player.hud = hud
	add_child(player)


# ---------------------------------------------------------------- Bauen
func _cells_for(id: String, cell: Vector3i) -> Array[Vector3i]:
	var cells: Array[Vector3i] = [cell]
	if id in ["palisade", "stone_wall", "gate"]:
		cells.append(cell + Vector3i.UP)
	elif id in ["crossbow_tower", "archer_tower", "watchtower"]:
		cells.append(cell + Vector3i.UP)
		cells.append(cell + Vector3i.UP * 2)
	elif id == "rampart":
		cells.append(cell + Vector3i.UP)
	elif id == "hut":   # 2x2 Felder, 3 hoch
		cells.clear()
		for y in 3:
			for dx in 2:
				for dz in 2:
					cells.append(cell + Vector3i(dx, y, dz))
	elif id in ["storage", "ammo_depot"]:
		cells.append(cell + Vector3i(1, 0, 0))
		cells.append(cell + Vector3i(0, 0, 1))
		cells.append(cell + Vector3i(1, 0, 1))
	elif id == "ladder":
		for k in range(1, ladder_info(cell).h):
			cells.append(cell + Vector3i.UP * k)
	return cells


# ---------------------------------------------------------------- Leitern
const CLIMBABLE := ["rampart", "stone_wall", "palisade", "stone_block", "wood_block", "dirt_block", "crossbow_tower", "archer_tower", "gate"]


## Leiter an dieser Zelle: Richtung zur Mauer daneben (dir) und Höhe der Mauer (h).
## dir = ZERO heißt: keine Mauer daneben.
func ladder_info(cell: Vector3i) -> Dictionary:
	var best := {"dir": Vector3i.ZERO, "h": 2}
	for d in PAL_DIRS:
		# höchste Mauerzelle dieser Säule (Boden darunter darf etwas höher/tiefer liegen)
		var top := -1000
		for k in range(-2, 10):
			var n = structures.get(cell + d + Vector3i.UP * k)
			if n != null and is_instance_valid(n) and n.id in CLIMBABLE:
				top = k + 1
		if top > 0 and (best.dir == Vector3i.ZERO or top > best.h):
			best = {"dir": d, "h": maxi(top, 2)}
	return best


## Zielt man mit der Leiter auf eine Mauer, rutscht sie bis auf den Boden davor.
func snap_ladder(cell: Vector3i) -> Vector3i:
	var c := cell
	while c.y > h_at(c.x, c.z) and not structures.has(c + Vector3i.DOWN):
		c.y -= 1
	return c


## Steht der Punkt an einer Leiter? Gibt die Leiter zurück (oder null).
func ladder_at(p: Vector3) -> Node:
	var c := Vector3i(floori(p.x), floori(p.y + 0.2), floori(p.z))
	for k in [0, -1]:
		var n = structures.get(c + Vector3i.UP * k)
		if n != null and is_instance_valid(n) and n.id == "ladder":
			return n
	return null


## Liegt die Zelle in der Schutzzone am Lager (Bewohner, Händler, neue Arbeiter)?
func in_safe_zone(cell: Vector3i) -> bool:
	return cell.x >= -SAFE_ZONE and cell.x < SAFE_ZONE and cell.z >= -SAFE_ZONE and cell.z < SAFE_ZONE


const WALLS := ["palisade", "stone_wall", "rampart", "gate"]


func can_place(id: String, cell: Vector3i, player_pos: Vector3) -> bool:
	if id in PLOTS:   # Lager und Werkstätten: nur auf ihrem festen Platz, nur einmal
		return cell == plot_cell(id) and not plot_built(id)
	if in_safe_zone(cell):
		return false
	var dgc := dungeon_cell(cell.x, cell.z)
	if not dgc.is_empty() and dgc.t != "wall" and cell.y < dgc.d.h:
		return false   # nicht im Gewölbe bauen (Türen und Gänge bleiben frei)
	var pc := Vector3i(floori(player_pos.x), floori(player_pos.y + 0.1), floori(player_pos.z))
	for c in _cells_for(id, cell):
		if structures.has(c) or c.y < h_at(c.x, c.z):
			return false
		if c == pc or c == pc + Vector3i.UP:
			return false
		if farmland.has(Vector2i(c.x, c.z)) or till_marks.has(Vector2i(c.x, c.z)):
			return false   # nichts auf Beete bauen (Palisaden, Mauern, Blöcke ...)
	if id in WALLS:   # keine Palisade/Mauer auf eine andere Palisade/Mauer
		var under = structures.get(cell + Vector3i.DOWN)
		if under != null and is_instance_valid(under) and under.id in WALLS:
			return false
	if id in ["palisade", "spikes", "torch", "gate", "pit_trap", "storage", "ladder", "ammo_box", "pitch_bucket"]:
		# braucht festen Boden darunter
		var below := cell + Vector3i.DOWN
		if below.y >= h_at(cell.x, cell.z) and not structures.has(below):
			return false
	if Vector2(cell.x + 0.5, cell.z + 0.5).length() < 1.2:
		return false   # nicht ins Lagerfeuer
	if id == "ladder" and ladder_info(cell).dir == Vector3i.ZERO:
		return false   # Leitern nur an Mauern
	if id == "ammo_box" and turret_next_to(cell) == null:
		return false   # Munitionskisten nur direkt an einem Geschütz
	if id == "pitch_bucket" and nose_next_to(cell) == null:
		return false   # Pecheimer nur direkt an einer Pechnase
	if id == "wall_crossbow":   # nur oben auf eine Steinmauer / Wehrmauer
		var wall = structures.get(cell + Vector3i.DOWN)
		if wall == null or not is_instance_valid(wall) or not wall.id in ["stone_wall", "rampart"]:
			return false
	return true


# ---------------------------------------------------------------- Feste Plätze im Lager
## Nur hier (und nur einmal) lassen sich Lager und Werkstätten bauen.
## cell = Ecke mit den kleinsten Koordinaten, size = Kantenlänge in Blöcken.
const PLOTS := {
	"storage": {"cell": Vector2i(3, 3), "size": 2, "label": "Werkstofflager"},
	"ammo_depot": {"cell": Vector2i(-5, -5), "size": 2, "label": "Munitionslager"},
	"workbench": {"cell": Vector2i(4, -5), "size": 1, "label": "Werkbank"},
	"food_storage": {"cell": Vector2i(5, 0), "size": 1, "label": "Lebensmittel"},
	"oven": {"cell": Vector2i(5, -2), "size": 1, "label": "Ofen"},
	"well": {"cell": Vector2i(-1, -7), "size": 1, "label": "Brunnen"},
}
## Frei baubare Bauwerke, die mehr als ein Feld groß sind (Kantenlänge).
const BIG := {"hut": 2}
var plot_labels: Array = []
var plot_markers := {}


func plot_cell(id: String) -> Vector3i:
	var c: Vector2i = PLOTS[id].cell
	return Vector3i(c.x, h_at(c.x, c.y), c.y)


func plot_built(id: String) -> bool:
	var s = structures.get(plot_cell(id))
	return s != null and is_instance_valid(s) and s.id == id


## Mitte eines Bauwerks auf dieser Zelle (2x2-Bauwerke liegen auf der Kreuzung ihrer vier Zellen).
func structure_center(id: String, cell: Vector3i) -> Vector3:
	var size: int = PLOTS[id].size if id in PLOTS else BIG.get(id, 1)
	return Vector3(cell) + Vector3(size / 2.0, 0, size / 2.0)


## Umriss und Beschriftung der freien Plätze: feine Linien am Boden.
func _make_plots() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.95, 0.7, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for id in PLOTS:
		var p: Dictionary = PLOTS[id]
		var root := Node3D.new()
		var c := plot_cell(id)
		root.position = Vector3(c) + Vector3(0, 0.02, 0)
		add_child(root)
		var n: int = p.size
		for i in n * 4:   # gestrichelte Kante
			var t := (i % n) + 0.5
			var side := i / n
			var pos: Vector3 = [Vector3(t, 0, 0.03), Vector3(t, 0, n - 0.03), Vector3(0.03, 0, t), Vector3(n - 0.03, 0, t)][side]
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.6, 0.01, 0.05) if side < 2 else Vector3(0.05, 0.01, 0.6)
			bm.material = mat
			mi.mesh = bm
			mi.position = pos
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
		var l := Label3D.new()
		l.text = p.label
		l.font_size = 40
		l.pixel_size = 0.004 * n
		l.modulate = Color(1, 0.95, 0.75, 0.75)
		l.outline_size = 6
		l.rotation.x = -PI / 2
		l.position = Vector3(n / 2.0, 0.02, n / 2.0)
		root.add_child(l)
		plot_labels.append(l)
		plot_markers[id] = root
		root.visible = false


# ---------------------------------------------------------------- Munitionskisten
## Geschütz direkt neben dieser Zelle (gleiche Höhe), sonst null.
func turret_next_to(cell: Vector3i) -> Node:
	for d in PAL_DIRS:
		var n = structures.get(cell + d)
		if n != null and is_instance_valid(n) and n.id in BallistaScript.WEAPONS:
			return n
	return null


## Pechnase direkt neben dieser Zelle (für den Pecheimer), sonst null.
func nose_next_to(cell: Vector3i) -> Node:
	for d in PAL_DIRS:
		var n = structures.get(cell + d)
		if n != null and is_instance_valid(n) and n.id == "pitch_nose":
			return n
	return null


## Zelle bis auf festen Boden absenken (Leitern, Munitionskisten).
func snap_down(cell: Vector3i) -> Vector3i:
	var c := cell
	while c.y > h_at(c.x, c.z) and not structures.has(c + Vector3i.DOWN):
		c.y -= 1
	return c


const STORE_SLOTS := {"storage": 9, "ammo_depot": 18, "ammo_box": 4, "food_storage": 12, "pitch_bucket": 2}
const STORAGE_LEVELS := [9, 18, 27]   # Plätze je Ausbaustufe des Werkstofflagers
const STORAGE_UPGRADE := [{"wood": 16, "stone": 6}, {"wood": 24, "stone": 12, "iron": 4}]
const AMMO_ITEMS := ["arrow", "stone_ball"]


## Werkstofflager eine Stufe ausbauen. Gibt "" oder einen Grund zurück.
func upgrade_storage(s: Node) -> String:
	if s.level >= STORAGE_LEVELS.size():
		return "Das Lager ist schon voll ausgebaut."
	var cost: Dictionary = STORAGE_UPGRADE[s.level - 1]
	if not Game.has_items(cost):
		return "Für den Ausbau fehlt: " + Game.cost_text(cost)
	Game.remove_items(cost)
	s.level += 1
	s.inv.resize(STORAGE_LEVELS[s.level - 1])
	refresh_store(s)
	net_store(s)
	return ""


## Aussehen eines Lagers: Ausbaustufe und wie voll es ist (Stapel wachsen mit dem Füllstand).
func refresh_store(s: Node) -> void:
	if not is_instance_valid(s):
		return
	for ch in s.get_children():
		if ch.has_meta("dyn"):
			s.remove_child(ch)
			ch.queue_free()
	var parts: Array = []
	var wood := Color(0.5, 0.35, 0.18)
	var f: float = s.inv.fill()
	var kinds: Array = s.inv.ids()
	match s.id:
		"storage":
			if s.level >= 2:   # niedriger Bretterzaun hinten und an den Seiten
				for i in 4:
					parts.append(_part_box(Vector3(0.5, 0.5, 0.06), wood.darkened(0.1 * (i % 2)), Vector3(-0.75 + i * 0.5, 0.4, -0.95)))
				for sx in [-0.95, 0.95]:
					for i in 4:
						parts.append(_part_box(Vector3(0.06, 0.5, 0.5), wood.darkened(0.1 * (i % 2)), Vector3(sx, 0.4, -0.75 + i * 0.5)))
			if s.level >= 3:   # Pfosten und Dach
				for px in [-0.95, 0.95]:
					for pz in [-0.95, 0.95]:
						parts.append(_part_box(Vector3(0.12, 2.3, 0.12), wood.darkened(0.3), Vector3(px, 1.15, pz)))
				var roof := _part_box(Vector3(2.3, 0.08, 2.3), Color(0.55, 0.25, 0.15), Vector3(0, 2.3, 0))
				roof.rotation.x = -0.12
				parts.append(roof)
			# Stapel: je voller, desto mehr und höher
			var spots := [Vector2(-0.55, -0.55), Vector2(0, -0.55), Vector2(0.55, -0.55), Vector2(-0.55, 0), Vector2(0, 0), Vector2(0.55, 0), Vector2(-0.55, 0.55), Vector2(0, 0.55), Vector2(0.55, 0.55)]
			var piles := ceili(f * spots.size()) if f > 0.0 else 0
			var layers := 1 + int(f > 0.4) + int(f > 0.75) + (1 if s.level >= 2 and f > 0.9 else 0)
			for i in piles:
				var kind: String = kinds[i % kinds.size()] if not kinds.is_empty() else "wood"
				for k in layers:
					parts.append_array(_pile(kind, Vector3(spots[i].x, 0.15 + k * 0.32, spots[i].y)))
		"ammo_depot":
			for px in [-0.9, 0.9]:   # Gestell
				parts.append(_part_box(Vector3(0.1, 1.3, 1.9), wood.darkened(0.3), Vector3(px, 0.65, 0)))
			for y in [0.45, 0.95]:
				parts.append(_part_box(Vector3(1.8, 0.06, 1.8), wood, Vector3(0, y, 0)))
			var n := ceili(f * 12.0) if f > 0.0 else 0
			for i in n:
				var kind: String = kinds[i % kinds.size()]
				var p := Vector3(-0.6 + (i % 3) * 0.6, 0.12 + (i / 6) * 0.5, -0.45 + ((i / 3) % 2) * 0.9)
				parts.append_array(_pile(kind, p))
		"food_storage":
			var n := ceili(f * 8.0) if f > 0.0 else 0
			for i in n:
				var kind: String = kinds[i % kinds.size()]
				parts.append_array(_pile(kind, Vector3(-0.22 + (i % 2) * 0.44, 0.11 + (i / 2 % 2) * 0.52 + (i / 4) * 0.0, -0.05), 0.75))
		"pitch_bucket":
			if f > 0.0:
				parts.append(_part_cyl(0.24, 0.24, 0.02, Color(0.03, 0.025, 0.02), Vector3(0, 0.08 + 0.4 * f, 0)))
		"ammo_box":
			var n := ceili(f * 4.0) if f > 0.0 else 0
			for i in n:
				var kind: String = kinds[i % kinds.size()]
				parts.append_array(_pile(kind, Vector3(-0.15 + (i % 2) * 0.3, 0.3, -0.12 + (i / 2) * 0.24), 0.6))
	for p in parts:
		p.set_meta("dyn", true)
		s.add_child(p)
	if s.has_method("_shade"):
		s._shade()


## Ein Häufchen Ware: Holzscheite, Steine, Pfeilbündel, Kugeln, Säcke oder Kisten.
func _pile(kind: String, p: Vector3, sc := 1.0) -> Array:
	var out: Array = []
	match kind:
		"wood", "stick", "sapling":
			for i in 3:
				var lg := _part_cyl(0.07 * sc, 0.07 * sc, 0.45 * sc, Color(0.45, 0.3, 0.15), p + Vector3(-0.15 + i * 0.15, 0.07, 0) * sc)
				lg.rotation.x = PI / 2
				out.append(lg)
		"stone", "pebble", "iron", "copper_ore", "dirt":
			var col: Color = {"iron": Color(0.7, 0.5, 0.4), "copper_ore": Color(0.8, 0.5, 0.28), "dirt": Color(0.4, 0.28, 0.16)}.get(kind, Color(0.5, 0.5, 0.52))
			out.append(_part_box(Vector3(0.3, 0.22, 0.3) * sc, col, p + Vector3(0, 0.11, 0) * sc))
			out.append(_part_box(Vector3(0.18, 0.15, 0.18) * sc, col.lightened(0.08), p + Vector3(0.05, 0.28, 0.02) * sc))
		"arrow":
			for i in 5:
				var a := _part_box(Vector3(0.025, 0.4, 0.025) * sc, Color(0.6, 0.45, 0.25), p + Vector3(-0.08 + i * 0.04, 0.2, (i % 2) * 0.04) * sc)
				a.rotation.z = (i - 2) * 0.08
				out.append(a)
			out.append(_part_box(Vector3(0.22, 0.06, 0.1) * sc, Color(0.35, 0.22, 0.1), p + Vector3(0, 0.12, 0.02) * sc))
		"stone_ball":
			for i in 3:
				var b := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.1 * sc
				sm.height = 0.2 * sc
				sm.radial_segments = 8
				sm.rings = 4
				b.mesh = sm
				b.position = p + Vector3(-0.1 + i * 0.1, 0.1, 0) * sc
				_part_mat(b, Color(0.45, 0.45, 0.47))
				out.append(b)
		"fish", "cooked_fish":
			var fc := Color(0.55, 0.6, 0.68) if kind == "fish" else Color(0.72, 0.45, 0.2)
			for i in 2:
				out.append(_part_box(Vector3(0.36, 0.08, 0.12) * sc, fc, p + Vector3(0, 0.05 + i * 0.08, -0.06 + i * 0.1) * sc))
				out.append(_part_box(Vector3(0.06, 0.1, 0.12) * sc, fc.darkened(0.2), p + Vector3(-0.2, 0.05 + i * 0.08, -0.06 + i * 0.1) * sc))
		"wheat", "potato", "carrot", "seed_wheat", "seed_potato", "seed_carrot", "bread", "baked_potato":
			out.append(_part_box(Vector3(0.3, 0.3, 0.26) * sc, Color(0.75, 0.65, 0.45), p + Vector3(0, 0.15, 0) * sc))
			out.append(_part_box(Vector3(0.1, 0.06, 0.1) * sc, Color(0.55, 0.42, 0.25), p + Vector3(0, 0.33, 0) * sc))
		_:
			out.append(_part_box(Vector3(0.32, 0.28, 0.32) * sc, Color(0.62, 0.45, 0.24), p + Vector3(0, 0.14, 0) * sc))
	return out


func make_visual(id: String, ghost := false) -> Node3D:
	var root := Node3D.new()
	var col: Color = Game.BLUEPRINTS[id].color
	match id:
		"wood_block", "dirt_block":
			root.add_child(block_cube(id, false))
		"stone_block":
			root.add_child(_part_box(Vector3(1, 1, 1), col, Vector3(0, 0.5, 0)))
		"palisade":
			for i in 3:
				var x := -0.33 + i * 0.33
				root.add_child(_part_cyl(0.16, 0.16, 1.75, col, Vector3(x, 0.875, 0)))
				root.add_child(_part_cyl(0.0, 0.16, 0.3, col.lightened(0.15), Vector3(x, 1.9, 0)))
			root.add_child(_part_box(Vector3(1.0, 0.12, 0.12), col.darkened(0.3), Vector3(0, 1.2, 0.17)))
			root.add_child(_part_box(Vector3(1.0, 0.12, 0.12), col.darkened(0.3), Vector3(0, 0.5, 0.17)))
		"stone_wall":
			# zwei Steinlagen mit versetzten Fugen, oben Zinnen
			for y in 4:
				var off := 0.25 if y % 2 == 0 else 0.0
				for i in 4:
					var x := -1.0 + off + i * 0.5
					var x0 := maxf(x, -0.5)
					var x1 := minf(x + 0.5, 0.5)
					if x1 - x0 < 0.05:
						continue
					var shade := col.darkened(0.06 * ((i + y) % 3))
					root.add_child(_part_box(Vector3(x1 - x0 - 0.03, 0.4, 1.0), shade, Vector3((x0 + x1) / 2, 0.2 + y * 0.42, 0)))
			root.add_child(_part_box(Vector3(1.0, 1.7, 0.94), col.darkened(0.35), Vector3(0, 0.85, 0)))   # Mörtel dahinter
			for i in 2:
				root.add_child(_part_box(Vector3(0.36, 0.3, 1.0), col.lightened(0.05), Vector3(-0.27 + i * 0.54, 1.85, 0)))
		"gate":
			# zwei Pfosten, dazwischen ein Torflügel, der sich für Freunde öffnet
			for sx in [-1, 1]:
				root.add_child(_part_box(Vector3(0.16, 2.1, 0.3), col.darkened(0.3), Vector3(sx * 0.46, 1.05, 0)))
			root.add_child(_part_box(Vector3(1.08, 0.16, 0.3), col.darkened(0.3), Vector3(0, 2.05, 0)))
			var door := Node3D.new()
			door.name = "Door"
			door.position = Vector3(-0.38, 0, 0)   # Angel am linken Pfosten
			for i in 4:
				door.add_child(_part_box(Vector3(0.18, 1.85, 0.1), col.darkened(0.08 * (i % 2)), Vector3(0.1 + i * 0.19, 0.95, 0)))
			for y in [0.4, 1.5]:
				door.add_child(_part_box(Vector3(0.78, 0.1, 0.13), Color(0.22, 0.22, 0.24), Vector3(0.38, y, 0)))   # Eisenbänder
			door.add_child(_part_box(Vector3(0.08, 0.08, 0.16), Color(0.22, 0.22, 0.24), Vector3(0.62, 0.95, 0)))   # Griff
			root.add_child(door)
		"storage":
			# Stufe 1: flache 2x2-Holzfläche (Ausbau und Ware setzt refresh_store)
			for i in 6:
				root.add_child(_part_box(Vector3(1.95, 0.06, 0.28), col.darkened(0.06 * (i % 2)), Vector3(0, 0.12, -0.83 + i * 0.333)))
			for pz in [-0.8, 0.0, 0.8]:
				root.add_child(_part_box(Vector3(1.95, 0.1, 0.14), col.darkened(0.35), Vector3(0, 0.05, pz)))
		"ammo_depot":
			# Bodenplatte des großen Munitionslagers (Gestell und Ware setzt refresh_store)
			root.add_child(_part_box(Vector3(1.95, 0.1, 1.95), col.darkened(0.2), Vector3(0, 0.05, 0)))
			if ghost:
				for px in [-0.9, 0.9]:
					root.add_child(_part_box(Vector3(0.1, 1.3, 1.9), col.darkened(0.3), Vector3(px, 0.65, 0)))
		"well":
			# runder Brunnen: Steinring, Wasser, zwei Pfosten mit Dach und Eimer
			for i in 8:
				var a := i * TAU / 8.0
				var b := _part_box(Vector3(0.36, 0.7, 0.16), col.darkened(0.05 * (i % 2)), Vector3(cos(a) * 0.4, 0.35, sin(a) * 0.4))
				b.rotation.y = -a + PI / 2
				root.add_child(b)
			var wtr := _part_cyl(0.36, 0.36, 0.04, Color(0.2, 0.45, 0.75), Vector3(0, 0.55, 0))
			root.add_child(wtr)
			for sx in [-0.45, 0.45]:
				root.add_child(_part_box(Vector3(0.08, 1.5, 0.08), Color(0.42, 0.28, 0.14), Vector3(sx, 0.95, 0)))
			root.add_child(_part_box(Vector3(1.05, 0.06, 0.06), Color(0.42, 0.28, 0.14), Vector3(0, 1.45, 0)))
			var rf2 := _part_box(Vector3(1.2, 0.05, 0.9), Color(0.55, 0.25, 0.15), Vector3(0, 1.72, 0))
			root.add_child(rf2)
			root.add_child(_part_box(Vector3(0.16, 0.18, 0.16), Color(0.45, 0.3, 0.15), Vector3(0, 1.05, 0)))
		"water_barrel":
			root.add_child(_part_cyl(0.3, 0.3, 0.85, col, Vector3(0, 0.425, 0)))
			for y in [0.15, 0.7]:
				root.add_child(_part_cyl(0.31, 0.31, 0.05, Color(0.3, 0.3, 0.32), Vector3(0, y, 0)))
			var surf := _part_cyl(0.27, 0.27, 0.02, Color(0.2, 0.45, 0.75), Vector3(0, 0.84, 0))
			surf.name = "Water"
			root.add_child(surf)
		"watchtower":
			# hoher Holzturm mit Plattform, Dach und Glocke
			for px in [-0.4, 0.4]:
				for pz in [-0.4, 0.4]:
					root.add_child(_part_box(Vector3(0.12, 3.2, 0.12), col.darkened(0.3), Vector3(px, 1.6, pz)))
			for y in [0.9, 1.9]:
				var x1 := _part_box(Vector3(1.0, 0.07, 0.07), col, Vector3(0, y, 0.4))
				x1.rotation.z = 0.6
				root.add_child(x1)
			root.add_child(_part_box(Vector3(1.1, 0.1, 1.1), col, Vector3(0, 2.4, 0)))
			var rf3 := _part_cyl(0.0, 0.85, 0.7, Color(0.55, 0.25, 0.15), Vector3(0, 3.55, 0))
			root.add_child(rf3)
			var bell := _part_cyl(0.08, 0.2, 0.28, Color(0.8, 0.62, 0.2), Vector3(0, 2.95, 0))
			bell.name = "Bell"
			root.add_child(bell)
		"food_storage":
			# Vorratsregal: Rückwand, zwei Böden, Pfosten, kleines Dach (Ware setzt refresh_store)
			root.add_child(_part_box(Vector3(0.96, 1.5, 0.06), col.darkened(0.2), Vector3(0, 0.75, -0.27)))
			for y in [0.08, 0.6, 1.1]:
				root.add_child(_part_box(Vector3(0.96, 0.06, 0.56), col, Vector3(0, y, 0)))
			for px in [-0.45, 0.45]:
				for pz in [-0.25, 0.25]:
					root.add_child(_part_box(Vector3(0.07, 1.55, 0.07), col.darkened(0.35), Vector3(px, 0.78, pz)))
			var rf := _part_box(Vector3(1.1, 0.06, 0.75), Color(0.55, 0.25, 0.15), Vector3(0, 1.6, 0.02))
			rf.rotation.x = 0.15
			root.add_child(rf)
		"oven":
			# gemauerter Ofen mit Feueröffnung und Schornstein
			var st := Color(0.4, 0.37, 0.35)
			root.add_child(_part_box(Vector3(0.96, 0.55, 0.96), st.darkened(0.1), Vector3(0, 0.275, 0)))
			root.add_child(_part_box(Vector3(0.84, 0.4, 0.84), st, Vector3(0, 0.75, 0)))
			root.add_child(_part_box(Vector3(0.6, 0.18, 0.6), st.lightened(0.05), Vector3(0, 1.04, 0)))
			root.add_child(_part_box(Vector3(0.2, 0.35, 0.2), st.darkened(0.25), Vector3(0.2, 1.3, -0.2)))
			root.add_child(_part_box(Vector3(0.44, 0.3, 0.04), Color(0.08, 0.05, 0.04), Vector3(0, 0.4, 0.47)))
			var glow := _part_box(Vector3(0.36, 0.1, 0.03), Color(0.9, 0.4, 0.1), Vector3(0, 0.3, 0.48))
			glow.name = "Glow"
			root.add_child(glow)
		"pitch_bucket":
			# Holzbottich mit Eisenreifen und Henkel; das Pech darin steigt mit dem Füllstand
			root.add_child(_part_cyl(0.27, 0.23, 0.5, col, Vector3(0, 0.25, 0)))
			for y in [0.1, 0.4]:
				root.add_child(_part_cyl(0.275 - (0.4 - y) * 0.08, 0.275 - (0.4 - y) * 0.08, 0.05, Color(0.25, 0.25, 0.27), Vector3(0, y, 0)))
			for sx in [-0.27, 0.27]:
				root.add_child(_part_box(Vector3(0.04, 0.14, 0.04), Color(0.25, 0.25, 0.27), Vector3(sx, 0.55, 0)))
			root.add_child(_part_box(Vector3(0.58, 0.035, 0.035), Color(0.25, 0.25, 0.27), Vector3(0, 0.63, 0)))
		"ammo_box":
			# offene Kiste
			root.add_child(_part_box(Vector3(0.7, 0.06, 0.6), col.darkened(0.2), Vector3(0, 0.03, 0)))
			for sz in [-0.28, 0.28]:
				root.add_child(_part_box(Vector3(0.7, 0.42, 0.05), col, Vector3(0, 0.24, sz)))
			for sx in [-0.33, 0.33]:
				root.add_child(_part_box(Vector3(0.05, 0.42, 0.6), col.darkened(0.1), Vector3(sx, 0.24, 0)))
		"pit_trap":
			# Grube mit Pfählen, dünn mit Ästen abgedeckt
			root.add_child(_part_box(Vector3(0.96, 0.04, 0.96), Color(0.1, 0.07, 0.05), Vector3(0, 0.02, 0)))
			for i in 4:
				var b := _part_box(Vector3(1.0, 0.05, 0.08), col.lightened(0.1), Vector3(0, 0.06, -0.36 + i * 0.24))
				b.rotation.y = 0.25 if i % 2 == 0 else -0.2
				root.add_child(b)
			for px in [-0.25, 0.25]:
				for pz in [-0.25, 0.25]:
					root.add_child(_part_cyl(0.0, 0.05, 0.35, Color(0.55, 0.42, 0.25), Vector3(px, 0.17, pz)))
		"spikes":
			# ein angespitzter Stock, schräg in den Boden gerammt, Kieselsteine halten ihn
			var stake := Node3D.new()
			stake.name = "Stake"
			stake.position = Vector3(0, 0, 0.18)
			stake.rotation.x = -0.62   # Spitze zeigt nach vorn (-z, zum Gegner)
			root.add_child(stake)
			var lower := _part_cyl(0.065, 0.075, 0.55, col, Vector3(0, 0.2, 0))
			lower.name = "Lower"
			stake.add_child(lower)
			var upper := _part_cyl(0.0, 0.065, 0.6, col.lightened(0.12), Vector3(0, 0.775, 0))
			upper.name = "Upper"
			stake.add_child(upper)
			var fallen := _part_cyl(0.0, 0.065, 0.6, col.darkened(0.15), Vector3(0.28, 0.07, -0.2))
			fallen.name = "Fallen"
			fallen.rotation = Vector3(0, 0.7, PI / 2)
			fallen.visible = false
			root.add_child(fallen)
			for i in 7:   # Kieselsteine rund um den Fuß
				var a := TAU * i / 7.0 + 0.3
				var r := 0.17 + 0.05 * (i % 3)
				var sz := 0.08 + 0.025 * ((i * 5) % 3)
				var pb := _part_box(Vector3(sz * 1.2, sz * 0.8, sz), Color(0.55, 0.55, 0.53).darkened(0.08 * (i % 3)), Vector3(cos(a) * r, sz * 0.35, 0.18 + sin(a) * r))
				pb.rotation.y = a * 1.7
				pb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # kleine Steinchen: kein Schatten,
				pb.visibility_range_end = 22.0                                   # und nur aus der Nähe sichtbar
				root.add_child(pb)
		"workbench":
			root.add_child(_part_box(Vector3(1.0, 0.12, 0.7), col, Vector3(0, 0.82, 0)))
			for lx in [-0.42, 0.42]:
				for lz in [-0.27, 0.27]:
					root.add_child(_part_box(Vector3(0.1, 0.78, 0.1), col.darkened(0.3), Vector3(lx, 0.39, lz)))
			root.add_child(_part_box(Vector3(0.9, 0.06, 0.06), col.darkened(0.3), Vector3(0, 0.3, 0)))
			root.add_child(_part_box(Vector3(0.3, 0.05, 0.12), Color(0.55, 0.55, 0.55), Vector3(0.2, 0.91, 0.1)))   # Säge
			root.add_child(_part_box(Vector3(0.06, 0.06, 0.25), Color(0.35, 0.22, 0.1), Vector3(-0.25, 0.91, -0.1)))   # Hammerstiel
			root.add_child(_part_box(Vector3(0.12, 0.08, 0.08), Color(0.4, 0.4, 0.42), Vector3(-0.25, 0.93, -0.22)))   # Hammerkopf
		"ballista":
			# Dreibein-Sockel und drehbarer Kopf mit großer Armbrust
			root.add_child(_part_box(Vector3(0.9, 0.15, 0.9), col.darkened(0.3), Vector3(0, 0.075, 0)))
			root.add_child(_part_cyl(0.1, 0.14, 0.9, col, Vector3(0, 0.55, 0)))
			var head := Node3D.new()
			head.name = "Head"
			head.position = Vector3(0, 1.05, 0)
			head.add_child(_part_box(Vector3(0.16, 0.14, 1.3), col, Vector3(0, 0, 0)))            # Schaft
			for sx in [-1, 1]:
				var arm := _part_box(Vector3(0.75, 0.07, 0.09), Color(0.35, 0.25, 0.12), Vector3(sx * 0.36, 0.02, -0.52))
				arm.rotation.y = sx * 0.35
				head.add_child(arm)
			head.add_child(_part_box(Vector3(1.25, 0.02, 0.02), Color(0.9, 0.88, 0.8), Vector3(0, 0.03, -0.3)))   # Sehne
			var bbolt := _part_box(Vector3(0.05, 0.05, 0.9), Color(0.55, 0.55, 0.58), Vector3(0, 0.1, -0.2))   # Bolzen
			bbolt.name = "Bolt"
			head.add_child(bbolt)
			head.add_child(_part_box(Vector3(0.2, 0.2, 0.2), Color(0.5, 0.5, 0.52), Vector3(0, -0.05, 0.4)))      # Kurbel
			root.add_child(head)
		"archer_tower":
			# niedriger Holzturm: Schütze steht knapp über den Palisaden und schießt mit dem Bogen
			for px in [-0.42, 0.42]:
				for pz in [-0.42, 0.42]:
					root.add_child(_part_box(Vector3(0.14, 2.2, 0.14), col.darkened(0.25), Vector3(px, 1.1, pz)))
			for side in [0, 1]:
				var brace := _part_box(Vector3(1.0, 0.08, 0.08), col.darkened(0.4), Vector3(0, 1.1, -0.42 if side == 0 else 0.42))
				brace.rotation.z = 0.6 if side == 0 else -0.6
				root.add_child(brace)
			root.add_child(_part_box(Vector3(1.4, 0.12, 1.4), col, Vector3(0, 2.22, 0)))
			for i in 4:
				if i == 2:
					continue   # hinten offen
				for k in 4:   # Brüstung aus Brettern
					var plank := _part_box(Vector3(0.3, 0.55, 0.06), col.darkened(0.08 * (k % 2)), Vector3(-0.51 + k * 0.34, 2.55, -0.67))
					plank.position = plank.position.rotated(Vector3.UP, i * PI / 2)
					plank.rotation.y = i * PI / 2
					root.add_child(plank)
			var ahead := Node3D.new()
			ahead.name = "Head"
			ahead.position = Vector3(0, 3.6, 0)
			root.add_child(ahead)
		"rampart":
			# dicke Wehrmauer: Steinlagen mit versetzten Fugen; Zinnen setzt _rebuild_rampart
			for y in 4:
				var off := 0.25 if y % 2 == 0 else 0.0
				for i in 4:
					var x := -1.0 + off + i * 0.5
					var x0 := maxf(x, -0.5)
					var x1 := minf(x + 0.5, 0.5)
					if x1 - x0 < 0.05:
						continue
					var shade := col.darkened(0.06 * ((i + y) % 3))
					root.add_child(_part_box(Vector3(x1 - x0 - 0.03, 0.47, 1.0), shade, Vector3((x0 + x1) / 2, 0.25 + y * 0.5, 0)))
					root.add_child(_part_box(Vector3(1.0, 0.47, x1 - x0 - 0.03), shade.darkened(0.04), Vector3(0, 0.25 + y * 0.5, (x0 + x1) / 2)))
			root.add_child(_part_box(Vector3(0.97, 2.0, 0.97), col.darkened(0.35), Vector3(0, 1.0, 0)))   # Mörtel
			root.add_child(_part_box(Vector3(1.0, 0.06, 1.0), col.lightened(0.08), Vector3(0, 1.98, 0)))   # Wehrgang
			if ghost:
				_rampart_merlons(root, [Vector3i(0, 0, -1), Vector3i(0, 0, 1)], col)
		"ladder":
			_ladder_parts(root, 3, col)
		"crossbow_tower":
			# vier Pfosten, Plattform mit Geländer, oben eine Armbrust (so hoch wie der Bogenturm)
			for px in [-0.42, 0.42]:
				for pz in [-0.42, 0.42]:
					root.add_child(_part_box(Vector3(0.14, 2.2, 0.14), col.darkened(0.25), Vector3(px, 1.1, pz)))
			for hy in [1.1]:
				for side in [0, 1]:
					var brace := _part_box(Vector3(1.0, 0.08, 0.08), col.darkened(0.4), Vector3(0, hy, -0.42 if side == 0 else 0.42))
					brace.rotation.z = 0.5 if side == 0 else -0.5
					root.add_child(brace)
			root.add_child(_part_box(Vector3(1.5, 0.12, 1.5), col, Vector3(0, 2.22, 0)))
			for i in 4:
				var rail := _part_box(Vector3(1.5, 0.5, 0.08), col.darkened(0.2), Vector3(0, 2.51, 0))
				rail.position += Vector3(0, 0, -0.71).rotated(Vector3.UP, i * PI / 2)
				rail.rotation.y = i * PI / 2
				if i != 2:   # hinten offen: dort steht der Schütze
					root.add_child(rail)
			root.add_child(_part_box(Vector3(0.12, 0.5, 0.12), col.darkened(0.3), Vector3(0, 2.53, -0.15)))
			var thead := Node3D.new()
			thead.name = "Head"
			thead.position = Vector3(0, 2.86, -0.15)
			thead.add_child(_part_box(Vector3(0.1, 0.1, 0.95), col, Vector3.ZERO))
			for sx in [-1, 1]:
				var tarm := _part_box(Vector3(0.5, 0.05, 0.07), Color(0.35, 0.25, 0.12), Vector3(sx * 0.24, 0.02, -0.38))
				tarm.rotation.y = sx * 0.35
				thead.add_child(tarm)
			thead.add_child(_part_box(Vector3(0.85, 0.02, 0.02), Color(0.9, 0.88, 0.8), Vector3(0, 0.03, -0.22)))
			var tbolt := _part_box(Vector3(0.04, 0.04, 0.6), Color(0.55, 0.55, 0.58), Vector3(0, 0.08, -0.15))
			tbolt.name = "Bolt"
			thead.add_child(tbolt)
			root.add_child(thead)
		"catapult":
			# Fahrgestell mit Rädern, drehbarer Aufbau mit Wurfarm
			var dark := col.darkened(0.35)
			for sx in [-1, 1]:
				for sz in [-1, 1]:
					var wheel := _part_cyl(0.28, 0.28, 0.1, dark, Vector3(sx * 0.62, 0.28, sz * 0.55))
					wheel.rotation.z = PI / 2
					root.add_child(wheel)
			var chead := Node3D.new()
			chead.name = "Head"
			chead.position = Vector3(0, 0.3, 0)
			for sx in [-1, 1]:
				chead.add_child(_part_box(Vector3(0.12, 0.14, 1.6), col, Vector3(sx * 0.45, 0.1, 0)))
				var post := _part_box(Vector3(0.12, 1.0, 0.12), col, Vector3(sx * 0.45, 0.6, -0.2))
				post.rotation.x = -0.25
				chead.add_child(post)
			chead.add_child(_part_box(Vector3(1.02, 0.12, 0.12), col, Vector3(0, 0.1, 0.7)))
			chead.add_child(_part_box(Vector3(1.02, 0.12, 0.12), col, Vector3(0, 0.1, -0.7)))
			chead.add_child(_part_box(Vector3(1.0, 0.14, 0.14), dark, Vector3(0, 1.05, -0.32)))   # Querbalken als Anschlag
			chead.add_child(_part_box(Vector3(0.4, 0.4, 0.4), Color(0.45, 0.45, 0.47), Vector3(0, 0.35, -0.55)))   # Gegengewicht
			var arm := Node3D.new()
			arm.name = "Arm"
			arm.position = Vector3(0, 0.35, 0.05)
			arm.rotation.x = 0.0
			var beam := _part_box(Vector3(0.1, 0.1, 1.5), col.lightened(0.1), Vector3(0, 0.05, 0.6))
			arm.add_child(beam)
			arm.add_child(_part_box(Vector3(0.36, 0.1, 0.36), dark, Vector3(0, 0.1, 1.3)))      # Wurfschale
			arm.add_child(_part_cyl(0.16, 0.16, 0.2, Color(0.5, 0.48, 0.45), Vector3(0, 0.25, 1.3)))   # Stein
			chead.add_child(arm)
			root.add_child(chead)
		"cannon":
			# Lafette mit zwei Rädern, eisernes Rohr
			var iron := Color(0.16, 0.16, 0.18)
			root.add_child(_part_box(Vector3(0.55, 0.3, 1.1), col, Vector3(0, 0.35, 0.1)))
			root.add_child(_part_box(Vector3(0.3, 0.15, 0.8), col.darkened(0.3), Vector3(0, 0.12, 0.65)))
			for sx in [-1, 1]:
				var cw := _part_cyl(0.38, 0.38, 0.1, col.darkened(0.35), Vector3(sx * 0.36, 0.38, -0.05))
				cw.rotation.z = PI / 2
				root.add_child(cw)
				root.add_child(_part_cyl(0.06, 0.06, 0.14, iron, Vector3(sx * 0.42, 0.38, -0.05)))
			var khead := Node3D.new()
			khead.name = "Head"
			khead.position = Vector3(0, 0.72, -0.05)
			var barrel := _part_cyl(0.13, 0.19, 1.5, iron, Vector3(0, 0, -0.3))
			barrel.rotation.x = -PI / 2
			khead.add_child(barrel)
			var ring := _part_cyl(0.17, 0.17, 0.1, iron.lightened(0.15), Vector3(0, 0, -1.0))
			ring.rotation.x = PI / 2
			khead.add_child(ring)
			khead.add_child(_part_box(Vector3(0.22, 0.22, 0.25), iron, Vector3(0, 0, 0.5)))
			root.add_child(khead)
		"wall_crossbow":
			# kleine Armbrust auf einem Dreibein, steht oben auf der Mauer
			root.add_child(_part_box(Vector3(0.55, 0.08, 0.55), col.darkened(0.3), Vector3(0, 0.04, 0)))
			root.add_child(_part_cyl(0.06, 0.09, 0.55, col.darkened(0.15), Vector3(0, 0.34, 0)))
			var whead := Node3D.new()
			whead.name = "Head"
			whead.position = Vector3(0, 0.68, 0)
			whead.add_child(_part_box(Vector3(0.1, 0.1, 0.95), col, Vector3.ZERO))
			for sx in [-1, 1]:
				var warm := _part_box(Vector3(0.5, 0.05, 0.07), Color(0.35, 0.25, 0.12), Vector3(sx * 0.24, 0.02, -0.38))
				warm.rotation.y = sx * 0.35
				whead.add_child(warm)
			whead.add_child(_part_box(Vector3(0.85, 0.02, 0.02), Color(0.9, 0.88, 0.8), Vector3(0, 0.03, -0.22)))
			var wbolt := _part_box(Vector3(0.04, 0.04, 0.6), Color(0.55, 0.55, 0.58), Vector3(0, 0.08, -0.15))
			wbolt.name = "Bolt"
			whead.add_child(wbolt)
			root.add_child(whead)
		"pitch_nose":
			# Holzgestell mit Eisenkessel, Ausguss nach vorn (+z), darunter glimmende Kohlen
			for x in [-0.35, 0.35]:
				for z in [-0.35, 0.35]:
					root.add_child(_part_box(Vector3(0.1, 0.7, 0.1), col, Vector3(x, 0.35, z)))
			root.add_child(_part_box(Vector3(0.85, 0.08, 0.85), col.darkened(0.2), Vector3(0, 0.12, 0)))
			root.add_child(_part_cyl(0.32, 0.24, 0.42, Color(0.22, 0.22, 0.24), Vector3(0, 0.55, 0)))
			root.add_child(_part_cyl(0.28, 0.28, 0.02, Color(0.03, 0.025, 0.02), Vector3(0, 0.765, 0)))
			var spout := _part_box(Vector3(0.14, 0.08, 0.55), Color(0.22, 0.22, 0.24), Vector3(0, 0.7, 0.45))
			spout.rotation.x = 0.35
			root.add_child(spout)
			root.add_child(_part_box(Vector3(0.3, 0.06, 0.3), Color(0.9, 0.35, 0.08), Vector3(0, 0.2, 0)))
		"torch":
			# Holzstab, Eisenring, Kopf aus umwickeltem Pechtuch, darauf eine echte Flamme
			root.add_child(_part_cyl(0.05, 0.065, 1.15, col.darkened(0.55), Vector3(0, 0.575, 0)))
			root.add_child(_part_cyl(0.075, 0.075, 0.06, Color(0.25, 0.24, 0.23), Vector3(0, 1.05, 0)))
			root.add_child(_part_cyl(0.1, 0.075, 0.2, Color(0.2, 0.13, 0.08), Vector3(0, 1.18, 0)))
			root.add_child(_part_cyl(0.09, 0.1, 0.04, Color(0.3, 0.2, 0.12), Vector3(0, 1.13, 0)))
			var fl := Node3D.new()
			fl.set_script(TorchFlame)
			fl.name = "Flame"
			fl.with_light = false
			fl.position = Vector3(0, 1.3, 0)
			root.add_child(fl)
		"hut":
			# Holzhütte (2x2 Felder, für einen Arbeiter): Bretterwände, Satteldach, Tür vorne (+z), Fensterchen
			var hut_n := Node3D.new()
			hut_n.scale = Vector3(2, 2, 2)
			root.add_child(hut_n)
			hut_n.add_child(_part_box(Vector3(0.96, 0.08, 0.96), col.darkened(0.35), Vector3(0, 0.04, 0)))
			for i in 4:
				hut_n.add_child(_part_box(Vector3(0.92, 0.28, 0.9), col.darkened(0.08 * (i % 2)), Vector3(0, 0.22 + i * 0.28, 0)))
			for cx in [-0.45, 0.45]:
				for cz in [-0.44, 0.44]:
					hut_n.add_child(_part_box(Vector3(0.1, 1.2, 0.1), col.darkened(0.4), Vector3(cx, 0.6, cz)))
			var roof_col := Color(0.42, 0.24, 0.14)
			for sx in [-1.0, 1.0]:
				var r := _part_box(Vector3(0.72, 0.07, 1.12), roof_col.darkened(0.08 if sx > 0 else 0.0), Vector3(sx * 0.27, 1.42, 0))
				r.rotation.z = -sx * 0.68
				hut_n.add_child(r)
			for gz in [-0.44, 0.44]:   # Giebel
				var g := _part_box(Vector3(0.62, 0.62, 0.06), col.darkened(0.15), Vector3(0, 1.2, gz))
				g.rotation.z = PI / 4
				g.scale = Vector3(1, 1, 1)
				hut_n.add_child(g)
			hut_n.add_child(_part_box(Vector3(0.36, 0.72, 0.04), col.darkened(0.55), Vector3(0, 0.44, 0.47)))   # Tür
			hut_n.add_child(_part_box(Vector3(0.05, 0.05, 0.03), Color(0.75, 0.65, 0.3), Vector3(0.12, 0.44, 0.5)))
			hut_n.add_child(_part_box(Vector3(0.04, 0.24, 0.24), Color(0.95, 0.8, 0.45), Vector3(0.47, 0.75, 0)))   # Fenster
			hut_n.add_child(_part_box(Vector3(0.12, 0.5, 0.12), Color(0.45, 0.45, 0.47), Vector3(0.25, 1.55, -0.25)))   # Schornstein
	if ghost:
		for c in root.find_children("*", "MeshInstance3D", true, false):
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.no_depth_test = true
			c.material_override = m
	return root


func tint_ghost(ghost: Node3D, ok: bool) -> void:
	var c := Color(0.3, 1, 0.4, 0.4) if ok else Color(1, 0.25, 0.2, 0.4)
	for m in ghost.find_children("*", "MeshInstance3D", true, false):
		m.material_override.albedo_color = c


func _part_box(size: Vector3, col: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	_part_mat(mi, col)
	return mi


func _part_cyl(top: float, bottom: float, height: float, col: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = 6
	mi.mesh = cm
	mi.position = pos
	_part_mat(mi, col)
	return mi


func _part_mat(mi: MeshInstance3D, col: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	mi.material_override = m
	mi.set_meta("base", col)


## rot: Drehung in 90°-Schritten (R-Taste), -1 = automatisch quer zum Spieler.
func place_structure(id: String, cell: Vector3i, rot := -1) -> void:
	if id == "hut" and rot < 0 and player:   # Tür zeigt zum Bauenden
		var dh: Vector3 = player.global_position - structure_center(id, cell)
		rot = posmod(roundi(atan2(dh.x, dh.z) / (PI / 2)), 4)
	net_send("place", [id, cell, rot])
	var bp: Dictionary = Game.BLUEPRINTS[id]
	var s = StaticBody3D.new()
	s.set_script(BallistaScript if id in BallistaScript.WEAPONS else StructureScript)
	s.id = id
	var hp_mult := 1.5 if Game.has_research("masonry") and bp.cost.get("stone", 0) > bp.cost.get("wood", 0) else 1.0
	s.hp = bp.hp * hp_mult
	s.max_hp = bp.hp * hp_mult
	s.position = structure_center(id, cell)
	var vis := make_visual(id)
	for c in vis.get_children():
		vis.remove_child(c)
		s.add_child(c)
	vis.free()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	match id:
		"palisade":
			box.size = Vector3(1, 2, 0.5)
		"stone_wall":
			box.size = Vector3(1, 2, 1)
		"storage":
			box.size = Vector3(1, 1.4, 1)
		"gate":
			box.size = Vector3(1, 2.1, 0.4)
			s.collision_layer = 8   # nur Gegner prallen ab, Spieler und Arbeiter gehen durch
		"ballista", "catapult", "cannon":
			box.size = Vector3(1.0, 1.1, 1.0)
		"crossbow_tower", "archer_tower":
			box.size = Vector3(1.0, 2.28, 1.0)
		"rampart":
			box.size = Vector3(1, 2, 1)
		"storage":
			box.size = Vector3(2, 0.3, 2)
		"ammo_depot":
			box.size = Vector3(2, 1.3, 2)
		"ammo_box":
			box.size = Vector3(0.75, 0.5, 0.65)
		"pitch_bucket":
			box.size = Vector3(0.6, 0.55, 0.6)
		"food_storage":
			box.size = Vector3(1, 1.6, 0.6)
		"well":
			box.size = Vector3(1, 1.0, 1)
		"water_barrel":
			box.size = Vector3(0.7, 0.9, 0.7)
		"watchtower":
			box.size = Vector3(1, 3.0, 1)
		"oven":
			box.size = Vector3(1, 1.3, 1)
		"hut":
			box.size = Vector3(1.92, 3.2, 1.92)
		"ladder":
			box.size = Vector3(0.9, 1.0, 0.25)
			s.collision_layer = 2   # man geht hindurch; klettern übernimmt der Spieler selbst
		"pitch_nose":
			box.size = Vector3(0.9, 0.8, 0.9)
		"wall_crossbow":
			box.size = Vector3(0.35, 0.7, 0.35)
			s.collision_layer = 2   # Schütze steht direkt dahinter
		"spikes", "torch", "pit_trap":
			box.size = Vector3(0.9, 0.8, 0.9)
			s.collision_layer = 2   # nicht im Weg, aber abreißbar
		_:
			box.size = Vector3.ONE
	cs.shape = box
	cs.position.y = box.size.y / 2
	s.add_child(cs)
	if rot >= 0:
		s.rotation.y = rot * PI / 2
	elif id in ["palisade", "gate"]:
		# Palisade/Tor quer zur Blickrichtung des Spielers stellen
		var d: Vector3 = player.global_position - s.position
		if absf(d.x) > absf(d.z):
			s.rotation.y = PI / 2
	if id == "palisade":
		# Palisaden werden in Weltrichtung aus "Armen" gebaut (gerade, Ecke, T)
		# Achse 0/1 gerade (x/z), 2/3 schräg (+x+z / +x-z); Drehung 4–7 = schräg
		s.set_meta("axis", 2 + rot % 2 if rot >= 4 else (1 if is_equal_approx(absf(sin(s.rotation.y)), 1.0) else 0))
		s.set_meta("inner", -1 if (rot >= 6 or (rot >= 2 and rot < 4)) else 1)   # Drehung 2/3: Querlatten (Innenseite) auf der anderen Seite
		s.rotation.y = 0
	if id in ["spikes", "pit_trap"]:
		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 4
		var acs := CollisionShape3D.new()
		var abox := BoxShape3D.new()
		abox.size = Vector3(1.1, 1.0, 1.1)
		acs.shape = abox
		acs.position.y = 0.5
		area.add_child(acs)
		s.add_child(area)
		s.spike_area = area
	if id in ["well", "water_barrel"]:
		s.add_to_group("water_sources")
		if id == "water_barrel":
			s.set_meta("water", 4)
	if id == "watchtower":
		s.add_to_group("watchtowers")
	if id == "dirt_block":
		s.add_to_group("dirt_blocks")
	if id == "hut":
		s.add_to_group("huts")
		var zz := Label3D.new()
		zz.name = "Zzz"
		zz.text = "Zzz"
		zz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		zz.font_size = 56
		zz.pixel_size = 0.004
		zz.outline_size = 10
		zz.modulate = Color(0.75, 0.85, 1.0)
		zz.position.y = 4.0
		zz.visible = false
		s.add_child(zz)
		# Lagerleben: Rauch aus dem Schornstein und Licht im Fenster, wenn jemand zu Hause ist
		var smoke := CPUParticles3D.new()
		smoke.name = "Smoke"
		smoke.amount = 10
		smoke.lifetime = 3.5
		smoke.position = Vector3(0.5, 3.7, -0.5)
		smoke.direction = Vector3.UP
		smoke.spread = 12.0
		smoke.gravity = Vector3(0.15, 0.25, 0)
		smoke.initial_velocity_min = 0.3
		smoke.initial_velocity_max = 0.5
		smoke.scale_amount_min = 0.6
		smoke.scale_amount_max = 1.4
		var sm := QuadMesh.new()
		sm.size = Vector2(0.25, 0.25)
		var smat := StandardMaterial3D.new()
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smat.vertex_color_use_as_albedo = true
		sm.material = smat
		smoke.mesh = sm
		var grad := Gradient.new()
		grad.set_color(0, Color(0.6, 0.6, 0.6, 0.5))
		grad.set_color(1, Color(0.75, 0.75, 0.75, 0.0))
		smoke.color_ramp = grad
		smoke.emitting = false
		s.add_child(smoke)
		var win := OmniLight3D.new()
		win.name = "WinLight"
		win.light_color = Color(1, 0.7, 0.35)
		win.light_energy = 0.9
		win.omni_range = 3.0
		win.position = Vector3(1.4, 1.5, 0)
		win.visible = false
		s.add_child(win)
	if id == "pitch_nose":
		s.set_meta("pitch", 2)   # die Baukosten-Ladung steckt schon drin
	if id == "oven":
		s.add_to_group("ovens")
		var fire := OmniLight3D.new()
		fire.name = "OvenFire"
		fire.light_color = Color(1, 0.55, 0.2)
		fire.light_energy = 0.0
		fire.omni_range = 4
		fire.position = Vector3(0, 0.45, 0.6)
		s.add_child(fire)
	if id == "torch":
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.65, 0.3)
		light.light_energy = 1.4
		light.omni_range = 7
		light.position.y = 1.4
		s.add_child(light)
		var fl := s.find_child("Flame", true, false)
		if fl:
			fl.light = light   # die Flamme lässt das Licht flackern
	if id in STORE_SLOTS:
		s.inv = Inv.new(STORE_SLOTS[id])
		s.add_to_group({"storage": "storages", "ammo_depot": "ammo_depots", "ammo_box": "ammo_boxes", "food_storage": "food_storages", "pitch_bucket": "pitch_buckets"}[id])
		if id == "food_storage":
			s.inv.allowed = Game.FOOD_ITEMS
		elif id == "pitch_bucket":
			s.inv.allowed = ["pitch"]
		elif id != "storage":
			s.inv.allowed = AMMO_ITEMS
		s.inv.changed.connect(refresh_store.bind(s))
	if id == "pitch_bucket":
		var nz := nose_next_to(cell)
		if nz:
			var dn: Vector3 = nz.global_position - s.position
			s.rotation.y = atan2(dn.x, dn.z)
	if id == "ammo_box":
		var t := turret_next_to(cell)
		if t:
			t.ammo_box = s
			s.set_meta("turret", t)
			var d: Vector3 = t.global_position - s.position
			s.rotation.y = atan2(d.x, d.z)
	if id in PLOTS:
		plot_markers[id].visible = false
	s.cells = _cells_for(id, cell)
	if id == "ladder":
		# an die Mauer lehnen und so hoch wie sie machen
		var li := ladder_info(cell)
		for ch in s.get_children():
			if ch is MeshInstance3D:
				s.remove_child(ch)
				ch.queue_free()
		_ladder_parts(s, li.h, Game.BLUEPRINTS.ladder.color)
		s.rotation.y = atan2(-float(li.dir.x), -float(li.dir.z))
		for ch in s.get_children():
			if ch is CollisionShape3D:
				ch.shape.size = Vector3(0.9, li.h, 0.25)
				ch.position = Vector3(0, li.h / 2.0, -0.38)
		s.add_to_group("ladders")
	for c in s.cells:
		structures[c] = s
	s.destroyed.connect(_on_structure_destroyed)
	add_child(s)
	if id in STORE_SLOTS:
		refresh_store(s)
	if id == "ladder":
		s.set_meta("dir", ladder_info(cell).dir)
	if id == "palisade":
		_refresh_palisades(cell)
	else:
		merge_parts(s)
	_refresh_ramparts(cell)
	nav_cache.clear()
	enemy_nav.clear()


## Feste Einzelteile eines Bauwerks (namenlose Kästen/Zylinder) zu einem Mesh verschmelzen:
## ein Zeichenaufruf statt vieler. Benannte Teile (Tür, Kopf, Glocke, Flamme …) bleiben einzeln.
func merge_parts(s: Node3D) -> void:
	var parts := []
	_collect_parts(s, Transform3D.IDENTITY, parts)
	if parts.size() < 2:
		return
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var xf: Transform3D = p[1]
		var arr: Array = mi.mesh.surface_get_arrays(0)
		var start := verts.size()
		var col: Color = mi.get_meta("base")
		var nb := xf.basis.inverse().transposed()
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var pu = arr[Mesh.ARRAY_TEX_UV]
		for v in pv:
			verts.append(xf * v)
		for n in pn:
			norms.append((nb * n).normalized())
		for i in pv.size():
			uvs.append(pu[i] if pu != null and i < pu.size() else Vector2.ZERO)
			cols.append(col)
		var pi = arr[Mesh.ARRAY_INDEX]
		if pi == null or pi.is_empty():
			for i in pv.size():
				idx.append(start + i)
		else:
			for i in pi:
				idx.append(start + i)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	var k := clampf(s.hp / s.max_hp, 0.35, 1.0) if "hp" in s and s.max_hp > 0 else 1.0
	m.albedo_color = Color(k, k, k)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = m
	mi.set_meta("base", Color.WHITE)
	mi.set_meta("merged", true)
	for p in parts:
		p[0].get_parent().remove_child(p[0])
		p[0].queue_free()
	s.add_child(mi)


func _collect_parts(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		if not str(c.name).begins_with("@") or c.get_script() != null:
			continue   # benannte Teile werden noch gebraucht (Tür, Geschützkopf …)
		if c is MeshInstance3D:
			var mi: MeshInstance3D = c
			var m = mi.material_override
			if mi.has_meta("base") and not mi.has_meta("merged") and mi.visible and mi.get_child_count() == 0 					and mi.mesh != null and mi.mesh.get_surface_count() == 1 and m is StandardMaterial3D 					and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled 					and m.albedo_texture == null and not m.vertex_color_use_as_albedo 					and (xf * mi.transform).basis.determinant() > 0.0:
				out.append([mi, xf * mi.transform])
		elif c.get_class() == "Node3D":
			_collect_parts(c, xf * c.transform, out)


# ---------------------------------------------------------------- Palisaden-Ecken
const PAL_DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const PAL_DIAG: Array[Vector3i] = [Vector3i(1, 0, 1), Vector3i(-1, 0, -1), Vector3i(1, 0, -1), Vector3i(-1, 0, 1)]


## Palisade, deren Reihe in Richtung d verläuft (also auf die Nachbarzelle zeigt)?
func _pal_along(cell: Vector3i, d: Vector3i) -> bool:
	var n = structures.get(cell)
	if n == null or not is_instance_valid(n) or n.id != "palisade" or n.cells[0] != cell:
		return false
	return d in _pal_axis(n.get_meta("axis", 0))


## Die zwei Richtungen, in die eine Palisade mit dieser Achse verläuft.
func _pal_axis(axis: int) -> Array:
	var v: Vector3i = [Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(1, 0, -1)][axis]
	return [v, -v]


func _refresh_palisades(cell: Vector3i) -> void:
	for d in [Vector3i.ZERO] + PAL_DIRS + PAL_DIAG:
		var n = structures.get(cell + d)
		if n and is_instance_valid(n) and n.id == "palisade" and n.cells[0] == cell + d:
			_rebuild_palisade(n)


## Pfähle und Hitbox neu setzen: gerade Reihe, oder Ecke wenn eine
## quer stehende Palisade an diese stößt.
func _rebuild_palisade(s: Node) -> void:
	var c: Vector3i = s.cells[0]
	var axis: int = s.get_meta("axis", 0)
	var own_dirs := _pal_axis(axis)
	var ax: Vector3i = own_dirs[0]
	var own := []
	var side := []
	for d in PAL_DIRS + PAL_DIAG:
		if _pal_along(c + d, d):
			if d in own_dirs:
				own.append(d)
			else:
				side.append(d)
	var arms := []
	if side.is_empty():
		arms = [ax, -ax]   # gerade
	else:
		arms = own.duplicate()
		if arms.is_empty():
			# freies Ende wird zur Ecke: eigener Arm zeigt zum Spieler
			var to_player: float = (player.global_position - s.global_position).dot(Vector3(ax)) if player else 1.0
			arms = [ax if to_player >= 0 else -ax]
		arms += side
	for ch in s.get_children():
		if ch is MeshInstance3D or ch is CollisionShape3D:
			s.remove_child(ch)
			ch.queue_free()
	var col: Color = Game.BLUEPRINTS.palisade.color
	var k := clampf(s.hp / s.max_hp, 0.35, 1.0)
	var posts := [Vector3.ZERO]
	for d in arms:
		if d.x != 0 and d.z != 0:
			posts.append(Vector3(d) * 0.25)   # schräg: bis in die Zellecke, wo der Nachbar anschließt
			posts.append(Vector3(d) * 0.5)
		else:
			posts.append(Vector3(d) * 0.33)
	for p in posts:
		s.add_child(_part_cyl(0.16, 0.16, 1.75, col, p + Vector3(0, 0.875, 0)))
		s.add_child(_part_cyl(0.0, 0.16, 0.3, col.lightened(0.15), p + Vector3(0, 1.9, 0)))
	# Querlatten auf der Innenseite (bei Ecken zur Ecke hin, sonst die gewählte Seite)
	var perp := Vector3(-ax.z, 0, ax.x).normalized() if axis >= 2 else Vector3(absi(ax.z), 0, absi(ax.x))
	var inner := perp * float(s.get_meta("inner", 1))
	if not side.is_empty():
		inner = Vector3(side[0]).normalized()
	for d in arms:
		var dv := Vector3(d)
		var dn := dv.normalized()
		var off := inner * 0.17
		if absf(dn.dot(inner)) > 0.5:   # Arm zeigt selbst nach innen: Latte daneben
			off = Vector3(arms[0] if arms[0] != d else arms[1]).normalized() * 0.17
		var ln := dv.length() * 0.5
		for y in [1.2, 0.5]:
			var rail := _part_box(Vector3(ln, 0.12, 0.12), col.darkened(0.3), dv * 0.25 + off + Vector3(0, y, 0))
			rail.rotation.y = atan2(-dn.z, dn.x)
			s.add_child(rail)
	for ch in s.get_children():
		if ch is MeshInstance3D and ch.material_override is StandardMaterial3D:
			var base: Color = ch.get_meta("base", ch.material_override.albedo_color)
			ch.material_override.albedo_color = Color(base.r * k, base.g * k, base.b * k)
	# Hitbox: Mitte plus ein Kasten je Arm (schräge Arme gedreht bis in die Zellecke)
	var cs0 := CollisionShape3D.new()
	var box0 := BoxShape3D.new()
	box0.size = Vector3(0.5, 2, 0.5)
	cs0.shape = box0
	cs0.position = Vector3(0, 1, 0)
	s.add_child(cs0)
	for d in arms:
		var dv := Vector3(d)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(dv.length() * 0.5, 2, 0.5)
		cs.shape = box
		cs.position = dv * 0.25 + Vector3(0, 1, 0)
		cs.rotation.y = atan2(-dv.z, dv.x)
		s.add_child(cs)
	merge_parts(s)


## Steht eine Werkbank in Reichweite?
func near_workbench(pos: Vector3, dist := 5.0) -> bool:
	return near_structure("workbench", pos, dist)


func near_structure(sid: String, pos: Vector3, dist := 5.0) -> bool:
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == sid and s.global_position.distance_to(pos) < dist:
			return true
	return false


func remove_structure(s: Node) -> void:
	if s.id == "hut":
		_hut_demolished(s)
	if not s.cells.is_empty():
		net_send("remove", [s.cells[0]])
	_on_structure_destroyed(s)
	s.queue_free()


func _on_structure_destroyed(s: Node) -> void:
	for c in s.cells:
		if structures.get(c) == s:
			structures.erase(c)
	if s.id == "palisade":
		_refresh_palisades(s.cells[0])
	if s.id in ["rampart", "ladder"]:
		_refresh_ramparts(s.cells[0])
	nav_cache.clear()
	enemy_nav.clear()


# ---------------------------------------------------------------- Wehrmauer
func _is_rampart(cell: Vector3i) -> bool:
	var n = structures.get(cell)
	return n != null and is_instance_valid(n) and n.id == "rampart" and n.cells[0] == cell


## Wehrmauer in der Nachbarsäule, deren Fuß höchstens 1 Block höher/tiefer liegt (oder null).
func _rampart_near(c: Vector3i) -> Node:
	for k in [0, -1, 1]:
		if _is_rampart(c + Vector3i.UP * k):
			return structures[c + Vector3i.UP * k]
	return null


func _ladder_below(c: Vector3i) -> bool:
	for k in range(-2, 3):
		var n = structures.get(c + Vector3i.UP * k)
		if n != null and is_instance_valid(n) and n.id == "ladder":
			return true
	return false


func _refresh_ramparts(cell: Vector3i) -> void:
	for d in [Vector3i.ZERO] + PAL_DIRS:
		var r := _rampart_near(cell + d)
		if r:
			_rebuild_rampart(r)


## Zinnen nur an den Außenkanten: wo keine Wehrmauer anschließt. Mehrere Reihen
## nebeneinander ergeben einen breiten Wehrgang; zwischen den Zinnen ist Platz für Kanonen.
func _rebuild_rampart(s: Node) -> void:
	for ch in s.get_children():
		if ch.has_meta("merlon"):
			s.remove_child(ch)
			ch.queue_free()
	var open := []
	for d in PAL_DIRS:
		if _rampart_near(s.cells[0] + d) == null and not _ladder_below(s.cells[0] + d):
			open.append(d)   # an einer Leiter bleibt die Brüstung offen (Durchstieg)
	_rampart_merlons(s, open, Game.BLUEPRINTS.rampart.color)
	s._shade()


func _rampart_merlons(root: Node3D, open: Array, col: Color) -> void:
	for d in open:
		var dv := Vector3(d)
		var along := Vector3(absf(dv.z), 0, absf(dv.x))
		var edge := dv * 0.4
		# niedrige Brüstung über die ganze Kante, darauf zwei Zinnen an den Ecken
		var parts := [[along * 1.0 + Vector3(0, 0.35, 0) + Vector3(absf(dv.x), 0, absf(dv.z)) * 0.2, edge + Vector3(0, 2.17, 0)]]
		for e in [-0.35, 0.35]:
			parts.append([along * 0.3 + Vector3(0, 0.45, 0) + Vector3(absf(dv.x), 0, absf(dv.z)) * 0.2, edge + along * e + Vector3(0, 2.57, 0)])
		for pt in parts:
			var mi := _part_box(pt[0], col.lightened(0.04), pt[1])
			mi.set_meta("merlon", true)
			root.add_child(mi)
			if root is StaticBody3D:
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = pt[0]
				cs.shape = box
				cs.position = pt[1]
				cs.set_meta("merlon", true)
				root.add_child(cs)


func _ladder_parts(root: Node3D, h: int, col: Color) -> void:
	for sx in [-0.36, 0.36]:
		root.add_child(_part_box(Vector3(0.08, h + 0.3, 0.08), col.darkened(0.15), Vector3(sx, (h + 0.3) / 2.0, -0.4)))
	for i in int(h * 3.5):
		root.add_child(_part_box(Vector3(0.72, 0.06, 0.06), col, Vector3(0, 0.2 + i * 0.28, -0.4)))


# ---------------------------------------------------------------- Gegner & Wellen
func _spawn_enemy(kind: String, pos: Vector3) -> Node:
	var e = CharacterBody3D.new()
	e.set_script(EnemyScript)
	e.setup(kind, player)
	e.position = pos
	add_child(e)
	far_cull(e, 140.0 if kind in ["chief", "dark_knight", "troll", "king"] else 110.0)
	if Net.is_client() and not _puppet_spawn:
		# Mitspieler: Gegner denkt und kämpft nur beim Host, hier erscheint er als Abbild (snap)
		e.remove_from_group("enemies")
		e.queue_free()
	elif not _puppet_spawn:
		net_register(e)
	return e


## Leistung: Modelle erst ab dieser Entfernung zeichnen (Gegner, Spitzpfähle der Burgen ...).
func far_cull(n: Node, dist: float) -> void:
	for g in n.find_children("*", "GeometryInstance3D", true, false):
		if g.visibility_range_end > 0.0 and g.visibility_range_end < dist:
			continue   # hat schon eine kürzere Sichtweite (z. B. Kieselsteine)
		g.visibility_range_end = dist
		g.visibility_range_end_margin = 4.0


func _edge_pos(angle: float) -> Vector3:
	var r := rng.randf_range(100.0, 112.0)   # weit genug weg: man hat kurz Zeit, sich zu orientieren
	var x := cos(angle) * r
	var z := sin(angle) * r
	return Vector3(x, h_at(floori(x), floori(z)) + 0.5, z)


var _plot_tick := 0.0


## Platzmarkierung nur zeigen, wenn man das Bauwerk schon bauen kann (Bauplan da, noch nicht gebaut).
func _update_plot_markers() -> void:
	for id in plot_markers:
		plot_markers[id].visible = id in Game.blueprints and not plot_built(id)


func _process(delta: float) -> void:
	t += delta
	# alle paar Minuten still speichern (nur Host / allein, nicht in Tests)
	_check_camp_level(delta)
	if Game.camp_name == "":
		set_camp_level(camp_level)
	_camp_life(delta)
	_research_tick(delta)
	autosave_t += delta
	if autosave_t >= AUTOSAVE_EVERY:
		autosave_t = 0.0
		if not game_over and Game.has_axe and get_tree().current_scene == self and not Net.is_client():
			save_game(true)
	if player:   # Schrift am Boden immer so drehen, dass man sie vom Spieler aus lesen kann
		for l in plot_labels:
			if l.is_visible_in_tree():
				var v: Vector3 = l.global_position - player.global_position
				l.rotation = Vector3(-PI / 2, atan2(-v.x, -v.z), 0)
	_plot_tick -= delta
	if _plot_tick <= 0.0:
		_plot_tick = 0.5
		_update_plot_markers()
	if fire_light:
		fire_light.light_energy = 2.3 + sin(t * 11.0) * 0.25 + sin(t * 23.0) * 0.15
	_advance_time(delta)
	_update_weather(delta)
	if int(t * 2.0) != int((t - delta) * 2.0):   # Musik passend zur Lage (halbe Sekunde reicht)
		Sfx.set_mood("boss" if _boss_fight() else ("battle" if wave_alive > 0 else ("night" if is_night else "day")))
	_update_waves(delta)
	_swim_fish(delta)
	animal_t -= delta
	if animal_t <= 0.0:   # erlegtes Wild wächst langsam nach
		animal_t = 30.0
		if get_tree().get_nodes_in_group("animals").size() < ANIMAL_COUNT:
			_spawn_animal()
	_discover_mines()
	for c in clouds:
		c.position.x += CLOUD_SPEED * delta
		if c.position.x > CLOUD_LIMIT:
			c.position.x -= CLOUD_LIMIT * 2.0


func _make_clouds() -> void:
	cloud_mat = StandardMaterial3D.new()
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.vertex_color_use_as_albedo = true
	cloud_mat.disable_fog = true
	cloud_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for i in 110:
		# Wolke wächst Zelle für Zelle zu einem zusammenhängenden Haufen
		var cells := {Vector2i.ZERO: true}
		var want := rng.randi_range(4, 16)
		while cells.size() < want:
			var keys := cells.keys()
			var k: Vector2i = keys[rng.randi() % keys.size()]
			cells[k + dirs[rng.randi() % 4]] = true
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var s := CLOUD_CELL
		var hgt := 2.0
		for k: Vector2i in cells:
			var a := Vector3(k.x * s, 0, k.y * s)
			var b := a + Vector3(s, 0, 0)
			var c := a + Vector3(s, 0, s)
			var d := a + Vector3(0, 0, s)
			var up := Vector3(0, hgt, 0)
			_quad(st, a + up, b + up, c + up, d + up, Vector3.UP, Color.WHITE)
			_quad(st, a, d, c, b, Vector3.DOWN, Color(0.8, 0.82, 0.86))
			# Seiten nur am Rand des Haufens
			if not cells.has(k + Vector2i(1, 0)):
				_quad(st, b, b + up, c + up, c, Vector3.RIGHT, Color(0.92, 0.93, 0.95))
			if not cells.has(k + Vector2i(-1, 0)):
				_quad(st, d, d + up, a + up, a, Vector3.LEFT, Color(0.92, 0.93, 0.95))
			if not cells.has(k + Vector2i(0, 1)):
				_quad(st, c, c + up, d + up, d, Vector3.BACK, Color(0.88, 0.89, 0.92))
			if not cells.has(k + Vector2i(0, -1)):
				_quad(st, a, a + up, b + up, b, Vector3.FORWARD, Color(0.88, 0.89, 0.92))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = cloud_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(rng.randf_range(-CLOUD_LIMIT, CLOUD_LIMIT), CLOUD_H + rng.randi_range(0, 2) * 2.0, rng.randf_range(-CLOUD_LIMIT, CLOUD_LIMIT))
		add_child(mi)
		clouds.append(mi)


func _update_waves(delta: float) -> void:
	if game_over or not Game.has_axe or Net.is_client():
		Game.set_wave_text("")
		return
	if Game.waves_done < 1:   # vor der ersten Welle (am ersten Tag) bleibt es ruhig
		Game.set_wave_text("")
		return
	if not is_night:   # tagsüber ist Ruhe (außer bei Wellen)
		Game.set_wave_text("")
		return
	if Game.rule("roam") <= 0.0:   # Spielregel: keine Streuner
		Game.set_wave_text("")
		return
	trickle_timer -= delta * 1.5 * Game.rule("roam")
	if trickle_timer <= 0:
		trickle_timer = rng.randf_range(TRICKLE_MIN, TRICKLE_MAX)
		if trickle_alive < TRICKLE_CAP:
			var a := rng.randf() * TAU
			for i in 1:
				var pool := ["orc", "orc", "rat", "rat"]
				if wave >= 2:
					pool += ["skeleton", "cultist", "orc_archer"]
				if wave >= 3:
					pool += ["dwarf", "spider"]
				if is_night:
					pool += ["wolf", "wolf", "wraith"]
				var kind: String = pool[rng.randi() % pool.size()]
				# Wölfe kommen im Rudel zu dritt
				for j in (3 if kind == "wolf" else 1):
					var e = _spawn_enemy(kind, _edge_pos(a + rng.randf_range(-0.2, 0.2)))
					e.killed.connect(func(_e): trickle_alive -= 1)
					trickle_alive += 1
	Game.set_wave_text("")   # keine Anzeige, wie viele Gegner kommen


## Gegner der Welle n: die Zusammensetzung wächst mit jeder Welle.
## Die ersten fünf Wellen sind fest geplant (steigen spürbar an), die fünfte ist der
## Häuptling mit großem Heer. Danach wächst die Welle nach Formel weiter.
const WAVE_PLAN := [
	{"orc": 4, "rat": 2},
	{"orc": 5, "rat": 2, "wolf": 3, "skeleton": 2, "orc_archer": 2, "cultist": 1, "ladder": 1},
	{"orc": 6, "dwarf": 2, "skeleton": 3, "spider": 2, "orc_archer": 2, "cultist": 2, "wolf": 3, "ram": 1, "ladder": 2},
	{"orc": 7, "dwarf": 3, "skeleton": 3, "spider": 2, "orc_archer": 3, "cultist": 2, "wolf": 4, "wraith": 2, "troll": 1, "ram": 1, "ladder": 2},
	{"orc": 10, "dwarf": 4, "skeleton": 4, "spider": 3, "orc_archer": 4, "cultist": 3, "wolf": 6, "wraith": 2, "troll": 2, "ram": 2, "ladder": 3, "chief": 1},
]
## Verstärkung, die bei Häuptlingswellen nachrückt (aus einer anderen Richtung).
const REINFORCE := {"wolf": 4, "orc_archer": 3, "troll": 1, "ram": 1, "cultist": 2}
const REINFORCE_DELAY := 50.0


## Schwerer als normal: 40 % mehr Fußvolk in jeder Welle (Häuptling, Rammböcke und Leiterträger nicht).
func _wave_kinds(n: int) -> Array:
	var kinds := _wave_kinds_base(n)
	var foot := kinds.filter(func(k): return k not in ["chief", "dark_knight", "ram", "ladder"])
	# Spielregel Gegneranzahl: das Fußvolk wächst oder schrumpft (Häuptling, Rammböcke, Leiterträger bleiben)
	var grow := 1.0 if n <= 1 else (1.2 if n == 2 else 1.4)   # die ersten Wellen sind gnädiger
	var want := roundi(foot.size() * grow * Game.rule("count"))
	var extra := want - foot.size()
	if extra >= 0:
		for i in extra:
			kinds.append(foot[i % foot.size()])
	else:
		for i in -extra:
			kinds.erase(foot[foot.size() - 1 - (i % foot.size())])
	return kinds


func _wave_kinds_base(n: int) -> Array:
	var kinds := []
	if n <= WAVE_PLAN.size():
		for k in WAVE_PLAN[n - 1]:
			for i in WAVE_PLAN[n - 1][k]:
				kinds.append(k)
		return kinds
	for i in 5 + n:
		kinds.append("orc")
	for i in 1 + int(n / 2.0):
		kinds.append("rat")
	for i in maxi(0, n - 2):
		kinds.append("dwarf")
	for i in int(n / 2.0) + 1:
		kinds.append("skeleton")
	for i in int((n + 1) / 2.0):
		kinds.append("cultist")
	for i in int(n / 2.0) + 1:
		kinds.append("orc_archer")
	for i in n:
		kinds.append("wolf")
	for i in int((n - 1) / 2.0):
		kinds.append("spider")
	for i in int((n - 1) / 3.0):
		kinds.append("wraith")
	for i in int((n - 2) / 2.0):
		kinds.append("troll")
	for i in int((n - 1) / 2.0):
		kinds.append("ram")
	for i in 1 + int(n / 3.0):   # Leiterträger
		kinds.append("ladder")
	if n % 10 == 0:   # alle 10 Wellen führt der Schwarze Ritter an
		kinds.append("dark_knight")
	elif n % 5 == 0:   # sonst alle 5 Wellen ein Ork-Häuptling
		kinds.append("chief")
	else:   # später hat jede Welle einen Schwerpunkt: ein paar mehr von einer Art
		for i in 2 + int(n / 4.0):
			kinds.append(_wave_focus(n))
	return kinds


## Wellengegner sind zäher als normal: Welle 1 normal, Welle 2 +10 %, dann +25 %, ab Welle 4 je Welle noch +10 %.
func wave_hp_mult(n: int) -> float:
	if n <= 1:
		return 1.0
	if n == 2:
		return 1.1
	return 1.25 + 0.1 * maxi(0, n - 3)


## Schwerpunkt-Gegner ab Welle 6 (reihum, damit die Wellen verschieden sind).
const WAVE_FOCUS := ["skeleton", "wolf", "spider", "wraith", "dwarf", "troll", "cultist", "orc_archer"]


func _wave_focus(n: int) -> String:
	return WAVE_FOCUS[(n - 6) % WAVE_FOCUS.size()]


## Wellen heißen nach ihrem gefährlichsten Gegner (statt Welle 1, 2, ...).
const WAVE_NAMES := [["dark_knight", "Ritterwelle"], ["chief", "Häuptlingswelle"], ["troll", "Trollwelle"], ["wraith", "Geisterwelle"],
	["spider", "Spinnenwelle"], ["dwarf", "Zwergenwelle"], ["wolf", "Wolfswelle"], ["orc", "Orkwelle"]]

const FOCUS_NAMES := {"skeleton": "Skelettwelle", "wolf": "Wolfswelle", "spider": "Spinnenwelle", "wraith": "Geisterwelle",
	"dwarf": "Zwergenwelle", "troll": "Trollwelle", "cultist": "Kultistenwelle", "orc_archer": "Bogenschützenwelle"}


func wave_name(n: int) -> String:
	if n > 5 and n % 5 != 0:
		return FOCUS_NAMES[_wave_focus(n)]
	var kinds := _wave_kinds(n)
	for wn in WAVE_NAMES:
		if wn[0] in kinds:
			return wn[1]
	return "Welle"


func _start_wave() -> void:
	wave += 1
	var kinds := _wave_kinds(wave)
	var boss := wave % 5 == 0
	Game.announce("Mitternacht! Die %s greift das Lager an!%s" % [wave_name(wave), "
Ein ORK-HÄUPTLING führt sie an!" if boss else ""])
	Sfx.ui("horn", -2.0)
	var a0 := next_angle()
	next_wave_angle = -1.0
	Game.wave_dir = Vector3.INF
	# Taktik: ab Welle 3 aus zwei, ab Welle 6 aus drei Richtungen; jede Gruppe sammelt sich erst
	var groups := 1 if wave < 3 else (2 if wave < 6 else 3)
	var angles := [a0]
	for g in range(1, groups):
		angles.append(a0 + (TAU / groups) * g + rng.randf_range(-0.3, 0.3))
	var until := Time.get_ticks_msec() / 1000.0 + 32.0
	var gi := 0
	for kind in kinds:
		var ga: float = angles[gi % groups]
		gi += 1
		var e = _wave_spawn(kind, _edge_pos(ga + rng.randf_range(-0.35, 0.35)))
		if e and not STATS_RAM.has(kind):
			var rp := Vector3(cos(ga) * 52.0 + rng.randf_range(-5, 5), 0, sin(ga) * 52.0 + rng.randf_range(-5, 5))
			rp.y = h_at(floori(rp.x), floori(rp.z)) + 0.5
			e.rally = rp
			e.rally_until = until
	if groups > 1:
		var names := []
		for ga in angles:
			var dg := fposmod(rad_to_deg(atan2(cos(ga), -sin(ga))), 360.0)
			names.append(DIR_NAMES[int(round(dg / 45.0)) % 8])
		Game.announce("Sie kommen aus %s!" % " und ".join(PackedStringArray(names)))
	if boss:   # Häuptlingswelle: Verstärkung fällt später von der Seite ein
		var a1 := a0 + (PI * 0.6 if rng.randf() < 0.5 else -PI * 0.6)
		var n := 0
		for k in REINFORCE:
			n += REINFORCE[k]
		wave_alive += n   # schon mitzählen, damit die Welle nicht vorher als besiegt gilt
		var w := wave
		get_tree().create_timer(REINFORCE_DELAY).timeout.connect(func():
			if game_over or wave != w:
				return
			var deg := fposmod(rad_to_deg(atan2(cos(a1), -sin(a1))), 360.0)
			Game.announce("Verstärkung! Wölfe, Trolle und ein Rammbock\nfallen aus dem %s ein!" % DIR_NAMES[int(round(deg / 45.0)) % 8])
			Sfx.ui("horn", 0.0)
			for k in REINFORCE:
				for i in REINFORCE[k]:
					wave_alive -= 1
					_wave_spawn(k, _edge_pos(a1 + rng.randf_range(-0.4, 0.4))))


const STATS_RAM := {"ram": true}


## Bossmusik: ein lebender Boss in der Nähe, der kämpft (Welle oder aufgeweckter Burgherr).
func _boss_fight() -> bool:
	if player == null:
		return false
	for b in get_tree().get_nodes_in_group("bosses"):
		if is_instance_valid(b) and b.hp > 0 and (not b.guard or b.alerted or b.boss_phase > 1) \
				and b.global_position.distance_to(player.global_position) < 80.0:
			return true
	return false


func _wave_spawn(kind: String, pos: Vector3) -> Node:
	var e = _spawn_enemy(kind, pos)
	var m := wave_hp_mult(wave)
	if m > 1.0:
		e.hp *= m
		e.set_meta("max_hp", e.hp)
	e.killed.connect(_on_wave_enemy_killed)
	wave_alive += 1
	return e


## Richtung der nächsten Welle (einmal ausgewürfelt, damit der Wachturm sie vorher kennt).
func next_angle() -> float:
	if next_wave_angle < 0.0:
		next_wave_angle = rng.randf() * TAU
	return next_wave_angle


const DIR_NAMES := ["Norden", "Nordosten", "Osten", "Südosten", "Süden", "Südwesten", "Westen", "Nordwesten"]


## Wachturm: zwei Stunden vor Mitternacht läutet die Glocke und verrät die Richtung.
func _ring_bell() -> void:
	var towers := get_tree().get_nodes_in_group("watchtowers")
	if towers.is_empty():
		return
	var a := next_angle()
	var p := Vector3(cos(a), 0, sin(a)) * 105.0
	Game.wave_dir = p
	var deg := fposmod(rad_to_deg(atan2(p.x, -p.z)), 360.0)
	var dn: String = DIR_NAMES[int(round(deg / 45.0)) % 8]
	Game.announce("Die Glocke läutet!
Die %s kommt um Mitternacht aus dem %s." % [wave_name(wave + 1), dn])
	Sfx.ui("bell", -4.0)
	for t in towers:
		var b: Node3D = t.get_node_or_null("Bell")
		if b:
			var tw := t.create_tween().set_loops(6)
			tw.tween_property(b, "rotation:z", 0.5, 0.18)
			tw.tween_property(b, "rotation:z", -0.5, 0.36)
			tw.tween_property(b, "rotation:z", 0.0, 0.18)


func _on_wave_enemy_killed(_e: Node) -> void:
	wave_alive -= 1
	if wave_alive <= 0 and not game_over:
		var gold := roundi((40 + wave * 2) * Game.rule("gold"))   # Wellenlohn: zusammen mit den Abschüssen etwa 50–120 Gold je Nacht
		if not Net.is_client():   # nur einmal auszahlen (vom Host) – in die gemeinsame Kasse, egal wie viele mitspielen
			Game.add_money(gold)
		Game.waves_done = maxi(Game.waves_done, wave)
		Sfx.ui("victory", -3.0)
		Game.announce("%s abgewehrt! +%d Gold" % [wave_name(wave), gold])


## Fällt auch nur ein Bewohner, ist das Spiel verloren.
func _on_inhabitant_died(npc: Node) -> void:
	if game_over or Net.is_client():   # Mitspieler: über Sieg und Niederlage entscheidet der Host
		return
	game_over = true
	var ws := end_stats()
	net_send("gameover", [npc.npc_name, ws])
	_show_end(npc.npc_name, ws)


## Werte für die Übersicht am Spielende (gemeinsam für alle Spieler).
func end_stats() -> Dictionary:
	return {"Tage überlebt": day_count, "Wellen abgewehrt": Game.waves_done, "Gegner besiegt": kill_count,
		"Burgen erobert": castles_won.size(), "Arbeiter": get_tree().get_nodes_in_group("workers").size(), "Gold": Game.money}


func _show_end(who: String, ws: Dictionary) -> void:
	game_over = true
	Game.announce("%s ist gefallen!\nDas Lager ist verloren..." % who)
	if player and player.hud:
		player.hud.show_end("Das Lager ist verloren", ws, _end_continue)
		player.hud.add_end_row(Net.my_name if Net.active else "Du", Game.stats)
		# gleich zuschauen; die Übersicht kommt mit Enter
		player.game_ended = true
		player.start_spectating(-1.0, false)
		player.hud.toggle_end()
	Net.share_stats()


func _end_continue() -> void:
	Game.reset()
	if Net.active:   # Mehrspieler: alle zurück ins Hauptmenü
		Net.leave()
		Net.leave_reason = "Das Lager ist verloren."
		get_tree().change_scene_to_file("res://menu.tscn")
		return
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- Dungeons
## Zwei Gewölbe unter der Erde: der Kultistentempel und die Zwergenmine. Eine Treppe führt hinab,
## dahinter vier Räume in einer Reihe, getrennt durch verschlossene Türen. Den Schlüssel zur nächsten
## Tür findet man im Raum davor (bei einem Gegner oder in einer Truhe). Im letzten Raum wartet ein Boss.
## Lage: u = Schritte vom ersten Raum weg in die Tiefe (Treppe bei u < 0), v = seitlich (-4..4 im Raum).
const DG_DEPTH := 6          # Boden liegt so tief unter dem Gelände
const DG_ROOM := 9           # Raumlänge (u) – Breite ist immer 9 (v -4..4)
const DG_ROOMS := 4
const DG_RAMP := 9           # Treppe: u -9..-1
const DG_LEN := DG_ROOMS * (DG_ROOM + 1) - 1   # letzte Wandreihe (u = 39)
const DG_INFO := {
	"temple": {"name": "Kultistentempel", "floor": Tex.COBBLE, "keys": ["key_t1", "key_t2", "key_t3"], "flame": Color(0.7, 0.3, 1.0)},
	"dwarf": {"name": "Zwergenmine", "floor": Tex.GRAVEL, "keys": ["key_d1", "key_d2", "key_d3"], "flame": Color(1.0, 0.6, 0.25)},
}
var dungeons: Array = []
var dungeon_doors: Array = []   # Reihenfolge gleich bei allen Spielern (Mehrspieler, Spielstand)


## Plätze suchen (eigener Zufall: die übrige Welt bleibt bei gleichem Seed gleich).
func _plan_dungeons() -> void:
	var dr := RandomNumberGenerator.new()
	dr.seed = world_seed + 4111
	for kind in ["dwarf", "temple"]:
		var ring := Vector2(95.0, 150.0) if kind == "dwarf" else Vector2(125.0, 185.0)
		var best := {}
		for t in 300:
			var a := dr.randf() * TAU
			var r := dr.randf_range(ring.x, ring.y)
			var p := Vector2(cos(a), sin(a)) * r
			# Eingang zeigt zum Lager, die Räume reichen nach außen
			var fwd := Vector2i(signi(roundi(p.x)), 0) if absf(p.x) >= absf(p.y) else Vector2i(0, signi(roundi(p.y)))
			var origin := Vector2i(roundi(p.x), roundi(p.y))
			var d := {"kind": kind, "origin": origin, "fwd": fwd, "side": Vector2i(-fwd.y, fwd.x), "name": DG_INFO[kind].name}
			var mid := Vector2(origin + fwd * 15)
			if mid.length() > HALF - 30 or Vector2(origin).length() < 80.0:
				continue
			if _dg_clear(d, mid):
				best = d
				break
		if not best.is_empty():
			best.center = best.origin + best.fwd * 15   # für Karte und Abstände
			dungeons.append(best)


func _dg_clear(d: Dictionary, mid: Vector2) -> bool:
	for o in ruins + caves + camps + lakes + dungeons:
		var extra: float = castle_style(o).r + 12.0 if o in caves else (CAMP_RING + 8.0 if o in camps else (o.get("r", 0.0) + 10.0 if o in lakes else 14.0))
		if Vector2(o.center).distance_to(mid) < 26.0 + extra:
			return false
	for m in mines:
		if Vector2(m.start).distance_to(mid) < 60.0:
			return false
	for ps in pitch_spots:
		if Vector2(ps.center).distance_to(mid) < 45.0:
			return false
	return true


func _dg_local(d: Dictionary, x: int, z: int) -> Vector2i:
	var rx: int = x - d.origin.x
	var rz: int = z - d.origin.y
	return Vector2i(rx * d.fwd.x + rz * d.fwd.y, rx * d.side.x + rz * d.side.y)


## Weltposition (Mitte der Zelle u, v) in Höhe y; u, v dürfen auch Bruchteile sein.
func _dg_pos(d: Dictionary, u: float, v: float, y: float) -> Vector3:
	return Vector3(d.origin.x + 0.5 + d.fwd.x * u + d.side.x * v, y, d.origin.y + 0.5 + d.fwd.y * u + d.side.y * v)


func _dg_type(u: int, v: int) -> String:
	if u >= -DG_RAMP and u <= -1 and absi(v) <= 1:
		return "ramp"
	if u < 0 or u >= DG_LEN or absi(v) > 4:
		return ""
	if u % (DG_ROOM + 1) == DG_ROOM:
		return "door" if absi(v) <= 1 else ""
	return "room"


## Zelle in einem Dungeon: {"d", "t" (room/door/ramp/wall), "u", "v"} oder {}.
func dungeon_cell(x: int, z: int) -> Dictionary:
	for d in dungeons:
		var l := _dg_local(d, x, z)
		if l.x < -DG_RAMP - 1 or l.x > DG_LEN or absi(l.y) > 5:
			continue
		var t := _dg_type(l.x, l.y)
		return {"d": d, "t": t if t != "" else "wall", "u": l.x, "v": l.y}
	return {}


## Steht der Punkt unten in einem Gewölbe (unter der Decke)? Dann den Dungeon, sonst {}.
func in_dungeon(p: Vector3) -> Dictionary:
	var c := dungeon_cell(floori(p.x), floori(p.z))
	if not c.is_empty() and c.t in ["room", "door"] and p.y < c.d.h - 2.2:
		return c.d
	return {}


## Gelände: Räume und Treppe ausgehoben, drumherum eben auf Eingangshöhe.
func _dungeon_height(x: int, z: int, h: float) -> float:
	for d in dungeons:
		var l := _dg_local(d, x, z)
		var du := maxi(maxi(-DG_RAMP - 1 - l.x, l.x - DG_LEN), 0)
		var dv := maxi(absi(l.y) - 5, 0)
		var dist := Vector2(du, dv).length()
		if dist > 10.0:
			continue
		var t := _dg_type(l.x, l.y)
		if t == "room" or t == "door":
			if d.kind == "dwarf" and l.x >= 23 and l.x <= 25 and l.y != 0:
				return d.h - DG_DEPTH - 1   # Lavagraben
			return d.h - DG_DEPTH
		if t == "ramp":
			return d.h - roundi((l.x + DG_RAMP + 1) * DG_DEPTH / float(DG_RAMP + 1))
		if dist <= 3.0:
			return d.h
		return lerpf(d.h, h, (dist - 3.0) / 7.0)
	return h


## Wandkachel im Dungeon: Tempel aus Ziegeln (unten bemoost), Mine aus Fels mit Erzadern.
func _dg_wall_tex(d: Dictionary, x: int, y: int, z: int) -> int:
	var k := _hash01(x, y, z)
	if d.kind == "temple":
		if y <= d.h - DG_DEPTH or k < 0.18:
			return Tex.MOSSY_STONE
		return Tex.CRACKED_BRICK
	if k < 0.07:
		return Tex.IRON_ORE
	if k < 0.13:
		return Tex.COPPER_ORE
	if k < 0.2:
		return Tex.GRAVEL
	return Tex.CAVE_STONE


func _wall_tex(dgc: Dictionary, x: int, y: int, z: int, h: int, mm: Dictionary) -> int:
	if not dgc.is_empty():
		return _dg_wall_tex(dgc.d, x, y, z)
	return _side_tex(x, y, z, h, mm)


func _make_dungeons() -> void:
	for i in dungeons.size():
		var d: Dictionary = dungeons[i]
		d.idx = i
		_dg_roof(d)
		_dg_entrance(d)
		for r in DG_ROOMS:
			_dg_room(d, r)
		for r in DG_ROOMS - 1:
			_dg_door(d, r)


## Decke über Räumen und Türen: unten Gewölbe, oben Gras (von außen sieht man nur Wiese).
func _dg_roof(d: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: float = d.h
	var low: float = d.h - 2
	var ceil_tex: int = Tex.CRACKED_BRICK if d.kind == "temple" else Tex.CAVE_STONE
	for u in range(0, DG_LEN):
		for v in range(-4, 5):
			var t := _dg_type(u, v)
			if t != "room" and t != "door":
				continue
			var a := _dg_pos(d, u - 0.5, v - 0.5, 0)
			var b := _dg_pos(d, u + 0.5, v - 0.5, 0)
			var c := _dg_pos(d, u + 0.5, v + 0.5, 0)
			var e := _dg_pos(d, u - 0.5, v + 0.5, 0)
			var w := _dg_pos(d, u, v, 0)
			_quad(st, Vector3(a.x, top, a.z), Vector3(b.x, top, b.z), Vector3(c.x, top, c.z), Vector3(e.x, top, e.z), Vector3.UP, _grey(floori(w.x), 0, floori(w.z), 0.0), Tex.GRASS_TOP)
			_quad(st, Vector3(a.x, low, a.z), Vector3(e.x, low, e.z), Vector3(c.x, low, c.z), Vector3(b.x, low, b.z), Vector3.DOWN, _grey(floori(w.x), 1, floori(w.z), 0.35), ceil_tex)
			if u == 0 and absi(v) <= 1:   # Sturz über dem Eingang (zur Treppe hin)
				_quad(st, Vector3(a.x, low, a.z), Vector3(a.x, top, a.z), Vector3(e.x, top, e.z), Vector3(e.x, low, e.z), Vector3(-d.fwd.x, 0, -d.fwd.y), _grey(floori(w.x), 2, floori(w.z), 0.1), ceil_tex)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _block_material()
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)


func _dg_floor(d: Dictionary) -> float:
	return d.h - DG_DEPTH


## Wandfackel an der Seitenwand (v = ±4.4), Flamme in der Farbe des Dungeons.
func _dg_torch(d: Dictionary, u: float, v: float, y_off := 2.3) -> void:
	var p := _dg_pos(d, u, v, _dg_floor(d) + y_off)
	_torch_light(p, DG_INFO[d.kind].flame, 9.0)


func _dg_part(d: Dictionary, size: Vector3, col: Color, u: float, v: float, y: float, along := true) -> MeshInstance3D:
	# along: Länge (size.x) zeigt in Tiefenrichtung, sonst quer
	var mi := _part_box(Vector3(size.z, size.y, size.x) if along == (d.fwd.x == 0) else size, col, _dg_pos(d, u, v, y))
	add_child(mi)
	return mi


func _dg_glow(d: Dictionary, size: Vector3, col: Color, u: float, v: float, y: float) -> void:
	add_child(_mesh_box(size, _glow_mat(col), _dg_pos(d, u, v, y)))


## Eingang oben: Tempel mit Säulen, Sturz und Feuerschalen; Mine mit Holzrahmen, Lore und Erzhaufen.
func _dg_entrance(d: Dictionary) -> void:
	var top: float = d.h
	var u0 := -DG_RAMP - 1.0
	if d.kind == "temple":
		var stone := Color(0.32, 0.3, 0.33)
		for sv in [-2.0, 2.0]:
			_dg_part(d, Vector3(0.9, 4.2, 0.9), stone, u0, sv, top + 2.1)
			_dg_part(d, Vector3(1.2, 0.4, 1.2), stone.darkened(0.2), u0, sv, top + 0.2)
			_dg_part(d, Vector3(1.2, 0.4, 1.2), stone.darkened(0.2), u0, sv, top + 4.2)
			# violettes Banner
			_dg_part(d, Vector3(0.08, 2.2, 0.7), Color(0.35, 0.1, 0.45), u0 - 0.5, sv, top + 2.6)
			_torch_light(_dg_pos(d, u0 - 1.2, sv * 1.6, top + 1.1), DG_INFO[d.kind].flame, 8.0)
			_dg_part(d, Vector3(0.3, 1.0, 0.3), stone.darkened(0.3), u0 - 1.2, sv * 1.6, top + 0.5)
		_dg_part(d, Vector3(5.6, 0.7, 1.3), stone.darkened(0.1), u0, 0.0, top + 4.6, false)
		# Obelisken an den Ecken über dem Gewölbe
		for corner in [Vector2(2, -5.5), Vector2(2, 5.5), Vector2(DG_LEN - 1, -5.5), Vector2(DG_LEN - 1, 5.5)]:
			_dg_part(d, Vector3(0.8, 3.5, 0.8), Color(0.18, 0.16, 0.2), corner.x, corner.y, top + 1.75)
			_dg_glow(d, Vector3(0.3, 0.3, 0.3), Color(0.7, 0.3, 1.0), corner.x, corner.y, top + 3.7)
	else:
		var wood := Color(0.38, 0.26, 0.14)
		for sv in [-1.7, 1.7]:
			_dg_part(d, Vector3(0.35, 3.4, 0.35), wood, u0, sv, top + 1.7)
			_dg_part(d, Vector3(0.35, 3.4, 0.35), wood, -1.0, sv, _dg_floor(d) + 1.7)
		_dg_part(d, Vector3(4.2, 0.45, 0.45), wood.darkened(0.15), u0, 0.0, top + 3.4, false)
		# Lore mit Erz neben dem Eingang
		var cart_u := u0 - 1.5
		_dg_part(d, Vector3(1.4, 0.7, 0.9), Color(0.3, 0.3, 0.32), cart_u, 3.2, top + 0.6)
		_dg_part(d, Vector3(1.2, 0.3, 0.7), Color(0.45, 0.35, 0.3), cart_u, 3.2, top + 1.0)
		for wu in [-0.45, 0.45]:
			for wv in [-0.5, 0.5]:
				_dg_part(d, Vector3(0.3, 0.3, 0.1), Color(0.15, 0.15, 0.15), cart_u + wu, 3.2 + wv, top + 0.2)
		for k in 5:
			_dg_part(d, Vector3(0.5, 0.4, 0.5), Color(0.4, 0.38, 0.36).lerp(Color(0.6, 0.4, 0.25), float(k % 2)), u0 - 1.0 + k * 0.4, -3.3 + (k % 2) * 0.5, top + 0.2 + (k % 3) * 0.15)
		_torch_light(_dg_pos(d, u0, -1.7, top + 3.0), DG_INFO[d.kind].flame, 8.0)
		_torch_light(_dg_pos(d, u0, 1.7, top + 3.0), DG_INFO[d.kind].flame, 8.0)
	# Treppe hinab: Fackeln an den Wänden
	for sv in [-1.45, 1.45]:
		_torch_light(_dg_pos(d, -5.0, sv, d.h - 3 + 1.6), DG_INFO[d.kind].flame, 8.0)


## Ein Raum: Einrichtung, Fackeln, Gegner, Schlüssel bzw. Boss.
func _dg_room(d: Dictionary, r: int) -> void:
	var u0 := r * (DG_ROOM + 1)       # erste Zelle des Raums
	var um := u0 + 4.0                # Mitte
	var f := _dg_floor(d)
	for tu in [u0 + 1.0, u0 + 7.0]:
		_dg_torch(d, tu, -4.35)
		_dg_torch(d, tu, 4.35)
	var keys: Array = DG_INFO[d.kind].keys
	if d.kind == "temple":
		_dg_temple_room(d, r, u0, um, f)
	else:
		_dg_mine_room(d, r, u0, um, f)
	# Wachen
	var crews := {
		"temple": [["cultist", "cultist", "skeleton", "skeleton"], ["skeleton", "skeleton", "skeleton", "wraith"], ["cultist", "cultist", "cultist", "wraith", "wraith"], []],
		"dwarf": [["dwarf", "dwarf", "spider", "spider"], ["dwarf", "dwarf", "dwarf", "troll"], ["dwarf", "dwarf", "spider", "spider", "spider"], []],
	}
	var crew: Array = crews[d.kind][r]
	for i in crew.size():
		var g = _guard_at(crew[i], _dg_pos(d, u0 + 2.0 + (i % 3) * 2.5, -2.5 + (i % 2) * 5.0, f + 0.3))
		g.home = _dg_pos(d, um, 0, f)
		g.aggro_range = 9.0
		g.set_meta("dungeon", d.idx)
	# Schlüssel: Raum 1 und 3 trägt ein Anführer, Raum 2 liegt er in einer Truhe
	if r == 0 or r == 2:
		var lead_kind := "cultist" if d.kind == "temple" else "dwarf"
		var title := ("Torwächter" if r == 0 else "Ritualmeister") if d.kind == "temple" else ("Vorarbeiter" if r == 0 else "Schmiedemeister")
		var lead = _guard_at(lead_kind, _dg_pos(d, um + 2.0, 0, f + 0.3))
		lead.home = _dg_pos(d, um, 0, f)
		lead.aggro_range = 9.0
		lead.set_meta("dungeon", d.idx)
		lead.make_dungeon_boss(title, 3.0, 1.3, 1.15, false)
		lead.set_meta("drops", {keys[r]: 1, "gold": 6})
	elif r == 1:
		_make_chest(_dg_pos(d, u0 + 7.6, 3.4, f), {keys[1]: 1, "gold": 10}, "")
	else:   # letzter Raum: Boss und Schatz
		var boss_kind := "wraith" if d.kind == "temple" else "dwarf"
		var boss = _guard_at(boss_kind, _dg_pos(d, um + 1.0, 0, f + 0.3))
		boss.home = _dg_pos(d, um, 0, f)
		boss.aggro_range = 12.0
		boss.set_meta("dungeon", d.idx)
		if d.kind == "temple":
			boss.make_dungeon_boss("Hohepriester", 12.0, 2.0, 1.5)
			boss.set_meta("drops", {"ring_life": 1})
		else:
			boss.make_dungeon_boss("Zwergenkönig", 12.0, 2.0, 1.7)
			boss.set_meta("drops", {"ring_strength": 1})
		boss.set_meta("dungeon_boss", d.idx)
		var loot := {"gold": 90, "iron": 14, "copper_bar": 8} if d.kind == "temple" else {"gold": 90, "iron": 24, "copper_bar": 12, "stone": 30}
		_make_chest(_dg_pos(d, u0 + DG_ROOM - 1.0, 3.0, f), loot, "")


func _dg_temple_room(d: Dictionary, r: int, u0: int, um: float, f: float) -> void:
	var stone := Color(0.3, 0.28, 0.31)
	# Säulenreihen
	for pu in [u0 + 1.5, u0 + 4.0, u0 + 6.5]:
		for pv in [-3.0, 3.0]:
			_dg_part(d, Vector3(0.7, 4.0, 0.7), stone, pu, pv, f + 2.0)
			_dg_part(d, Vector3(0.95, 0.3, 0.95), stone.darkened(0.25), pu, pv, f + 0.15)
	# violetter Teppich in der Mitte
	_dg_part(d, Vector3(DG_ROOM - 0.4, 0.04, 2.0), Color(0.32, 0.08, 0.4), um, 0, f + 0.02)
	_dg_part(d, Vector3(DG_ROOM - 0.4, 0.05, 0.15), Color(0.75, 0.6, 0.25), um, -1.0, f + 0.03)
	_dg_part(d, Vector3(DG_ROOM - 0.4, 0.05, 0.15), Color(0.75, 0.6, 0.25), um, 1.0, f + 0.03)
	match r:
		1:   # Gruft: Sarkophage
			for su in [u0 + 2.5, u0 + 5.5]:
				for sv in [-3.6, 3.6]:
					_dg_part(d, Vector3(2.0, 0.8, 0.9), stone.lightened(0.1), su, sv, f + 0.4)
					_dg_part(d, Vector3(2.1, 0.15, 1.0), stone.darkened(0.2), su, sv, f + 0.85)
		2:   # Ritualkammer: leuchtender Runenkreis
			for k in 10:
				var a := k * TAU / 10.0
				_dg_glow(d, Vector3(0.5, 0.03, 0.12), Color(0.7, 0.25, 1.0), um + cos(a) * 2.2, sin(a) * 2.2, f + 0.04)
			for k in 5:
				var a := k * TAU / 5.0
				_dg_part(d, Vector3(0.12, 0.35, 0.12), Color(0.9, 0.85, 0.7), um + cos(a) * 2.8, sin(a) * 2.8, f + 0.18)
				_dg_glow(d, Vector3(0.06, 0.1, 0.06), Color(1, 0.7, 0.3), um + cos(a) * 2.8, sin(a) * 2.8, f + 0.42)
		3:   # Altarraum: Altar mit Kristall, Feuerschalen
			_dg_part(d, Vector3(1.4, 1.0, 3.0), stone.lightened(0.05), u0 + DG_ROOM - 2.2, 0, f + 0.5)
			_dg_part(d, Vector3(1.6, 0.15, 3.2), Color(0.32, 0.08, 0.4), u0 + DG_ROOM - 2.2, 0, f + 1.05)
			_dg_glow(d, Vector3(0.35, 0.8, 0.35), Color(0.75, 0.3, 1.0), u0 + DG_ROOM - 2.2, 0, f + 1.55)
			var lt := OmniLight3D.new()
			lt.light_color = Color(0.7, 0.3, 1.0)
			lt.light_energy = 2.0
			lt.omni_range = 7.0
			lt.position = _dg_pos(d, u0 + DG_ROOM - 2.2, 0, f + 2.0)
			add_child(lt)
			for bv in [-2.5, 2.5]:
				_dg_part(d, Vector3(0.25, 1.1, 0.25), Color(0.2, 0.2, 0.2), u0 + 2.0, bv, f + 0.55)
				_torch_light(_dg_pos(d, u0 + 2.0, bv, f + 1.2), DG_INFO.temple.flame, 7.0)


func _dg_mine_room(d: Dictionary, r: int, u0: int, um: float, f: float) -> void:
	var wood := Color(0.36, 0.24, 0.12)
	# Stützbalken: Pfosten an den Wänden, Querbalken unter der Decke
	for bu in [u0 + 0.6, u0 + 4.0, u0 + 7.4]:
		for bv in [-4.25, 4.25]:
			_dg_part(d, Vector3(0.3, 4.0, 0.3), wood, bu, bv, f + 2.0)
		_dg_part(d, Vector3(8.8, 0.35, 0.35), wood.darkened(0.15), bu, 0, f + 3.8, false)
	# Gleise in der Mitte mit Schwellen
	for rv in [-0.45, 0.45]:
		_dg_part(d, Vector3(DG_ROOM, 0.06, 0.07), Color(0.45, 0.42, 0.4), um, rv, f + 0.1)
	for k in 9:
		_dg_part(d, Vector3(0.22, 0.06, 1.3), wood.darkened(0.3), u0 + 0.5 + k, 0, f + 0.04)
	# Erzadern zum Abbauen an den Wänden
	for k in 3:
		var side := -4 if k % 2 == 0 else 4
		var cell := _dg_pos(d, u0 + 1.5 + k * 2.5, side, f)
		_rock_cube(_block_material(), floori(cell.x), roundi(f), floori(cell.z), true, k == 1)
	match r:
		1:   # Lore mit Erz, darin der Schlüssel liegt in der Truhe daneben
			_dg_part(d, Vector3(1.4, 0.7, 0.9), Color(0.3, 0.3, 0.32), um, 0, f + 0.45)
			_dg_part(d, Vector3(1.2, 0.3, 0.7), Color(0.5, 0.35, 0.25), um, 0, f + 0.85)
		2:   # Lavagraben quer durch den Raum, schmale Brücke in der Mitte
			var lava_mat := ShaderMaterial.new()
			lava_mat.shader = preload("res://shaders/lava.gdshader")
			_dg_part(d, Vector3(3.0, 0.12, 1.0), wood, u0 + 4.0, 0, f + 0.06)   # Brücke
			for sv in [-1, 1]:
				var lm := _mesh_box(Vector3(3.0, 0.1, 4.0) if d.fwd.x != 0 else Vector3(4.0, 0.1, 3.0), lava_mat, _dg_pos(d, u0 + 4.0, sv * 2.5, f - 0.55))
				lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(lm)
			var area := Area3D.new()
			area.set_script(preload("res://scripts/lava.gd"))
			for sv in [-1, 1]:
				var cs := CollisionShape3D.new()
				var bx := BoxShape3D.new()
				bx.size = Vector3(2.9, 1.4, 3.8) if d.fwd.x != 0 else Vector3(3.8, 1.4, 2.9)
				cs.shape = bx
				cs.position = _dg_pos(d, u0 + 4.0, sv * 2.5, f - 0.2)
				area.add_child(cs)
			add_child(area)
			var lt := OmniLight3D.new()
			lt.light_color = Color(1, 0.4, 0.1)
			lt.light_energy = 2.2
			lt.omni_range = 8.0
			lt.position = _dg_pos(d, u0 + 4.0, 0, f + 1.0)
			add_child(lt)
		3:   # Schatzhalle: Goldhaufen
			for k in 6:
				_dg_part(d, Vector3(0.45, 0.25, 0.45), Color(0.95, 0.78, 0.25), u0 + DG_ROOM - 2.0 + (k % 3) * 0.4, -1.4 + (k / 3) * 2.8, f + 0.12)


## Verschlossene Tür zwischen Raum r und r+1: schweres Gitter (Tempel: dunkles Eisen mit Runen, Mine: Holz mit Eisenbändern).
func _dg_door(d: Dictionary, r: int) -> void:
	var u := r * (DG_ROOM + 1) + DG_ROOM
	var f := _dg_floor(d)
	var door := StaticBody3D.new()
	door.set_script(preload("res://scripts/dungeon_door.gd"))
	door.key_id = DG_INFO[d.kind].keys[r]
	door.idx = dungeon_doors.size()
	door.position = _dg_pos(d, u, 0, f)
	door.rotation.y = atan2(float(d.fwd.x), float(d.fwd.y))
	var leaf := Node3D.new()
	door.add_child(leaf)
	door.leaf = leaf
	var main_col := Color(0.18, 0.17, 0.19) if d.kind == "temple" else Color(0.4, 0.27, 0.14)
	var band := Color(0.3, 0.29, 0.3) if d.kind == "temple" else Color(0.22, 0.21, 0.2)
	leaf.add_child(_part_box(Vector3(3.0, 4.0, 0.25), main_col, Vector3(0, 2.0, 0)))
	for by in [0.6, 2.0, 3.4]:
		leaf.add_child(_part_box(Vector3(3.05, 0.18, 0.32), band, Vector3(0, by, 0)))
	for bx in [-1.0, 0.0, 1.0]:
		leaf.add_child(_part_box(Vector3(0.12, 4.0, 0.3), band.darkened(0.2), Vector3(bx, 2.0, 0)))
	# Schloss mit Farbe des Schlüssels
	var lock_col: Color = [Color(0.75, 0.5, 0.25), Color(0.8, 0.82, 0.86), Color(0.95, 0.78, 0.25)][r]
	leaf.add_child(_part_box(Vector3(0.4, 0.5, 0.4), lock_col, Vector3(0, 1.5, 0)))
	if d.kind == "temple":
		for k in 3:
			var g := _mesh_box(Vector3(0.12, 0.5, 0.05), _glow_mat(Color(0.7, 0.3, 1.0)), Vector3(-0.9 + k * 0.9, 2.7, 0.17))
			leaf.add_child(g)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 4.0, 0.5)
	cs.shape = box
	cs.position.y = 2.0
	door.add_child(cs)
	add_child(door)
	dungeon_doors.append(door)


## Boss eines Dungeons besiegt.
func dungeon_boss_down(i: int) -> void:
	if i < 0 or i >= dungeons.size():
		return
	dungeons[i].cleared = true
	Game.announce("%s ist bezwungen! Der Schatz gehört euch." % dungeons[i].name)
	Sfx.ui("levelup", 0.0)


## Erfolge freischalten, deren Bedingung jetzt erfüllt ist.
func _check_achievements() -> void:
	if game_over or player == null:
		return
	var st: Dictionary = Game.stats
	var done := {
		"tree1": st.get("trees", 0) >= 1, "trees25": st.get("trees", 0) >= 25, "stones25": st.get("stones", 0) >= 25,
		"built50": st.get("built", 0) >= 50, "wave1": Game.waves_done >= 1, "wave10": Game.waves_done >= 10,
		"kills100": kill_count >= 100, "rich": Game.money >= 1000, "week": day_count >= 8,
		"workers5": get_tree().get_nodes_in_group("workers").size() >= 5, "camp3": Game.camp_level >= 3,
		"castle": not castles_won.is_empty(),
		"doors": dungeon_doors.filter(func(o): return o.opened).size() >= 3,
	}
	for dg in dungeons:
		if dg.get("cleared", false):
			done[dg.kind] = true
	for id in done:
		if done[id] and not id in Game.achievements:
			Game.unlock_achievement(id)
			return   # höchstens einer auf einmal (sonst stapeln sich die Meldungen)
