extends Node3D
## Baut die Welt beim Start: Blockgelände, Bäume, Felsen, Sammelobjekte,
## Ruinen mit Truhen und Wächtern, Lagerfeuer mit Bewohnern, Licht/Himmel,
## Spieler, HUD, Bausystem und Gegnerwellen.

const SIZE := 672           # Weltgröße in Blöcken (SIZE x SIZE; vorher 528, ~1,3x)
const CHUNK := 48           # Gelände wird in CHUNK x CHUNK Stücken gebaut
const TREE_FAR := 115.0     # Baummodelle (viele Dreiecke): etwas früher ausblenden
const FAR := 140.0          # Bäume und Felsen weiter weg werden nicht gezeichnet
const HALF := SIZE / 2
const SPREAD := 1.45        # Bauwerke (Ruinen, Burgen, Lager, Höhlen, Dungeons) so viel weiter draußen
const CAMP_H := 4           # Bodenhöhe am Lager
const CAMP_FLAT := 9.0      # Radius der flachen Lagerfläche
const SAFE_ZONE := 5       # Schutzzone ums Totem: Zellen -5..4 in x und z, dort darf nichts gebaut werden (früher 7)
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
## hold = true: absichtlich weggeworfen, wird erst wieder angezogen, wenn man einmal weggegangen ist.
func drop_items(pos: Vector3, items: Dictionary, hold := false, wear := 0.0) -> void:   # wear: Abnutzung eines fallengelassenen Werkzeugs
	for id in items:
		var n: int = items[id]
		if n <= 0:
			continue
		_drop_seq += 1
		var uid := (multiplayer.get_unique_id() if Net.active else 1) * 1000000 + _drop_seq
		var a := randf() * TAU
		var vel := Vector3(cos(a) * randf_range(0.8, 2.0), randf_range(3.5, 5.0), sin(a) * randf_range(0.8, 2.0))
		_spawn_drop(uid, pos, id, n, vel, hold, wear)
		net_send("drop", [uid, pos, id, n, vel, wear])


## Inventar voll: was nicht mehr hineinpasst, fällt vor dem Spieler zu Boden.
func _on_inventory_full(id: String, amount: int) -> void:
	if player and is_instance_valid(player):
		drop_items(player.global_position + Vector3.UP, {id: amount})


func _spawn_drop(uid: int, pos: Vector3, id: String, n: int, vel: Vector3, hold := false, wear := 0.0, age := 0.0) -> void:
	var d := Node3D.new()
	d.set_script(DropScript)
	d.hold = hold
	d.uid = uid
	d.item = id
	d.amount = n
	d.wear = wear
	d.vel = vel
	d.age = age
	if age > 0.0:   # aus dem Spielstand: liegt schon
		d.landed = true
		d.ground_y = pos.y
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
	{"name": "Storage"},
	{"name": "Settlement", "need": {"hut": 3, "well": 1, "workers": 3}, "gold": 50},
	{"name": "Village", "need": {"hut": 6, "house": 2, "storage": 1, "food_storage": 1, "oven": 1, "workers": 6, "mood": 60}, "gold": 120},
	{"name": "Castle Village", "need": {"hut": 9, "big_house": 2, "workbench": 1, "watchtower": 1, "workers": 9, "mood": 70}, "gold": 250},
]
const CAMP_NEED_NAMES := {"hut": "Homes at the market", "house": "of these House or larger", "big_house": "of these Town House", "well": "Well at the market", "workers": "Workers", "storage": "Material Storage",
	"food_storage": "Food Storage", "oven": "Oven", "workbench": "Workbench", "watchtower": "Watchtower", "mood": "Ø happiness %"}
var camp_level := 1
var _camp_t := 0.0


## Fortschritt zur nächsten Stufe: [[Name, hat, braucht], ...] (leer = höchste Stufe).
func camp_progress() -> Array:
	if camp_level >= CAMP_LEVELS.size():
		return []
	var need: Dictionary = CAMP_LEVELS[camp_level].need
	var have := {}
	for s in get_tree().get_nodes_in_group("structures"):
		if s.hp > 0 and not s.is_queued_for_deletion() and (not (s.id in Game.HOUSE_BEDS or s.id == "well") or in_market(s.global_position)):   # Häuser und Brunnen zählen nur auf dem Marktplatz
			var sid: String = "hut" if s.id in Game.HOUSE_BEDS else s.id   # jede Wohnhaus-Stufe zählt als Hütte
			have[sid] = have.get(sid, 0) + 1
			if s.id in ["house", "big_house"]:
				have.house = have.get("house", 0) + 1
			if s.id == "big_house":
				have.big_house = have.get("big_house", 0) + 1
	var ws := crew().filter(func(w): return w.is_alive())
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
	Game.announce_all("Your camp is now a %s! +%d gold
The trader brings more and better workers.%s" % [CAMP_LEVELS[camp_level - 1].name, gold,
		{2: "
New: house – huts can be upgraded (E at the hut).
New: resource trader's stall for your market.", 3: "
New: town house for 4 workers.
New: arms dealer's stall for your market."}.get(camp_level, "")])
	Sfx.ui("levelup", 0.0)


func set_camp_level(lv: int) -> void:
	camp_level = clampi(lv, 1, CAMP_LEVELS.size())
	Game.camp_level = camp_level
	Game.camp_name = "%s (level %d)" % [CAMP_LEVELS[camp_level - 1].name, camp_level]
	if not Net.is_client():   # Häuser wachsen mit dem Lager: zuerst nur Hütten
		if camp_level >= 2:   # ab Siedlung: Wohnhaus (Hütten ausbauen)
			Game.unlock_blueprint("house")
			Game.unlock_blueprint("resource_stall")   # weitere Händler: hier je Dorfstatus ergänzen
		else:
			Game.blueprints.erase("house")   # alter Spielstand: bekam es zu früh
		if camp_level >= 3:   # ab Dorf: Stadthaus für 4 Arbeiter
			Game.unlock_blueprint("big_house")
			Game.unlock_blueprint("arms_stall")
		else:
			Game.blueprints.erase("big_house")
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
				get_tree().create_timer(i * 1.3, false).timeout.connect(func(): if is_instance_valid(t): Sfx.play("bell", t.global_position + Vector3.UP * 3.0, -3.0, 0.02, 0.5))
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
	DEAD_GRASS_TOP, DEAD_GRASS_SIDE, BARREN_TOP, BARREN_SIDE, TAR_SOIL, PLANKS, MOSSY_STONE, CRACKED_BRICK, COBBLE, BIRCH_BARK, NEEDLES,
	CUT_STONE, MOSS, LEAF_LITTER, PATH }
const TILES := 26
const TILE_PX := 16
var block_mat: ShaderMaterial
var tree_mat: ShaderMaterial   # wie block_mat, aber die Krone schwankt im Wind
# Wolken: blockige Haufen hoch oben, ziehen langsam vorbei
const CLOUD_H := 46.0
const CLOUD_CELL := 4.0
const CLOUD_SPEED := 1.5
const CLOUD_LIMIT := 420.0
var clouds: Array[Node3D] = []
var cloud_mat: StandardMaterial3D
var cloud_shader: ShaderMaterial

## Seit Dez 2026 ausgeblendet: das Totem (totem.gd) vergibt die Aufträge. true = Junge und alter Mann sitzen wieder am Feuer.
const OLD_FIGURES := false
## Einleitung (gekürzt): Junge 4 Aufträge, alter Mann die ersten 3 (INTRO_OLD_MAN). Danach gibt es Erfahrung (Game.intro_done).
const BOY_QUESTS := [
	{
		"intro": "Hello! Without a tool you won't get far here. Bring me 3 sticks and 2 pebbles, and I'll build you a hand axe!",
		"need": {"stick": 3, "pebble": 2},
		"reward": {"axe": true, "blueprint": "hand_axe"},
		"thanks": "Done! A hand axe – a pebble on a stick. With it you can fell trees and break stone, but only with effort, and it doesn't last long. I'll show you right away how to build one – for you or a worker.",
	},
	{
		"intro": "We need wood for the night. Fell a few trees and bring me 10 wood!",
		"need": {"wood": 10},
		"reward": {"gold": 15, "blueprint": ["bread", "baked_potato"]},
		"thanks": "Great, thanks! Here, 15 gold – and mom's recipes for bread and baked potatoes. Food heals you: take it in your hand and left click. Ask the old man, he knows a lot about building.",
	},
	{
		"intro": "The hand axe doesn't last long. Bring me 5 stone and 3 sticks, and I'll show you how to build stone tools.",
		"need": {"stone": 5, "stick": 3},
		"reward": {"blueprint": ["pickaxe", "axe"], "gold": 20},
		"thanks": "A sharp stone, tightly bound to the handle! You build the stone axe and stone pickaxe at the workbench – much stronger and more durable. The old man knows how to make a workbench.",
	},
	{
		"intro": "The cultists shoot from afar. We should shoot back! Bring me 6 wood and 5 sticks.",
		"need": {"wood": 6, "stick": 5},
		"reward": {"blueprint": ["bow", "arrows", "feather_arrows"]},
		"thanks": "That's how you build a bow and arrows! The bow at the workbench, arrows you can carve anywhere.",
	},
]
const INTRO_OLD_MAN := 3   # so viele Aufträge des alten Mannes gehören zur Einleitung
const OLD_MAN_QUESTS := [
	{
		"intro": "Hmm... a young warrior. Wisdom has its price. Bring me 6 wood and 2 sticks, and I'll teach you to carve a wooden sword.",
		"need": {"wood": 6, "stick": 2},
		"reward": {"blueprint": "sword"},
		"thanks": "Hard oak, well balanced. You'll find it in the build menu (F).",
		"requires_axe": true,
	},
	{
		"intro": "Bring me 8 wood, and I'll show you how to raise a palisade and ram spike stakes into the ground.",
		"need": {"wood": 8},
		"reward": {"blueprint": "palisade"},
		"thanks": "Sharp stakes, deep in the earth, close together. That stops the orcs. You can rotate them with R. And build a wooden gate: it lets you and your people through, but not the enemies. Spike stakes in front (sticks and pebbles) slow the attackers and wound them.",
	},
	{
		"intro": "Whoever wants tools needs a workbench. Bring me 10 wood and 4 stone, and I'll tell you how to make one.",
		"need": {"wood": 10, "stone": 4},
		"reward": {"blueprint": ["workbench", "oven"]},
		"thanks": "A solid top, four strong legs. At it you make pickaxe and bow. And take the plan for an oven: you cook in it. You smelt ore into bars in the forge.",
	},
	{
		"intro": "Out there are caves, iron ore glitters deep in the rock. But they are full of vermin. Bring me 4 iron bars – you smelt the ore in the forge – and I'll pay you well for them.",
		"need": {"iron": 4},
		"reward": {"gold": 80, "blueprint": "anvil"},   # Eisenwerkzeug gibt es nur am Forschungstisch
		"thanks": "Iron, hardened in fire! At the anvil it becomes tools – how to forge them, you find out at the research table. Come back to me when you have survived a few nights.",
		"merchant": true,
	},
	{
		"intro": "You survived two nights – not bad. But your skin is thin. Smelt me 4 copper bars and bring 4 hides, and I'll make you a breastplate.",
		"need": {"copper_bar": 4, "hide": 4},
		"reward": {"item": "copper_armor", "gold": 40},
		"thanks": "Copper riveted onto leather – wear it, it catches many a club blow. And listen: I have sent for an old friend, a scholar. He can research many things that even I don't know.",
		"requires_waves": 2,
		"scholar": true,
	},
	{
		"intro": "Wooden palisades burn, stones don't. Bring me 30 stone and 6 iron, and I'll show you a tower from which crossbows keep the orcs at a distance.",
		"need": {"stone": 30, "iron": 6},
		"reward": {"blueprint": "crossbow_tower"},
		"thanks": "Thick walls below, arrow slits above. The crossbow tower shoots by itself when it has bolts.",
		"requires_waves": 3,
	},
	{
		"intro": "My grandfather told of black pitch that wells up from the earth far out – almost at the edge of the world. Scoop me 6 pitch at a pitch spring, and I'll teach you the old castle lore.",
		"need": {"pitch": 6},
		"reward": {"blueprint": "pitch_nose"},
		"thanks": "Hot pitch from the wall – that has stopped whole armies! And ask the scholar about braziers: hold a drawn bow into the burning pitch and your arrow flies as fire.",
		"requires_waves": 3,
	},
	{
		"intro": "Soon a wave will come that we can't stop with arrows alone. An army marches on a full stomach: bring me 6 cooked meat, 4 bread and 10 feather arrows.",
		"need": {"cooked_meat": 6, "bread": 4, "feather_arrow": 10},
		"reward": {"blueprint": "catapult", "gold": 60},
		"thanks": "With that you are prepared. Here is the plan for a catapult – it hurls stone balls far over your walls.",
		"requires_waves": 4,
	},
	{
		"intro": "The orc chieftain has fallen ... but his tribe will return, stronger than ever. For the last secret I need 15 iron, 8 copper bars and 10 pitch.",
		"need": {"iron": 15, "copper_bar": 8, "pitch": 10},
		"reward": {"blueprint": "cannon", "gold": 250},
		"thanks": "Iron, cast around powder and fire – a cannon! I know nothing more. You are now the master of this camp.",
		"requires_waves": 5,
	},
]

var heights := PackedInt32Array()
var rng := RandomNumberGenerator.new()
const TOTEM_GLOW := Color(1.0, 0.74, 0.45)
var fire_light: OmniLight3D   # sanftes Nachtlicht des Totems
var pyre: Node3D          # Holzstoß unter dem Totem
var totem_gold := 0       # Lohn der besiegten Wellen, liegt am Totem bereit
var road: Node = preload("res://scripts/road_events.gd").new()   # Ereignisse unterwegs
var bigcave: Node3D = preload("res://scripts/big_cave.gd").new()   # große Höhlen mit See und Boss
var room: Node3D = preload("res://scripts/house_room.gd").new()   # Wohnstube, in der der Spieler gerade ist
var film: Node3D = preload("res://scripts/pitch_film.gd").new()   # Pech auf Graben und Boden
var herds: Node = preload("res://scripts/herds.gd").new()   # Wildpferde und gezähmte Pferde
var wildlife: Node = preload("res://scripts/wildlife.gd").new()   # Wolfsrudel und Bären
var hood := preload("res://scripts/hood.gd").new()   # was den Häusern in der Nachbarschaft gefällt und was sie stört
var hood_ids := Game.HOUSE_BEDS.keys() + hood.NEAR.keys()
var raid := preload("res://scripts/raid.gd").new()   # was die Trupps wollen, von wo sie kommen, was sie kosten
var nights: Node = preload("res://scripts/nights.gd").new()   # besondere Nächte, Anführer mit Namen
var story: Node = preload("res://scripts/story.gd").new()   # Geschichte und Enden
var pact := ""            # Opfer für diese Nacht (totem.gd PACTS), gilt bis zum Morgen
var fire_out := false     # Gold geholt: das Feuer bleibt bis zum nächsten Abend aus
var player
var t := 0.0
var dusk: Node3D = preload("res://scripts/dusk.gd").new()   # Nebel, Fackelring und Endburg-Augen
var citadel_eyes := Vector3.INF   # höchster Turm der Endburg
var citadel_scale := 1.0
const DAY_LENGTH := 1800.0  # Sekunden für einen ganzen Tag (24 Stunden) = 30 min (vorher 20)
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
const PITCH_SINK := 0.5   # Pechspiegel so weit unter dem Rand: das geglättete Ufer liegt tiefer als die Blockhöhe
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
var _map_open := false   # Karte schon ganz aufgedeckt (Regel "map")
var fog_ver := 0   # zählt hoch, sobald neues Gebiet aufgedeckt wird (Minimap zieht dann nach)
var last_reveal := Vector3(INF, 0, INF)
const MINE_COUNT := 4
const MINE_ORES := ["stone", "stone", "copper", "iron"]   # was unten in der Halle abgebaut wird
const MINE_NAMES := {"stone": "Stone Cave", "copper": "Copper Cave", "iron": "Iron Cave", "silver": "Silver Cave"}
# Steinhöhlen werden offene Steinbrüche (Modell aus tools/make_quarry.py); Kupfer-/Eisenhöhlen bleiben Höhlen
const QUARRY_MODEL := "res://assets/models/quarry.glb"
const QUARRY_S := 16.0      # Maßstab: Modell ±0,94 -> ~30 m Durchmesser, Grube ~4,5 m tief
const QUARRY_RIM := 0.016   # Höhe der Außenkante über dem Modell-Ursprung (Modellmaß): liegt bündig auf dem Gelände
const QUARRY_PIT := -0.2    # Grubenboden (Modellmaß)
const QUARRY_FLAT := 26.0   # so weit ringsum ist das Gelände eingeebnet
var quarries: Array = []    # {center: Vector2i, h: int}
## Umriss des Modells, gemessen von tools/make_quarry.py (Felder -20..19): # = tief absenken (Grube), + = knapp darunter,
## o = vom Modell bedeckt, Gelände bleibt eben; Ziffer = so viele Felder außerhalb.
const QUARRY_MASK := [
	"..........66666666666666666666..........",
	"........665555555555555555555566........",
	"......6655444444444444444444445566......",
	".....6654443333333333333333334445566....",
	"....665443322222222222222222233444566...",
	"...6654432211111111111111111122334456...",
	"...654432111oooooooooooooooo1112234456..",
	"..65443211ooo++++++++++++++ooo11123456..",
	"..6543211oo+++############+++ooo1234456.",
	"..654321oo++################+++o1123456.",
	"..654321o++###################+oo123456.",
	".6544321o+####################++o123456.",
	".6543211o+#####################+o123456.",
	".654321oo+#####################+o123456.",
	"6544321o++#####################+o1234456",
	"6543211o+######################+o1123456",
	"654321oo+######################+oo123456",
	"654321o++######################++o123456",
	"654321o+########################+o123456",
	"654321o+########################+o123456",
	"654321o+########################+o123456",
	"654321o+########################+o123456",
	"544321o+########################+o123456",
	"543211o+########################+o123456",
	"54321oo+########################+o123456",
	"54321oo+########################+o123456",
	"543211o+########################+o123456",
	"544321o+#######################++o123456",
	"654321o+#######################+oo123456",
	"654321o+++####################++o1123456",
	"654321ooo+##################+++oo1234456",
	"65432111o+++###++++++++++#+++ooo1123456.",
	"65443221ooo++++++++++++++++ooo111234456.",
	".654432111ooooooo111111ooooo1112234456..",
	".6654432211111111122221111111223344566..",
	"..66544332222222223333222222233444566...",
	"...665444333333333444433333334445566....",
	"....665544444444444554444444445566......",
	"......66555555555556655555555566........",
	"........66666666666..666666666..........",
]


## Zeichen aus QUARRY_MASK für dieses Feld (gedreht wie das Modell).
func _quarry_mark(q: Dictionary, x: int, z: int) -> String:
	var lx: float = x + 0.5 - q.center.x
	var lz: float = z + 0.5 - q.center.y
	if absf(lx) > 20.0 or absf(lz) > 20.0:
		return "."
	if not q.has("turn"):
		q.turn = int(floorf(_hash01(q.center.x, 41, q.center.y) * 4.0))
	for i in q.turn:
		var t := lx
		lx = -lz
		lz = t
	return QUARRY_MASK[floori(lz) + 20][floori(lx) + 20]


## Abstand zum Rand des nächsten Steinbruchs in Feldern: 0 = auf dem Modell, INF = weit weg.
func quarry_edge(x: int, z: int) -> float:
	var best := INF
	for q in quarries:
		var m := _quarry_mark(q, x, z)
		if m in ["#", "+", "o"]:
			return 0.0
		if m != ".":
			best = minf(best, float(m))
	return best
const MINE_DEPTH := 14.7  # (vorher 32, dann 21, jetzt x0.7) so tief windet sich die Höhlenspirale hinab
const SPIRAL_R0 := 16.5   # Radius der Spirale am Eingang
const SPIRAL_R1 := 6.5    # Radius am Ende (vor der Halle) – Windungen liegen weit genug auseinander, keine Klippen
const SPIRAL_TURNS := 0.9 # Umdrehungen (vorher 1.8: Höhlen halb so lang)
const TUBE_R := 1.5       # Röhre: 3 Blöcke Durchmesser
const MINE_HALF := 2      # Höhlenende: Halbmesser der runden Ausbuchtung am Gangende
const MINE_DROP := 2.1    # so viel tiefer geht es gleich am Anfang hinab ...
const MINE_DROP_U := 0.25 # ... auf diesem Anteil der Spirale (etwa die ersten 10 Felder)
const MINE_HILL_R := 8.5  # Hügel über dem Gangbeginn: so weit reicht er seitlich über den Gang hinaus
var lakes: Array = []
var water_mat: ShaderMaterial
var structures: Dictionary = {}   # Vector3i -> Bauwerk
# Wellen
var wave := 0
var wave_alive := 0
var _wave_on_remote := false   # Mitspieler: läuft beim Host gerade eine Welle (für die Kampfmusik)
var _wave_on_sent := false
var _wtext_sent := ""
## Letzte Wellengegner (Weltpunkte x/z) für die pulsierenden Punkte auf der Karte; Mitspieler bekommen sie vom Host ("wleft").
var wave_left := PackedVector2Array()
var wave_near := false   # Wellengegner nah am Lager: Schützen bleiben auch tagsüber wach
const WAVE_FEW := 5      # nachts erscheinen die Punkte erst, wenn nur noch so wenige übrig sind


## Host: Punkte der übrigen Wellengegner sammeln (alle bei Tag, nachts nur die letzten).
func _update_wave_left() -> void:
	var pts := PackedVector2Array()
	wave_near = false
	for e in get_tree().get_nodes_in_group("wave_foes"):
		if e.hp <= 0 or e.is_queued_for_deletion():
			continue
		var p := Vector2(e.global_position.x, e.global_position.z)
		wave_near = wave_near or p.length() < 70.0
		pts.append(p)
	if is_night and wave_alive > WAVE_FEW:
		pts.clear()
	if not (pts.is_empty() and wave_left.is_empty()):
		net_send("wleft", [pts])
	wave_left = pts


func _exit_tree() -> void:
	DungeonDeco.finish()


var trickle_timer := 90.0
var trickle_alive := 0
var trickle_foes: Array = []   # nachts gekommene Streuner: verschwinden bei Tag, wenn kein Spieler nah ist
var _dawn_t := 0.0
var game_over := false
var veg_noise: FastNoiseLite
var pause_menu: CanvasLayer


func _ready() -> void:
	Game.inventory_full.connect(_on_inventory_full)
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
	bays = save.is_empty() or save.get("bays", false)   # ältere Welten behalten ihre gerade Küste (dort stehen womöglich Häuser)
	print("World seed: ", rng.seed)
	_plan_ruins()
	_plan_pitch()
	_plan_dungeons()
	citadel = save.is_empty() or save.get("citadel", false)   # Spielstand von früher: Gelände bleibt, die Königsburg ist das Ziel
	if citadel:
		_plan_citadel()
	_add_silver_mine()
	river = save.is_empty() or save.get("river", false)   # Spielstand von früher: dort steht womöglich schon ein Dorf
	if river:
		River.plan(self)
		_biome_n = 0   # die Wüste beginnt jetzt an seinem Südufer
	oasis = save.is_empty() or save.get("oasis", false)   # Spielstand von früher: keine neuen Seen
	if oasis:
		_add_oasis_lakes()
	_make_environment()
	var amb := Node3D.new()   # fallende Blätter, Glühwürmchen (nur Optik)
	amb.name = "AmbientFx"
	amb.set_script(preload("res://scripts/ambient_fx.gd"))
	add_child(amb)
	_make_clouds()
	high_lake = save.is_empty() or save.get("high_lake", false)   # Spielstand von früher: See bleibt, wo er war
	_make_heights()
	var undug := {}
	if not save.is_empty():   # abgegrabene Erde wieder abtragen, bevor das Gelände gebaut wird
		dig_log = save.get("dig_log", {})
		for c in dig_log:
			undug[c] = heights[(c.x + HALF) + (c.y + HALF) * SIZE]
			heights[(c.x + HALF) + (c.y + HALF) * SIZE] = dig_log[c]
		dug = save.get("dug", {})
		washed = save.get("washed", {})
		wear = save.get("wear", {})
		_house_paths_saved = save.has("house_paths")
		house_paths = save.get("house_paths", {})
	_flatten_pitch()
	_plan_landmarks(save)
	if save.has("bank_keep"):
		bank_keep = save.bank_keep
	else:   # Spielstand von früher: an Bauten und Äckern am Bach bleibt der Boden, wie er war
		for e in save.get("structures", []):
			_keep_bank(Vector2i(e.cell.x, e.cell.z))
		for e in save.get("farmland", []):
			if e is Dictionary:
				_keep_bank(e.cell)
	for c in undug:   # Bäche verlaufen wie beim ersten Mal: ein gegrabener Kanal oder Damm darf ihren Lauf beim Laden nicht ändern
		if h_at(c.x, c.y) == dig_log[c]:
			heights[(c.x + HALF) + (c.y + HALF) * SIZE] = undug[c]
	mount_streams = save.is_empty() or save.get("mount_streams", false)   # Spielstand von früher: Gelände bleibt, wie es war
	_carve_streams()
	for c in dig_log:   # abgegrabene Erde gilt auch an Bächen und Steinkreisen
		heights[(c.x + HALF) + (c.y + HALF) * SIZE] = dig_log[c]
	_plan_caravan_routes()   # vor den Bäumen: auf den Straßen wächst nichts
	_make_terrain()
	_make_lakes()
	_make_sea()
	_make_streams()
	_make_water_plants()
	live_water = preload("res://scripts/live_water.gd").new()
	live_water.name = "LiveWater"
	add_child(live_water)
	live_water.setup(self)
	water_fx.world = self
	add_child(water_fx)
	_make_landmarks()
	_make_trees_and_rocks(save)
	_build_splat()
	_paint_roads()
	_make_bridges()
	_make_glow_shrooms()
	_make_meadows()
	_make_border()
	_make_pickups()
	for i in ANIMAL_COUNT:
		_spawn_animal()
	_make_camp()
	_make_safe_zone_marker()
	_make_player()
	var bfx := Node3D.new()   # Biom-Stimmung: Hitzeflimmern, Sandstaub, Schneeverwehungen, Eisknarzen
	bfx.set_script(preload("res://scripts/biome_fx.gd"))
	bfx.world = self
	add_child(bfx)
	_make_ruins()   # nach dem Spieler: Wächter brauchen ihn als Ziel
	_make_desert_tombs()
	for i in landmarks.size():   # Steinkreise: heutige Wächter (Gegner werden nicht gespeichert)
		if landmarks[i].kind == "circle":
			_circle_strike(i, false)
	_make_caves()
	_make_camps()
	rivals = RivalScript.new()
	rivals.name = "Rivals"
	add_child(rivals)
	rivals.setup(self)
	diplo.w = self
	diplo.name = "Diplo"
	add_child(diplo)
	tax.w = self
	tax.name = "Tax"
	add_child(tax)
	add_child(preload("res://scripts/anim_pace.gd").new())
	if river:
		var bg := preload("res://scripts/bridge_guard.gd").new()
		bg.name = "BridgeGuard"
		add_child(bg)
		bg.setup(self)
	heating = preload("res://scripts/heating.gd").new()
	heating.name = "Heating"
	heating.w = self
	add_child(heating)
	_make_pitch_pits()
	for i in mines.size():
		_make_mine(mines[i], i)
	_make_quarries()
	_cave_pebbles()
	_make_dungeons()
	_apply_view_ranges.call_deferred()
	# Kleine Lichter (Fackeln, Fenster, Runen ...) blenden in der Ferne aus: der Kompatibilitäts-Renderer
	# nimmt pro Geländestück nur wenige Lichter, sonst fällt das Lagerfeuer heraus.
	for n in find_children("*", "OmniLight3D", true, false):
		_fade_light(n)
	get_tree().node_added.connect(_fade_light)
	var ach := Timer.new()   # Erfolge prüfen (alle paar Sekunden)
	ach.wait_time = 3.0
	ach.autostart = true
	ach.timeout.connect(_check_achievements)
	add_child(ach)
	pause_menu = CanvasLayer.new()
	pause_menu.set_script(preload("res://scripts/pause_menu.gd"))
	add_child(pause_menu)
	Game.settings_changed.connect(apply_quality)
	add_child(preload("res://scripts/gfx_auto.gd").new())
	apply_quality()
	if not save.is_empty():
		_load_rest(save)
	elif not Net.is_client() and Game.rules.get("kit", "") != "":
		Game.Profile.give_kit(Game.rules.kit)
	if Net.hosting:
		var ips: Array = Net.local_ips()
		get_tree().create_timer(2.5, false).timeout.connect(func(): Game.announce("Your game is open for players!\nAddress: %s" % (", ".join(ips) if not ips.is_empty() else "127.0.0.1")))


# ---------------------------------------------------------------- Umgebung
## Grafikstufe (0 niedrig, 1 mittel, 2 hoch): Schatten, Lichtstrahlen, Leuchten.
func apply_quality() -> void:
	var q := Game.gfx_quality()
	env.volumetric_fog_enabled = SUN_RAYS and q > 0
	env.glow_enabled = q > 0
	if fire_light:
		fire_light.shadow_enabled = q > 0
	if water_mat:
		water_mat.set_shader_parameter("mirror", 1.0 if q == 2 else 0.0)
	_terrain_material().set_shader_parameter("relief", [0.0, 0.7, 1.0][q])
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)
	_grass_reach()
	for l in [sun, moon]:
		l.directional_shadow_max_distance = [22.0, 45.0, 80.0][q]
		l.light_angular_distance = 0.6 if q == 2 else 0.0   # Hoch: Schatten werden mit dem Abstand weicher (Äste oben weich, Stamm am Fuß scharf)
		l.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][q]


## Gras-Weite je Grafikstufe: Shader und Stücke gemeinsam verkürzen (weniger Halme auf schwachen PCs)
func _grass_reach() -> void:
	var k := Game.gfx_grass()
	_terrain_material().set_shader_parameter("grass_k", k)
	for gm in grass_mats:
		if gm.get_shader_parameter("far_card") != null:
			gm.set_shader_parameter("fade", GRASS_FAR * k)
			gm.set_shader_parameter("fade_in", Vector2(GRASS_FADE.x * k - 4.0, GRASS_FADE.y * k - 8.0))
		else:
			gm.set_shader_parameter("fade", GRASS_FADE * k)
	for n: MultiMeshInstance3D in get_tree().get_nodes_in_group("grass_mm"):
		var r: Vector2 = n.get_meta("reach")
		n.visibility_range_begin = maxf(0.0, (r.x + 28.0) * k - 28.0) if r.x > 0.0 else 0.0
		n.visibility_range_end = (r.y - 24.0) * k + 24.0


func _make_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	var sm := sky_mat
	sm.sky_top_color = Color(0.35, 0.55, 0.85)
	sm.sky_horizon_color = Color(0.75, 0.8, 0.85)
	sm.ground_horizon_color = Color(0.5, 0.5, 0.45)
	sm.ground_curve = 0.6   # Erdfarbe erst weit unten (Vorgabe 0,02 kippt schon knapp unter dem Horizont)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.55, 0.55, 0.55)
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0   # helle Stellen laufen weich aus, statt weiß auszureißen
	env.tonemap_exposure = 0.92
	# kein SSAO: schluckte im Schatten das ganze Umgebungslicht (Bäume und Kisten schwarz)
	env.fog_aerial_perspective = 0.55   # Dunst nimmt in der Ferne die Himmelsfarbe an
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
	if SUN_RAYS:   # Sonnenstrahlen: dünner Volumen-Dunst streut Sonnenlicht nach vorn (Lichtbahnen durch Bäume)
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.004
		env.volumetric_fog_albedo = Color(0.95, 0.95, 0.95)
		env.volumetric_fog_anisotropy = 0.75
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1, 0.95, 0.85)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45
	# Leistung: 2 statt 4 Stufen (jede Stufe zeichnet die Welt noch einmal); etwas Abstand zur Fläche, weiche Kanten
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = false   # Leistung
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 2.5   # weniger: Streifen auf Blättern bei tiefer Sonne
	sun.shadow_blur = 1.8
	RenderingServer.directional_shadow_atlas_set_size(2048, true)   # Leistung (vorher 4096)
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.0
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY   # die Mondscheibe malt ambient_fx.gd
	moon.rotation_degrees = Vector3(-36, 150, 0)   # tief genug, dass man ihn beim Umsehen sieht
	moon.shadow_enabled = true   # Mondschatten: nur nachts, dann ruht der Sonnenschatten
	moon.directional_shadow_max_distance = 45
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.shadow_normal_bias = 2.5
	moon.shadow_blur = 2.0
	moon.shadow_opacity = 0.85
	add_child(moon)
	_update_daylight()


# ---------------------------------------------------------------- Tag und Nacht
## Ein ganzer Tag dauert DAY_LENGTH Sekunden; nachts kommen mehr Gegner.
const SUN_MAX := 1.55     # Sonne zu Himmelslicht (1.15, siehe unten) etwa 2:1: Schatten bleiben klar, aber man erkennt alles darin
const SUN_RAYS := true   # Sonnenstrahlen über Volumen-Dunst (Forward+); false spart Leistung


func _update_daylight() -> void:
	# Sonnenaufgang 6:00, Untergang 19:30; Höhepunkt kurz vor 13 Uhr
	var elev := sin((hour - 6.0) / 13.5 * PI)
	# Helligkeit: lange Dämmerung (morgens ab 5 Uhr, abends bis ~20:45), Nacht laut Ansage 20–6 Uhr
	var day := smoothstep(5.0, 7.0, hour) if hour < 12.0 else 1.0 - smoothstep(19.0, 20.8, hour)   # 0 Nacht ... 1 Tag
	# Glühen am Horizont: am stärksten, wenn die Sonne gerade auf- bzw. untergeht (auch kurz danach)
	var dusk := clampf(1.0 - absf(elev - 0.03) / 0.3, 0.0, 1.0) * (1.0 - cave_dim)
	# Die Sonne wandert jedes Bild ein Stück weiter (flüssige Schatten); ganz flach nie (Streifen), aber tief: lange Schatten
	sun.rotation = Vector3(-maxf(elev * PI / 2.2, 0.11), (hour - 12.5) / 13.5 * PI * 0.9 - 0.5, 0)
	sun.light_energy = SUN_MAX * smoothstep(-0.16, 0.2, elev)   # am Horizont sanft weg, die Dämmerung behält Licht und Schatten
	sun.visible = sun.light_energy > 0.01
	Fx.rim_mat().set_shader_parameter("night", (1.0 - day) * (1.0 - cave_dim))
	var haze := Color(0.36, 0.38, 0.46).lerp(Color.WHITE, day)
	if absf(haze.r - Fx.smoke_light.r) > 0.02 or (haze.r != Fx.smoke_light.r and day in [0.0, 1.0]):
		Fx.smoke_light = haze
		get_tree().set_group("smoke_lit", "color", haze)
	sun.shadow_normal_bias = lerpf(4.0, 2.5, smoothstep(0.1, 0.4, elev))   # tiefe Sonne: keine Streifen
	if SUN_RAYS:
		# Strahlen vor allem bei tiefer Sonne, mittags nur zart; nachts und im Regen aus
		var rays := lerpf(0.35, 1.6, 1.0 - smoothstep(0.1, 0.6, elev)) * smoothstep(-0.05, 0.05, elev) * (1.0 - cave_dim)
		sun.light_volumetric_fog_energy = rays
		env.volumetric_fog_density = (0.003 + 0.004 * dusk + 0.006 * morning_mist()) * (1.0 - cave_dim)
		env.volumetric_fog_albedo = Color(1, 1, 1).lerp(Color(1, 0.8, 0.6), dusk)
	moon.light_energy = 1.2 * (1.0 - day)   # hell genug für Schatten, dazwischen bleibt es Nacht
	moon.visible = moon.light_energy > 0.01 and not sun.visible   # nie zwei Schattenlichter zugleich
	sky_mat.sky_top_color = Color(0.05, 0.1, 0.25).lerp(Color(0.2, 0.36, 0.6), day).lerp(Color(0.2, 0.28, 0.52), dusk * 0.55)
	var horizon := Color(0.13, 0.2, 0.38).lerp(Color(0.66, 0.76, 0.86), day)
	sky_mat.sky_horizon_color = horizon.lerp(Color(1.0, 0.52, 0.24), dusk * 0.85)   # Abendrot / Morgenrot
	sky_mat.sky_curve = lerpf(0.15, 0.3, dusk)   # Abendrot steigt höher
	sky_mat.sun_curve = lerpf(0.15, 0.04, dusk)   # tiefe Sonne: großer, weicher Schein am Himmel
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.05, 0.08, 0.14).lerp(Color(0.3, 0.45, 0.62), day), 0.6)   # hinter der Meereskante: dunstiges Wasser statt Lehm
	sky_mat.ground_bottom_color = Color(0.03, 0.03, 0.04).lerp(Color(0.3, 0.29, 0.2), day)   # Rückstrahlung der Wiese: warmes Licht von unten
	if cloud_mat:
		cloud_mat.albedo_color = Color(0.16, 0.18, 0.26).lerp(Color.WHITE, day).lerp(Color(1, 0.62, 0.45), dusk * 0.75)   # angestrahlte Wolken
	# in der Höhle kaum Himmelslicht: dunkel und grau statt bläulich
	env.ambient_light_energy = (lerpf(lerpf(0.65, 0.12, cave_dim), 1.15, day) + 0.55 * day * (1.0 - cave_dim) * (1.0 - smoothstep(0.1, 0.5, elev))) * (1.0 - 0.7 * cave_dim)   # tiefe Sonne: Schatten nicht schwarz
	env.ambient_light_sky_contribution = 1.0 - 0.85 * cave_dim
	env.tonemap_exposure = 0.92 + 0.3 * day * (1.0 - smoothstep(0.1, 0.5, elev)) * (1.0 - cave_dim)   # Auge gewöhnt sich ans Dämmerlicht
	env.fog_light_color = Color(0.04, 0.06, 0.13).lerp(Color(0.6, 0.7, 0.8), day)
	if water_mat:   # Wasser spiegelt den Himmel und wird nachts dunkel
		water_mat.set_shader_parameter("sky_color", sky_mat.sky_horizon_color.lerp(sky_mat.sky_top_color, 0.4))
		water_mat.set_shader_parameter("night", 1.0 - day)
		if _spray_mat:
			_spray_mat.albedo_color = Color(Color(0.16, 0.2, 0.32).lerp(Color(0.92, 0.96, 1.0), day), 0.3)
		water_mat.set_shader_parameter("rain", smoothstep(0.3, 0.8, weather_k))
	if terrain_mat:
		terrain_mat.set_shader_parameter("wet", ground_wet)
		terrain_mat.set_shader_parameter("rain", smoothstep(0.3, 0.8, weather_k))
	for m in _rock_shaders:
		m.set_shader_parameter("wet", ground_wet)
	# Wetter: Regen und Sturm verdunkeln und vergrauen den Himmel
	var wk := weather_k
	var gloom := wk * lerpf(0.5, 0.8, weather_storm_k)
	sun.light_energy *= 1.0 - gloom
	moon.light_energy *= 1.0 - gloom * 0.75   # sonst leuchtet der Dunst nachts hell vor schwarzem Himmel
	env.ambient_light_energy *= 1.0 - gloom * 0.7
	env.ambient_light_energy += flash * 2.5
	var grey := Color(0.085, 0.095, 0.125).lerp(Color(0.42, 0.44, 0.48), day).lerp(Color(0.2, 0.21, 0.25), weather_storm_k * day)
	sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(grey * 0.85, wk * 0.9)
	sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(grey, wk * 0.85)
	var lit := clampf(flash, 0.0, 1.0) * weather_storm_k   # der Blitz erhellt Himmel und Wolken von innen
	sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(Color(0.45, 0.5, 0.72), lit * 0.5)
	sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.6, 0.66, 0.9), lit * 0.55)
	if cloud_mat:
		cloud_mat.albedo_color = cloud_mat.albedo_color.lerp(grey * 1.1, wk * 0.8).lerp(Color(0.72, 0.77, 1.0), lit * 0.6)
		cloud_shader.set_shader_parameter("tint", cloud_mat.albedo_color)
		cloud_shader.set_shader_parameter("grow", lerpf(2.3, 3.2, weather_storm_k))
		cloud_shader.set_shader_parameter("cover", wk)   # Sonnenschein: gar keine Wolken
		if clouds[0].visible != (wk > 0.0):
			for c in clouds:
				c.visible = wk > 0.0
	env.fog_density = 0.0048 + 0.0132 * wk + 0.016 * morning_mist()
	env.fog_sky_affect = lerpf(0.12 + 0.2 * dusk, 1.0, maxf(wk, morning_mist()))   # vorher lag der Dunst ganz über dem Himmel: nur eine Farbfläche
	env.fog_light_color = env.fog_light_color.lerp(grey * 1.25, wk * 0.7)   # sonst leuchtet der Himmel weiß durch die Wolkenlücken
	# schwache Sonne nicht mehr an den Himmel malen: sie wäre dunkler als das Abendrot (dunkler Fleck)
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY if sun.light_energy > 0.8 else DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_color_mood(day, dusk, wk)
	# Unter dem Horizont: derselbe Dunst wie darüber, nur einen Hauch dunkler. Das Meer läuft an der Sichtgrenze darin aus (water.gdshader),
	# sonst sieht man von oben einen dunklen Balken.
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.015, 0.025, 0.05).lerp(Color(0.2, 0.33, 0.5), day), 0.06)
	if water_mat:
		water_mat.set_shader_parameter("view_end", Game.gfx_view())
	if nights.world:
		nights.tint()
	# Wind-Takt selbst aufsummieren: TIME * Windstärke im Shader ließe das Gras bei jeder Änderung rasend zittern
	var wind := 0.25 + wk * (0.5 + 0.25 * weather_storm_k)
	for fm in _flag_mats:
		fm.set_shader_parameter("wind", wind)
		fm.set_shader_parameter("wind_time", _wind_phase)
	for gm in grass_mats:
		gm.set_shader_parameter("wind", wind)
		gm.set_shader_parameter("wind_time", _wind_phase)
	_grass_push()
	# Wolkenschatten: nur wenn Wolken da sind, schwach (dann ist ohnehin alles im Schatten)
	RenderingServer.global_shader_parameter_set("cloud_shadow", Vector4(0.85, 0.45, _wind_phase, 0.75 * day * smoothstep(0.0, 0.35, wk) * (1.0 - 0.65 * smoothstep(0.4, 1.0, wk))))   # beim Aufziehen wandern deutliche Schatten übers Land, unter der dichten Decke kaum noch
	var to_sun := sun.global_transform.basis.z
	RenderingServer.global_shader_parameter_set("sun_glow", Vector4(to_sun.x, to_sun.y, to_sun.z, (0.45 + dusk * 0.6) * day * (1.0 - wk * 0.8)))   # tief stehende Sonne: stärker
	is_night = hour >= 20.0 or hour < 6.0
	Game.clock_text = "%s · Day %d · %02d:%02d%s" % [SEASONS[season_index()], day_count, int(hour), int(fmod(hour, 1.0) * 60.0), "  ☾" if is_night else ""]
	_season_tick()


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
	var morning := clampf(1.0 - absf(hour - 6.4) / 2.0, 0.0, 1.0)
	var evening := clampf(1.0 - absf(hour - 18.6) / 2.0, 0.0, 1.0)
	# Sonnenfarbe nach ihrer Höhe: mittags weiß, Goldene Stunde gelb-orange, am Horizont tief orange-rot
	var elev := sin((hour - 6.0) / 13.5 * PI)
	var golden := 1.0 - smoothstep(0.02, 0.55, elev)
	var sun_col := Color(1, 0.96, 0.88).lerp(Color(1, 0.72, 0.42), golden).lerp(Color(1, 0.45, 0.2), golden * golden)
	if hour < 12.0:
		sun_col = sun_col.lerp(Color(1, 0.8, 0.6), golden * 0.3)   # Morgen etwas kühler und rosiger als der Abend
	sun.light_color = sun_col
	# Umgebungslicht: nachts bläulich, abends ein Hauch Violett, morgens warm
	var amb := Color(0.86, 0.86, 0.82).lerp(Color(1, 0.88, 0.7), morning * 0.6).lerp(Color(0.85, 0.65, 0.85), evening * 0.5)
	amb = amb.lerp(Color(0.35, 0.45, 0.85), 1.0 - day)
	env.ambient_light_color = amb
	env.ambient_light_sky_contribution = lerpf(0.55, 0.6, day) * (1.0 - 0.85 * cave_dim)   # tags nicht nur Himmelsblau: sonst sind Schatten marineblau
	var fog := env.fog_light_color
	fog = fog.lerp(Color(0.95, 0.8, 0.6), morning * day * 0.45).lerp(Color(0.85, 0.55, 0.6), evening * day * 0.5)
	fog = fog.lerp(Color(1.0, 0.58, 0.36), dusk * 0.55)   # Abend-/Morgenrot auch im Dunst am Horizont
	env.fog_light_color = fog
	env.fog_sun_scatter = 0.1 + dusk * 0.7 * (1.0 - wk)   # Dunst glüht zur tiefen Sonne hin
	# Sättigung: tagsüber kräftig, bei Regen und nachts blasser; Kontrast leicht erhöht
	env.adjustment_saturation = lerpf(0.72, 1.0, day) + 0.08 * (morning + evening) - 0.2 * wk
	env.adjustment_contrast = 1.03
	env.adjustment_brightness = 1.0


# ---------------------------------------------------------------- Wetter
## Klar, Regen oder Sturm; wechselt alle paar Minuten. Regen lässt Pflanzen
## schneller wachsen und füllt Wasserfässer, Sturm ist dunkel und blitzt.
var weather := "clear"
var weather_t := 200.0
var weather_k := 0.0        # 0 = klar ... 1 = voller Regen (weich überblendet)
var _wind_phase := 0.0       # Takt des Gras-Winds (wächst mit der Windstärke, ohne Sprünge)
var weather_storm_k := 0.0
var ground_wet := 0.0       # Nässe des Bodens: folgt dem Regen, trocknet in ~3 Minuten
var flash := 0.0
var flash_t := 8.0
var barrel_t := 0.0
var rain: GPUParticles3D
var storm: Storm


func set_weather(w: String) -> void:
	if w == weather:
		return
	weather = w
	match w:
		"rain":
			pass
		"storm":
			pass   # keine Meldung mehr (Wunsch)
		_:
			pass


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
	# weiche, schmale Schliere (radialer Verlauf auf einem hohen Viereck), stets aufrecht zur Kamera gedreht
	var drop := QuadMesh.new()
	drop.size = Vector2(0.04, 0.65)
	var gt := GradientTexture2D.new()
	gt.width = 16
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = g
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	dm.albedo_texture = gt
	dm.albedo_color = Color(0.78, 0.82, 0.9, 0.5)
	drop.material = dm
	rain.draw_pass_1 = drop
	rain.emitting = false
	add_child(rain)
	storm = Storm.new()
	add_child(storm)


var _rain_water_t := 0.0
var _snowing := false


## Gruppen-Erfahrung: einmal pro Sekunde das Verdiente an die Mitspieler schicken.
var _gxp_t := 0.0


func _group_xp_tick(delta: float) -> void:
	_gxp_t -= delta
	if _gxp_t > 0.0:
		return
	_gxp_t = 1.0
	if Game.group_xp_pool > 0.0 and Net.active and player and is_instance_valid(player):
		net_send("gxp", [player.global_position, Game.group_xp_pool])
	Game.group_xp_pool = 0.0


## Fußspuren im Schnee: ein MultiMesh mit Ringpuffer; jede Spur verblasst nach PRINT_LIFE Sekunden.
const PRINT_MAX := 320
const PRINT_LIFE := 40.0
var _prints: MultiMesh
var _print_born := PackedFloat32Array()
var _print_i := 0
var _print_fade_t := 0.0
var _prints_mat: ShaderMaterial


## Von Spielern, Mitspielern und Tieren in jedem Bild gerufen: alle `stride` Meter ein Abdruck, abwechselnd links/rechts.
func track(who: Node3D, size: float, stride: float) -> void:
	var p := who.global_position
	if not who.has_meta("trk"):
		who.set_meta("trk", p)
		return
	var last: Vector3 = who.get_meta("trk")
	var d := Vector2(p.x - last.x, p.z - last.z)
	if d.length() < stride:
		return
	who.set_meta("trk", p)
	if d.length() > stride * 4.0 or absf(p.y - last.y) > 1.2:
		return   # gesprungen, teleportiert
	var side: int = who.get_meta("trk_s", 1)
	who.set_meta("trk_s", -side)
	snow_print(p, atan2(-d.x, -d.y), side, size)


func snow_print(pos: Vector3, yaw: float, side: int, size := 1.0) -> void:
	if biome_amount(pos.x, pos.z, BIOME_SNOW) < 0.55:
		return
	if pos.y < water_level(pos.x, pos.z) + 0.05:
		return   # im Wasser
	if _prints == null:
		_make_prints()
	var b := Basis(Vector3.UP, yaw)
	var at := pos + b * Vector3(0.12 * side * size, 0, 0)
	# echte Bodenfläche per Strahl (das Gelände weicht vom geglätteten top_y ab); auf Bauten keine Spur
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * 1.2, 1))
	if hit.is_empty() or pos.y - hit.position.y > 0.9 or pos.y - hit.position.y < -0.3 or (hit.collider is Node and (hit.collider.is_in_group("structures") or hit.collider.get_parent().is_in_group("structures"))):
		return
	at.y = hit.position.y + 0.03
	var nrm: Vector3 = hit.normal   # an den Hang anlegen, damit der Abdruck nicht halb im Boden steckt
	var tilt := Basis(Quaternion(Vector3.UP, nrm)) if nrm.y < 0.999 and nrm.y > 0.5 else Basis()
	_prints.set_instance_transform(_print_i, Transform3D(tilt * b.scaled(Vector3(size, 1, size)), at))
	_prints.set_instance_color(_print_i, Color(1, 1, 1, 1))
	_print_born[_print_i] = t
	_print_i = (_print_i + 1) % PRINT_MAX


func _make_prints() -> void:
	# Fußform (Ballen + Ferse) direkt im Shader; dunkelt den Schnee darunter ab (Multiplikation):
	# sichtbar bei jedem Licht, auch im grellen Mittagsschnee
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;\nuniform float light = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float sole = length(vec2(p.x / 0.8, (UV.y - 0.33) / 0.3));
	float heel = length(vec2(p.x / 0.62, (UV.y - 0.78) / 0.19));
	float a = clamp((1.0 - min(sole, heel)) * 5.0, 0.0, 1.0) * COLOR.a;
	ALBEDO = vec3(0.17, 0.2, 0.29) * mix(0.25, 1.0, light);   // bläulicher Schatten im Schnee, nachts dunkler
	ALPHA = a * 0.6;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_prints_mat = mat
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.16, 0.3)
	pm.material = mat
	_prints = MultiMesh.new()
	_prints.transform_format = MultiMesh.TRANSFORM_3D
	_prints.use_colors = true
	_prints.mesh = pm
	_prints.instance_count = PRINT_MAX
	_print_born.resize(PRINT_MAX)
	for i in PRINT_MAX:
		_prints.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -500, 0)))
		_prints.set_instance_color(i, Color(1, 1, 1, 0))
		_print_born[i] = -1000.0
	var mi := MultiMeshInstance3D.new()
	mi.name = "SnowPrints"
	mi.multimesh = _prints
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-HALF, -60, -HALF), Vector3(SIZE, 200, SIZE))
	add_child(mi)


func _prints_fade(delta: float) -> void:
	if _prints == null:
		return
	_print_fade_t -= delta
	if _print_fade_t > 0.0:
		return
	_print_fade_t = 0.5
	_prints_mat.set_shader_parameter("light", sun.light_energy / SUN_MAX if sun.visible else 0.0)
	for i in PRINT_MAX:
		var age := t - _print_born[i]
		if age >= 0.0 and age < PRINT_LIFE + 1.0:
			_prints.set_instance_color(i, Color(1, 1, 1, clampf(1.0 - (age - PRINT_LIFE * 0.6) / (PRINT_LIFE * 0.4), 0.0, 1.0)))


# ---------------------------------------------------------------- Jahreszeiten
## Ein Jahr = 15 Tage: 4 Frühling, 4 Sommer, 4 Herbst, 3 Winter. Hängt nur an Tag und Uhrzeit (im Mehrspieler bei allen gleich).
## Winter: Schnee deckt die Wiese (zur Wüste hin dünn und fleckig, die Wüste bleibt Sand), Seen und Bäche frieren zu
## (kein Fischen), auf den Feldern wächst nichts, Kälte zehrt am Hunger. Die Shader lesen die globalen Werte winter/autumn.
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SEASON_DAYS := 4.0   # Frühling, Sommer, Herbst je 4 Tage, danach 3 Tage Winter
const YEAR_DAYS := 15.0
var winter_k := 0.0
var autumn_k := 0.0
var _season_last := -1
var _sand_k := 0.0
var _winter_warned := -1


## Stelle im Jahr in Tagen (0 = Frühlingsbeginn); der Tag beginnt um 6 Uhr.
func year_pos() -> float:
	if Game.rules.get("world", "") == "winter":   # Endloser Winter
		return 3.0 * SEASON_DAYS + 1.0
	return fposmod(day_count - 1 + fposmod(hour - 6.0, 24.0) / 24.0, YEAR_DAYS)


func season_index() -> int:
	return mini(int(year_pos() / SEASON_DAYS), 3)


## Wie weit Schnee (Herbst und Winter) und Wüste (Frühling bis Herbstanfang) vorgedrungen sind, 0..1:
## bei 1 liegt die Grenze ein Stück hinter dem Lager (SEASON_REACH).
const BIOME_SPREAD := false   # aus: Schnee und Wüste bleiben das ganze Jahr an ihrem Platz
func season_spread() -> Vector2:
	if not BIOME_SPREAD:
		return Vector2.ZERO
	var y := year_pos()
	var s := smoothstep(8.5, 12.5, y) * (1.0 - smoothstep(14.0, 15.0, y))   # Schnee: wächst im Herbst, voll im Winter, taut am letzten Wintertag
	var d := smoothstep(1.5, 5.0, y) * (1.0 - smoothstep(7.0, 10.0, y))   # Wüste: wächst im Frühling, voll im Sommer
	return Vector2(s, d)


const SEASON_REACH := 30.0   # so weit (m) hinter die Lagermitte reichen Schnee bzw. Wüste auf dem Höhepunkt
var snow_front := SNOW_LINE
var sand_front := SAND_LINE


## Wie season_cover im Shader: Schnee/Wüste an dieser Stelle samt der gewanderten Grenzen (fürs Spiel: Kälte, Durst, Eis ...).
func season_amount(x: float, z: float, kind: int) -> float:
	if _biome_n == 0:
		_build_biomes()
	var k := clampi(int((x + HALF) / BIOME_RES), 0, _biome_n - 1) + clampi(int((z + HALF) / BIOME_RES), 0, _biome_n - 1) * _biome_n
	var e: float = _biome_e[k]
	var pn: float = _biome_pn[k]
	if kind == BIOME_SNOW:
		return maxf(_biome_snow[k], smoothstep(0.35, 0.65, clampf((snow_front - e) / 45.0 + 0.5 + pn * 0.9, 0.0, 1.0)))
	return maxf(_biome_sand[k], smoothstep(0.35, 0.65, clampf((e - sand_front) / 45.0 + 0.5 + pn * 0.9, 0.0, 1.0)))


const Storm := preload("res://scripts/storm.gd")
const CampLook := preload("res://scripts/camp_look.gd")
const DungeonDeco := preload("res://scripts/dungeon_deco.gd")
const SeasonDeco := preload("res://scripts/season_deco.gd")
var season_deco: SeasonDeco
var _snow_cap: ShaderMaterial
var _cap_t := 0.0


## Namen und "Zzz" (Gruppe "name_tags") nur zeigen, wenn man die Figur oder das Haus aus der Nähe ansieht.
## Über die Durchsichtigkeit statt visible: das schalten die Figuren selbst.
const TAG_DIST := 14.0
var _tag_t := 0.0
func _name_tags(delta: float) -> void:
	_tag_t -= delta
	if _tag_t > 0.0:
		return
	_tag_t = 0.1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.global_position
	var look := -cam.global_basis.z
	for l: Label3D in get_tree().get_nodes_in_group("name_tags"):
		var foot: Vector3 = l.get_parent().global_position
		var flat := Vector2(foot.x - from.x, foot.z - from.z).length()
		var y := clampf(from.y + look.y / maxf(Vector2(look.x, look.z).length(), 0.05) * flat, foot.y, maxf(foot.y, l.global_position.y))   # Blickhöhe an der Figur
		var to := Vector3(foot.x, y, foot.z) - from
		var hide := 0.0 if to.length() < TAG_DIST and look.angle_to(to) < atan2(l.get_meta("wide", 0.55), maxf(flat, 0.3)) else 1.0
		if l.transparency != hide:
			l.transparency = hide


## Schnee auf Dächern, Mauern, Ruinen und Burgen in der Nähe, sobald dort Schnee liegt (zweite Materialschicht).
var _cap_big := []
var _cap_t0 := 0
func _snow_caps(delta: float) -> void:
	_cap_t -= delta
	if _cap_t > 0.0:
		return
	_cap_t = 2.0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _snow_cap == null:
		_snow_cap = ShaderMaterial.new()
		_snow_cap.shader = preload("res://shaders/snow_cap.gdshader")
		_snow_cap.set_shader_parameter("village_r", season_deco.VILLAGE_R)
	_snow_cap.set_shader_parameter("village", season_deco.frost)
	var all: Array = get_tree().get_nodes_in_group("structures") + get_tree().get_nodes_in_group("rival_built")
	if _cap_t0 <= Time.get_ticks_msec():   # alle Kinder nach Namen durchsehen dauert: nur selten
		_cap_t0 = Time.get_ticks_msec() + 30000
		_cap_big = get_children().filter(func(c): return c is Node3D and (c.name.begins_with("Burg") or c.name.begins_with("Feindlager") or c.name.contains("Ruin")))
	all += _cap_big.filter(func(c): return is_instance_valid(c))
	for s: Node3D in all:
		var p := s.global_position
		var on := cam.global_position.distance_to(p) < 110.0 and (season_amount(p.x, p.z, BIOME_SNOW) > 0.02 or season_deco.frost > 0.02 and p.length() < season_deco.VILLAGE_R)
		if on == s.has_meta("snowcap"):
			continue
		if on:
			s.set_meta("snowcap", true)
		else:
			s.remove_meta("snowcap")
		var parts := s.find_children("*", "MeshInstance3D", true, false)
		var dry := _dry_below(s, parts) if on else 0.0
		for m: MeshInstance3D in parts:
			var mat := m.get_active_material(0) if m.mesh != null and m.mesh.get_surface_count() > 0 else null
			if on and m.material_overlay == null and not (mat is BaseMaterial3D and (mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or mat.emission_enabled)):
				m.material_overlay = _snow_cap
				if dry > 0.0:
					m.set_instance_shader_parameter("dry_below", dry)
			elif not on and m.material_overlay == _snow_cap:
				m.material_overlay = null


## Unter dem eigenen Dach bleibt es trocken: Weltkoordinate y, ab der auf einem Bauwerk Schnee liegt (0 = überall, etwa Mauern).
func _dry_below(s: Node3D, parts: Array) -> float:
	if not s.is_in_group("structures"):
		return 0.0
	var top := 0.0
	for m: MeshInstance3D in parts:
		if m.has_meta("wall"):
			return 0.0
		if m.mesh != null and m.is_visible_in_tree():
			top = maxf(top, (m.global_transform * m.get_aabb()).end.y - s.global_position.y)
	return s.global_position.y + maxf(1.1, top * 0.3) if top > 1.8 else 0.0


func _season_tick() -> void:
	var y := year_pos()
	var sp := season_spread()
	var w := sp.x
	var a := smoothstep(8.0, 9.0, y) * (1.0 - smoothstep(14.5, 15.0, y))
	if absf(w - winter_k) > 0.002 or absf(sp.y - _sand_k) > 0.002 or absf(a - autumn_k) > 0.002 or _season_last == -1:
		winter_k = w
		_sand_k = sp.y
		autumn_k = a
		snow_front = lerpf(SNOW_LINE, SEASON_REACH, w)
		sand_front = lerpf(SAND_LINE, -SEASON_REACH, sp.y)
		RenderingServer.global_shader_parameter_set("winter", w)
		RenderingServer.global_shader_parameter_set("autumn", a)
		RenderingServer.global_shader_parameter_set("snow_front", snow_front)
		RenderingServer.global_shader_parameter_set("sand_front", sand_front)
		if _season_last == -1:
			if _biome_n == 0:
				_build_biomes()
			RenderingServer.global_shader_parameter_set("season_map", biome_tex)
			RenderingServer.global_shader_parameter_set("season_half", float(HALF))
			RenderingServer.global_shader_parameter_set("season_size", float(SIZE))
		_freeze_lakes()
	var si := season_index()
	if si != _season_last:
		_season_last = si
	if si == 2 and y >= 10.0 and _winter_warned != day_count:   # zwei Tage vorher warnen
		_winter_warned = day_count
		Game.notify("Winter is coming: get warm clothes and store wood or coal – your workers need heating!")


## Seen, bis zu denen der Schnee gewandert ist, frieren zu: begehbar, keine Fische (im Schneegebiet immer gefroren).
func _freeze_lakes() -> void:
	for l in lakes:
		if not l.has("mi_w") or live_water.owns_lake(lakes.find(l)):   # lebendige Seen frieren (noch) nicht zu
			continue
		var on := season_amount(l.center.x, l.center.y, BIOME_SNOW) > 0.5
		if l.frozen == on:
			continue
		l.frozen = on
		var mi: MeshInstance3D = l.mi_w
		if on:
			var ib := StaticBody3D.new()
			ib.name = "Eis"
			var ics := CollisionShape3D.new()
			ics.shape = mi.mesh.create_trimesh_shape()
			ib.add_child(ics)
			mi.add_child(ib)
		elif mi.has_node("Eis"):
			mi.get_node("Eis").queue_free()


## Im Schneegebiet fallen statt Regentropfen langsame Flocken.
func _set_snowfall(on: bool) -> void:
	if on == _snowing or rain == null:
		return
	_snowing = on
	var pm := rain.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = 1.5 if on else 22.0
	pm.initial_velocity_max = 3.0 if on else 26.0
	pm.gravity = Vector3(0, -1.2 if on else -10.0, 0)
	pm.spread = 25.0 if on else 3.0
	(rain.draw_pass_1 as QuadMesh).size = Vector2(0.09, 0.09) if on else Vector2(0.04, 0.65)
	rain.lifetime = 5.0 if on else 1.1


func _update_weather(delta: float) -> void:
	weather_t -= delta
	if weather_t <= 0.0 and not Net.is_client():   # Mitspieler bekommen das Wetter vom Host (sonst springt es hin und her)
		var r := rng.randf()
		if weather == "clear":
			set_weather("storm" if r < 0.25 else ("rain" if r < 0.7 else "clear"))
		else:
			set_weather("clear" if r < 0.65 else ("rain" if weather == "storm" else "storm"))
		weather_t = rng.randf_range(150.0, 260.0) if weather == "clear" else rng.randf_range(80.0, 160.0)
	var wet := 0.0 if weather == "clear" else 1.0
	weather_k = move_toward(weather_k, wet, delta * 0.04)   # 25 s: der Himmel zieht langsam zu
	weather_storm_k = move_toward(weather_storm_k, 1.0 if weather == "storm" else 0.0, delta * 0.04)
	ground_wet = move_toward(ground_wet, weather_k, delta * (0.05 if weather_k > ground_wet else 0.006))
	Game.growth_mult = 1.0 + weather_k * 1.5
	_rain_water_t -= delta
	if weather_k > 0.5 and _rain_water_t <= 0.0:   # Regen gießt die Felder (wie ein Wassereimer)
		_rain_water_t = 5.0
		for c in get_tree().get_nodes_in_group("crops"):
			if not c.ripe and c.wet < 60.0:
				c.water()
	_wind_phase = fmod(_wind_phase + delta * (1.1 + (0.25 + weather_k * (0.5 + 0.25 * weather_storm_k)) * 1.6), 10000.0)
	if rain == null:
		_make_rain()
	rain.emitting = weather_k > 0.3
	rain.amount_ratio = clampf(weather_k * (1.0 + weather_storm_k), 0.05, 1.0) if rain.emitting else 0.0
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p:
		rain.global_position = p.global_position + Vector3(0, 16, 0)
		var pb := biome(p.global_position.x, p.global_position.z)
		_set_snowfall(season_amount(p.global_position.x, p.global_position.z, BIOME_SNOW) > 0.5)
		if season_amount(p.global_position.x, p.global_position.z, BIOME_DESERT) > 0.5:
			rain.emitting = false   # in der Wüste regnet es nicht
	(rain.process_material as ParticleProcessMaterial).direction = Vector3(0.1 + 0.5 * weather_storm_k, -1, 0)
	# Blitze im Sturm
	flash = maxf(0.0, flash - delta * 4.0)
	if weather_storm_k > 0.7:
		flash_t -= delta
		if flash_t <= 0.0:
			flash_t = rng.randf_range(5.0, 14.0)
			flash = 1.0
			storm.far_bolt()
			get_tree().create_timer(0.18, false).timeout.connect(func(): flash = 0.8)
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
		Game.notify("In multiplayer only the host saves.")
		return false
	var d := save_data()
	if d.is_empty():
		return false
	var ok := Game.write_save(d, Game.AUTO_SAVE if auto else path)
	if ok:
		var slot := Game.SAVE_SLOTS.find(path)
		if not auto:
			Game.notify("Saved" + (" (slot %d)" % (slot + 1) if slot >= 0 else ""))
	return ok


# ---------------------------------------------------------------- Mehrspieler: Welt-Ereignisse
var net_quiet := false   # true, während ein Ereignis eines Mitspielers nachgemacht wird


## Eigene Veränderung an die Mitspieler weitergeben (nicht beim Nachmachen fremder).
func net_send(kind: String, args: Array) -> void:
	if not net_quiet and Net.active:
		Net.world_event(kind, args)


var _dirty_stores := {}
var _store_t := 0.0
var _hp_sent := {}   # Host: zuletzt gesendetes Leben je Bauwerk
var _hp_t := 0.0
var _plant_t := 0.0


func _store_dirty(s: Node) -> void:
	if not net_quiet and Net.active:
		_dirty_stores[s] = true


## Mehrspieler, alle 0,3 s: geänderte Lager an alle; der Host schickt dazu das Leben beschädigter Bauwerke.
func _net_sync(delta: float) -> void:
	if not Net.active:
		return
	_store_t -= delta
	if _store_t <= 0.0 and not _dirty_stores.is_empty():
		_store_t = 0.3
		for s in _dirty_stores:
			if is_instance_valid(s):
				net_store(s)
		_dirty_stores.clear()
	if Net.is_client():
		return
	_plant_t -= delta
	if _plant_t <= 0.0:
		_plant_t = 3.0
		var ps := _plant_state()
		if not ps[0].is_empty() or not ps[1].is_empty():
			net_send("plants", ps)
	_hp_t -= delta
	if _hp_t > 0.0:
		return
	_hp_t = 0.5
	var out := []
	for s in get_tree().get_nodes_in_group("structures"):
		if s.cells.is_empty() or s.hp <= 0:
			continue
		var k: int = s.get_instance_id()
		if absf(_hp_sent.get(k, s.max_hp) - s.hp) >= 0.5:
			_hp_sent[k] = s.hp
			out.append([s.cells[0], s.hp])
	if not out.is_empty():
		net_send("shp", [out])


func net_store(s: Node) -> void:
	if s and not s.cells.is_empty() and s.inv:
		net_send("store", [s.cells[0], s.inv.slots.duplicate(true), s.level])


## Ernten, Fällen usw. finden das Ding beim Mitspieler über seinen Platz.
## Wassereimer über Pflanzen ausgießen: alle wachsenden Pflanzen im Umkreis werden gegossen.
func water_crops(p: Vector3, r := 2.6) -> int:
	var n := 0
	for c in get_tree().get_nodes_in_group("crops"):
		if c is Node3D and not c.ripe and Vector2(c.global_position.x - p.x, c.global_position.z - p.z).length() < r and absf(c.global_position.y - p.y) < 3.0:
			c.water()
			n += 1
	return n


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


## Bauwerk zu einer Zelle aus einer Netz-Nachricht. Die Höhe kann beim Mitspieler abweichen
## (Boden unter Lagern/Häusern ist schon eingeebnet), darum zur Not dieselbe Säule absuchen –
## nur nach großen Bauten: sonst träfe die zweite Meldung über ein Mauerstück das nächste darüber oder darunter.
func net_struct(cell: Vector3i) -> Node:
	var s = structures.get(cell)
	if s != null and is_instance_valid(s):
		return s
	for dy in [1, -1, 2, -2, 3, -3]:
		s = structures.get(cell + Vector3i(0, dy, 0))
		if s != null and is_instance_valid(s) and s.cells.size() > 1 and not s.id in WALLS and s.cells[0] == cell + Vector3i(0, dy, 0):
			return s
	return null


func net_apply(kind: String, a: Array) -> void:
	net_quiet = true
	match kind:
		"water":
			live_water.net_tiles(a[0], a[1])
		"letter":
			Game.letter(a[0], a[1], a[2], a[3])
		"report":
			Game.notify(a[0])
		"cheat":   # ein Spieler hat "Alles bekommen" gedrückt: alle bekommen die Sachen
			preload("res://scripts/pause_menu.gd").cheat_items()
			diplo.unlock()
			Game.announce("Everything unlocked (by a teammate)")
		"alert":   # Warnung eines anderen Spielers (Bewohner/Arbeiter angegriffen)
			Game.alert(a[0])
		"announce":   # Wellenmeldungen vom Host
			Game.announce(a[0])
			if a[1] != "":
				Sfx.ui(a[1], a[2])
		"rules":   # Host hat eine Spielregel geändert
			Game.rules.merge(a[0], true)
		"dgdoor":
			if a[0] >= 0 and a[0] < dungeon_doors.size():
				dungeon_doors[a[0]].open_door(true)
		"place":
			if not structures.has(a[1]):
				place_structure(a[0], a[1], a[2], a[3] if a.size() > 3 else -1, a[4] if a.size() > 4 else "")
		"akind":   # Produktionsart eines Wirtschaftsgebäudes [Zelle, Art]
			var ps = structures.get(a[0])
			if ps and is_instance_valid(ps):
				ps.set_meta("akind", a[1])
		"rlist":   # Mitspieler meldet seine Forschung [Peer, ids] (für gemeinsame Arbeiter)
			Net.team_research[a[0]] = a[1]
			if not Net.is_client():   # was er schon mitbringt, bekommen alle (deferred: dann wird es auch weitergeschickt)
				for rid in a[1]:
					finish_research.call_deferred(rid)
		"rdone":   # Forschung gehört allen: ein Mitspieler hat sie freigeschaltet
			finish_research(a[0], true)
		"hwood":   # Mitspieler hat Gehärtetes Holz erforscht: seine Holzbauten werden fester [Name]
			if not Net.is_client():
				harden_wood_of(a[0])
		"remove":
			var s = net_struct(a[0])
			if s and is_instance_valid(s):
				Sfx.play("demolish", s.global_position, -8.0)
				remove_structure(s)
		"fall":   # Host: diese Bauwerke haben keinen Halt mehr
			for c in a[0]:
				var s = net_struct(c)
				if s and is_instance_valid(s):
					_collapse(s)
		"nohold":   # Mitspieler hat ohne Halt gebaut: der Host lässt es einstürzen
			support_lost([a[0] + Vector3i.DOWN], [a[0]])
		"shp":   # Host: Leben der Bauwerke (0 = zerstört)
			for e in a[0]:
				var s = net_struct(e[0])
				if s and is_instance_valid(s) and s.hp > 0:
					if e[1] <= 0.0:
						s.take_damage(s.hp + 1.0)
					else:
						if e[1] < s.hp:
							s.hurt_t = t   # beschädigt: Reparatur erst nach einer ruhigen Weile
						s.hp = e[1]
						s._shade()
		"hp":
			var s = net_struct(a[0])
			if s and is_instance_valid(s):
				s.hp = a[1]
				s._shade()
		"meta":
			var s = net_struct(a[0])
			if s and is_instance_valid(s):
				if a[1] == "water":
					s.set_barrel(a[2])
				else:
					s.set_meta(a[1], a[2])
					if a[1] == "stones":
						high.show_stones(s)
					elif a[1] == "herd" and player and player.hud:
						player.hud.herd_changed(s)
		"store":
			var s = net_struct(a[0])
			if s and is_instance_valid(s) and s.inv:
				if s.id in LEVELS and a[2] != s.level:
					s.level = a[2]
					s.inv.resize(LEVELS[s.id][s.level - 1])
				s.inv.slots = a[1]
				s.inv.changed.emit()
				refresh_store(s)
		"hit":
			var n := _find_near("harvest_" + a[0], a[1])
			if n == null and a[0] == "wood":   # junger Baum
				n = _find_near("planted_trees", a[1])
			if n:
				n.remote_hit(a[2])
		"plants":
			_apply_plants(a[0], a[1])
		"dig":
			if h_at(a[0], a[1]) != a[2]:
				_dig_apply(a[0], a[1], a[2])
			if Net.hosting:   # der Host hat das letzte Wort: graben zwei gleichzeitig, gilt überall seine Höhe
				net_quiet = false
				net_send("dig", [a[0], a[1], h_at(a[0], a[1])])
				net_quiet = true
		"grass":
			cut_grass(a[0])
		"wash":   # Host: Wasser hat hier das Gras weggeschwemmt [Felder]
			wash_grass(a[0])
		"till":   # wer gehackt hat, hat schon geprüft: hier nur anlegen
			if not farmland.has(a[0]):
				_make_plot(a[0])
		"untill":
			untill(a[0])
		"crop":
			plant_crop(a[0], a[1], a[2] if a.size() > 2 else -1)
		"sapling":
			plant_sapling(a[0])
		"water_crops":   # Mitspieler hat Pflanzen gegossen
			water_crops(a[0])
		"harvest":
			var c := _find_near("crops", a[0])
			if c and c.ripe:
				c.harvest(true, 1, {})
		"pickup":
			var p := _find_near("pickups", a[0])
			if p:
				p.queue_free()
		"pickspawn":   # Host: ein Stock/Kiesel ist nachgewachsen
			spawn_regen_pickup(a[0], a[1])
		"rockspawn":
			spawn_regen_rock(a[0], a[1], a[2])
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
		"parry":   # Mitspieler hat einen Hieb mit dem Schild pariert
			var pe = net_nodes.get(a[0])
			if Net.hosting and is_instance_valid(pe) and not pe.puppet:
				pe.parried()
		"horse":
			herds.net(a)
		"road":
			road.net(a)
		"wild":
			wildlife.net(a)
		"bigcave":
			bigcave.net(a)
		"film":
			film.net(a)
		"trap":
			var s = net_struct(a[0])
			if s and is_instance_valid(s) and s.has_node("Trap"):
				s.get_node("Trap").net(a[1])
		"held":
			var e = net_nodes.get(a[0])
			if e and is_instance_valid(e) and e.hp > 0:
				Traps.hold(e, a[1], a[2], a[3])
		"ehit":   # Mitspieler hat einen Gegner getroffen [id, Schaden, von Peer]
			var e = net_nodes.get(a[0])
			if Net.hosting and e and is_instance_valid(e) and not e.puppet and e.hp > 0:
				var r = Net.remotes.get(a[2])
				e.provoker = r.hitbox if r and is_instance_valid(r) and r.hitbox else null
				net_quiet = false   # Tod ("edie") und Kill-Erfahrung müssen raus, obwohl wir gerade eine Nachricht verarbeiten
				e.take_damage(a[1])
				if e.hp <= 0:   # tödlicher Treffer des Mitspielers: er bekommt die Kill-Erfahrung
					net_send("killxp", [a[2], Game.KILL_XP.enemies])
				net_quiet = true
		"gxp":   # Gruppen-Erfahrung [Position des Verdieners, Menge]: wer in der Nähe ist, bekommt einen Anteil
			if player and is_instance_valid(player) and player.global_position.distance_to(a[0]) < Game.GROUP_XP_RANGE:
				Game.add_group_xp(a[1])
		"wavemus":   # Host: Welle läuft / ist vorbei (Kampfmusik beim Mitspieler)
			_wave_on_remote = a[0]
		"wleft":   # Host: wo die letzten Wellengegner sind (Punkte auf der Karte)
			wave_left = a[0]
		"wsay":   # Host: was ein Arbeiter tut und warum er nicht arbeitet [id, Tätigkeit, Grund]
			var ww = net_nodes.get(a[0])
			if ww and is_instance_valid(ww) and ww.puppet:
				ww.r_act = a[1]
				ww.r_idle = a[2]
		"yday":   # Host: Tagesbilanz der Arbeiter (Produktionsübersicht)
			yield_days.append([a[0], a[1]])
			day_yield.clear()
		"ytoday":   # Host: was heute schon ins Lager kam
			day_yield = a[0]
		"wtext":   # Host: Wellen-Ansage oben
			Game.set_wave_text(a[0])
		"wdir":   # Host: Glocke hat geläutet, Richtung der nächsten Welle (Kompass)
			Game.wave_dir = a[0]
		"wplan":   # Host: der Wachturm hat die Trupps der Nacht gesehen
			raid.show_plan(a[0])
		"xpon":   # ein Mitspieler hat die Einleitung geschafft: Erfahrung für alle frei
			if not Game.xp_unlocked:
				Game.xp_unlocked = true
				Game.notify("%s finished the introduction – you gain experience now, too" % (a[0] if a.size() > 0 else "A teammate"))
				Game.scholar_start()
				Game.quest_changed.emit()
		"killxp":   # [Peer, Erfahrung] – nur der gemeinte Spieler nimmt sie
			if Net.active and a[0] == multiplayer.get_unique_id():
				Game.add_xp("combat", a[1])
		"bp":
			Game.unlock_blueprint(a[0])
		"totemgold":   # [Lohn am Totem, Feuer aus]
			totem_gold = a[0]
			fire_out = a[1]
		"bolt":   # Blitz einer Gewitternacht (Schaden rechnet der Host)
			lightning_bolt(a[0])
		"pactask":   # [Opfer, Peer]: Mitspieler bittet um einen Segen
			if Net.hosting:
				net_quiet = false
				ask_pact(a[0], a[1])
		"pact":   # [Opfer, wer bezahlt]: gilt heute Nacht für alle
			_set_pact(a[0], a[1] == multiplayer.get_unique_id())
		"choose":   # Mitspieler antwortet dem Totem
			if Net.hosting:
				net_quiet = false
				story.choose(a[0])
		"finale":   # die letzte Nacht steht bevor
			story.set_finale(a[0], a[1])
		"ending":
			story.show(a[0])
		"ach":   # Erfolg für alle
			Game.unlock_achievement(a[0])
		"totemtake":   # Mitspieler holt den Lohn ab
			if Net.hosting:
				net_quiet = false
				take_totem_gold()
		"totem":   # ein Mitspieler hat das Feuer ausgebaut [Stufe]
			get_node("Camp/Totem").grown(a[0])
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
					Game.announce("A resource trader moves into the castle")
		"rival":   # Host: Zustand eines fremden Lagers [Nummer, Zustand]
			rivals.apply(a[0], a[1])
		"tax":   # Host: Stand der Abgaben
			tax.load_state(a[0])
		"diplo":   # Host: Stand der Diplomatie
			diplo.load_state(a[0])
		"diplosay":   # Host: Antwort eines Königs
			diplo.changed.emit(a[0], a[1])
		"diplodo":   # Mitspieler hat im Diplomatie-Menü etwas gewählt
			if Net.hosting:
				net_quiet = false
				diplo.act(a[0], a[1])
		"taxdo":   # Mitspieler hat mit dem Steuereintreiber gesprochen
			if Net.hosting:
				net_quiet = false
				tax.act(a[0], player.global_position)
		"rloot":   # jemand hat ein Lager eines fremden Königs geplündert [Lager, Stück, Stunde]
			rivals.took(a[0], a[1], a[2])
		"rhit":   # Mitspieler schlägt auf ein Bauwerk eines fremden Lagers ein [Lager, Stück, Schaden]
			rivals.net_hit(a[0], a[1], a[2])
		"heat":   # Host: Heizen [Einstellung, Wärme, warm?, Stunden ohne Wärme]
			if Net.is_client():
				heating.mode = a[0]
				heating.fuel = a[1]
				heating.warm = a[2]
				heating.cold_h = a[3]
		"heatmode":
			if Net.hosting:
				heating.mode = a[0]
		"site_clear":   # Host: Ruine oder Feindlager ist leer gekämpft
			if a[0] in ["ruins", "camps"] and a[1] < get(a[0]).size():
				get(a[0])[a[1]].cleared = true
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
		"bfx":
			EnemyScript.special_fx(a[0], a[1], a[2], a[3])
		"rstart":   # Forschung ist wieder gemeinsam: Start [id, Restzeit]
			start_research(a[0], true)
			if a.size() > 1 and Game.research_active == a[0]:
				Game.research_left = a[1]
		"lmloot":   # Steinkreis/Brunnen wurde geplündert
			landmark_looted(a[0], true)
		"lmday":   # Altar eines Steinkreises heute schon berührt
			landmarks[a[0]].claim_day = a[1]
		"csum":   # Fluch am Altar: Tote erheben sich (Gegner entstehen beim Host)
			if not Net.is_client():
				circle_summon(a[0], a[1])
		"rpay":   # gemeinsame Forschung: Mitspieler hat eingezahlt [id, Rohstoff, Menge]
			Game.add_research_paid(a[0], a[1], a[2])
			Game.inventory_changed.emit()
		"scholar":
			spawn_scholar(true)
		"drop":
			_spawn_drop(a[0], a[1], a[2], a[3], a[4], false, a[5] if a.size() > 5 else 0.0)
		"dpick":
			for d in get_tree().get_nodes_in_group("drops"):
				if d.uid == a[0]:
					d.queue_free()
		"bgrass":
			var gs = net_struct(a[0])
			if gs and is_instance_valid(gs) and gs.id == "dirt_block":
				set_block_grass(gs, a[1])
		"cgun_hp":
			if a[0] >= 0 and a[0] < castle_guns.size() and is_instance_valid(castle_guns[a[0]]):
				var g = castle_guns[a[0]]
				g.hp = minf(g.hp, a[1])
				if g.hp <= 0:
					g.destroyed(false)
		"spell":
			var sp := Area3D.new()
			sp.set_script(preload("res://scripts/spell.gd"))
			sp.visual = true
			add_child(sp)
			sp.setup(a[0], a[1], a[2])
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


## Gras weicht beim Durchlaufen zur Seite (shaders/grass.gdshader): Füße des eigenen Spielers und bis zu drei Mitspieler.
func _grass_push() -> void:
	var feet: Array[Vector3] = []
	if player and is_instance_valid(player):
		feet.append(player.global_position)
	for r in Net.remotes.values():
		if feet.size() < 4 and is_instance_valid(r) and r.get("hitbox") and is_instance_valid(r.hitbox):
			feet.append(r.hitbox.global_position)
	for i in 4:
		var p: Vector3 = feet[i] if i < feet.size() else Vector3(0, -1000, 0)
		RenderingServer.global_shader_parameter_set("grass_push_%d" % i, Vector4(p.x, p.y, p.z, 0.0))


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
	var d := {"version": 1, "rules": Game.rules.duplicate(), "seed": world_seed, "hour": hour, "day": day_count, "wave": wave, "wave_paid": wave_paid, "raid": raid.shown, "totem_gold": totem_gold, "fire_out": fire_out, "pact": pact, "nemesis": nights.nemesis, "story": story.save(), "weather": weather,
		"dig_log": dig_log, "dug": dug, "washed": washed, "wear": wear, "house_paths": house_paths, "fog": fog, "game": Game.save_state(),
		"player": {"pos": bigcave.top_pos(room.save_pos(player.global_position)), "rot": player.rotation.y, "hp": player.hp},
		"merchant": has_node("Haendler"), "castles_won": castles_won, "trade_sold": trade_sold, "kills": kill_count, "camp_level": camp_level,
		"research": Game.research, "research_active": Game.research_active, "research_left": Game.research_left, "landmarks_looted": landmarks.map(func(l): return l.looted), "circle_days": landmarks.map(func(l): return l.get("claim_day", -1)), "research_paid": Game.research_paid,
		"guests": Net.guest_saves.duplicate(true)}
	d.mines = mines.map(func(m): return m.discovered)
	d.mines_cleared = mines.map(func(m): return m.get("cleared", false))
	d.sites_cleared = {"ruins": ruins.map(func(o): return o.get("cleared", false)), "camps": camps.map(func(o): return o.get("cleared", false))}
	d.dg_doors = dungeon_doors.filter(func(o): return o.opened).map(func(o): return o.idx)
	d.dg_cleared = dungeons.map(func(o): return o.get("cleared", false))
	d.pitch_found = pitch_spots.map(func(ps): return ps.found)
	d.scholar = has_node("Camp/Scholar")
	d.yield_days = yield_days
	d.rivals = rivals.save()
	d.tax = tax.save()
	d.diplo = diplo.save()
	d.citadel = citadel
	d.bays = bays
	d.road = road.save()
	d.wild = wildlife.save()
	d.bigcave = bigcave.save()
	d.film = film.save()
	d.herds = herds.save()
	d.live_water = live_water.save()
	d.heat = heating.save()
	d.wave_foes = get_tree().get_nodes_in_group("wave_foes").filter(func(e): return e.hp > 0 and not e.is_queued_for_deletion()).map(func(e): return [e.kind, e.global_position, e.hp, e.level, e.mount.coat if e.mount else -1, e.engine.crew_left if e.engine else 0])
	d.late_troops = late_troops.duplicate(true)
	d.drops = get_tree().get_nodes_in_group("drops").filter(func(o): return not o.taken).map(func(o): return [o.uid, bigcave.top_pos(room.save_pos(o.global_position) if o.global_position.y < room.DEEP * 0.5 else o.global_position), o.item, o.amount, o.wear, o.age])
	d.day_yield = day_yield
	var gd := []
	for i in castle_guns.size():
		if not is_instance_valid(castle_guns[i]) or castle_guns[i].hp <= 0:
			gd.append(i)
	d.guns_down = gd
	var npcs := {}
	for n in get_tree().get_nodes_in_group("inhabitants"):
		if not "stage" in n:   # Sklavenhändler am Feuer: hat keine Aufträge
			continue
		npcs[n.npc_name] = {"stage": n.stage, "talked": n.talked, "hp": n.hp}
	d.npcs = npcs
	d.free_plots = true
	d.yards = true
	d.big_fires = true   # Lagerfeuer 2x2
	d.house_hp = true
	var sts := []
	for s in get_children():
		if not s.is_in_group("structures") or s.hp <= 0 or s.cells.is_empty():
			continue
		var e := {"id": s.id, "cell": s.cells[0], "hp": s.hp, "level": s.level, "rp": s.get_meta("rp", 0), "by": s.get_meta("by", "")}
		e.rot = s.get_meta("axis", 0) + (2 if s.get_meta("axis", 0) >= 2 else 0) + (2 if s.get_meta("inner", 1) < 0 else 0) if s.id == "palisade" else (s.get_meta("diag") if s.has_meta("diag") else posmod(roundi(s.rotation.y / (PI / 2)), 4))
		if s.has_meta("small"):
			e.rot += 4
		if s.has_meta("beam"):
			e.rot = s.get_meta("beam")
		elif s.has_meta("step") or s.has_meta("bracket"):
			e.rot = s.get_meta("step", s.get_meta("bracket", 0))
		if s.has_meta("hb"):
			e.rot = s.get_meta("hb")
		if s.has_meta("stones"):
			e.stones = s.get_meta("stones")
		if s.has_meta("built"):   # Marktstand: seit wann er steht
			e.built = s.get_meta("built")
		if s.repair_wait() > 0.0:
			e.hurt = s.repair_wait()
		if s.inv:
			e.slots = s.inv.slots.duplicate(true)
		if s.has_meta("water"):
			e.water = s.get_meta("water")
		if s.has_meta("burn"):
			e.burn = s.get_meta("burn")
		if s.has_meta("pitch"):
			e.pitch = s.get_meta("pitch")
		if s.get_meta("out", false):
			e.out = true
		if s.get_meta("grass", false):
			e.grass = true
		if s.has_meta("akind"):
			e.akind = s.get_meta("akind")
		if s.get_meta("noline", false):   # Marktplatz: Rand ausgeblendet
			e.noline = true
		if not s.get_meta("want", {}).is_empty():   # Mindestbestand im Lager
			e.want = s.get_meta("want").duplicate()
		if not s.get_meta("herd", {}).is_empty():   # Hühner und Schafe am Bauernhof
			e.herd = s.get_meta("herd").duplicate()
		for k in ["furn", "work", "up", "sprung"]:   # Möbel, Vorrat in Mühle/Räucherei/Bienenstock, hochgezogene Zugbrücke
			if s.has_meta(k):
				e[k] = s.get_meta(k)
		if s.id == "altar":   # Altar-Mana und eingelegter Stab
			e.amana = s.altar_mana()
			e.wands = s.altar_wands().duplicate(true)
		sts.append(e)
	d.structures = sts
	d.letters = Game.letters.duplicate(true)
	d.beacon = get_node("Camp/Totem").stage
	d.bank_keep = bank_keep
	d.mount_streams = mount_streams
	d.high_lake = high_lake
	d.oasis = oasis
	d.river = river
	d.bracket_decks = true
	d.decks = true   # Balken tragen ihren Boden als eigene Bauten (siehe load)
	var crops := []
	for c in farmland:
		var e := {"cell": c}
		var p = planted.get(c)
		if p and is_instance_valid(p):
			e.item = p.item
			e.ripe = p.ripe
			e.left = p.grow_left
			e.farm = p.farm_perk
			if p.wet > 8.0:   # gegossen (bis 8 s: nur der Graben daneben)
				e.wet = p.wet
		crops.append(e)
	d.farmland = crops
	d.wild_picked = wild_picked
	_save_nature(d)
	d.planted_trees = get_tree().get_nodes_in_group("planted_trees").filter(func(t): return t.hp > 0).map(func(t): return [t.get_meta("planted"), t.age])
	var ws := []
	for w in get_tree().get_nodes_in_group("workers"):
		if not w.is_alive():
			continue
		ws.append({"name": w.worker_name, "stats": w.stats.duplicate(), "job": w.job, "area": w.area.duplicate(),
			"gear": w.gear.duplicate(), "bag": w.bag.slots.duplicate(true), "hp": w.hp, "pos": w.global_position,
			"idle": w.idle_spot, "hunger": w.hunger, "xp": w.xp.duplicate(), "thirst": w.thirst, "mood": w.mood, "water_q": w.water_q, "bought": w.bought, "job_t": w.job_t, "tool_wear": w.tool_wear, "hat": w.hat_hue, "fights": w.fights, "hold": w.hold, "hold_pos": w.hold_pos, "carry": w.carry.duplicate()})
	d.workers = ws
	return d


## Bäume, Felsen, Stöcke und Kiesel genau so sichern, wie sie jetzt dastehen. Allein aus der Weltzahl kommen sie nicht
## gleich zurück: gegrabene Erde verschiebt den Zufall, und Gefälltes stünde wieder da – auch mitten in der Basis.
func _save_nature(d: Dictionary) -> void:
	var planted_at := {}
	for t in get_tree().get_nodes_in_group("planted_trees"):
		planted_at[t.get_meta("planted")] = true
	var trees := PackedInt32Array()
	for c in tree_cells:
		if not planted_at.has(c):
			trees.append(c.x)
			trees.append(c.y)
	d.trees = trees
	var hurt := []   # angeschlagene Bäume: Feld -> Schläge übrig
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.hp > 0 and t.hp < t.hp_max and not t.has_meta("planted"):
			hurt.append([Vector2i(floori(t.global_position.x), floori(t.global_position.z)), t.hp])
	d.trees_hurt = hurt
	var rocks := []   # [Feld, Höhe, Schläge übrig, Feld des Steins darüber oder null]
	for r in get_tree().get_nodes_in_group("field_rocks"):
		if r.hp <= 0 or r.is_queued_for_deletion():
			continue
		var up = r.get_meta("above") if r.has_meta("above") else null
		rocks.append([r.get_meta("cell"), r.position.y, r.hp, up.get_meta("cell") if is_instance_valid(up) and up.hp > 0 else null])
	d.rocks = rocks
	d.rock_goal = _rock_goal
	var picks := []
	for p in get_tree().get_nodes_in_group("pickups"):
		if not p.is_queued_for_deletion():
			picks.append([p.item_id, p.position])
	d.pickups = picks
	d.pick_goal = _pick_goal


## Gespeicherte Felsen hinstellen (statt der neu gewürfelten).
func _load_rocks(list: Array) -> void:
	var mat := _block_material()
	var by_cell := {}
	for e in list:
		var c: Vector3i = e[0]
		var b := _rock_cube(mat, c.x, c.y, c.z)
		if _rock_mesh == null:
			b.position.y = e[1]
		else:   # nicht die gespeicherte Höhe: ältere Spielstände haben Steine halb im Boden
			b.position.y = ground_y(c.x + 0.5, c.z + 0.5)
		b.hp = e[2]
		b.add_to_group("field_rocks")
		by_cell[c] = b
	for e in list:
		if e[3] != null and by_cell.has(e[3]):
			by_cell[e[0]].set_meta("above", by_cell[e[3]])
			if _rock_mesh != null:
				by_cell[e[3]].position.y += ROCK_STEP


## Stöcke und Kiesel: aufgehobene weg, nachgewachsene dazu.
func _load_pickups(d: Dictionary) -> void:
	if not d.has("pickups"):
		return
	_pick_goal = d.get("pick_goal", {}).duplicate()
	var want := {}
	for e in d.pickups:
		want[[e[0], Vector2i(roundi(e[1].x * 10.0), roundi(e[1].z * 10.0))]] = e[1]
	for p in get_tree().get_nodes_in_group("pickups"):
		var k := [p.item_id, Vector2i(roundi(p.position.x * 10.0), roundi(p.position.z * 10.0))]
		if want.has(k):
			want.erase(k)
		else:
			p.queue_free()
	for k in want:
		spawn_regen_pickup(k[0], want[k])


## Ältere Spielstände kennen die Bäume und Felsen nicht: wenigstens räumen, was zu nah an Bauwerken und Äckern steht.
func _clear_base_nature() -> void:
	var near := {}
	var cells := {}
	for c in structures:
		var k := Vector2i(c.x, c.z)
		var thin: bool = is_instance_valid(structures[c]) and structures[c].id in ["path", "bridge", "fence", "torch"]   # Wege im Wald: nur das Feld selbst
		cells[k] = maxi(cells.get(k, 0), 1 if thin else 3)
	for c in farmland:
		cells[c] = 3
	for c: Vector2i in cells:
		var r: int = cells[c]
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				near[c + Vector2i(dx, dz)] = true
	for g in ["harvest_wood", "field_rocks"]:
		for n in get_tree().get_nodes_in_group(g):
			if n.has_meta("planted") or not near.has(Vector2i(floori(n.position.x), floori(n.position.z))):
				continue
			if g == "harvest_wood":
				tree_felled(n.position)
			n.queue_free()


func _clear_rival_nature() -> void:
	for lm in landmarks:
		if lm.kind != "rival":
			continue
		for g in ["harvest_wood", "field_rocks", "pickups"]:
			for n in get_tree().get_nodes_in_group(g):
				if Vector2(n.position.x - lm.center.x, n.position.z - lm.center.y).length() < lm.r:
					if g == "harvest_wood":
						tree_felled(n.position)
					n.queue_free()


## Nach dem Erzeugen der Welt: Bauwerke, Arbeiter und Spieler wiederherstellen.
func _load_rest(d: Dictionary) -> void:
	net_quiet = true
	_load_rest_inner(d)
	net_quiet = false


func _load_rest_inner(d: Dictionary) -> void:
	Game.no_fire_arrows(d)
	Game.load_state(d.get("game", {}))
	if not Net.is_client():
		Net.guest_saves = d.get("guests", {}).duplicate(true)
	if Net.is_client():   # Rucksack, Leiste, Fähigkeiten sind pro Spieler: Mitspieler fangen leer an
		var axe := Game.has_axe
		var bps := Game.blueprints.duplicate()
		var gold := Game.money
		var waves := Game.waves_done
		var mine = d.get("guests", {}).get(Net.my_name)   # schon einmal mitgespielt: eigener Stand zurück
		Game.reset()
		if mine is Dictionary and mine.has("game"):
			Game.load_state(mine.game)
			d.player = mine.get("player", {})
		else:
			if axe:
				Game.give_axe()
			d.erase("player")
			Game.letters = d.get("letters", []).duplicate(true)   # neu dabei: was noch ungelesen beim Host liegt, erklärt auch ihm die Lage
			if not Game.letters.is_empty():
				Game.letter_came.emit()
		for b in bps:   # Baupläne gehören allen (auch neuen Mitspielern, deren Quest beim Host schon erledigt ist)
			if b not in Game.blueprints and not Game.research_blueprint(b):   # ... außer erforschte: jeder forscht für sich
				Game.blueprints.append(b)
		Game.money = gold
		Game.waves_done = waves   # Aufträge (Game.quests, npc_progress) bleiben pro Spieler
		if d.get("game", {}).get("xp_unlocked", false):   # Host ist über die Einleitung hinaus: Mitspieler sammelt gleich Erfahrung wie er
			Game.xp_unlocked = true
			Game.scholar_start()
		# Forschung ist gemeinsam: Stand des Hosts übernehmen (eigene frühere Forschung bleibt dazu erhalten)
		for rid in d.get("research", {}):
			if not Game.research.has(rid) and Game.RESEARCH.has(rid):
				Game.research[rid] = true
				for bp in Game.RESEARCH[rid].get("blueprint", []):
					Game.unlock_blueprint(bp, false)
		Game.research_active = d.get("research_active", "")
		Game.research_left = d.get("research_left", 0.0)
		Game.research_paid = d.get("research_paid", {}).duplicate(true)
		net_send.call_deferred("rlist", [multiplayer.get_unique_id(), Game.research.keys()])   # eigene Forschung dem Host melden
		Game.inventory_changed.emit()
		Game.quest_changed.emit()
	hour = d.get("hour", 8.0)
	kill_count = d.get("kills", 0)
	set_camp_level(d.get("camp_level", 1))
	if not Net.is_client() and not d.get("game", {}).has("research"):   # älterer Spielstand: Forschung stand in der Welt
		Game.research = d.get("research", {})
		Game.research_active = d.get("research_active", "")
		Game.research_left = d.get("research_left", 0.0)
		Game.research_paid = d.get("research_paid", {})
	heating.load_state(d.get("heat", {}))
	get_node("Camp/Totem").grown(d.get("beacon", 0), true)   # Mitspieler: das Feuer ist so weit wie beim Host
	if not Net.is_client():
		Game.letters = d.get("letters", [])
		if not Game.letters.is_empty():
			Game.letter_came.emit()
	live_water.load_state(d.get("live_water", {}))
	if d.has("diplo"):
		diplo.load_state(d.diplo)
	if d.has("tax"):
		tax.load_state(d.tax)
	if d.has("rivals"):
		rivals.load_state(d.rivals)
	else:   # älterer Spielstand: am neuen Platz der fremden Lager Bäume und Felsen räumen
		_clear_rival_nature.call_deferred()
	var lml: Array = d.get("landmarks_looted", [])
	for i in mini(lml.size(), landmarks.size()):
		landmarks[i].looted = lml[i]
	if Game.research.has("scouting"):
		_reveal_map()
	day_count = d.get("day", 1)
	var lcd: Array = d.get("circle_days", [])
	for i in mini(lcd.size(), landmarks.size()):
		landmarks[i].claim_day = lcd[i]
		if lcd[i] == day_count:   # heute schon freigekämpft: der Kreis bleibt bis Mitternacht leer
			for e in get_tree().get_nodes_in_group("circle_foes"):
				if e.get_meta("circle", -1) == i:
					e.queue_free()
	Game.rules = Game.rules_from_save(d.get("rules", {}))   # Spielregeln der Welt (Mitspieler bekommen die des Hosts)
	wave = d.get("wave", 0)
	wave_paid = d.get("wave_paid", wave)   # ältere Stände: als bezahlt ansehen
	raid.resume(d.get("raid", []))
	totem_gold = int(d.get("totem_gold", 0))
	fire_out = d.get("fire_out", false)
	pact = d.get("pact", "")
	road.load_events.call_deferred(d.get("road", []))
	wildlife.load_state(d.get("wild", {}))
	bigcave.load_state(d.get("bigcave", []))
	film.load_state.call_deferred(d.get("film", []))
	nights.nemesis = d.get("nemesis", {})
	story.load_from(d.get("story", {}))
	get_node("Camp/Totem").apply_kind()
	pyre.power = -1.0
	Game.waves_done = maxi(Game.waves_done, wave)
	weather = d.get("weather", "clear")
	weather_k = 0.0 if weather == "clear" else 1.0
	for c in dug:
		_remove_grass(c)
	for c in washed:
		_remove_grass(c)
	var f: PackedByteArray = d.get("fog", PackedByteArray())
	if f.size() == SIZE * SIZE * 2:   # nicht mit fog.size() vergleichen: die Nebelkarte entsteht erst beim ersten Aufdecken
		fog = f
		fog_ver += 1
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
	var sc: Dictionary = d.get("sites_cleared", {})
	for list in sc:
		for i in mini(sc[list].size(), get(list).size()):
			get(list)[i].cleared = sc[list][i]
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_meta("site") and get(e.get_meta("site")[0])[e.get_meta("site")[1]].get("cleared", false):
			e.queue_free()
		elif e.has_meta("mine") and mines[e.get_meta("mine")].get("cleared", false):
			e.queue_free()
		elif e.has_meta("dungeon") and dungeons[e.get_meta("dungeon")].get("cleared", false):
			e.queue_free()   # bezwungener Dungeon bleibt leer
	var pf: Array = d.get("pitch_found", [])
	for i in mini(pf.size(), pitch_spots.size()):
		pitch_spots[i].found = pf[i]
	trade_sold = d.get("trade_sold", {})
	for cw in d.get("castles_won", []):
		_win_castle(cw.i, cw.pos)
		if cw.i < caves.size() and caves[cw.i].get("style", "") == "royal":
			royal_done = true
		if cw.i < caves.size() and caves[cw.i].get("style", "") == "citadel":
			citadel_done = true
	for i in d.get("guns_down", []):
		if i < castle_guns.size() and is_instance_valid(castle_guns[i]):
			castle_guns[i].queue_free()
	var npcs: Dictionary = d.get("npcs", {}).duplicate()
	for old in Game.NPC_RENAME:   # older saves: German NPC names
		if npcs.has(old):
			npcs[Game.NPC_RENAME[old]] = npcs[old]
	if d.get("scholar", npcs.has("Scholar")):
		spawn_scholar(true)
	yield_days = d.get("yield_days", []).duplicate(true)
	day_yield = d.get("day_yield", {}).duplicate()
	for n in get_tree().get_nodes_in_group("inhabitants"):
		if npcs.has(n.npc_name):
			if not Net.is_client() and not Game.npc_progress.has(n.npc_name):   # älterer Spielstand: Fortschritt aus der Welt
				n.stage = npcs[n.npc_name].stage
				n.talked = npcs[n.npc_name].talked
			n.hp = npcs[n.npc_name].hp
			if n.has_method("_update_label"):
				n._update_label()
	var sts: Array = d.get("structures", []).filter(func(e): return e.id != "platform") + d.get("structures", []).filter(func(e): return e.id == "platform")
	var old_well := false
	for e in sts:   # Boden zuletzt: er richtet sich nach seinem Balken
		if e.id == "magic_table":   # Magietisch gibt es nicht mehr
			continue
		if e.id == "well" and maxi(absi(e.cell.x), absi(e.cell.z)) < 7:   # alter Brunnen auf seinem festen Platz am Feuer: zieht unten auf den Markt um
			old_well = true
			continue
		if e.id in OLD_PLOTS and not d.get("free_plots", false):   # älterer Spielstand: fester Platz und Drehung von früher
			e.cell = plot_cell(e.id)
			e.rot = OLD_PLOTS[e.id].rot
		if e.id == "campfire" and not d.get("big_fires", false):   # bis 23. Dez 2026 ein Feld groß: bleibt so
			e.rot = posmod(e.rot, 4) + 4
		if e.id in Game.HOUSE_BEDS and not d.get("yards", false):   # bis 23. Dez 2026 ohne Garten: bleibt klein, damit nichts im Weg steht
			e.rot = posmod(e.rot, 4) + 4
		if e.id in RECT and e.rot == 2:   # gesichert in Vierteldrehungen, gebaut wird in halben: stand sonst nach dem Laden verkehrt herum
			e.rot = 1
		if e.id == "pit_trap" and h_at(e.cell.x, e.cell.z) >= e.cell.y:   # bis 24. Dez 2026 lag sie auf dem Boden: Loch darunter ausheben
			e.cell.y -= 1
			for q in _cells_for("pit_trap", e.cell):
				_dig_apply(q.x, q.z, e.cell.y - 1)
		place_structure(e.id, e.cell, e.rot, int(e.get("rp", -1)), e.get("by", ""))   # ältere Stände: Forschung des Ladenden
		var s = structures.get(e.cell)
		if s == null:
			continue
		s.hp = e.hp
		if e.id in Game.HOUSE_BEDS and not d.get("house_hp", false):   # Häuser halten seitdem mehr aus: gleicher Zustand in Prozent
			s.hp = minf(s.max_hp, e.hp * Game.BLUEPRINTS[e.id].hp / HouseYard.OLD_HP[e.id])
		if e.has("hurt"):
			s.hurt_t = t - s.REPAIR_WAIT + e.hurt
		if e.has("akind"):
			s.set_meta("akind", e.akind)
		if e.has("want"):
			s.set_meta("want", e.want)
		if e.has("noline"):
			s.set_meta("noline", true)
		if e.has("herd"):
			s.set_meta("herd", e.herd)
		for k in ["furn", "work", "up", "sprung"]:
			if e.has(k):
				s.set_meta(k, e[k])
		if s.has_node("Works"):
			s.get_node("Works").old_stock()
		if e.has("amana"):
			s.set_meta("amana", e.amana)
			if e.has("wands"):
				s.set_meta("wands", e.wands.duplicate(true))
			else:   # ältere Stände: ein Stab im Fach
				s.set_meta("wand", e.get("wand", ""))
				s.set_meta("wand_wear", e.get("wand_wear", 0.0))
		if s.id in LEVELS and e.level > 1:
			s.level = e.level
			s.inv.resize(LEVELS[s.id][s.level - 1])
		if e.has("slots") and s.inv:
			s.inv.slots = e.slots
			s.inv.fit(LEVELS[s.id][s.level - 1] if s.id in LEVELS else STORE_SLOTS[s.id])   # ältere Stände: das Lager hatte andere Größen
			s.inv.changed.emit()
		if e.has("water"):
			s.set_barrel(e.water)
		if e.has("built"):
			s.set_meta("built", e.built)
			s.set_meta("told", 99)   # der Brief kam schon beim Bauen
		if e.has("stones"):
			s.set_meta("stones", int(e.stones))
			high.show_stones(s)
		if e.has("burn"):
			s.set_meta("burn", e.burn)
		if e.has("pitch"):
			if s.id == "brazier":   # ältere Stände: die Schale hatte noch kein Fach
				s.inv.add("pitch", int(e.pitch))
			else:
				s.set_meta("pitch", e.pitch)
		if e.get("out", false):
			s.set_meta("out", true)
		if e.get("grass", false):
			set_block_grass(s, true)
	if not d.get("decks", false) or not d.get("bracket_decks", false):   # ältere Stände: Balken waren ohne Boden begehbar, sie bekommen ihn geschenkt
		for b in get_tree().get_nodes_in_group("span"):
			if b.id == "bracket" or b.id == "beam" and not d.get("decks", false):
				for c: Vector3i in b.cells:
					if bare_beam(c):
						place_structure("platform", c + high.DECK, 0, 0)
	if not Net.is_client():
		_old_market(d.get("merchant", false), old_well)
	wild_picked = d.get("wild_picked", []).duplicate()
	for wp in wild_picked:
		var wc := _find_near("crops", wp)
		if wc and not wc.planted:
			wc.queue_free()
	for e in d.get("farmland", []):
		_make_plot(e.cell)
		if e.has("item"):
			var h := h_at(e.cell.x, e.cell.y)
			if plant_crop(e.item, Vector3(e.cell.x + 0.5, h, e.cell.y + 0.5), (Game.PERK_BITS.farming if e.farm else 0) if e.has("farm") else -1):
				var c = planted[e.cell]
				c.grow_left = e.left
				if e.has("wet"):
					c.water()
					c.wet = e.wet
				if e.ripe:
					c._regrow()
	if d.has("trees"):
		_load_pickups(d)
	else:
		_clear_base_nature()
	for e in d.get("planted_trees", []):
		_plant_tree(e[0], e[1])
	for e in ([] if Net.is_client() else d.get("workers", [])):   # Mitspieler: Arbeiter kommen als Abbilder vom Host
		var w = spawn_worker(e.name, e.stats, true)
		w.idle_spot = e.idle if not _idle_blocked(e.idle) else free_idle_spot()   # alte Stände: nicht auf dem Platz des Sklavenhändlers
		w.global_position = e.pos + Vector3.UP * 0.2
		w.fights = e.get("fights", 0)
		w.dye_hat(e.get("hat", w.hat_hue))
		w.hold = e.get("hold", false)
		w.hold_pos = e.get("hold_pos", e.pos)
		w.hp = e.hp
		w.hunger = e.hunger
		w.thirst = e.get("thirst", 100.0)
		w.mood = e.get("mood", 70.0)
		w.water_q = e.get("water_q", 1.0)
		w.bought = e.get("bought", 0)
		w.xp = e.xp
		w.bag.slots = e.bag
		w.set_job(e.job if e.job != "pitch" else "", true)   # Pechsammler gibt es nicht mehr: ohne Arbeit
		if not e.area.is_empty() and not (w.job == "farm" and e.area.has("lake")):   # Bauern arbeiten jetzt am Bauernhof, nicht mehr am See
			w.set_area(e.area)
		w.job_t = e.get("job_t", -1000.0)   # ältere Stände: Beruf frei
		w.gear = e.gear   # erst nach dem Beruf: sonst legt set_job das Werkzeug ab
		w.tool_wear = e.get("tool_wear", 0)
		w.carry = e.get("carry", {})
		w.delivering = not w.carry.is_empty()   # bringt erst weg, was er auf dem Rücken hatte
		w._refresh_bundle()
		w._refresh_gear()
		w._update_label()
	herds.load_state(d.get("herds", {}), d.get("horses", []))
	var p: Dictionary = d.get("player", {})
	if p.has("pos"):
		player.global_position = p.pos + Vector3.UP * 0.2
		player.rotation.y = p.rot
		player.hp = p.hp
		Game.player_hp = p.hp
	for o in d.get("drops", []):   # was am Boden lag (Mitspieler behalten die Nummern des Hosts, damit das Aufheben zusammenpasst)
		_drop_seq += 1
		_spawn_drop(o[0] if Net.is_client() else 1000000 + _drop_seq, o[1], o[2], o[3], Vector3.ZERO, false, o[4], o[5])
	if not Net.is_client():   # übrige Wellengegner wieder hinstellen (Mitspieler bekommen Abbilder)
		for wf in d.get("wave_foes", []):
			var foe := _wave_spawn(wf[0], wf[1] + Vector3.UP * 0.3)
			foe.set_level(wf[3])
			foe.hp = wf[2]
			if wf.size() > 4 and wf[4] >= 0:
				foe.set_mount(wf[4])
			if wf.size() > 5 and foe.engine:   # leerer Belagerungsturm füllt sich nicht wieder
				foe.engine.crew_left = wf[5]
		for t in d.get("late_troops", []):
			_send_later(t[0], t[1], t[2], t[3], t[4])
	_update_daylight()
	if Net.is_client():
		Game.announce("Playing with %s – day %d" % [Net.last_ip, day_count])


func _advance_time(delta: float) -> void:
	var before := hour
	var night_fast := 2.0 if (hour >= 20.0 or hour < 6.0) else 1.0   # Nacht vergeht doppelt so schnell
	hour += delta * Game.rule("tempo") * night_fast * ((24.0 - 8.0) / FIRST_DAY if day_count == 1 else 24.0 / DAY_LENGTH)
	if hour >= 24.0:
		hour -= 24.0
		_circle_midnight()   # Steinkreise: Blitz, neue Wächter
		if dusk.attack_night():
			get_node("Camp/Totem").flare()
		if not game_over and Game.has_axe and not Net.is_client():
			_start_wave()   # Punkt Mitternacht: große Welle (im Mehrspieler nur beim Host)
	if before < raid.SPY_HOUR and hour >= raid.SPY_HOUR and not game_over and Game.has_axe:
		raid.spy()
	if before < 18.0 and hour >= 18.0 and not game_over and Game.has_axe:
		nights.warn()
	if before < 22.0 and hour >= 22.0 and not game_over and Game.has_axe:
		_ring_bell()
	if before < 6.0 and hour >= 6.0:
		if not Net.is_client():
			wave_dawn()
			if Game.has_axe:
				raid.dawn()
		if nights.tonight() != "" and Game.has_axe:
			Game.add_stat("sn_" + nights.tonight())
		if Game.intro_done():
			story.seen += 1
		day_count += 1
		for k in trade_sold:   # der Markt erholt sich: jeden Tag ein Fünftel
			trade_sold[k] = int(trade_sold[k] * 0.8)
		if Game.has_axe and not game_over:
			Game.Profile.bank(self)
		if not Net.is_client():
			_day_report()
		if not game_over and Game.has_axe and get_tree().current_scene == self and not Net.is_client():
			save_game(true)   # Morgens wird automatisch gespeichert (nicht in Tests)
	_update_daylight()


## Was die Arbeiter seit dem letzten Morgen ins Lager gebracht haben (nur beim Host gezählt).
var day_yield := {}
var yield_days := []   # alle bisherigen Tage: [[Tag, {Ware: Menge}], ...] (Produktionsübersicht, Taste H)


func count_yield(items: Dictionary) -> void:
	for k in items:
		day_yield[k] = day_yield.get(k, 0) + items[k]
	net_send("ytoday", [day_yield])


## Morgens: kurzer Bericht über die Ernte des Vortags (geht auch an die Mitspieler).
func _day_report() -> void:
	yield_days.append([day_count - 1, day_yield.duplicate()])
	net_send("yday", [day_count - 1, day_yield.duplicate()])
	if day_yield.is_empty():
		return
	var ks := day_yield.keys()
	ks.sort_custom(func(a, b): return day_yield[a] > day_yield[b])
	var parts := []
	for k in ks.slice(0, 6):
		parts.append("%d %s" % [day_yield[k], Game.item_name(k)])
	if ks.size() > 6:
		parts.append("…")
	var text := "Report of day %d – the workers brought: %s" % [day_count - 1, ", ".join(PackedStringArray(parts))]
	day_yield.clear()
	Game.notify(text)
	net_send("report", [text])


# ---------------------------------------------------------------- Gelände
func _plan_ruins() -> void:
	# Jede Ruine hat ihre Bewohner: ein Totenacker, ein Kult, ein Spukort (Listen nie kürzen: gleiche Anzahl hält alte Welten gleich)
	# Ruinen: zufällige Richtungen (mit Abstand zueinander) und Entfernungen
	ruins = [
		{"r": rng.randf_range(_sp(75), _sp(95)), "blueprint": "", "guards": ["skeleton", "skeleton", "rat", "rat", "skeleton"]},
		{"r": rng.randf_range(_sp(105), _sp(125)), "blueprint": "", "guards": ["cultist", "cultist", "cultist", "skeleton", "cultist", "skeleton", "skeleton"]},
		{"r": rng.randf_range(_sp(140), _sp(165)), "blueprint": "", "guards": ["wraith", "witch", "skeleton", "wraith", "wraith", "wraith", "skeleton"]},
	]
	var a0 := rng.randf() * TAU
	var order := [0, 1, 2]
	_shuffle(order)
	for i in ruins.size():
		var r: Dictionary = ruins[i]
		r.angle = a0 + order[i] * TAU / 3.0 + rng.randf_range(-0.5, 0.5)
		r.center = Vector2i(roundi(cos(r.angle) * r.r), roundi(sin(r.angle) * r.r))
	# Höhlen: weit draußen, mit Abstand zu den Ruinen
	# Burgen: Schatztruhe und Vorratstruhe. Auf der Karte findet man nur noch die Baupläne für Katapult und Kanone.
	var cave_loot := [
		{"blueprint": ""},
		{"blueprint": "catapult"},
		{"blueprint": "cannon"},
	]
	for c in cave_loot:
		var spot := _free_spot(_sp(100.0), _sp(172.0), 40.0)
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
		rp = Vector2(cos(ra), sin(ra)) * rr.randf_range(238.0, 252.0)
		if caves.all(func(c): return rp.distance_to(Vector2(c.center)) > 75.0) and ruins.all(func(r): return rp.distance_to(Vector2(r.center)) > 45.0):
			break
	caves.append({"style": "royal", "center": Vector2i(roundi(rp.x), roundi(rp.y)), "blueprint": "",
		})
	# Feindlager: je weiter draußen, desto mehr und stärkere Gegner
	var camp_plan := [
		{"ring": Vector2(60.0, 90.0), "blueprint": "",
			"guards": ["orc", "orc", "orc", "orc_archer", "wolf", "wolf", "orc", "wolf"]},
		{"ring": Vector2(85.0, 125.0), "blueprint": "",
			"guards": ["orc", "orc", "orc", "orc", "orc_archer", "orc_archer", "wolf", "wolf", "orc"]},
		{"ring": Vector2(115.0, 155.0), "blueprint": "",
			"guards": ["orc", "orc", "orc", "orc", "orc_archer", "orc_archer", "wolf", "wolf", "orc", "orc_archer", "troll"]},
		{"ring": Vector2(140.0, 175.0), "blueprint": "",
			"guards": ["orc", "orc", "orc", "orc", "orc", "orc_archer", "orc_archer", "orc_archer", "wolf", "wolf", "wolf", "orc", "troll", "troll"]},
	]
	for c in camp_plan:
		var spot := _free_spot(_sp(c.ring.x), _sp(c.ring.y), 34.0)
		c.center = Vector2i(roundi(spot.x), roundi(spot.y))
		camps.append(c)
	# Höhlen: zwei Steinhöhlen (eine nah am Lager), weiter draußen eine Kupfer-
	# und ganz weit draußen eine Eisenhöhle
	for i in MINE_COUNT:
		var ore: String = MINE_ORES[i]
		var ring: Vector2 = {"stone": Vector2(60.0, 120.0), "copper": Vector2(120.0, 150.0), "iron": Vector2(150.0, 175.0)}[ore]
		var m := {}
		var qspot := Vector2.ZERO
		for attempt in 60:
			var spot := _free_spot(52.0, 66.0, 45.0) if i == 0 else _free_spot(_sp(ring.x), _sp(ring.y), 45.0)   # eine nah am Lager
			qspot = spot
			m = _gen_mine(Vector2i(roundi(spot.x), roundi(spot.y)))
			if not m.is_empty() and _mine_inland(m) and m.cells.keys().all(func(q): return Vector2(q).length() > 17.0):
				break   # nicht unter dem Lager hindurch
			m = {}
		if m.is_empty():
			continue
		if ore == "stone" and ResourceLoader.exists(QUARRY_MODEL):   # Welt-Zufall wie vorher verbraucht, nur statt Höhle ein Steinbruch
			quarries.append({"center": Vector2i(roundi(qspot.x), roundi(qspot.y)), "h": 0})
			continue
		m.discovered = false
		m.ore = ore
		m.name = MINE_NAMES[ore]
		mines.append(m)
	# Seen
	for i in 11:
		var spot := _free_spot(50.0, 50.0, 30.0) if i == 0 else _free_spot(85.0, HALF - 40.0, 40.0)
		lakes.append({"center": spot, "r": rng.randf_range(9.0, 16.0) if i > 0 else 9.0, "name": "Lake %d" % (i + 1)})
		lakes[-1]["frozen"] = biome(spot.x, spot.y) == BIOME_SNOW   # im Schneegebiet: zugefroren, begehbar
	_add_snow_lakes()


## Abstand vom Lager, weiter nach außen gerückt (aber nicht in den Randhügel).
func _sp(r: float) -> float:
	return minf(r * SPREAD, 250.0)   # weiter über die Karte verteilt (Küste beginnt bei ~296)


## Zufälliger Punkt im Ring rmin..rmax, mit Abstand zu Ruinen, Höhlen und Seen.
## Pechquellen: 3 Stück ganz weit draußen. Eigener Zufall, damit der Rest der Welt gleich bleibt.
func _plan_pitch() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + 4711
	pitch_spots = []
	var a0 := r.randf() * TAU
	for i in 3:
		var a := a0 + i * TAU / 3.0 + r.randf_range(-0.4, 0.4)
		var d := r.randf_range(_sp(150.0), _sp(185.0))
		pitch_spots.append({"center": Vector2i(roundi(cos(a) * d), roundi(sin(a) * d)), "found": false, "a": a, "d": d})


## Handelskarawane (scripts/caravan.gd): ab Tag 2 mit 1/3 je Tag (nie zwei Tage hintereinander), aus Norden oder Süden,
## auf einem von drei festen Wegen je Welt: vom Nordrand (Schnee) durch die Wiesen zum Südrand (Wüste), mit Abstand
## zum Lager. Unterwegs rastet sie auf einem freien Platz in der Wiese. Weg und Zeit hängen nur von Seed und Tag ab.
const CaravanScript := preload("res://scripts/caravan.gd")
const CARAVAN_CAMP_GAP := 50.0   # so weit bleiben die Wege vom Lager weg
var _caravan_t := 0.0
var _boss_told := -1      # Tag, an dem der Brief zur Boss-Nacht kam
var _caravan_told := -1   # Tag, an dem die Karawane schon gemeldet wurde
const CARAVAN_TELL_H := 8.0
var _cplan := {}
var _cplan_day := -1
var caravan_routes: Array = []   # [{"n": Vector2, "rest": Vector2, "s": Vector2}] (beim ersten Bedarf geplant)


## Karawanenstraßen: drei feste Wege je Welt, je einer quer (West → Ost) durch Schnee, Wiese und Wüste, mit Rastplatz.
## Wegsuche über ein grobes Raster: steile Hänge und Höhen kosten viel (die Straße geht um Berge herum), Seen, Burgen,
## Lager, Höhlen und Orte sind gesperrt, ebenso der Umkreis des Spielerlagers. Geplant, bevor die Bäume wachsen:
## auf Straße und Rastplatz steht kein Baum (road_cells, siehe _near_site). Gemalt in der Bodenkarte (soil B).
const ROAD_GRID := 4
var road_cells := {}   # Zelle -> true
var link_roads: Array = []   # Wege von der Wiesenstraße über den großen Fluss zur Wüstenstraße [PackedVector2Array]
const COAST_ROAD := 21.0     # so weit vor dem Kartenrand (Küstenlinie bei 18) endet jede Straße


## Alle Straßenstücke der Welt.
func road_lines() -> Array:
	var out := []
	for rt in caravan_routes:
		out.append(rt.p1)
		out.append(rt.p2)
	return out + link_roads


## Straße (erster Punkt = Kartenrand) am Strand enden lassen statt im Meer.
func _trim_road(pl: PackedVector2Array) -> PackedVector2Array:
	var i := pl.size() - 1
	while i > 0 and coast_d(pl[i - 1].x, pl[i - 1].y) < HALF - COAST_ROAD:
		i -= 1
	return pl.slice(i) if i < pl.size() - 1 else pl


func _road_blocked(p: Vector2) -> bool:
	if river and river_out(p.x, p.y) < 5.0:
		return true
	for l in lakes:
		if p.distance_to(Vector2(l.center)) < l.r + 4.0:
			return true
	for c in caves:
		if p.distance_to(Vector2(c.center)) < castle_style(c).r + 12.0:
			return true
	for c in camps:
		if p.distance_to(Vector2(c.center)) < CAMP_RING + 8.0:
			return true
	for o in ruins + dungeons + pitch_spots:
		if p.distance_to(Vector2(o.center)) < (30.0 if o in dungeons else 14.0):
			return true
	for lm in landmarks:
		if p.distance_to(Vector2(lm.center)) < lm.get("r", 6.0) + 6.0:
			return true
	for m in mines:
		if m.zone.has(Vector2i(floori(p.x), floori(p.y))):
			return true
	return false


func _plan_caravan_routes() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + 5150
	caravan_routes = []
	road_cells = {}
	var n := SIZE / ROAD_GRID
	var ag := AStarGrid2D.new()
	ag.region = Rect2i(0, 0, n, n)
	ag.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	ag.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	ag.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	ag.update()
	var cell_xz := func(i: int, j: int) -> Vector2: return Vector2(i * ROAD_GRID - HALF + ROAD_GRID / 2.0, j * ROAD_GRID - HALF + ROAD_GRID / 2.0)
	var base := PackedFloat32Array()   # Grundkosten je Rasterpunkt (< 0: gesperrt)
	base.resize(n * n)
	for j in n:
		for i in n:
			var p: Vector2 = cell_xz.call(i, j)
			var x := floori(p.x)
			var z := floori(p.y)
			if p.length() < CARAVAN_CAMP_GAP or absf(p.y) > HALF - 14 or _road_blocked(p) or river and coast_d(p.x, p.y) > HALF - COAST_ROAD - 3.0:
				base[i + j * n] = -1.0
				ag.set_point_solid(Vector2i(i, j))
				continue
			var h := h_at(x, z)
			var sl := 0
			for d in [Vector2i(ROAD_GRID, 0), Vector2i(0, ROAD_GRID), Vector2i(-ROAD_GRID, 0), Vector2i(0, -ROAD_GRID)]:
				sl = maxi(sl, absi(h_at(x + d.x, z + d.y) - h))
			base[i + j * n] = 1.0 + sl * sl * 2.0 + maxf(0.0, h - CAMP_H - 5.0) * 0.8
	var to_id := func(p: Vector2) -> Vector2i:
		var id := Vector2i(clampi(floori((p.x + HALF) / ROAD_GRID), 0, n - 1), clampi(floori((p.y + HALF) / ROAD_GRID), 0, n - 1))
		for rr in 6:   # nächster freier Punkt
			for dj in range(-rr, rr + 1):
				for di in range(-rr, rr + 1):
					var q := id + Vector2i(di, dj)
					if ag.is_in_boundsv(q) and not ag.is_point_solid(q):
						return q
		return id
	var path := func(a: Vector2, b: Vector2) -> PackedVector2Array:
		var ids: Array[Vector2i] = ag.get_id_path(to_id.call(a), to_id.call(b))
		var out := PackedVector2Array()
		for q in ids:
			out.append(cell_xz.call(q.x, q.y))
		for it in 2:   # glätten (Chaikin): sanfte Kurven statt Rasterecken
			if out.size() < 3:
				break
			var sm := PackedVector2Array([out[0]])
			for k in out.size() - 1:
				sm.append(out[k].lerp(out[k + 1], 0.25))
				sm.append(out[k].lerp(out[k + 1], 0.75))
			sm.append(out[-1])
			out = sm
		return out
	# Je Biom eine Straße von West nach Ost: auf der Höhe (z), wo das Biom quer über die Karte am breitesten ist,
	# und möglichst waagerecht – Abweichen von dieser Linie und Verlassen des Bioms kosten extra.
	for bm in [BIOME_SNOW, BIOME_MEADOW, BIOME_DESERT]:
		var best_z := 0.0
		var best_f := -1.0
		var zz := -HALF + 30.0
		while zz < HALF - 30.0:
			var f := 0.0
			var xx := -HALF + 20.0
			while xx < HALF - 20.0:
				f += 1.0 if biome(xx, zz) == bm else 0.0
				xx += 16.0
			if bm == BIOME_MEADOW and absf(zz) < CARAVAN_CAMP_GAP + 25.0:
				f -= 1000.0   # Wiese: nicht mitten durchs Lager, sondern nördlich oder südlich daran vorbei
			f += r.randf() * 2.0
			if f > best_f:
				best_f = f
				best_z = zz
			zz += 8.0
		for j in n:
			for i in n:
				var bw: float = base[i + j * n]
				if bw < 0.0:
					continue
				var p: Vector2 = cell_xz.call(i, j)
				var dz := absf(p.y - best_z)
				ag.set_point_weight_scale(Vector2i(i, j), bw + dz * dz * 0.004 + (0.0 if biome(p.x, p.y) == bm else 3.0))
		for t in 40:
			var rest := Vector2(r.randf_range(-70.0, 70.0), best_z + r.randf_range(-12.0, 12.0))
			if rest.length() < CARAVAN_CAMP_GAP + 10.0 or biome(rest.x, rest.y) != bm or _road_blocked(rest) or _water_near(rest, 7.0):
				continue
			var ww := Vector2(-HALF + 22.0, best_z)
			var ee := Vector2(HALF - 22.0, best_z)
			if river:   # am Strand beginnen
				while ag.is_point_solid(Vector2i(floori((ww.x + HALF) / ROAD_GRID), floori((ww.y + HALF) / ROAD_GRID))) and ww.x < -80.0:
					ww.x += ROAD_GRID
				while ag.is_point_solid(Vector2i(floori((ee.x + HALF) / ROAD_GRID), floori((ee.y + HALF) / ROAD_GRID))) and ee.x > 80.0:
					ee.x -= ROAD_GRID
			var p1: PackedVector2Array = path.call(ww, rest)
			var p2: PackedVector2Array = path.call(rest, ee)
			if p1.size() < 2 or p2.size() < 2:
				continue
			p1 = _trim_road(p1)
			p2.reverse()
			p2 = _trim_road(p2)
			p2.reverse()
			caravan_routes.append({"n": p1[0], "rest": rest, "s": p2[-1], "p1": p1, "p2": p2, "biome": bm})
			break
	link_roads = []
	var spans := []
	if river:
		for j in n:
			for i in n:
				if base[i + j * n] >= 0.0:
					ag.set_point_weight_scale(Vector2i(i, j), base[i + j * n])
		for sp in River.crossings(self):
			var ends := []
			for e in [[sp.a - sp.n * 6.0, BIOME_MEADOW], [sp.b + sp.n * 6.0, BIOME_DESERT]]:   # je Ufer zum nächsten Punkt seiner Handelsstraße
				var to := Vector2.INF
				for rt in caravan_routes:
					if rt.biome == e[1]:
						for q in rt.p1 + rt.p2:
							if q.distance_to(e[0]) < to.distance_to(e[0]):
								to = q
				var pl: PackedVector2Array = path.call(e[0], to) if to != Vector2.INF else PackedVector2Array()
				ends.append(pl if pl.size() > 1 else PackedVector2Array([e[0]]))
			var line: PackedVector2Array = ends[0].duplicate()
			line.reverse()
			line.append_array(PackedVector2Array([sp.a, sp.b]))
			line.append_array(ends[1])
			link_roads.append(line)
			spans.append(sp)
	_plan_bridges(spans)
	for pl in road_lines():
			for k in pl.size() - 1:
				var a: Vector2 = pl[k]
				var b: Vector2 = pl[k + 1]
				var ln := a.distance_to(b)
				var t := 0.0
				while t <= ln:
					var q := a.lerp(b, t / maxf(ln, 0.001))
					for dz in range(-2, 3):
						for dx in range(-2, 3):
							road_cells[Vector2i(floori(q.x) + dx, floori(q.y) + dz)] = true
					t += 1.0
	for rt in caravan_routes:
		for dz in range(-6, 7):   # Rastplatz
			for dx in range(-6, 7):
				road_cells[Vector2i(floori(rt.rest.x) + dx, floori(rt.rest.y) + dz)] = true


func _water_near(p: Vector2, r: float) -> bool:
	for dz in range(-int(r), int(r) + 1, 2):
		for dx in range(-int(r), int(r) + 1, 2):
			if stream_cells.has(Vector2i(floori(p.x) + dx, floori(p.y) + dz)):
				return true
	return false


## Brücken: wo eine Straße einen Bach kreuzt, eine Holzbrücke von Ufer zu Ufer. [{"a", "b": Vector2, "y": Deckhöhe}]
var road_bridges: Array = []   # "w" nur bei den großen über den Fluss


func _plan_bridges(spans := []) -> void:
	road_bridges = []
	for sp in spans:   # die großen über den Fluss
		var ya := _bank_y(sp.a - sp.n * BRIDGE_OVER, sp.n, 2.0)
		var yb := _bank_y(sp.b + sp.n * BRIDGE_OVER, sp.n, 2.0)
		road_bridges.append({"a": sp.a, "b": sp.b, "y": maxf(ya, yb), "ya": ya, "yb": yb, "w": River.BRIDGE_SCALE})
	for pl in road_lines():
			var wet := false
			var a := Vector2.ZERO
			var top := -INF
			for k in pl.size() - 1:
				var ln: float = pl[k].distance_to(pl[k + 1])
				var t := 0.0
				while t < ln:
					var q: Vector2 = pl[k].lerp(pl[k + 1], t / ln)
					var w := false
					for dz in [-1, 0, 1]:   # Straße ist breit: auch knapp daneben zählt
						for dx in [-1, 0, 1]:
							if stream_cells.has(Vector2i(floori(q.x) + dx, floori(q.y) + dz)):
								w = true
					if w and not wet:
						wet = true
						a = q
						top = -INF
					if w:
						top = maxf(top, ground_y(q.x, q.y))
						var sc := Vector2i(floori(q.x), floori(q.y))
						if stream_cells.has(sc):
							top = maxf(top, stream_cells[sc] - WATER_DROP)
					elif wet:
						wet = false
						var dir := (q - a).normalized()
						var a2 := a - dir * 1.2
						var b2 := q + dir * 1.2
						var y := maxf(top, maxf(ground_y(a2.x, a2.y), ground_y(b2.x, b2.y))) + 0.25
						# Jedes Ende liegt auf seinem eigenen Ufer; nur wenn das Deck sonst ins Wasser taucht, kommt alles höher
						var ya := _bank_y(a2 - dir * BRIDGE_OVER, dir)
						var yb := _bank_y(b2 + dir * BRIDGE_OVER, dir)
						var up := maxf(0.0, top + 0.15 - 0.133 * BRIDGE_W - minf(ya, yb))
						road_bridges.append({"a": a2, "b": b2, "y": y, "ya": ya + up, "yb": yb + up})
					t += 0.5


## Bodenhöhe unter einem Brückenende, über die ganze Breite: die tiefste Stelle, damit nirgends Luft bleibt.
func _bank_y(p: Vector2, dir: Vector2, wide := 1.0) -> float:
	var s := Vector2(-dir.y, dir.x) * wide
	var y := INF
	for k in [-1.4, -0.7, 0.0, 0.7, 1.4]:
		y = minf(y, ground_y(p.x + s.x * k, p.y + s.y * k))
	return y


## Deckhöhe einer Brücke an (x, z) oder -INF (für Karawane und Spieler).
## Brückenmodell (Brücke_Neu.glb, tools/dec12_models.py): Quelle 1.9 lang, 0.6 breit, Deck 0.133 über den Rampenenden,
## Rampen je 18 % der Länge. Es reicht 2 m über beide Ufer hinaus.
const BRIDGE_MODEL := "res://assets/models/bridge_model.glb"
const BRIDGE_W := 5.5        # Breite und Höhe: 0.6 * 5.5 = 3.3 m breit
const BRIDGE_OVER := 2.0


var _bridge_glb := ResourceLoader.exists(BRIDGE_MODEL)   # einmal nachsehen: 0,3 ms je Abfrage, bridge_y fragt oft


func bridge_y(x: float, z: float) -> float:
	var p := Vector2(x, z)
	if _bridge_glb:
		for br in road_bridges:
			var d: Vector2 = (br.b - br.a).normalized()
			var a: Vector2 = br.a - d * BRIDGE_OVER
			var ab: Vector2 = br.b + d * BRIDGE_OVER - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var bw: float = br.get("w", BRIDGE_W)
			if p.distance_to(a + ab * t) < 0.29 * bw:
				return lerpf(br.ya, br.yb, t) + 0.133 * bw * clampf(minf(t, 1.0 - t) / 0.18, 0.0, 1.0)
		return -INF
	for br in road_bridges:
		var ab: Vector2 = br.b - br.a
		var t := clampf((p - br.a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(br.a + ab * t) < 1.7:
			return br.y + sin(t * PI) * 0.35
	return -INF


func _make_bridges() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.5, 0.36, 0.22)
	wood.roughness = 0.9
	for br in road_bridges:
		var a: Vector2 = br.a
		var b: Vector2 = br.b
		var ln := a.distance_to(b)
		var node := StaticBody3D.new()
		node.name = "Bruecke"
		node.position = Vector3((a.x + b.x) * 0.5, br.y, (a.y + b.y) * 0.5)
		node.rotation.y = atan2(b.x - a.x, b.y - a.y)
		add_child(node)
		if ResourceLoader.exists(BRIDGE_MODEL):
			var full := ln + 2.0 * BRIDGE_OVER
			node.position.y = (br.ya + br.yb) * 0.5   # Rampenenden auf dem Ufer, geneigt, wenn die Ufer verschieden hoch sind
			node.rotation.x = -atan2(br.yb - br.ya, full)
			var bw: float = br.get("w", BRIDGE_W)
			var sc := Vector3(bw, bw, Vector2(full, br.yb - br.ya).length() / 1.9)
			var inst: Node3D = load(BRIDGE_MODEL).instantiate()
			inst.scale = sc
			node.add_child(inst)
			var faces := PackedVector3Array()   # Kollision aus dem Modell (Geländer inklusive), Maßstab eingerechnet
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				for f in mi.mesh.get_faces():
					faces.append(f * sc)
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			var mcs := CollisionShape3D.new()
			mcs.shape = shape
			node.add_child(mcs)
			if br.has("w"):
				River.trestles(self, node, br)
			far_cull(node, 200.0 if not br.has("w") else 420.0)
			continue
		var planks := ceili(ln / 0.42)
		for k in planks:   # Bohlen quer, leicht gewölbt
			var t := (k + 0.5) / planks
			var m := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(3.0, 0.12, 0.38)
			m.mesh = bx
			m.material_override = wood
			m.position = Vector3(0, sin(t * PI) * 0.35 - 0.06, (t - 0.5) * ln)
			m.rotation.y = (_hash01(k, 7, 3) - 0.5) * 0.06
			node.add_child(m)
		for s in [-1.0, 1.0]:   # Geländer: Pfosten und Handlauf
			var posts := maxi(2, ceili(ln / 1.6) + 1)
			for k in posts:
				var t := float(k) / (posts - 1)
				var pm := MeshInstance3D.new()
				var pb := BoxMesh.new()
				pb.size = Vector3(0.14, 0.9, 0.14)
				pm.mesh = pb
				pm.material_override = wood
				pm.position = Vector3(s * 1.42, sin(t * PI) * 0.35 + 0.4, (t - 0.5) * ln)
				node.add_child(pm)
			for k in 2:   # zwei Hälften folgen der Wölbung
				var rm := MeshInstance3D.new()
				var rb := BoxMesh.new()
				rb.size = Vector3(0.09, 0.09, ln * 0.52)
				rm.mesh = rb
				rm.material_override = wood
				var zc := (k - 0.5) * ln * 0.5
				rm.position = Vector3(s * 1.42, 0.85 + 0.35 * 0.72, zc)
				rm.rotation.x = (0.35 * 2.0 / ln) * (1.0 if k == 0 else -1.0) * 1.2
				node.add_child(rm)
		var cs := CollisionShape3D.new()   # begehbar: flache Kiste unter dem Deck
		var box := BoxShape3D.new()
		box.size = Vector3(3.0, 0.3, ln)
		cs.shape = box
		cs.position = Vector3(0, 0.05, 0)
		node.add_child(cs)
		far_cull(node, 160.0)


## Straßen in die Bodenkarte malen (soil B, A = kein Gras): Mitte kräftig, Ränder ausgefranst.
func _paint_roads() -> void:
	if soil_img == null:
		return
	for pl in road_lines():
			for k in pl.size() - 1:
				var a: Vector2 = pl[k]
				var b: Vector2 = pl[k + 1]
				var ln := a.distance_to(b)
				var side := (b - a).orthogonal() / maxf(ln, 0.001)
				var t := 0.0
				while t <= ln:
					var q := a.lerp(b, t / maxf(ln, 0.001))
					for o in [-1.3, -0.7, 0.0, 0.7, 1.3]:
						var w: Vector2 = q + side * o
						var c := Vector2i(floori(w.x), floori(w.y))
						if c.x < -HALF or c.x >= HALF or c.y < -HALF or c.y >= HALF:
							continue
						var v := 1.0 - absf(o) * 0.4
						var px := soil_img.get_pixel(c.x + HALF, c.y + HALF)
						if px.b < v and water_level(c.x + 0.5, c.y + 0.5) == -INF:
							px.b = v
							px.a = maxf(px.a, v)
							soil_img.set_pixel(c.x + HALF, c.y + HALF, px)
					t += 0.5
	for rt in caravan_routes:
		for dz in range(-6, 7):   # Rastplatz: runder, festgefahrener Platz
			for dx in range(-6, 7):
				var d := Vector2(dx, dz).length()
				if d > 6.5:
					continue
				var c := Vector2i(floori(rt.rest.x) + dx, floori(rt.rest.y) + dz)
				var px := soil_img.get_pixel(c.x + HALF, c.y + HALF)
				px.b = maxf(px.b, clampf((6.5 - d) / 2.0, 0.0, 0.9))
				px.a = maxf(px.a, px.b)
				soil_img.set_pixel(c.x + HALF, c.y + HALF, px)
	soil_tex.update(soil_img)
	_road_details()


## Straßen-Details: zwei dunkle Fahrspuren, ab und zu ein Stein am Rand; am Rastplatz Feuerstelle und Kisten.
## Fester Zufall aus der Lage (_hash01), verbraucht keine Welt-Zufallszahlen.
func _road_details() -> void:
	var ruts := []
	var stones := []
	for pl in road_lines():
			for k in pl.size() - 1:
				var a: Vector2 = pl[k]
				var b: Vector2 = pl[k + 1]
				var ln := a.distance_to(b)
				if ln < 0.01:
					continue
				var dir := (b - a) / ln
				var side := dir.orthogonal()
				var yaw := atan2(dir.x, dir.y)
				var t := 0.0
				while t < ln:
					var q := a + dir * t
					t += 1.0
					if caravan_routes.any(func(rt): return q.distance_to(rt.rest) < 5.5) or water_level(q.x, q.y) > -INF or bridge_y(q.x, q.y) > -INF:
						continue
					for s in [-0.82, 0.82]:   # Spurweite des Planwagens (Räder bei ±0,82 m)
						var w: Vector2 = q + side * s
						ruts.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.24, 1.0, 1.15)),   # schmal quer, lang längs zum Weg
						 Vector3(w.x, ground_y(w.x, w.y) + 0.05, w.y)))
					var hv := _hash01(floori(q.x * 3.0), 71, floori(q.y * 3.0))
					if hv < 0.28:
						var sgn := -1.0 if hv < 0.14 else 1.0
						var w2: Vector2 = q + side * sgn * (1.9 + hv)
						var sc := 0.6 + hv * 2.0
						stones.append(Transform3D(Basis(Vector3.UP, hv * 40.0) * Basis(Vector3.RIGHT, hv * 9.0) * Basis.from_scale(Vector3(1.25, 0.8, 1.0) * sc * 0.15), Vector3(w2.x, ground_y(w2.x, w2.y) + 0.03, w2.y)))
	for rt in caravan_routes:
		_rest_place(rt)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.3, 0.21, 0.12)   # deckend: halbtransparent verschwanden die Spuren im Boden
	rm.roughness = 1.0
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	pm.material = rm
	var sm := Small.boulder(5)   # kantige Feldsteine statt glatter Linsen
	sm.surface_set_material(0, preload("res://scripts/biome_deco.gd")._mat(Color(0.47, 0.41, 0.33)))
	for pair in [[pm, ruts], [sm, stones]]:
		var list: Array = pair[1]
		var chunks := {}   # in 40-m-Feldern, damit Ferne ausgeblendet wird
		for xf in list:
			var key := Vector2i(floori(xf.origin.x / 40.0), floori(xf.origin.z / 40.0))
			if not chunks.has(key):
				chunks[key] = []
			chunks[key].append(xf)
		for key in chunks:
			var org := Vector3(key.x * 40.0 + 20.0, 0.0, key.y * 40.0 + 20.0)   # Knoten in die Feldmitte: Sichtweite zählt ab dort
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = pair[0]
			mm.instance_count = chunks[key].size()
			for i in chunks[key].size():
				var lx: Transform3D = chunks[key][i].translated(-org)
				if pair[1] == ruts:   # Spurrillen erst, wenn die Karawane drüberfährt (siehe _ruts_tick)
					var cell := Vector2i(floori(chunks[key][i].origin.x / 3.0), floori(chunks[key][i].origin.z / 3.0))
					if not _rut_grid.has(cell):
						_rut_grid[cell] = []
					_rut_grid[cell].append(_ruts.size())
					_ruts.append([mm, i, lx, chunks[key][i].origin])
					lx = Transform3D(Basis.from_scale(Vector3.ZERO), lx.origin)
				mm.set_instance_transform(i, lx)
			var mmi := MultiMeshInstance3D.new()
			mmi.position = org
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 90.0
			add_child(mmi)


var _ruts := []         # je Spur: [MultiMesh, Index, Transform, Weltpunkt]
var _rut_grid := {}     # 3-m-Feld -> Spurnummern
var _rut_until := {}    # sichtbare Spur -> Spieltag (mit Bruchteil), bis zu dem sie bleibt
var _ruts_t := 0.0


## Spurrillen erscheinen, wo die Karawane fährt, und verschwinden einen Spieltag später wieder.
func _ruts_tick(delta: float) -> void:
	_ruts_t -= delta
	if _ruts_t > 0.0 or _ruts.is_empty():
		return
	_ruts_t = 0.25
	var now := day_count + hour / 24.0
	var car = get_node_or_null("Caravan")
	if car:
		var cp: Vector3 = car.global_position
		var c0 := Vector2i(floori(cp.x / 3.0), floori(cp.z / 3.0))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				for ri: int in _rut_grid.get(c0 + Vector2i(dx, dz), []):
					var r: Array = _ruts[ri]
					if Vector2(r[3].x - cp.x, r[3].z - cp.z).length() < 2.6:
						if not _rut_until.has(ri):
							r[0].set_instance_transform(r[1], r[2])
						_rut_until[ri] = now + 1.0
	for ri in _rut_until.keys():
		if now >= _rut_until[ri]:
			_rut_until.erase(ri)
			var r: Array = _ruts[ri]
			r[0].set_instance_transform(r[1], Transform3D(Basis.from_scale(Vector3.ZERO), r[2].origin))


## Rastplatz: Feuerstelle (Steinring, Holzscheite, Glut) an der einen Seite, Kisten an der anderen.
func _rest_place(rt: Dictionary) -> void:
	var pl: PackedVector2Array = rt.p1
	var dir := (pl[-1] - pl[maxi(pl.size() - 4, 0)]).normalized()
	var side := dir.orthogonal()
	var node := Node3D.new()
	node.name = "Rest Stop"
	add_child(node)
	var f := _flat_spot(rt.rest, side * 4.2)
	var fire := Node3D.new()   # dein Lagerfeuer aus dem Dorf
	fire.position = Vector3(f.x, ground_y(f.x, f.y), f.y)
	node.add_child(fire)
	var logs: Node3D = load("res://assets/models/campfire.glb").instantiate()
	logs.basis = _slope_basis(f, 0.0) * logs.basis
	fire.add_child(logs)
	_campfire_fx(fire)
	_solid_box(fire, Vector3(1.2, 0.4, 1.2), Transform3D(Basis(), Vector3(0, 0.2, 0)))
	Sfx.loop(fire, "fire_loop", -10.0, 4.0)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.55, 0.2)
	lt.light_energy = 1.8
	lt.omni_range = 10.0
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 55.0
	lt.distance_fade_length = 15.0
	lt.position.y = 1.0
	fire.add_child(lt)
	var c := _flat_spot(rt.rest, side * -4.4)
	side = (rt.rest - c).normalized()   # Kisten schauen zur Mitte
	var goods := Node3D.new()   # Kisten und Truhe der Händler
	goods.transform = Transform3D(_slope_basis(c, atan2(side.x, side.y)), Vector3(c.x, ground_y(c.x, c.y) - 0.03, c.y))
	node.add_child(goods)
	for g in [["ammo_box", Vector3(-0.55, 0, 0), 0.95, 0.12], ["ammo_box", Vector3(0.5, 0, -0.1), 0.95, -0.2], ["ammo_box", Vector3(-0.1, 0.45, -0.05), 0.85, 0.5],
	 ["Truhe_lod", Vector3(1.75, 0, 0.15), 1.05, -0.35], ["ammo_box", Vector3(-1.75, 0, 0.35), 0.8, 0.7]]:
		var bx := Node3D.new()
		bx.transform = Transform3D(Basis(Vector3.UP, g[3]), g[1])
		goods.add_child(bx)
		_fit_model(bx, "res://assets/models/%s.glb" % g[0], Vector3(g[2], 1.0, g[2]))
	_solid_box(goods, Vector3(4.4, 1.0, 1.0), Transform3D(Basis(), Vector3(0, 0.5, 0.05)))
	far_cull(node, 110.0)


## Ebenste Stelle auf dieser Seite des Rastplatzes.
func _flat_spot(rest: Vector2, off: Vector2) -> Vector2:
	var best := rest + off
	var low := INF
	for k in [0, 1, -1, 2, -2, 3, -3]:
		var p := rest + off.rotated(k * 0.3)
		var tilt := _slope_basis(p, 0.0).y.angle_to(Vector3.UP) + absf(k) * 0.02
		if tilt < low:
			low = tilt
			best = p
	return best


## Drehung um yaw, dazu an den Hang geneigt.
func _slope_basis(p: Vector2, yaw: float) -> Basis:
	var n := Vector3(ground_y(p.x - 1.0, p.y) - ground_y(p.x + 1.0, p.y), 2.0, ground_y(p.x, p.y - 1.0) - ground_y(p.x, p.y + 1.0)).normalized()
	return Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)


func _solid_box(root: Node3D, size: Vector3, at: Transform3D) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = size
	sb.transform = at
	sb.add_child(cs)
	root.add_child(sb)


## Kommt an diesem Tag eine Karawane? Tag 1 nie, sonst mit 1/3, aber nie zwei Tage hintereinander.
## Fester Zufall aus Seed und Tag (alle Mitspieler sehen dasselbe).
func _caravan_roll(day: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + day * 977
	return r.randf()


var _caravan_days: Array[bool] = [false, false]   # Tag -> kommt eine (Tag 0 und 1 nie); wächst nur einmal je Tag


func caravan_comes(day: int) -> bool:
	if day < 0:
		return false
	while _caravan_days.size() <= day:   # jeder Tag hängt nur vom Vortag ab: einmal ausrechnen, dann nachschlagen
		var d := _caravan_days.size()
		_caravan_days.append(not _caravan_days[d - 1] and _caravan_roll(d) < 1.0 / 3.0)
	return _caravan_days[day]


func caravan_plan(day: int) -> Dictionary:
	if caravan_routes.is_empty() or not caravan_comes(day):
		return {}
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + day * 977 + 1
	var ri := r.randi() % caravan_routes.size()   # eine der drei Straßen
	var rt: Dictionary = caravan_routes[ri]
	var west := r.randf() < 0.5
	var bm: int = rt.get("biome", BIOME_MEADOW)   # Schneeweg: Nordkarawane, Wüstenweg: Wüstenkarawane, Wiese: beide
	var north := bm == BIOME_SNOW or (bm == BIOME_MEADOW and r.randf() < 0.5)
	var p1: PackedVector2Array = rt.p1
	var p2: PackedVector2Array = rt.p2
	if not west:   # von Osten: derselbe Weg rückwärts
		p1 = rt.p2.duplicate()
		p1.reverse()
		p2 = rt.p1.duplicate()
		p2.reverse()
	var road := "snow" if bm == BIOME_SNOW else ("desert" if bm == BIOME_DESERT else "meadow")   # Ware hängt an der Strecke
	return {"kind": "north" if north else "south", "p1": p1, "p2": p2, "rest": rt.rest, "route": ri, "road": road}


## "62 m westlich vom Lager" (für Ansagen).
func dir_text(p: Vector2) -> String:
	var dirs := ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]
	return "%d m %s of the camp" % [roundi(p.length()), dirs[posmod(roundi(p.angle() / (TAU / 8.0)), 8)]]


func _caravan_tick(delta: float) -> void:
	_caravan_t -= delta
	if _caravan_t > 0.0 or player == null:
		return
	_caravan_t = 1.0
	if _cplan_day != day_count:
		_cplan_day = day_count
		_cplan = caravan_plan(day_count)
	var plan := _cplan
	var cur := get_node_or_null("Caravan")
	var late: float = cur.held if cur else 0.0   # hat für den Spieler angehalten: kommt entsprechend später ans Ende
	var want: bool = not plan.is_empty() and hour >= CaravanScript.T_START and hour < CaravanScript.T_END + late
	if cur and (not want or cur.plan.kind != plan.get("kind", "")):
		cur.queue_free()
		cur = null
	if want and cur == null:
		var c := StaticBody3D.new()
		c.name = "Caravan"
		c.set_script(CaravanScript)
		c.setup(plan)
		add_child(c)
	# Meldung um 8 Uhr morgens (einmal je Tag), solange sie noch nicht rastet
	if cur == null:
		cur = get_node_or_null("Caravan")
	if cur and not cur.is_queued_for_deletion() and _caravan_told != day_count and hour >= CARAVAN_TELL_H and hour < CaravanScript.T_ARRIVE:
		_caravan_told = day_count
		Game.letter("A caravan is coming", "Greetings, friend!\n\nWe come %s with a wagon full of goods. From %d to %d o'clock we rest %s.\n\nBring something to trade – we buy as well as we sell." % [
			CaravanScript.KINDS[plan.kind].from, int(CaravanScript.T_ARRIVE), int(CaravanScript.T_LEAVE), dir_text(plan.rest)],
			"The master of the %s" % cur.title, Color(0.2, 0.42, 0.24))
	if hour >= CARAVAN_TELL_H and hour < 20.0 and _boss_told != day_count and not Net.is_client() and boss_wave(wave + 1):
		_boss_told = day_count
		var knight: bool = (wave + 1) % 10 == 0
		Game.letter_all("Tonight we come", "Little builder,\n\nyour fires can be seen from far away. At midnight I lead my whole army against your walls – more than you have ever seen.\n\nSharpen your stakes. It will not help you.",
			"The Dark Knight" if knight else "The Orc Chieftain", Color(0.14, 0.13, 0.17) if knight else Color(0.27, 0.36, 0.14))


## Steht man auf einem zugefrorenen See?
func on_ice(p: Vector3) -> bool:
	for l in lakes:
		if l.get("frozen", false) and lake_d(l, p.x, p.z) < l.r - 0.6:
			return true
	return false


## Silberhöhle: nur im Norden (Schneegebiet). Eigener Zufall und nach allem anderen geplant: der übrige Weltaufbau bleibt gleich.
func _add_silver_mine() -> void:
	var keep := rng
	rng = RandomNumberGenerator.new()
	rng.seed = world_seed + 8088
	for t in 300:
		var p := Vector2(rng.randf_range(-HALF + 45, HALF - 45), rng.randf_range(-HALF + 40, SNOW_LINE - 25.0))
		if biome_amount(p.x, p.y, BIOME_SNOW) < 0.85:
			continue
		var ok := true
		for o in ruins + caves + camps + lakes + mines + pitch_spots + dungeons:
			var oc: Vector2 = Vector2(o.start) if o in mines else Vector2(o.center)
			if oc.distance_to(p) < (75.0 if o in dungeons or o in caves else 50.0):
				ok = false
				break
		if not ok:
			continue
		var m := _gen_mine(Vector2i(roundi(p.x), roundi(p.y)))
		if m.is_empty() or not _mine_inland(m):
			continue
		m.discovered = false
		m.ore = "silver"
		m.name = MINE_NAMES.silver
		mines.append(m)
		break
	rng = keep


## Im Schneegebiet liegen immer zwei zugefrorene Seen (eigener Zufall: der übrige Weltaufbau bleibt gleich).
func _add_snow_lakes() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + 6060
	var have := lakes.filter(func(l): return l.frozen).size()
	for t in 400:
		if have >= 2:
			return
		var p := Vector2(r.randf_range(-HALF + 30, HALF - 30), r.randf_range(-HALF + 25, -150.0))
		if biome_amount(p.x, p.y, BIOME_SNOW) < 0.9:
			continue
		var ok := true
		for o in ruins + caves + camps + lakes + mines:
			var extra := 16.0 if o in mines else (14.0 if o in caves else (6.0 if o in camps else 0.0))
			if o.has("center") and Vector2(o.center).distance_to(p) < 40.0 + extra:
				ok = false
				break
		if not ok:
			continue
		lakes.append({"center": p, "r": r.randf_range(9.0, 14.0), "name": "Ice Lake %d" % (have + 1), "frozen": true})
		have += 1


## In der Wüste liegen immer zwei Seen mit Palmen (eigener Zufall wie bei den Eisseen).
func _add_oasis_lakes() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + 7070
	var have := lakes.filter(func(l): return biome_amount(l.center.x, l.center.y, BIOME_DESERT) > 0.5).size()
	for t in 400:
		if have >= 2:
			return
		var p := Vector2(r.randf_range(-HALF + 40, HALF - 40), r.randf_range(150.0, HALF - 40))
		if biome_amount(p.x, p.y, BIOME_DESERT) < 0.9 or coast_d(p.x, p.y) > HALF - SEA_KEEP - 10:
			continue
		if (ruins + caves + camps + lakes + mines + dungeons + pitch_spots + quarries).any(func(o):
				var extra := 16.0 if o in mines or o in dungeons else (14.0 if o in caves else (6.0 if o in camps else 0.0))
				return o.has("center") and Vector2(o.center).distance_to(p) < 40.0 + extra):
			continue
		have += 1
		lakes.append({"center": p, "r": r.randf_range(8.0, 12.0), "name": "Oasis %d" % have, "frozen": false})


func _free_spot(rmin: float, rmax: float, gap: float) -> Vector2:
	var best := Vector2.ZERO
	for t in 200:
		var a := rng.randf() * TAU
		var r := rng.randf_range(rmin, rmax)
		var p := Vector2(cos(a) * r, sin(a) * r)
		best = p
		var ok := true
		for o in ruins + caves + camps + lakes + mines + quarries:
			var extra := 16.0 if o in mines or o in quarries else (14.0 if o in caves else (6.0 if o in camps else 0.0))
			if o.has("center") and Vector2(o.center).distance_to(p) < gap * 1.3 + extra:   # mehr Abstand: Orte verteilen sich
				ok = false
				break
		if ok:
			return p
	return best


## Wasserspiegel an dieser Stelle (oder -INF, wenn kein See).
## Seen sind nicht kreisrund: der Abstand zur Mitte wird je Richtung gestaucht/gedehnt (Ufer buchtig).
## Alle Prüfungen "lake_d < l.r + x" folgen so derselben Uferlinie (Gelände, Wasserfläche, Wasserstand).
const LAKE_WOB := 1.3   # so weit kann das Ufer höchstens über l.r hinausreichen
## Schnelle Vorprüfung ohne Winkelrechnung: weiter draußen kann lake_d nie kleiner als r + grow sein (Ufer schwankt höchstens um 26 %).
static func _lake_near(l: Dictionary, x: float, z: float, grow: float) -> bool:
	var dx: float = x - l.center.x
	var dz: float = z - l.center.y
	var m: float = (l.r + maxf(grow, 0.0)) * 1.27
	return dx * dx + dz * dz < m * m


static func lake_d(l: Dictionary, x: float, z: float) -> float:
	var dx: float = x - l.center.x
	var dz: float = z - l.center.y
	var raw := sqrt(dx * dx + dz * dz)
	if raw < 0.01:
		return raw
	var a := atan2(dz, dx)
	var ph := fmod(float(l.center.x) * 7.31 + float(l.center.y) * 13.7, TAU)   # je See eigene Form
	return raw / (1.0 + 0.13 * sin(2.0 * a + ph) + 0.08 * sin(3.0 * a + ph * 1.7) + 0.05 * sin(5.0 * a + ph * 2.3))


func water_level(x: float, z: float) -> float:
	if x > HALF + 2000.0:
		return bigcave.water(x, z)   # unterirdischer See
	var sc := Vector2i(floori(x), floori(z))
	if live_water:
		var lv: float = live_water.level(sc)
		if not is_nan(lv):
			return lv
	if h_at(sc.x, sc.y) < SEA_Y and coast_d(x, z) > HALF - SEA_BAND:
		return SEA_Y   # Meer
	if stream_cells.has(sc):
		return stream_cells[sc] - WATER_DROP
	for l in lakes:
		if _lake_near(l, x, z, 0.0) and lake_d(l, x, z) < l.r and not l.get("frozen", false):
			return l.h - WATER_DROP
	return -INF


var mount_noise: FastNoiseLite
var near_mount := Vector2(INF, INF)   # Mitte des Bergmassivs nahe am Lager
var ripple_noise: FastNoiseLite
var size_noise: FastNoiseLite   # wie hoch die Berge einer Gegend werden: hier Hügel, dort Gipfel


## Bodenhöhe: sanfte, weite Wellen + kleine Unruhe; Berge nur in großen Bergregionen (nicht am Lager).
func _noise_h(noise: FastNoiseLite, x: float, z: float, mountains := true, castles := caves) -> float:
	var h := 4.0 + noise.get_noise_2d(x, z) * 2.6 + ripple_noise.get_noise_2d(x, z) * 0.9
	if mountains:
		var m := mount_noise.get_noise_2d(x, z)
		# ein Bergmassiv liegt sicher in Sichtweite des Lagers (nicht zu nah)
		m += 0.55 * exp(-Vector2(x, z).distance_squared_to(near_mount) / (2.0 * 20.0 * 20.0))
		var away := clampf((Vector2(x, z).length() - 30.0) / 25.0, 0.0, 1.0)
		# jede Burg thront auf einem eigenen Berg
		var castle_bump := 0.0
		for c in castles:
			castle_bump = maxf(castle_bump, exp(-Vector2(x, z).distance_squared_to(Vector2(c.center)) / (2.0 * 32.0 * 32.0)))
		m += 0.5 * castle_bump
		if m > 0.14:
			# manche Gegenden nur sanfte Hügel, andere hohe Gipfel (Burgberge und das Massiv am Lager immer hoch)
			var big := smoothstep(-0.2, 0.25, size_noise.get_noise_2d(x, z)) if size_noise else 1.0
			big = maxf(big, maxf(castle_bump, exp(-Vector2(x, z).distance_squared_to(near_mount) / (2.0 * 24.0 * 24.0))) * 1.3)
			var amp := lerpf(6.0, 20.0, clampf(big, 0.0, 1.0))
			# weiche Form: flacher Fuß, gerundete Kuppe (keine spitzen Nadeln)
			var t := clampf((m - 0.14) / 0.5, 0.0, 1.0)
			h += t * t * (3.0 - 2.0 * t) * amp * away * (smoothstep(20.0, 75.0, river_out(x, z)) if river else 1.0)
	return h


## Mischen mit dem Welt-Zufall, damit ein geladener Spielstand dieselbe Welt bekommt.
func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


const LAKE_UP := 3   # Blöcke, die der See am Dorf mindestens über dem Lagerfeuer liegt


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
	_lower_mines(noise)
	for m in mines:
		m.h0 = maxi(CAMP_H, roundi(_noise_h(noise, m.start.x, m.start.y)))
	for l in lakes:
		l.h = maxi(3, roundi(_noise_h(noise, l.center.x, l.center.y, false)))
	if high_lake:   # See am Dorf: sein Wasser läuft von selbst in einen Graben ums Lager
		lakes[0].h = maxi(lakes[0].h, CAMP_H + LAKE_UP)
	_grow_lakes(noise)
	for q in quarries:
		q.h = maxi(CAMP_H, roundi(_noise_h(noise, q.center.x, q.center.y, false)))
	for dg in dungeons:
		dg.h = maxi(9, roundi(_noise_h(noise, dg.center.x, dg.center.y)))
	for q in quarries:
		_quarry_mark(q, floori(q.center.x), floori(q.center.y))   # Drehung festlegen, bevor mehrere Kerne sie lesen
	var rows := []
	rows.resize(SIZE)
	_parallel(SIZE, func(i): rows[i] = _height_row(noise.duplicate(), i - HALF), _sample_places().map(func(p): return p.y + HALF))
	heights = PackedInt32Array()
	for r in rows:
		heights.append_array(r)


## Rechenarbeit beim Weltaufbau auf alle Prozessorkerne verteilen: job(0) ... job(n - 1), wartet bis alle fertig sind.
## Die Aufgaben dürfen gemeinsame Daten nur lesen und legen ihr Ergebnis an ihrem eigenen Platz ab.
## Erst laufen Stichproben (gleichmäßig verteilt und die Aufgaben in first) auf einem Kern: Godot merkt sich beim ersten Durchlauf
## einer Zeile ohne feste Datentypen die passende Rechenart, und tun das zwei Kerne gleichzeitig, stürzt das Spiel lautlos ab
## (etwa jeder 80. Weltstart; tests/check_kerne).
## shortcut: eine Zeile, die keine Stichprobe erreicht, bleibt ungeschützt; dann first ergänzen oder dort feste Datentypen setzen
func _parallel(n: int, job: Callable, first := []) -> void:
	var early := {}
	var few := 5 if n > 20 else mini(n, 3)
	for k in few:
		early[(2 * k + 1) * n / (2 * few)] = true
	for i: int in first:
		if i >= 0 and i < n:
			early[i] = true
	for i: int in early:
		job.call(i)
	Net.breathe()
	var rest := range(n).filter(func(i): return not early.has(i))
	n = rest.size()
	job = _nth.bind(job, rest)
	if n > 0:   # nicht auf allen Kernen: Funktionsaufrufe teilen sich in Godot eine Sperre, mit 12 statt 7 Strängen dauerte es 60 % länger
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, n, maxi(2, roundi(OS.get_processor_count() * 0.6)), true))
	Net.breathe()


func _nth(k: int, job: Callable, rest: Array) -> void:
	job.call(rest[k])


## Je Art von Ort zwei Beispiele (alle Gewölbe), dazu Bach, Fluss, Gegrabenes, Acker, Bauwerk: dort laufen die seltenen Zeilen (_parallel).
func _sample_places() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for list: Array in [ruins, caves, camps, lakes, quarries, landmarks]:
		for e in list.slice(0, 2):
			out.append(Vector2i(Vector2(e.center)))
	for d in dungeons:
		out.append(d.origin)
		out.append(Vector2i(Vector2(d.center)))
	for m in mines.slice(0, 2):
		out.append(m.start)
	for cells: Dictionary in [stream_cells, bank_cells, dug, farmland]:
		if not cells.is_empty():
			out.append(cells.keys()[cells.size() / 2])
	if not structures.is_empty():
		var c: Vector3i = structures.keys()[0]
		out.append(Vector2i(c.x, c.z))
	if river:
		out.append(Vector2i(0, roundi(river_z[HALF])))
	return out


## Kopien der Orte, die den Abschnitt x .. x + seg der Zeile z überhaupt erreichen.
func _near_copies(list: Array, x: int, z: int, seg: int, reach: float) -> Array:
	var out := []
	for e in list:
		if absf(e.center.y - z) < reach and e.center.x > x - reach and e.center.x < x + seg + reach:
			out.append(e.duplicate())
	return out


## Eine Zeile der Höhenkarte.
func _height_row(noise: FastNoiseLite, z: int) -> PackedInt32Array:
		var row := PackedInt32Array()
		row.resize(SIZE)
		# eigene Kopien: greifen alle Kerne auf dieselben Einträge zu, bremsen sie sich gegenseitig aus. Orte, die von
		# diesem Abschnitt weit weg sind, können die Höhe nicht mehr ändern (_slope_to begrenzt auf ~0,9 Blöcke je Feld).
		# Auch jeder Funktionsaufruf auf der Welt bremst die anderen Kerne: im Normalfall steht hier alles direkt.
		const SEG := 56
		var peaks := PackedVector2Array()
		for e in caves:
			peaks.append(Vector2(e.center))
		var mountn: FastNoiseLite = mount_noise.duplicate()
		var sizen: FastNoiseLite = size_noise.duplicate()
		var ripple: FastNoiseLite = ripple_noise.duplicate()
		var massif := near_mount
		var dungeon_row := false
		for dg in dungeons:
			if absf(dg.origin.y - z) < _dg_len(dg) + DG_RAMP + 20:
				dungeon_row = true
		var ruins_z := []
		var caves_z := []
		var camps_z := []
		var lakes_z := []
		var quarries_z := []
		var mines_z := []
		var rz := river_z.duplicate()   # leer: kein Fluss
		var has_river := river
		for x in range(-HALF, HALF):
			var by_river := has_river and absf(z - rz[x + HALF]) < 110.0
			if (x + HALF) % SEG == 0:
				ruins_z = _near_copies(ruins, x, z, SEG, RUIN_FLAT + 60.0)
				caves_z = _near_copies(caves, x, z, SEG, 130.0)
				camps_z = _near_copies(camps, x, z, SEG, CAMP_RING + 65.0)
				lakes_z = _near_copies(lakes, x, z, SEG, 120.0)
				quarries_z = _near_copies(quarries, x, z, SEG, QUARRY_FLAT + 60.0)
				mines_z = []
				for m in mines:
					if z >= m.lo.y and z <= m.hi.y and x + SEG >= m.lo.x and x <= m.hi.x:
						mines_z.append(m.duplicate())
			# ab hier wie _noise_h (dort auch die Erklärungen) – beide müssen gleich rechnen
			var at := Vector2(x, z)
			var h := 4.0 + noise.get_noise_2d(x, z) * 2.6 + ripple.get_noise_2d(x, z) * 0.9
			var mo := mountn.get_noise_2d(x, z)
			mo += 0.55 * exp(-at.distance_squared_to(massif) / (2.0 * 20.0 * 20.0))
			var bump := 0.0
			for pk in peaks:
				bump = maxf(bump, exp(-at.distance_squared_to(pk) / (2.0 * 32.0 * 32.0)))
			mo += 0.5 * bump
			if mo > 0.14:
				var away := clampf((at.length() - 30.0) / 25.0, 0.0, 1.0)
				var big := smoothstep(-0.2, 0.25, sizen.get_noise_2d(x, z))
				big = maxf(big, maxf(bump, exp(-at.distance_squared_to(massif) / (2.0 * 24.0 * 24.0))) * 1.3)
				var tt := clampf((mo - 0.14) / 0.5, 0.0, 1.0)
				h += tt * tt * (3.0 - 2.0 * tt) * lerpf(6.0, 20.0, clampf(big, 0.0, 1.0)) * away * (smoothstep(20.0, 75.0, river_out(x, z)) if by_river else 1.0)
			var d := Vector2(x + 0.5, z + 0.5).length()
			# Ebene Flächen gehen mit höchstens ~0,9 Blöcken pro Feld ins Gelände über (statt fester Übergangsbreite):
			# so entstehen auch bei großem Höhenunterschied keine Steilwände
			if d < CAMP_FLAT:
				h = CAMP_H
			elif d - CAMP_FLAT < 6.0 or absf(h - CAMP_H) > (d - CAMP_FLAT) * 0.9 + 0.5:   # sonst ändert _slope_to nichts
				h = _slope_to(h, CAMP_H, d - CAMP_FLAT)
			for r in ruins_z:   # Ruinen stehen auf ebenem Grund
				var rd := Vector2(x + 0.5 - r.center.x, z + 0.5 - r.center.y).length()
				if rd < RUIN_FLAT:   # ebener Grund bis zur äußeren Mauer
					h = r.h
				elif rd - RUIN_FLAT < 6.0 or absf(h - r.h) > (rd - RUIN_FLAT) * 0.9 + 0.5:
					h = _slope_to(h, r.h, rd - RUIN_FLAT)
			for r in caves_z:   # Burgen: große ebene Fläche (quadratisch), drumherum ein Bergfuß
				var half: float = castle_style(r).r + 5.0
				const KR := 5.0   # Eckenrundung der Fläche: die Mauern bleiben innen, außen kein Quadrat
				var qx := absf(x + 0.5 - r.center.x) - half + KR
				var qz := absf(z + 0.5 - r.center.y) - half + KR
				var rd := Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length() + minf(maxf(qx, qz), 0.0) - KR
				if rd < 0.0:
					h = r.h
				else:
					# sanfter, runder Bergfuß (Abstand zur Fläche mit runden Ecken), etwas unregelmäßig
					var out := rd * (0.8 + 0.2 * ripple.get_noise_2d(x * 0.5, z * 0.5))   # höchstens ~1 Block pro Feld: begehbar
					if h < r.h - out:
						h = r.h - out
					elif h > r.h + out:
						h = r.h + out
			for r in camps_z:   # Feindlager: ebene Fläche
				# Abstand zum abgerundeten Quadrat (Ecken Radius 3), Rand leicht gewellt
				var qx := absf(x + 0.5 - r.center.x - 0.5) - CAMP_RING + 1.0
				var qz := absf(z + 0.5 - r.center.y - 0.5) - CAMP_RING + 1.0
				var rd := CAMP_RING - 1.0 + Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length() + minf(maxf(qx, qz), 0.0)
				rd += ripple.get_noise_2d(x * 0.4, z * 0.4) * 1.2
				if rd < CAMP_RING + 2:
					h = r.h
				elif rd - CAMP_RING - 2 < 6.0 or absf(h - r.h) > (rd - CAMP_RING - 2) * 0.9 + 0.5:
					h = _slope_to(h, r.h, rd - CAMP_RING - 2)
			for l in lakes_z:   # Mulde mit flachem Ufer
				var ld := lake_d(l, x + 0.5, z + 0.5)
				if ld < l.r:
					h = l.h - (2 if ld < l.r * 0.55 else 1)
				elif ld < l.r + 3:
					h = l.h
				elif ld - l.r - 3 < 6.0 or absf(h - l.h) > (ld - l.r - 3) * 0.9 + 0.5:
					h = _slope_to(h, l.h, ld - l.r - 3)
			for m in mines_z:
				h = _mine_height(m, x, z, h)
			var in_quarry := false
			for q in quarries_z:   # Steinbruch: unter dem Modell abgesenkt (Grube tief), ringsum eben, außen sanft angeglichen
				var qo := Vector2(x + 0.5, z + 0.5) - Vector2(q.center)
				var qd := qo.length()
				var qm := _quarry_mark(q, x, z) if qd < 29.0 else "."
				if qm == "#":
					h = q.h - 7
					in_quarry = true
				elif qm == "+":   # nur Felder, die das Modell samt Nachbarn ganz verdeckt: am Rand bleibt der Boden eben, ohne Spalt
					h = q.h - 2
					in_quarry = true
				elif qm != "." or qd < QUARRY_FLAT:
					h = q.h
				elif qd - QUARRY_FLAT < 6.0 or absf(h - q.h) > (qd - QUARRY_FLAT) * 0.9 + 0.5:
					h = _slope_to(h, q.h, qd - QUARRY_FLAT)
			if dungeon_row:
				h = _dungeon_height(x, z, h)
			var in_mine := not mines_z.is_empty() and not mine_at(x, z).is_empty()
			var edge := coast_d(x + 0.5, z + 0.5) if by_river or maxi(absi(x), absi(z)) > HALF - 60 or absi(x) + absi(z) > HALF else 0.0   # innen unwichtig
			var lowest := -99 if in_mine or in_quarry or dungeon_row and dungeon_cell(x, z).get("t", "") == "room" else 1   # nur Höhlen, Steinbrüche (und der Meeresgrund) dürfen tiefer liegen
			if edge > HALF - 40 and not in_mine:   # Küste: flacher Strand, der sanft ins Meer läuft
				var beach := maxf(SEA_FLOOR, SEA_Y + 1.2 - (edge - (HALF - 22)) * 0.3)
				var t := smoothstep(HALF - 40.0, HALF - 22.0, edge)   # höheres Land senkt sich vorher zum Strand ab
				h = lerpf(h, minf(h, beach), t)
				if edge > HALF - SEA_BAND:
					lowest = roundi(SEA_FLOOR)
			row[x + HALF] = maxi(lowest, roundi(h))
		return row


## Höhlen nur im Flachland (höchstens MINE_MAX_DH über dem Lagerfeuer): am Berg schnitt der Eingang
## hohe senkrechte Wände ins Gelände. Zu hohe Höhlen ziehen in derselben Entfernung an eine flache Stelle um.
## Eigener Zufall, damit der übrige Weltaufbau gleich bleibt.
const MINE_MAX_DH := 2.0
func _lower_mines(noise: FastNoiseLite) -> void:
	var too_high := func(m: Dictionary) -> bool:
		for q in [m.start] + m.zone.keys():
			if _noise_h(noise, q.x, q.y) > CAMP_H + MINE_MAX_DH:
				return true
		return false
	var keep := rng
	rng = RandomNumberGenerator.new()
	rng.seed = world_seed + 5151
	for i in mines.size():
		var m: Dictionary = mines[i]
		if not too_high.call(m):
			continue
		var r := Vector2(m.start).length()
		for t in 400:
			var a := rng.randf() * TAU
			var p := Vector2(cos(a), sin(a)) * (r + rng.randf_range(-12.0, 12.0) + t * 0.05)
			if coast_d(p.x, p.y) > HALF - 30 or _noise_h(noise, p.x, p.y) > CAMP_H + MINE_MAX_DH:
				continue
			if m.ore == "silver" and biome_amount(p.x, p.y, BIOME_SNOW) < 0.85:
				continue
			var ok := true
			for o in ruins + caves + camps + lakes + mines + pitch_spots + dungeons:
				if o == m:
					continue
				var oc: Vector2 = Vector2(o.start) if o in mines else Vector2(o.center)
				if oc.distance_to(p) < (75.0 if o in dungeons or o in caves else 45.0):
					ok = false
					break
			if not ok:
				continue
			var n := _gen_mine(Vector2i(roundi(p.x), roundi(p.y)))
			if n.is_empty() or too_high.call(n) or not _mine_inland(n) or not n.cells.keys().all(func(q): return Vector2(q).length() > 17.0):
				continue
			for k in ["discovered", "ore", "name"]:
				n[k] = m[k]
			mines[i] = n
			break
	rng = keep


## Gelände h im Abstand dist von einer ebenen Fläche auf Höhe flat: nah dran weich angeglichen,
## und nie steiler als ~0,9 Blöcke pro Feld (reicht so weit hinaus, wie der Höhenunterschied verlangt).
func _slope_to(h: float, flat: float, dist: float) -> float:
	if dist < 6.0:
		h = lerpf(flat, h, smoothstep(0.0, 6.0, dist))
	var out := dist * 0.9 + 0.5
	return clampf(h, flat - out, flat + out)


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
		# am Eingang steiler hinab (sonst läge der Gang lange offen wie eine Schlucht), danach gleichmäßig
		yc = (TUBE_R + 0.05) - (MINE_DEPTH - MINE_DROP) * u - MINE_DROP * smoothstep(0.0, MINE_DROP_U, u)   # Boden beginnt genau auf Wiesenhöhe (vorher 0.8: eine Stufe tiefer); ohne Wellen im Boden: ohne Springen begehbar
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
	for q in cells:   # der Gangrand steigt an, aber nie über die Wiese: sonst steht vor dem Eingang ein Keil hoch
		cells[q].x = mini(cells[q].x, 0)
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
	# kleiner Hügel über dem Gangbeginn: deckt den Gang zu, bis er tief genug liegt; vor dem Eingang
	# flach, damit die Höhle seitlich aus dem Hang kommt statt aus einer langen offenen Rinne
	var hill := {}
	var mouth := Vector2(path[0]) + Vector2(0.5, 0.5)
	var fwd := (Vector2(path[mini(4, path.size() - 1)]) - Vector2(path[0])).normalized()
	for j in range(2, mini(path.size(), 60)):
		var need: float = cells[path[j]].y + 1.6   # über der Decke noch so viel Erde
		if need <= 0.0:
			continue
		var pj := Vector2(path[j]) + Vector2(0.5, 0.5)
		var rr := ceili(MINE_HILL_R)
		for dz in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var q: Vector2i = path[j] + Vector2i(dx, dz)
				var qc := Vector2(q) + Vector2(0.5, 0.5)
				var f := need * (1.0 - smoothstep(1.2, MINE_HILL_R, qc.distance_to(pj)))
				f *= smoothstep(-0.5, 2.2, (qc - mouth).dot(fwd))
				if f > hill.get(q, 0.0):
					hill[q] = f
	return {"start": path[0], "dir": dir, "path": path, "cells": cells, "index": index, "zone": zone,
		"hall": hall, "center": mid, "lo": lo - Vector2i(8, 8), "hi": hi + Vector2i(8, 8), "hill": hill}


## Höhle, deren Gang/Halle diese Zelle enthält (oder {}).
func mine_at(x: int, z: int) -> Dictionary:
	if _soft_cell(x, z):
		return {}
	var q := Vector2i(x, z)
	for m in mines:
		if m.cells.has(q):
			return m
	return {}


## Gangzellen mit Decke (darüber liegt Erde/Wiese) und die Höhe der Wiese darauf je Ecke (lid_top).
## Wird beim ersten Bedarf berechnet (braucht das fertige Gelände ringsum).
func _mine_lid(m: Dictionary) -> Dictionary:
	if m.has("lid"):
		return m.lid
	var lid := {}
	var hill: Dictionary = m.get("hill", {})
	for q: Vector2i in m.cells:
		if m.cells[q].y < roundi(hill.get(q, 0.0)):
			lid[q] = true
	var top := {}
	for q: Vector2i in lid:
		for k in 4:
			var pt: Vector2i = q + _CORNERS[k]
			if top.has(pt):
				continue
			# grenzt weiches Gelände an die Ecke: genau dessen Eckhöhe (keine Ritzen); sonst Mittel der Wiesenhöhen
			var soft := NAN
			var sum := 0.0
			var n := 0
			for kk in 4:
				var cell: Vector2i = pt - _CORNERS[kk]
				if not m.cells.has(cell) and not _hard_cell(cell.x, cell.y):
					soft = cell_corners(cell.x, cell.y)[kk]
					break
				if lid.has(cell):
					sum += m.h0 + roundi(hill.get(cell, 0.0))
					n += 1
			top[pt] = soft if not is_nan(soft) else sum / maxi(n, 1)
	m.lid = lid
	m.lid_top = top
	return lid


## Sichtbare Oberfläche: über Höhlengängen die Wiese auf der Decke, sonst das Gelände.
func top_y(px: float, pz: float) -> float:
	var x := floori(px)
	var z := floori(pz)
	for m in mines:
		if m.cells.has(Vector2i(x, z)) and _mine_lid(m).has(Vector2i(x, z)):
			var t: Dictionary = m.lid_top
			var cn := [t[Vector2i(x, z)], t[Vector2i(x + 1, z)], t[Vector2i(x + 1, z + 1)], t[Vector2i(x, z + 1)]]
			var fx := px - x
			var fz := pz - z
			if fx >= fz:
				return cn[0] + (cn[1] - cn[0]) * fx + (cn[2] - cn[1]) * fz
			return cn[0] + (cn[2] - cn[3]) * fx + (cn[3] - cn[0]) * fz
	var dc := dungeon_cell(x, z)
	if not dc.is_empty() and dc.t in ["room", "door"]:   # auf der Decke, nicht unten im Raum
		return dc.d.h
	return ground_y(px, pz)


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
	var out: float = m.h0 if d <= 2 else lerpf(m.h0, h, (d - 2) / 6.0)
	var hl: Dictionary = m.get("hill", {})
	return maxf(out, m.h0 + hl[q]) if hl.has(q) else out   # ohne Hügel fällt der Rand weich ab (sonst Steilwand)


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
const WALK_TOP := ["rampart", "stone_wall", "stone_block", "wood_block", "dirt_block", "beam", "bracket"]
const NAV_PASS := ["wall_step", "railing", "hoarding", "gate", "stone_gate", "spikes", "torch", "crystal_lamp", "brazier", "net_trap", "ladder", "ammo_box", "pitch_bucket"]   # um die Fallgrube laufen die Arbeiter herum
var nav_cache := {}    # Vector2i -> Standhöhe (oder NAV_BLOCK)
var nav_obst := {}     # Vector2i -> true (Bäume, Felsen, Leute)
var nav_pitch := {}    # Vector2i -> true: Pech (Gegner laufen lieber außen herum)
var nav_people := {}   # Vector2i -> true: nur Leute (für Gegner kein Hindernis, sie wollen ja zu ihnen)
var nav_obst_t := -100.0
var nav_dread := {}    # Vector2i (4×4 Felder) -> so viele Gegner fielen dort zuletzt; wer Verstand hat, geht außen herum
var path_wary := false # gilt für die gerade laufende Wegsuche
var nav_deck := false  # Start oder Ziel liegt auf einem Balken oder einer Hängebrücke: dann zählt die Decke, nicht der Weg darunter
var nav_rev := 0       # zählt jede Änderung an Bauten und Gelände: Arbeiter planen dann sofort neu
var nav_found := true  # hat die letzte Wegsuche (find_path) ihr Ziel erreicht?
var nav_wet := {}      # Vector2i -> Wassertiefe über dem Boden (0 = trocken)
var way_ms := 0        # vor dieser Zeit plant kein weiterer Arbeiter (Rechenzeit verteilen)
var nav_stairs := {}   # Vector2i -> Laufrichtung der Treppe in dieser Säule (nur längs begehbar, seitlich ist das Geländer)


func _nav_obstacles() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - nav_obst_t < 4.0:
		return
	nav_obst_t = now
	nav_obst.clear()
	nav_people.clear()
	nav_cache.clear()
	nav_wet.clear()
	enemy_nav.clear()
	nav_pitch.clear()
	for p in get_tree().get_nodes_in_group("pitch_puddles"):
		var pp: Vector3 = p.global_position
		var rr := ceili(p.radius + 0.6)
		for dx in range(-rr, rr + 1):
			for dz in range(-rr, rr + 1):
				var pc := Vector2i(floori(pp.x) + dx, floori(pp.z) + dz)
				if Vector2(pc.x + 0.5 - pp.x, pc.y + 0.5 - pp.z).length() < p.radius + 0.6:
					nav_pitch[pc] = true
	for fc in film.cells:
		if film.burning(fc):
			nav_pitch[fc] = true
	for ps in pitch_spots:   # Pechquellen: die ganze Grube (plus Rand) meiden, nicht nur die Mitte
		var pc0: Vector2i = ps.center
		for dx in range(-4, 5):
			for dz in range(-4, 5):
				if Vector2(dx, dz).length() < PITCH_R + 0.8:
					nav_pitch[pc0 + Vector2i(dx, dz)] = true
	for d in dungeons:   # Lavagraben der Zwergenmine
		if d.kind == "dwarf":
			for u in range(2 * (_dg_rl(d) + 1), 3 * (_dg_rl(d) + 1)):
				for v in range(-_dg_hw(d), _dg_hw(d) + 1):
					if _dg_lava(d, u, v):
						var lp := _dg_pos(d, u, v, 0.0)
						nav_pitch[Vector2i(floori(lp.x), floori(lp.z))] = true
	for p in get_tree().get_nodes_in_group("pitch_pits"):
		nav_pitch[Vector2i(floori(p.global_position.x), floori(p.global_position.z))] = true
	for g in ["harvest_wood", "harvest_stone", "inhabitants"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and (not "hp" in n or n.hp > 0):
				var c := Vector2i(floori(n.global_position.x), floori(n.global_position.z))
				if g == "inhabitants" and not nav_obst.has(c):
					nav_people[c] = true
				nav_obst[c] = true
	for e in get_tree().get_nodes_in_group("siege_towers"):   # angedockter Belagerungsturm: außen herum, Einstieg nur hinten
		var ec := Vector2i(floori(e.global_position.x), floori(e.global_position.z))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				if ec + Vector2i(dx, dz) != e.engine.cell:
					nav_obst[ec + Vector2i(dx, dz)] = true
	if rivals:   # Häuser und Palisaden der fremden Lager
		for c in rivals.cells:
			nav_obst[c] = true
	for c in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(-2, -1), Vector2i(-2, 0), Vector2i(1, -1), Vector2i(1, 0), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(-1, 1), Vector2i(0, 1)]:   # Totem mit Holzstoß
		nav_obst[c] = true
		nav_people.erase(c)
	var merchant := get_node_or_null("Haendler")
	if merchant and not MerchantScript.USE_STALL:
		var mp: Vector3 = merchant.global_position
		for dx in [-1, 0]:
			for dz in [-1, 0]:
				nav_obst[Vector2i(floori(mp.x) + dx, floori(mp.z) + dz)] = true
				nav_people.erase(Vector2i(floori(mp.x) + dx, floori(mp.z) + dz))


## Boden im Steinbruch: das Gelände liegt dort tief unter dem Modell, darum zählt die echte Oberfläche (Treppen, Grube).
var _quarry_h := {}    # Vector2i in halben Feldern (Feldmitte = 2x+1) -> Höhe


func _quarry_y(c2: Vector2i) -> float:
	if _quarry_h.has(c2):
		return _quarry_h[c2]
	var x := c2.x * 0.5
	var z := c2.y * 0.5
	var y := float(h_at(floori(x), floori(z)))
	for qi in quarries.size():
		var q: Dictionary = quarries[qi]
		var body := get_node_or_null("Quarry%d" % (qi + 1)) as StaticBody3D
		if body == null or maxf(absf(x - q.center.x), absf(z - q.center.y)) > QUARRY_S + 1.0:
			continue
		var skip: Array[RID] = []
		for t in 12:   # was davor steht (Leute, Steine), überspringen
			var rq := PhysicsRayQueryParameters3D.create(Vector3(x, q.h + 12.0, z), Vector3(x, q.h - 12.0, z), 0xFFFFFFFF, skip)
			var hit := get_world_3d().direct_space_state.intersect_ray(rq)
			if hit.is_empty():
				break
			if hit.collider == body:
				y = maxf(y, hit.position.y)
				break
			skip.append(hit.rid)
	_quarry_h[c2] = y
	return y


## Steinbruch an dieser Stelle (Weltpunkt), sonst -1.
func quarry_at(p: Vector2, r := QUARRY_S) -> int:
	for i in quarries.size():
		if Vector2(quarries[i].center).distance_to(p) < r:
			return i
	return -1


## Teil der Zugbrücke in dieser Zelle: "deck" (Brücke), "mid" (Durchgang) oder "post" (Pfosten).
func draw_part(n: Node, c: Vector3i) -> String:
	var o: Vector3i = n.cells[0]
	return "deck" if c.y < o.y else ("mid" if c.x == o.x and c.z == o.z else "post")


## Vorrat für den Winter: im Winter liegt für jeden Bewohner etwas Geräuchertes bereit.
func winter_store() -> bool:
	if winter_k < 0.5:
		return false
	var n := 0
	for s in get_tree().get_nodes_in_group("food_storages"):
		n += s.inv.count("smoked_meat") + s.inv.count("smoked_fish")
	return n >= crew().size()


## Standhöhe einer Säule (Boden oder Oberkante begehbarer Bauwerke), NAV_BLOCK = nicht begehbar.
func nav_h(c: Vector2i) -> int:
	if nav_cache.has(c):
		return nav_cache[c]
	nav_stairs.erase(c)
	var h := h_at(c.x, c.y) if quarry_at(Vector2(c), QUARRY_S * 1.5) < 0 else roundi(_quarry_y(c * 2 + Vector2i.ONE))
	var out := h
	if c.x < -HALF or c.x >= HALF or c.y < -HALF or c.y >= HALF or nav_obst.has(c):
		out = NAV_BLOCK
	else:
		for k in range(-2, 8):
			var n = structures.get(Vector3i(c.x, h + k, c.y))
			if n == null or not is_instance_valid(n):
				continue
			if n.id in NAV_PASS or n.id in ["beam", "bracket"] and not structures.has(Vector3i(c.x, h + k, c.y) + high.DECK):   # blanker Balken: niemand steht darauf
				continue
			if n.id == "drawbridge":
				var part := draw_part(n, Vector3i(c.x, h + k, c.y))
				if part == "deck" and not n.get_meta("up", false):
					out = maxi(out, h + k + 1)
				elif part == "post" or part == "mid" and n.get_meta("up", false):
					out = NAV_BLOCK
					break
				continue
			if n.id == "stairs":
				out = high.stairs_y(n, c)
				nav_stairs[c] = high.stairs_dir(n)
				continue
			if n.id == "round_tower":   # oben auf der Plattform, die Ecken gehören zum Zinnenkranz
				var deck := Vector3i(c.x, n.cells[0].y + high.TOWER_H - 1, c.y)
				out = deck.y + 1 if structures.get(deck) == n or high.tower_gap(n) == c else NAV_BLOCK   # schräg gesetzt: Ecke mit der Leiter
				if out == NAV_BLOCK:
					break
				continue
			if n.id in SPAN and k >= 2 and not nav_deck and not n.has_meta("low"):
				break   # Balkendecke: man geht darunter durch
			if n.id in WALK_TOP or n.id == "rope_bridge":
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
	for d in [Vector3i(1, 0, 1), Vector3i(1, 0, -1), Vector3i(-1, 0, 1), Vector3i(-1, 0, -1)]:   # schräg gesetzter Rundturm: Leiter über Eck
		var t = structures.get(Vector3i(c.x + d.x, h + 1, c.y + d.z))
		if t != null and is_instance_valid(t) and t.id == "round_tower" and high.tower_gap(t) == Vector2i(c.x + d.x, c.y + d.z) \
				and Vector3(d).dot(t.global_basis.z) < -1.2:
			return {"dir": d, "top": t.cells[0].y + high.TOWER_H}
	for d in PAL_DIRS:   # Leiter am Rundturm (vorn, +z des Turms)
		var t = structures.get(Vector3i(c.x + d.x, h + 1, c.y + d.z))
		if t != null and is_instance_valid(t) and t.id == "round_tower" and Vector3(d).dot(t.global_basis.z) < -0.9 \
				and absf((Vector3(c.x + 0.5, 0, c.y + 0.5) - t.global_position).dot(t.global_basis.x)) < 0.5:
			return {"dir": d, "top": t.cells[0].y + high.TOWER_H}
	return {}


const NAV_DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


## Kann man von Säule a (Höhe ha) nach b gehen? Gibt die Höhe von b zurück oder NAV_BLOCK.
func _nav_step(a: Vector2i, ha: int, b: Vector2i) -> int:
	var hb := nav_h(b)
	if hb == NAV_BLOCK:
		return NAV_BLOCK
	var d := b - a
	var da: Vector2i = nav_stairs.get(a, Vector2i.ZERO)
	var db: Vector2i = nav_stairs.get(b, Vector2i.ZERO)
	if da != Vector2i.ZERO and da != d and da != -d or db != Vector2i.ZERO and db != d and db != -d:
		return NAV_BLOCK
	if d.x != 0 and d.y != 0:   # schräg: nicht über Ecken schneiden, nur auf ebener Strecke
		if absi(hb - ha) > 3:   # Leiter am schräg gesetzten Rundturm
			var up := hb > ha
			var ld := _nav_ladder(a if up else b, mini(ha, hb))
			return hb if not ld.is_empty() and Vector2i(ld.dir.x, ld.dir.z) == (d if up else -d) and maxi(ha, hb) <= ld.top else NAV_BLOCK
		var h1 := nav_h(Vector2i(a.x + d.x, a.y))
		var h2 := nav_h(Vector2i(a.x, a.y + d.y))
		if h1 != ha or h2 != ha or hb != ha:
			return NAV_BLOCK
		return hb
	if hb - ha <= 1 and ha - hb <= 3:
		if not quarries.is_empty() and quarry_at(Vector2(b), QUARRY_S * 1.5) >= 0:   # echte Stufe, nicht nur die gerundete: höher springt keiner
			var ya := _quarry_y(a * 2 + Vector2i.ONE)
			if maxf(_quarry_y(b * 2 + Vector2i.ONE), _quarry_y(a * 2 + Vector2i.ONE + d)) > ya + 0.95:
				return NAV_BLOCK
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
	return call("_plan_path", from, to, reach, false)   # ohne Pausen liefert die Suche sofort ihr Ergebnis (call: sonst verlangt GDScript hier await)


## Dasselbe, aber auf mehrere Bilder verteilt: weite Wege (Höhle hinter einem fremden Dorf) hielten sonst das ganze Spiel an.
## Immer nur eine Suche zugleich (way_busy); way_cost = reine Rechenzeit in ms.
const SLICE_US := 4000   # so viel Rechenzeit je Bild
var way_busy := false
var way_cost := 0
var _slice_from := 0


func find_path_sliced(from: Vector3, to: Vector3, reach := 1.2) -> Array:
	way_busy = true
	way_cost = 0
	_slice_from = Time.get_ticks_usec()
	var out: Array = await _plan_path(from, to, reach, true)
	way_cost += int((Time.get_ticks_usec() - _slice_from) / 1000.0)
	way_busy = false
	return out


func _slice_over() -> bool:
	return Time.get_ticks_usec() - _slice_from > SLICE_US


## Pause bis zum nächsten Bild. Die Balken-Ansicht gilt nur für diese Suche, dazwischen planen andere.
func _breathe() -> void:
	way_cost += int((Time.get_ticks_usec() - _slice_from) / 1000.0)
	var deck := nav_deck
	if deck:
		nav_deck = false
		nav_cache.clear()
	await get_tree().physics_frame
	if deck:
		nav_deck = true
		nav_cache.clear()
	_slice_from = Time.get_ticks_usec()


func _plan_path(from: Vector3, to: Vector3, reach: float, slice: bool) -> Array:
	_nav_obstacles()
	nav_found = false
	if _on_span(from) or _on_span(to):
		nav_deck = true
		nav_cache.clear()
		var up: Array = await _find_path(from, to, reach, slice)
		nav_deck = false
		nav_cache.clear()
		return up
	return await _find_path(from, to, reach, slice)


## Umkreis der fremden Lager, die noch stehen: Arbeiter machen einen Bogen darum (Feld -> true).
var _rival_zone := {}
var _rival_zone_n := -1


func _rival_cells() -> Dictionary:
	if rivals == null:
		return _rival_zone
	var alive: Array = rivals.camps.filter(func(c): return not c.dead)
	if alive.size() != _rival_zone_n:
		_rival_zone_n = alive.size()
		_rival_zone.clear()
		var r: int = ceili(rivals.SITE_R) + 10
		for c in alive:
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if dx * dx + dz * dz <= r * r:
						_rival_zone[c.at + Vector2i(dx, dz)] = true
	return _rival_zone


## Steht der Punkt auf einem Balken, Träger oder einer Hängebrücke hoch über dem Boden?
func _on_span(p: Vector3) -> bool:
	for y in [-0.4, -1.1]:
		var n = structures.get(Vector3i(floori(p.x), floori(p.y + y), floori(p.z)))
		if n != null and is_instance_valid(n):
			return n.id in SPAN and not n.has_meta("low") and p.y > h_at(floori(p.x), floori(p.z)) + 1.5
	return false


func _find_path(from: Vector3, to: Vector3, reach: float, slice: bool) -> Array:
	var start := Vector2i(floori(from.x), floori(from.z))
	var goal2 := Vector2(to.x, to.z)
	var sh := nav_h(start)
	var aside := false   # steht neben oder unter der Treppe, deren Feld er gerade berührt: erst zur Seite heraus
	if sh != NAV_BLOCK and nav_stairs.has(start):
		var sd: Vector2i = nav_stairs[start]
		var across := Vector2(-sd.y, sd.x)
		var off := (Vector2(from.x, from.z) - Vector2(start) - Vector2(0.5, 0.5)).dot(across)
		if absf(off) > 0.3 or from.y < sh - 1.1:
			for s in ([1, -1] if off >= 0.0 else [-1, 1]):
				var q := start + Vector2i(across) * int(s)
				if not aside and nav_h(q) != NAV_BLOCK and not nav_stairs.has(q) and absf(nav_h(q) - from.y) < 1.3:
					start = q
					sh = nav_h(q)
					aside = true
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
	var asked := false
	var foreign := _rival_cells()
	if foreign.has(Vector2i(floori(to.x), floori(to.z))):   # will genau dorthin
		foreign = {}
	while not open_c.is_empty() and iters < 24000:
		if slice and _slice_over():
			await _breathe()
		if stall >= 1500 and not asked:   # kommt nicht näher: ist das Ziel ringsum zu, oder führt nur ein weiter Umweg hin (Tor auf der anderen Seite)?
			asked = true
			if await _sealed(to, reach, start, slice):
				break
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
			var cost: float = g[ck] + (1.414 if d.x != 0 and d.y != 0 else 1.0) + (0.4 if nh != ch else 0.0) + (2.0 if nh == h_at(nb.x, nb.y) and wet_at(nb) > 0.3 else 0.0) + (5.0 if foreign.has(nb) else 0.0)   # lieber über die Brücke als durchs Wasser, um fremde Lager herum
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
	nav_found = found
	if not found:   # nur so weit, wie er auch wieder zurückkommt (nicht in einen Graben springen)
		var ph := sh
		for i in cells.size():
			var hc: int = hts[key.call(cells[i])]
			if ph - hc > 1:
				cells.resize(i)
				break
			ph = hc
	# Weg glätten: vom letzten Punkt so weit wie möglich geradeaus (freie Sicht, gleiche Höhe)
	var pts: Array = []
	var anchor := Vector2(from.x, from.z)
	var ah: int = sh
	var i := 0
	if aside:
		pts.append(Vector3(start.x + 0.5, sh, start.y + 0.5))
		anchor = Vector2(start) + Vector2(0.5, 0.5)
	while i < cells.size():
		if slice and _slice_over():
			await _breathe()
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


## Kommt von außen niemand an dieses Ziel heran? Sucht rückwärts vom Ziel aus; ein großes freies Gebiet gilt als offen.
func _sealed(to: Vector3, reach: float, start: Vector2i, slice := false) -> bool:
	var todo: Array[Vector2i] = []
	var seen := {}
	var r := ceili(reach)
	var mid := Vector2i(floori(to.x), floori(to.z))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := mid + Vector2i(dx, dz)
			if Vector2(c.x + 0.5 - to.x, c.y + 0.5 - to.z).length() <= reach and nav_h(c) != NAV_BLOCK and absf(nav_h(c) - to.y) < 1.6:
				todo.append(c)
				seen[c] = true
	var i := 0
	while i < todo.size():
		if i > 5000:
			return false
		if slice and _slice_over():
			await _breathe()
		var cur := todo[i]
		i += 1
		if cur == start:
			return false
		for d in NAV_DIRS:
			var nb: Vector2i = cur + d
			if not seen.has(nb) and nav_h(nb) != NAV_BLOCK and _nav_step(nb, nav_h(nb), cur) != NAV_BLOCK:
				seen[nb] = true
				todo.append(nb)
	return true


## Gerade Linie von a nach b frei begehbar auf Höhe h? (prüft auch etwas Breite links und rechts)
func _nav_clear(a: Vector2, b: Vector2, h: int, enemy: bool, half_w := 0.3) -> bool:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return true
	var side := Vector2(-d.y, d.x) / l * half_w
	var n := ceili(l / 0.3)
	for s in n + 1:
		var p := a + d * (float(s) / n)
		for o in [Vector2.ZERO, side, -side]:
			var q: Vector2 = p + o
			var c := Vector2i(floori(q.x), floori(q.y))
			if enemy:
				var col := _enemy_col(c)
				if col[0] != h or col[1] != null or nav_pitch.has(c) or col[2] > 0.15 or path_wary and dread_at(c) >= 3.0:
					return false
			elif nav_h(c) != h or nav_stairs.has(c):   # Treppen nur Feld für Feld, sonst schneidet die Linie das Geländer
				return false
	return true


## Wie gefährlich das Feld den Gegnern vorkommt (0 = niemand gefallen, höchstens 6).
func dread_at(c: Vector2i) -> float:
	return minf(nav_dread.get(Vector2i((c.x + HALF) / 4, (c.y + HALF) / 4), 0.0), 6.0)


## Ein Angreifer ist gefallen. Dicht am Signalfeuer zählt nicht: dorthin müssen sie ja.
func note_death(p: Vector3) -> void:
	if Vector2(p.x, p.z).length() < 11.0:
		return
	var c := Vector2i((floori(p.x) + HALF) / 4, (floori(p.z) + HALF) / 4)
	nav_dread[c] = nav_dread.get(c, 0.0) + 1.0


## Fluchtweg eines Tiers: sucht rundum (bis FLEE_R Felder) das Feld, das am weitesten vom Verfolger weg und gut
## erreichbar ist – um Zäune, Mauern, Wasser, Bäume und Steilstufen herum. Dicht am Verfolger vorbei ist teuer.
var flee_frame := -1   # pro Physik-Bild plant nur ein Tier
var _flee_ok := {}     # Feld -> frei (nur während einer Suche)
const FLEE_R := 12
const FLEE_MAX := 200   # so viele Felder höchstens (Rechenzeit)


## heading: bisherige Laufrichtung – beim Neuplanen nicht grundlos hin und her springen.
func flee_path(from: Vector3, threat: Vector3, heading := Vector2.ZERO) -> Array:
	flee_frame = Engine.get_physics_frames()
	_nav_obstacles()
	_flee_ok.clear()
	var start := Vector2i(floori(from.x), floori(from.z))
	var foe := Vector2(threat.x, threat.z)
	var h0 := nav_h(start)
	if h0 == NAV_BLOCK:   # streift gerade einen Baum oder Fels
		h0 = roundi(from.y)
	var open_c: Array = [start]
	var open_f: Array = [0.0]
	var g := {start: 0.0}
	var hts := {start: h0}
	var came := {}
	var done := {}
	var best := start
	var best_s := Vector2(start.x + 0.5, start.y + 0.5).distance_to(foe)
	while not open_c.is_empty() and done.size() < FLEE_MAX:
		var cur: Vector2i = open_c[0]
		var last_c: Vector2i = open_c.pop_back()
		var last_f: float = open_f.pop_back()
		if not open_c.is_empty():
			open_c[0] = last_c
			open_f[0] = last_f
			_heap_down(open_c, open_f)
		if done.has(cur):
			continue
		done[cur] = true
		var gc: float = g[cur]
		var s := Vector2(cur.x + 0.5, cur.y + 0.5).distance_to(foe) - gc * 0.35 + clampf(Vector2(cur - start).normalized().dot(heading), -1.0, 1.0) * 1.5
		if s > best_s:   # Sackgasse (Ecke, Nische): nur, wenn es sonst nichts gibt
			var out_n := 0
			for k in 4:
				var q: Vector2i = cur + NAV_DIRS[k]
				out_n += 1 if _flee_free(q) and _nav_step(cur, hts[cur], q) != NAV_BLOCK else 0
			s -= 4.0 if out_n < 2 else (1.0 if out_n == 2 else 0.0)
		if s > best_s:
			best_s = s
			best = cur
		for d: Vector2i in NAV_DIRS:
			var nb := cur + d
			if done.has(nb) or maxi(absi(nb.x - start.x), absi(nb.y - start.y)) > FLEE_R or not _flee_free(nb):
				continue
			var nh := _nav_step(cur, hts[cur], nb)
			if nh == NAV_BLOCK or nh - int(hts[cur]) > 1 or int(hts[cur]) - nh > 3:   # keine Leitern
				continue
			if d.x != 0 and d.y != 0 and not (_flee_free(cur + Vector2i(d.x, 0)) and _flee_free(cur + Vector2i(0, d.y))):
				continue
			var near := Vector2(nb.x + 0.5, nb.y + 0.5).distance_to(foe)
			var cost: float = gc + (1.414 if d.x != 0 and d.y != 0 else 1.0) + (0.4 if nh != int(hts[cur]) else 0.0) + 12.0 / maxf(near * near, 0.5)
			for k in 4:   # Abstand zu Bäumen, Mauern und Ufer halten, sonst bleibt es hängen
				var q: Vector2i = nb + NAV_DIRS[k]
				if nav_h(q) == NAV_BLOCK or not _flee_free(q):
					cost += 0.5
			if cost < float(g.get(nb, INF)):
				g[nb] = cost
				hts[nb] = nh
				came[nb] = cur
				open_c.append(nb)
				open_f.append(cost - near * 0.6)   # zuerst vom Verfolger weg suchen: reicht viel weiter
				_heap_up(open_c, open_f)
	var cells: Array = []
	var c := best
	while c != start:
		cells.push_front(c)
		c = came[c]
	# glätten: gerade Strecken statt Zickzack von Feld zu Feld
	var out: Array = []
	var at := Vector2(from.x, from.z)
	var i := 0
	while i < cells.size():
		var j := i
		while j + 1 < cells.size() and hts[cells[j + 1]] == h0 and _flee_line(at, Vector2(cells[j + 1]) + Vector2(0.5, 0.5), h0):
			j += 1
		c = cells[j]
		out.append(Vector3(c.x + 0.5, hts[c], c.y + 0.5))
		at = Vector2(c) + Vector2(0.5, 0.5)
		h0 = hts[c]
		i = j + 1
	return out


## Gerade Linie für ein Tier frei (eben, kein Zaun, kein Wasser, mit etwas Breite)?
func _flee_line(a: Vector2, b: Vector2, h: int) -> bool:
	var side := (b - a).normalized().orthogonal() * 0.4
	var n := ceili(a.distance_to(b) / 0.4)
	for s in n + 1:
		var p := a.lerp(b, float(s) / maxi(n, 1))
		for o: Vector2 in [side, -side]:
			var c := Vector2i((p + o).floor())
			if nav_h(c) != h or not _flee_free(c):
				return false
	return true


## Für Tiere frei: kein Zaun, kein Tor, keine Spieße, kein offenes Wasser.
func _flee_free(c: Vector2i) -> bool:
	if not _flee_ok.has(c):
		var n = structures.get(Vector3i(c.x, h_at(c.x, c.y), c.y))
		var shut: bool = n != null and is_instance_valid(n) and n.id in ["fence", "gate", "stone_gate", "drawbridge", "spikes"]
		_flee_ok[c] = not shut and water_level(c.x + 0.5, c.y + 0.5) == -INF
	return _flee_ok[c]


# ---------------------------------------------------------------- Wegfindung der Gegner
## Gegner wägen ab: um eine Mauer herumlaufen oder sie zerschlagen. Ein Bauwerk im Weg kostet
## so viele Felder, wie der Gegner in der Zeit laufen könnte, die er zum Zerschlagen braucht.
const ENEMY_PASS := ["railing", "hoarding", "spikes", "torch", "brazier", "pit_trap", "net_trap", "ladder"]
var enemy_nav := {}   # Vector2i -> [Standhöhe oder NAV_BLOCK, Bauwerk im Weg oder null]
var path_frame := -1  # pro Physik-Bild rechnet nur ein Gegner einen Weg
var path_next_ms := 0  # Zeitbudget: nach einer teuren Wegsuche wartet der nächste Gegner kurz


## Darf jetzt ein Gegner einen Weg suchen? (höchstens einer pro Bild und nicht mehr als ~1/4 der Rechenzeit)
func path_ready() -> bool:
	return path_frame != Engine.get_physics_frames() and Time.get_ticks_msec() >= path_next_ms


## Wie tief steht hier Wasser über dem Boden (0 = trocken)?
func wet_at(c: Vector2i) -> float:
	if not nav_wet.has(c):
		nav_wet[c] = maxf(0.0, water_level(c.x + 0.5, c.y + 0.5) - h_at(c.x, c.y))
	return nav_wet[c]


## So schnell kommt ein Gegner im Wasser voran (Anteil seines Tempos).
static func wade(deep: float) -> float:
	return 1.0 if deep < 0.15 else lerpf(0.7, 0.4, clampf(deep, 0.0, 1.0))


## Darf ein Gegner diese Erdstufe abtragen? Nur, wo schon jemand gegraben, aufgeschüttet oder gebaut hat: Berge und Wiesen
## bleiben heil. Steht ein Bauwerk darauf, verliert es seinen Halt (support_lost) und stürzt ein.
func can_burrow(from: Vector2i, c: Vector2i) -> bool:
	return (dug.has(c) or dug.has(from) or structures.has(Vector3i(c.x, h_at(c.x, c.y), c.y))) and terrain_locked(c.x, c.y) == "" and not farmland.has(c)


const BURROW_S := 2.4   # Sekunden je Erdblock


func _enemy_col(c: Vector2i) -> Array:
	if enemy_nav.has(c):
		return enemy_nav[c]
	var out := [NAV_BLOCK, null]
	if c.x >= -HALF and c.x < HALF and c.y >= -HALF and c.y < HALF and (not nav_obst.has(c) or nav_people.has(c)) and not (rivals != null and rivals.cells.has(c)):
		var h := h_at(c.x, c.y)
		out = [h, null]
		var top := h
		for k in range(0, 4):
			var n = structures.get(Vector3i(c.x, h + k, c.y))
			if n != null and is_instance_valid(n) and n.id == "pit_trap" and not n.get_meta("sprung", false):
				top = h + k + 1   # Gegner halten die Decke der Fallgrube für festen Boden
				continue
			if n == null or not is_instance_valid(n) or n.id in ENEMY_PASS or n.has_meta("rival") or n.id in ["beam", "bracket"] and not structures.has(Vector3i(c.x, h + k, c.y) + high.DECK):
				continue
			if n.id == "drawbridge":   # unten: Brücke und Tor sind offen; oben: Graben davor, Tor zu
				var part := draw_part(n, Vector3i(c.x, h + k, c.y))
				var up: bool = n.get_meta("up", false)
				if part == "deck" and not up:
					top = h + k + 1
				if part == "deck" or part == "mid" and not up:
					continue
			if n.has_meta("low"):   # Hängebrücke von Ufer zu Ufer: man geht darüber
				top = h + k + 1
				continue
			if n.id in SPAN and k >= 2:
				break   # unter der Balkendecke durch
			if k == 0 and n.id in WALK_TOP and n.cells.size() == 1:
				top = h + 1   # einzelner Block: draufsteigen
				continue
			out[1] = n
			break
		out[0] = top
		out.append(wet_at(c) if top == h else 0.0)
	else:
		out.append(0.0)
	enemy_nav[c] = out
	return out


## Weg für Gegner: {"pts": [Vector3...], "walls": [Bauwerk oder null je Punkt]}.
## break_cost: Felder pro Lebenspunkt eines Bauwerks (Tempo / Schaden pro Sekunde).
func enemy_path(from: Vector3, to: Vector3, reach: float, break_cost: float, wide := false, dig_cost := 0.0) -> Dictionary:
	_burrow_cost = dig_cost
	path_frame = Engine.get_physics_frames()
	var t0 := Time.get_ticks_msec()
	# Burgen haben nur ein Tor: wer hinein oder heraus will, läuft zuerst dorthin. Sonst tastet die Suche die
	# ganze Mauer ab und kommt nicht um die Burg herum.
	var r := {}
	var near := []   # Burgen, deren Inneres für diesen Weg gesperrt ist (außen herum statt mittendurch)
	for cv in caves:
		var a := _in_castle(cv, from)
		var b := _in_castle(cv, to)
		if not a and not b:
			if Vector2(cv.center).distance_to(Vector2(from.x, from.z)) < 90.0:
				near.append(cv)
			continue
		if a == b:
			continue
		var gd := _castle_front(cv)
		var g2: Vector2 = Vector2(cv.center) + Vector2(0.5, 0.5) + Vector2(gd) * (castle_style(cv).r + 7.5)
		var gate := Vector3(g2.x, ground_y(g2.x, g2.y), g2.y)
		if Vector2(from.x, from.z).distance_to(g2) < (2.6 if b else 1.6):
			continue   # schon am Tor
		r = _enemy_path(from, gate, 1.4, break_cost, wide, [cv] if b else [])
		r.leg = r.found   # Etappe: am Tor gleich weiterplanen
		break
	if r.is_empty():
		r = _enemy_path(from, to, reach, break_cost, wide, near)
	var now := Time.get_ticks_msec()
	path_next_ms = now + (now - t0) * 3
	return r


## Ruinen, Burgen, Lager, Wahrzeichen, Dungeons und Steinbrüche sind Modelle: Mauern und Böden stehen nicht im
## Geländeraster. In ihren Feldern wird mit Strahlen getastet (Boden, Platz zum Stehen, freie Kante) und gemerkt.
var _site_cells := {}    # Vector2i -> true
var _site_floor := {}    # Vector4i(x, z, Höhe von wo aus * 2, breit) -> Standhöhe oder NAV_BLOCK
var _site_edge := {}     # Vector4i(x, z, Höhe * 2, Richtung) -> Kante frei?
var _site_probes := 0    # Strahlen in dieser Wegsuche (begrenzt, sonst ruckelt es; der nächste Versuch kennt sie schon)
var _site_shape: CapsuleShape3D
var nav_bumps := {}      # Vector2i -> ms: hier hing ein Gegner fest, eine Weile lieber herum
const SITE_PROBES := 450


func _build_sites() -> void:
	for br in road_bridges:   # die großen Brücken: Deck über tiefem Wasser
		if br.has("w"):
			var d: Vector2 = (br.b - br.a).normalized()
			var ln: float = br.a.distance_to(br.b) + 2.0 * BRIDGE_OVER + 2.0
			for u in int(ln * 2.0):
				for v in range(-6, 7):
					_site_cells[Vector2i((br.a + d * (u * 0.5 - BRIDGE_OVER - 1.0) + d.orthogonal() * v * 0.5).floor())] = true
	var add := func(c: Vector2i, r: int) -> void:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				_site_cells[c + Vector2i(dx, dz)] = true
	for r in ruins:
		add.call(r.center, 10)
	for c in caves:   # Burg selbst und die Treppe vor dem Tor; daneben ist gewöhnliches Gelände
		add.call(c.center, castle_style(c).r + 1)
		var gd := _castle_front(c)
		for u in range(castle_style(c).r, castle_style(c).r + 9):
			for v in range(-5, 6):
				_site_cells[c.center + gd * u + Vector2i(-gd.y, gd.x) * v] = true
	for c in camps:
		add.call(c.center, CAMP_HALF + 3)
	for lm in landmarks:
		add.call(lm.center, ceili(lm.get("r", 6.0)) + 1)
	for q in quarries:
		add.call(q.center, 17)
	for d in dungeons:
		for u in range(-DG_RAMP - 1, _dg_len(d) + 1):
			for v in range(-_dg_hw(d), _dg_hw(d) + 1):
				_site_cells[d.origin + d.fwd * u + d.side * v] = true


## Torseite einer Burg (zeigt zum Lager, wie in _make_caves).
func _castle_front(cv: Dictionary) -> Vector2i:
	var c: Vector2i = cv.center
	if absf(c.x) > absf(c.y):
		return Vector2i(-1, 0) if c.x > 0 else Vector2i(1, 0)
	return Vector2i(0, -1) if c.y > 0 else Vector2i(0, 1)


func _in_castle(cv: Dictionary, p: Vector3) -> bool:
	return maxf(absf(p.x - cv.center.x - 0.5), absf(p.z - cv.center.y - 0.5)) < castle_style(cv).r + 0.5


## Gebautes, Leute, Bäume und Felsen kennt die Wegsuche schon selbst: beim Tasten überspringen.
func _site_solid(o) -> bool:
	return o is Node and not (o is CharacterBody3D) and not o.is_in_group("structures") and not o.is_in_group("rival_built") and not o.is_in_group("inhabitants") \
		and not o.is_in_group("harvest_wood") and not o.is_in_group("harvest_stone")


func _site_ray(a: Vector3, b: Vector3) -> Dictionary:
	var skip: Array[RID] = []
	for t in 6:
		_site_probes += 1
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, skip))
		if hit.is_empty() or _site_solid(hit.collider):
			return hit
		skip.append(hit.rid)
	return {}


## Standhöhe in Feld b, wenn man aus Höhe ha kommt.
func _site_stand(b: Vector2i, ha: float, wide: bool) -> float:
	var key := Vector4i(b.x, b.y, roundi(ha * 2.0), int(wide))
	if _site_floor.has(key):
		return _site_floor[key]
	var out := float(NAV_BLOCK)
	var p := Vector3(b.x + 0.5, ha, b.y + 0.5)
	var hit := _site_ray(p + Vector3.UP * 1.4, p + Vector3.DOWN * 4.2)
	if not hit.is_empty():
		if _site_shape == null:
			_site_shape = CapsuleShape3D.new()
		_site_shape.radius = 0.48 if wide else 0.27
		_site_shape.height = 1.5
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = _site_shape
		q.collision_mask = 1
		q.transform.origin = hit.position + Vector3.UP * 1.12
		_site_probes += 2
		if not get_world_3d().direct_space_state.intersect_shape(q, 8).any(func(o): return _site_solid(o.collider)):
			out = hit.position.y
	_site_floor[key] = out
	return out


## Schritt von Feld a (Höhe ha) in Richtung NAV_DIRS[di]: neue Höhe oder NAV_BLOCK.
func _site_step(a: Vector2i, ha: float, di: int, wide: bool) -> float:
	var b: Vector2i = a + NAV_DIRS[di]
	var hb := _site_stand(b, ha, wide)
	if hb == NAV_BLOCK or hb - ha > 1.15:
		return NAV_BLOCK
	var key := Vector4i(a.x, a.y, roundi(ha * 2.0), di)
	if not _site_edge.has(key):
		var y := maxf(ha, hb) + 0.7   # dünne Wände zwischen den Feldern
		_site_edge[key] = _site_ray(Vector3(a.x + 0.5, y, a.y + 0.5), Vector3(b.x + 0.5, y, b.y + 0.5)).is_empty()
	return hb if _site_edge[key] else float(NAV_BLOCK)


## Getastetes vergessen (Tür ging auf, es wurde gegraben).
func forget_sites() -> void:
	_site_floor.clear()
	_site_edge.clear()


## Hier kam ein Gegner nicht weiter: die Stelle wird für eine Weile teuer.
func nav_bump(p: Vector3) -> void:
	nav_bumps[Vector2i(floori(p.x), floori(p.z))] = Time.get_ticks_msec() + 45000


## Feld für Gegner frei (begehbar, kein Bauwerk)?
var _burrow_cost := 0.0   # Felder je Erdblock (0 = dieser Gegner gräbt nicht)


func _enemy_open(c: Vector2i) -> bool:
	var col := _enemy_col(c)
	return col[0] != NAV_BLOCK and col[1] == null


## wide: breiter Gegner (Troll, Häuptling, Ritter): passt nicht durch 1 Feld breite Lücken.
func _enemy_path(from: Vector3, to: Vector3, reach: float, break_cost: float, wide := false, shut := []) -> Dictionary:
	_nav_obstacles()
	var start := Vector2i(floori(from.x), floori(from.z))
	var goal2 := Vector2(to.x, to.z)
	var key := func(c: Vector2i) -> int: return (c.x + HALF) + (c.y + HALF) * SIZE
	var open_c: Array = [start]
	var open_f: Array = [0.0]
	var g := {key.call(start): 0.0}
	var came := {}
	if _site_cells.is_empty():
		_build_sites()
	var shut_r := shut.map(func(cv): return Rect2i(cv.center - Vector2i.ONE * castle_style(cv).r, Vector2i.ONE * (castle_style(cv).r * 2 + 1)))
	var start_site := _site_cells.has(start)
	var goal_site := _site_cells.has(Vector2i(floori(to.x), floori(to.z)))
	var hts := {key.call(start): from.y if start_site else float(maxi(h_at(start.x, start.y), roundi(from.y)))}
	_site_probes = 0
	var now := Time.get_ticks_msec()
	var max_stall := 1400 if start_site or goal_site else 900   # in Burgen sind die Umwege länger
	var found := false
	var best := start
	var best_d := INF
	var iters := 0
	var via := {}   # Zielfeld -> Ork-Leiter, über die man dorthin kommt
	var stall := 0   # Schritte ohne Annäherung: Ziel ist so nicht erreichbar, dann reicht der beste Punkt
	while not open_c.is_empty() and iters < 9000 and stall < max_stall and _site_probes < SITE_PROBES:
		iters += 1
		if iters % 128 == 0 and Time.get_ticks_msec() - now > 60:   # Notbremse gegen Ruckler: der beste Punkt bis hierher reicht
			break
		var cur: Vector2i = open_c[0]
		var last_c: Vector2i = open_c.pop_back()
		var last_f: float = open_f.pop_back()
		if not open_c.is_empty():
			open_c[0] = last_c
			open_f[0] = last_f
			_heap_down(open_c, open_f)
		var ck: int = (cur.x + HALF) + (cur.y + HALF) * SIZE
		var ch: float = hts[ck]
		var in_site := _site_cells.has(cur)
		var dd := Vector2(cur.x + 0.5, cur.y + 0.5).distance_to(goal2)
		stall += 1
		if dd < best_d - 0.01:
			best_d = dd
			best = cur
			stall = 0
		if dd <= reach and (not in_site or absf(ch - to.y) < 2.5):   # in Burgen zählt auch das Stockwerk
			best = cur
			found = true
			break
		for di in 8:
			var d: Vector2i = NAV_DIRS[di]
			var nb: Vector2i = cur + d
			var col = enemy_nav.get(nb)
			if col == null:
				col = _enemy_col(nb)
			var nh: float = col[0]
			if nh == NAV_BLOCK:
				continue
			var digs := 0.0
			var nb_site := _site_cells.has(nb)
			if nb_site and not shut_r.is_empty() and shut_r.any(func(r: Rect2i): return r.has_point(nb)):
				continue
			if in_site or nb_site:
				var sh := _site_step(cur, ch, di, wide)
				if sh == NAV_BLOCK or ch - sh > 4.0:
					continue
				if nb_site or absf(sh - nh) > 1.6:
					nh = sh
			elif ch - nh > 4:
				continue
			elif nh - ch > 1:
				if _burrow_cost <= 0.0 or di > 3 or nh - ch > 4 or not can_burrow(cur, nb):
					continue
				digs = nh - ch - 1.0   # so viele Erdblöcke müssen weg
				nh = ch + 1.0
			var step := 1.0 + digs * _burrow_cost
			if col[2] > 0.15 and digs == 0.0 and nh - col[0] < 1.0:   # auf einer Brücke bleibt man trocken
				step /= wade(col[2]) if col[2] < 1.6 else 0.15   # tiefes Wasser: lieber den Umweg über die Brücke
			if nav_bumps.has(nb):
				if nav_bumps[nb] > now:
					step += 12.0
				else:
					nav_bumps.erase(nb)
			if d.x != 0 and d.y != 0:   # schräg nicht durch Ecken
				if in_site and (_site_step(cur, ch, 0 if d.x > 0 else 1, wide) == NAV_BLOCK or _site_step(cur, ch, 2 if d.y > 0 else 3, wide) == NAV_BLOCK):
					continue
				var sa = enemy_nav.get(Vector2i(cur.x + d.x, cur.y))
				var sb = enemy_nav.get(Vector2i(cur.x, cur.y + d.y))
				if sa == null:
					sa = _enemy_col(Vector2i(cur.x + d.x, cur.y))
				if sb == null:
					sb = _enemy_col(Vector2i(cur.x, cur.y + d.y))
				if sa[1] != null or sb[1] != null:
					continue
				if rivals != null and rivals.cells.has(Vector2i(cur.x + d.x, cur.y)) and rivals.cells.has(Vector2i(cur.x, cur.y + d.y)):
					continue   # nicht quer durch eine schräge Mauer
				step += 0.414
			elif wide and not in_site and col[1] == null and not _enemy_open(nb + Vector2i(d.y, d.x)) and not _enemy_open(nb - Vector2i(d.y, d.x)):
				continue   # Lücke zu eng für ihn: lieber herum oder eine Mauer zerschlagen
			if col[1] != null and digs == 0.0:   # wird die Erde darunter abgetragen, fällt es von selbst
				step += 1.0 + col[1].hp * break_cost
			if path_wary:
				step += dread_at(nb) * 1.6
			if nav_pitch.has(nb):
				step += 40.0   # Pech: lieber (fast jeden) Umweg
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
	var ah: float = hts[key.call(start)]
	var i := 0
	while i < cells.size():
		var j := i
		while j + 1 < cells.size() and j - i < 24 and not _site_cells.has(cells[j]) and not _site_cells.has(cells[j + 1]) and not via.has(key.call(cells[j])) and not via.has(key.call(cells[j + 1])) \
				and _enemy_col(cells[j])[1] == null and hts[key.call(cells[j + 1])] == ah \
				and hts[key.call(cells[j])] == ah and _nav_clear(anchor, Vector2(cells[j + 1]) + Vector2(0.5, 0.5), roundi(ah), true, 0.6 if wide else 0.4):
			j += 1
		var q: Vector2i = cells[j]
		pts.append(Vector3(q.x + 0.5, hts[key.call(q)], q.y + 0.5))
		var under: bool = came.has(key.call(q)) and _enemy_col(q)[0] - hts[key.call(q)] >= 1.0 and not _site_cells.has(q)   # er gräbt die Erde darunter weg
		walls.append(via.get(key.call(q), null if under else _enemy_col(q)[1]))
		anchor = Vector2(q) + Vector2(0.5, 0.5)
		ah = hts[key.call(q)]
		i = j + 1
	return {"pts": pts, "walls": walls, "found": found, "partial": not found and _site_probes >= SITE_PROBES}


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
			best = {"foot": foot, "d": d, "top": float(top), "land": land, "wall": structures.get(Vector3i(w.x, top - 1, w.y))}
	if best.is_empty():
		return null
	net_send("eladder", [from, wall.cells[0]])
	var lad := StaticBody3D.new()
	lad.set_script(SiegeLadderScript)
	var wn := _wall_near(Vector3i(best.foot.x + best.d.x, wall.cells[0].y, best.foot.y + best.d.y))
	if wn != null:   # wirkliche Krone statt Raster
		best.top = stack_top(wn).position.y + WALL_TOP
	var ln := lean_at(best.wall, Vector3i(best.d.x, 0, best.d.y))
	lad.setup(self, best.foot, best.d, ground_y(best.foot.x + 0.5, best.foot.y + 0.5), best.top, best.land, Vector2(ln[0].x, ln[0].z), ln[1])
	add_child(lad)
	enemy_ladders[best.foot] = lad
	nav_obst_t = -100.0   # Wege neu rechnen lassen
	for e in get_tree().get_nodes_in_group("enemies"):
		e.path_t = minf(e.path_t, randf_range(0.0, 1.5))
	Sfx.play("hit_wood", lad.global_position + Vector3.UP * 2.0, 0.0)
	Game.notify("Orc ladder at the wall!")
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


var _mood_place := "day"
var _mood_wait := 0


## Musik je Ort: Höhle, Nacht, Dorf, Wald, sonst offenes Land. Wechselt erst, wenn man 6 s am neuen Ort ist (Höhle und Nacht sofort).
func _music_mood() -> String:
	if cave_dim > 0.5 and not room.inside:
		return "cave"
	if is_night or player == null:
		return "night" if is_night else "day"
	var p := Vector2(player.global_position.x, player.global_position.z)
	var at := "village" if p.length() < 45.0 else ("forest" if veg_noise.get_noise_2d(p.x, p.y) > FOREST else "day")
	_mood_wait = 0 if at == _mood_place else _mood_wait + 1
	if _mood_wait >= 12:
		_mood_place = at
	return _mood_place


## Umgebung des Spielers auf der Karte aufdecken und Höhlen dort als entdeckt markieren.
var cave_dim := 0.0   # 0 = draußen, 1 = tief in der Höhle


func _discover_mines() -> void:
	if player == null:
		return
	var pp: Vector3 = player.global_position
	for d in dungeons:
		if not d.has("dressed") and Vector2(pp.x, pp.z).distance_to(Vector2(d.center)) < 55.0:
			DungeonDeco.dress(self, d)
	var im := in_mine(pp)
	var want := 0.0 if im.is_empty() else clampf((im.h0 - pp.y) / 5.0, 0.0, 1.0)
	if im.is_empty() and not in_dungeon(pp).is_empty():
		want = 0.85
	if room.inside:
		want = 0.8
	if bigcave.site_at(pp) >= 0:
		want = 0.85
	for lm in landmarks:
		if lm.kind == "pyramid" and absf(pp.y - lm.h) < 7.0:   # in der Pyramide nur das Licht der Öllampen
			var o := Vector2(pp.x - lm.center.x - 0.5, pp.z - lm.center.y - 0.5)
			var fw: Vector2i = _desert_frame(lm)[0]
			var v := o.dot(Vector2(fw))
			if v > -PYR_HALL - 1.0 and v < PYR_DOOR and absf(o.dot(Vector2(-fw.y, fw.x))) < 14.0:
				want = maxf(want, clampf((PYR_DOOR - v) / 7.0, 0.0, 0.9))
		elif lm.kind == "tomb" and absf(pp.y - lm.h) < 4.0:
			var o := Vector2(pp.x - lm.center.x - 0.5, pp.z - lm.center.y - 0.5)
			var fw: Vector2i = _desert_frame(lm)[0]
			var v := o.dot(Vector2(fw))
			if v > -1.9 and v < 2.2 and absf(o.dot(Vector2(-fw.y, fw.x))) < 3.7:
				want = maxf(want, clampf((2.2 - v) / 1.2, 0.0, 0.75))
	if absf(want - cave_dim) > 0.01:
		cave_dim = move_toward(cave_dim, want, get_process_delta_time() * 1.5)
		_update_daylight()
	if not _map_open and Game.rule("map") < 0.5:   # Regel "Karte: Aufgedeckt" (leicht): alles auf einmal
		_map_open = true
		reveal(0, 0, 1)   # legt die Nebelkarte an, falls es sie noch nicht gibt
		for i in SIZE * SIZE:
			fog[i * 2 + 1] = 0
		fog_ver += 1
		_reveal_map()
	if Vector2(pp.x - last_reveal.x, pp.z - last_reveal.z).length() > 1.5:   # öfter aufdecken (Minimap wirkt flüssiger)
		last_reveal = pp
		reveal(floori(pp.x), floori(pp.z), roundi(REVEAL_R * (1.0 + Game.ts("explore"))))   # Talentbaum: Entdeckungsradius
	# Höhlen erscheinen erst auf der Karte, wenn man den Eingang gefunden hat
	for m in mines:
		if not m.discovered and _found(pp, mine_door(m), 7.0):
			m.discovered = true
			Game.add_xp("digging", 15.0)   # Orte finden gibt Erfahrung
			Game.announce("%s found! On the map (M) you can send workers there." % m.name)
	for ps in pitch_spots:
		if not ps.found and _found(pp, Vector3(ps.center.x + 0.5, h_at(ps.center.x, ps.center.y), ps.center.y + 0.5), 12.0):
			ps.found = true
			Game.add_xp("crafting", 5.0)
	for c in caves:
		var door := Vector3(c.center.x + 0.5, c.h, c.center.y + 0.5)
		if not c.get("found", false) and _found(pp, door, 24.0):
			c.found = true
			Game.add_xp("combat", 20.0)
	for c in camps:
		var door := Vector3(c.center.x + 0.5, c.h, c.center.y + 0.5)
		if not c.get("found", false) and _found(pp, door, 16.0):
			c.found = true
			Game.add_xp("combat", 15.0)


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
					fog_ver += 1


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
## Wasser in einer Uferzelle: nur der Teil, wo das Gelände (bilinear über die Ecken) unter dem Spiegel liegt.
## Sutherland-Hodgman gegen die Höhenlinie, die Schnittpunkte liegen linear auf den Zellkanten.
func _near_stream(c: Vector2i) -> bool:
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if stream_cells.has(c + Vector2i(dx, dz)):
				return true
	return false


func _clip_water(st: SurfaceTool, x: int, z: int, cn: PackedFloat32Array, y: float, col: Color) -> void:
	_clip_water4(st, x, z, cn, PackedFloat32Array([y, y, y, y]), col)


## Wie _clip_water, aber mit eigener Wasserhöhe je Ecke (schräge Bachoberfläche).
func _clip_water4(st: SurfaceTool, x: int, z: int, cn: PackedFloat32Array, wy: PackedFloat32Array, col: Color, cols := PackedColorArray()) -> void:
	var pts: Array[Vector3] = []
	var pc: Array[Color] = []   # Farbe je Punkt (cols: je Ecke, sonst überall col) – so verlaufen Uferschaum und Strömung stufenlos
	for k in 4:
		var j := (k + 1) % 4
		var p := Vector3(x + _CORNERS[k].x, wy[k], z + _CORNERS[k].y)
		var q := Vector3(x + _CORNERS[j].x, wy[j], z + _CORNERS[j].y)
		var ck: Color = cols[k] if cols.size() == 4 else col
		var cj: Color = cols[j] if cols.size() == 4 else col
		var fp := cn[k] - wy[k]
		var fq := cn[j] - wy[j]
		if fp < 0.0:
			pts.append(p)
			pc.append(ck)
		if (fp < 0.0) != (fq < 0.0):
			var t := fp / (fp - fq)
			pts.append(p.lerp(q, t))
			pc.append(ck.lerp(cj, t))
	if pts.size() < 3:
		return
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(0.5 / TILES, 0.5))
	for i in range(1, pts.size() - 1):
		for idx in [0, i, i + 1]:
			st.set_color(pc[idx])
			st.add_vertex(pts[idx])


## Bach- oder Bachuferzelle in der Uferzone von l, deren Bach auf Seehöhe mündet (dann zeichnet nur der See).
func _is_mouth(c: Vector2i, l: Dictionary) -> bool:
	if lake_d(l, c.x + 0.5, c.y + 0.5) >= l.r + 2.5:
		return false
	var found := false
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var q: Vector2i = c + Vector2i(dx, dz)
			if stream_cells.has(q):
				if absf(stream_cells[q] - l.h) > 0.5:
					return false
				found = true
	return found


## Seewasser-Farbe an einem Gitterpunkt (rot = Ufernähe für den Schaum), stufenlos statt je Kachel.
func _lake_col_at(l: Dictionary, px: float, pz: float) -> Color:
	var dl := lake_d(l, px, pz)
	var e := clampf((dl - (l.r - 1.6)) / 1.6, 0.0, 1.0)
	# Mündung: Strömung fächert in den See auf (bzw. zieht zum Abfluss hin), am Einlauf etwas Schaum
	var fl := Vector2.ZERO
	var st := 0.0
	for m in _mouths_of(l):
		var mp: Vector2 = m.p
		var v: Vector2 = Vector2(px, pz) - mp
		var d: float = v.length()
		var k := clampf(1.0 - d / 5.5, 0.0, 1.0)
		if k <= 0.0:
			continue
		var dir: Vector2 = m.dir if d < 0.01 else v / d
		dir = (dir + m.dir).normalized()   # Hauptrichtung des Bachs, nach außen aufgefächert
		if not m.inflow:
			dir = -dir
		fl += dir * k
		st = maxf(st, k)
		if m.inflow:
			e = maxf(e, 0.86 * clampf(1.0 - d / 2.2, 0.0, 1.0))
	if st <= 0.0:
		return Color(e, e, e, 1.0)
	fl = fl.normalized() * 0.5 + Vector2(0.5, 0.5)
	return Color(e, fl.x, fl.y, 1.0 - st * 0.75)


var _fall_mat: ShaderMaterial


## Lebendiges Wasser hat Seen und Bäche übernommen: die festen Flächen dort nicht mehr zeichnen, Grund als Schlamm.
func _water_mask(mask: Texture2D, mud: Texture2D) -> void:
	for m in [water_mat, _fall_mat]:
		if m:
			m.set_shader_parameter("live_mask", mask)
			m.set_shader_parameter("live_on", 1.0)
			m.set_shader_parameter("world_half", float(HALF))
			m.set_shader_parameter("world_size", float(SIZE))
	_terrain_material().set_shader_parameter("mud_map", mud)
	_terrain_material().set_shader_parameter("mud_on", 1.0)


## Seerosen eines lebendigen Sees folgen dem Wasser und verschwinden, wenn er leer läuft.
func _lake_live(k: int) -> void:
	var l: Dictionary = lakes[k]
	var y: float = live_water.level(Vector2i(floori(l.center.x), floori(l.center.y)))
	for n in l.get("pads", []):
		n.visible = not is_nan(y) and y > -INF
		if n.visible:
			n.position.y = y - (l.h - WATER_DROP)


var _mouth_cache := {}   # Seemitte -> [{p: Mündungspunkt, dir: Bachrichtung in den See hinein, inflow}]


## Wo Bäche auf Seehöhe in den See münden (einmal berechnet; ändert sich nach der Weltentstehung nicht).
func _mouths_of(l: Dictionary) -> Array:
	var key: Vector2 = Vector2(l.center)
	if _mouth_cache.has(key):
		return _mouth_cache[key]
	var groups := []   # Bachzellen am Seeufer, nach Nähe gruppiert
	for c in stream_cells:
		if not _is_mouth(c, l):
			continue
		var pc := Vector2(c.x + 0.5, c.y + 0.5)
		var g = null
		for gg in groups:
			if gg.p.distance_to(pc) < 6.0:
				g = gg
		if g == null:
			g = {"p": pc, "sum": Vector2.ZERO, "n": 0, "best": INF, "flow": Vector2.ZERO}
			groups.append(g)
		g.sum += pc
		g.n += 1
		g.flow += stream_dir.get(c, Vector2.ZERO)
		var dl := pc.distance_to(Vector2(l.center))
		if dl < g.best:   # Mündungspunkt: die Bachzelle, die am weitesten im See liegt
			g.best = dl
			g.p = pc
	var out := []
	for g in groups:
		var inward: Vector2 = (Vector2(l.center) - g.p).normalized()
		out.append({"p": g.p, "dir": inward, "inflow": g.flow.dot(inward) >= 0.0})
	_mouth_cache[key] = out
	return out


## See, dessen Uferzone (bis 2,5 hinaus) an einem Gitterpunkt liegt, sonst {}.
func _lake_zone_at(px: float, pz: float, grow := 2.5) -> Dictionary:
	for l in lakes:
		if _lake_near(l, px, pz, grow) and lake_d(l, px, pz) < l.r + grow:
			return l
	return {}


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, tex := Tex.PLAIN, ao := PackedFloat32Array()) -> void:
	if _warp_on:
		# senkrechte Höhlenwand in halbe Meter teilen, damit die Verbiegung Rundungen statt Knicke ergibt
		if absf(n.y) < 0.5 and Vector2(a.x - d.x, a.z - d.z).length() > 0.6:   # nur waagrecht messen, sonst T-Stöße
			var m0 := (a + d) * 0.5
			var m1 := (b + c) * 0.5
			var ao0 := PackedFloat32Array()
			var ao1 := PackedFloat32Array()
			if ao.size() == 4:
				var am0: float = (ao[0] + ao[3]) * 0.5
				var am1: float = (ao[1] + ao[2]) * 0.5
				ao0 = PackedFloat32Array([ao[0], ao[1], am1, am0])
				ao1 = PackedFloat32Array([am0, am1, ao[2], ao[3]])
			_quad(st, a, b, m1, m0, n, col, tex, ao0)
			_quad(st, m0, m1, c, d, n, col, tex, ao1)
			return
		# Boden/Decke ebenso 2×2 teilen, sonst passen die Kantenmitten nicht zu den geteilten Wänden (Risse)
		if absf(n.y) >= 0.5 and Vector2(a.x - c.x, a.z - c.z).length() > 0.9:
			var ab := (a + b) * 0.5
			var bc := (b + c) * 0.5
			var cd := (c + d) * 0.5
			var da := (d + a) * 0.5
			var mm := (a + b + c + d) * 0.25
			var q := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
			if ao.size() == 4:
				var aab: float = (ao[0] + ao[1]) * 0.5
				var abc: float = (ao[1] + ao[2]) * 0.5
				var acd: float = (ao[2] + ao[3]) * 0.5
				var ada: float = (ao[3] + ao[0]) * 0.5
				var amm: float = (ao[0] + ao[1] + ao[2] + ao[3]) * 0.25
				q = [PackedFloat32Array([ao[0], aab, amm, ada]), PackedFloat32Array([aab, ao[1], abc, amm]),
					PackedFloat32Array([amm, abc, ao[2], acd]), PackedFloat32Array([ada, amm, acd, ao[3]])]
			_quad(st, a, ab, mm, da, n, col, tex, q[0])
			_quad(st, ab, b, bc, mm, n, col, tex, q[1])
			_quad(st, mm, bc, c, cd, n, col, tex, q[2])
			_quad(st, da, mm, cd, d, n, col, tex, q[3])
			return
		a = _cave_warp(a)
		b = _cave_warp(b)
		c = _cave_warp(c)
		d = _cave_warp(d)
		var g := (c - a).cross(b - d)
		if g.length() > 0.0001:
			g = g.normalized()
			n = g if g.dot(n) >= 0.0 else -g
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
	if SMOOTH_TERRAIN:
		return Tex.CAVE_STONE   # Fels; Kies-/Erdflecken und Gesteinsbänder malt der Geländeshader ohne Blockraster
	var k := fposmod(sin(floori(x / 2.0) * 31.7 + floori(y / 2.0) * 17.3 + floori(z / 2.0) * 57.1) * 43758.5453, 1.0)
	if k < 0.1:
		return Tex.DIRT
	if k < 0.17:
		return Tex.GRAVEL
	return Tex.CAVE_STONE


## Wand-/Bodenkachel: im Höhlenbereich (unter der Erdschicht) Höhlenstein, sonst normal.
func _side_tex(x: int, y: int, z: int, top: int, mm: Dictionary) -> int:
	if not mm.is_empty() and (y < mm.h0 - 3 or (SMOOTH_TERRAIN and y < top - 1)):
		return _cave_tex(x, y, z)   # glattes Gelände: Fels bis unter die Grasnarbe, Erdflecken malt der Shader
	if dug.has(Vector2i(x, z)) and y == top - 1:
		return Tex.DIRT   # abgegraben: kein Grasrand mehr
	if y == top - 1 and mm.is_empty():
		var ps := pitch_soil(x, z)
		if ps > 0:
			return [Tex.GRASS_SIDE, Tex.DEAD_GRASS_SIDE, Tex.BARREN_SIDE, Tex.TAR_SOIL][ps]
	var bt := _block_tex(y, top)
	return Tex.CAVE_STONE if bt == Tex.STONE else bt   # Geländefels: Rausch-Gestein statt Steinquader mit Fugen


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


## Höhlen ohne Blockkanten: jeder Eckpunkt in einer Höhle (unter der Wiese) wird seitlich nach einem
## glatten 3D-Rauschen verschoben. Die Verschiebung hängt nur von der Lage ab, darum passen Boden, Wände
## und Decke lückenlos zusammen – Wände werden schief und wellig, Ecken weich statt rechtwinklig.
var _cave_pts := {}      # Gitterpunkt (Vector2i) -> Höhe der Wiese über der Höhle
var _warp_on := false
var _cave_noise: FastNoiseLite
const CAVE_WARP := 0.85
const CAVE_COVE := 0.55   # so weit steigt der Höhlenboden an der Wand an bzw. senkt sich die Decke


func _cave_warp_prep() -> void:
	_cave_noise = FastNoiseLite.new()
	_cave_noise.seed = world_seed + 77
	_cave_noise.frequency = 0.33
	_cave_pts = {}
	for m in mines:
		for q: Vector2i in m.cells:
			for c in _CORNERS:
				_cave_pts[q + c] = maxi(_cave_pts.get(q + c, -9999), m.h0)


func _cave_warp(v: Vector3) -> Vector3:
	var key := Vector2i(roundi(v.x), roundi(v.z))
	if not _cave_pts.has(key) or v.y >= _cave_pts[key] - 0.05:
		return v
	var k := clampf((_cave_pts[key] - 0.05 - v.y) / 0.6, 0.0, 1.0)   # oben an der Wiese sanft auf 0
	# nur von x/z abhängig: senkrechte Kanten verschieben sich überall gleich, darum keine Risse zwischen Wandstücken
	return v + Vector3(_cave_noise.get_noise_2d(v.x, v.z), 0.0, _cave_noise.get_noise_2d(v.x + 91.0, v.z + 13.0)) * CAVE_WARP * k


## Weiche Schattierung in Höhlen: Normalen aller Eckpunkte an derselben Stelle (unter der Wiese) mitteln,
## sofern sie nicht entgegengesetzt zeigen – Kanten zwischen Boden, Wand und Decke wirken gerundet.
func _smooth_cave_normals(arr: Array) -> Array:
	if arr[Mesh.ARRAY_VERTEX] == null or arr[Mesh.ARRAY_VERTEX].is_empty():
		return arr
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var groups := {}
	for i in vs.size():
		var v := vs[i]
		var key := Vector2i(roundi(v.x), roundi(v.z))
		if not _cave_pts.has(key) or v.y >= _cave_pts[key] - 0.3:
			continue
		var k := Vector3i(roundi(v.x * 50.0), roundi(v.y * 50.0), roundi(v.z * 50.0))
		if not groups.has(k):
			groups[k] = PackedInt32Array()
		groups[k].append(i)
	var out := ns.duplicate()
	for k in groups:
		var ids: PackedInt32Array = groups[k]
		if ids.size() < 2:
			continue
		for i in ids:
			var s := Vector3.ZERO
			for j in ids:
				if ns[i].dot(ns[j]) > -0.3:
					s += ns[j]
			if s.length() > 0.001:
				out[i] = s.normalized()
	arr[Mesh.ARRAY_NORMAL] = out
	return arr


## Weiche Schattierung der Oberfläche: Normale an jedem Eckpunkt = Mittel der Flächen-Normalen aller Zellen,
## die dort auf gleicher Höhe zusammenstoßen (Klippen bleiben kantig). Aus den Höhen berechnet, daher ohne Naht an Chunkgrenzen.
func _smooth_top_normals(arr: Array, x0: int, z0: int) -> Array:
	if arr[Mesh.ARRAY_VERTEX] == null or arr[Mesh.ARRAY_VERTEX].is_empty():
		return arr
	var W := CHUNK + 2
	var cn := []      # Ecken der Zellen x0-1 .. x0+CHUNK
	var fn := PackedVector3Array()
	cn.resize(W * W)
	fn.resize(W * W)
	for j in W:
		for i in W:
			var gx := x0 - 1 + i + HALF
			var gz := z0 - 1 + j + HALF
			var c := PackedFloat32Array()
			if gx >= 0 and gz >= 0 and gx < SIZE and gz < SIZE and not is_nan(_corner_cache[(gx + gz * SIZE) * 4]):
				c = _corner_cache.slice((gx + gz * SIZE) * 4, (gx + gz * SIZE) * 4 + 4)
			else:
				c = cell_corners(gx - HALF, gz - HALF)
			cn[i + j * W] = c
			var a := Vector3(0, c[0], 0)
			var b := Vector3(1, c[1], 0)
			var cc := Vector3(1, c[2], 1)
			var d := Vector3(0, c[3], 1)
			var t := (cc - a).cross(b - d).normalized()
			fn[i + j * W] = -t if t.y < 0.0 else t
	# Schnellweg: Punkte, an denen alle vier Zellen auf gleicher Höhe zusammenstoßen (der Normalfall)
	var P := CHUNK + 1
	var pn := PackedVector3Array()
	var py := PackedFloat32Array()
	pn.resize(P * P)
	py.resize(P * P)
	for j in P:
		for i in P:
			var c0: PackedFloat32Array = cn[(i + 1) + (j + 1) * W]
			var c1: PackedFloat32Array = cn[i + (j + 1) * W]
			var c2: PackedFloat32Array = cn[i + j * W]
			var c3: PackedFloat32Array = cn[(i + 1) + j * W]
			var y0: float = c0[0]
			if absf(c1[1] - y0) < 0.02 and absf(c2[2] - y0) < 0.02 and absf(c3[3] - y0) < 0.02:
				pn[i + j * P] = (fn[(i + 1) + (j + 1) * W] + fn[i + (j + 1) * W] + fn[i + j * W] + fn[(i + 1) + j * W]).normalized()
				py[i + j * P] = y0
			else:
				py[i + j * P] = NAN
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	for vi in vs.size():
		if ns[vi].y < 0.3 or uv[vi].y == 0.5:   # 0.5: Böschung aus _spade_top, hat ihre eigenen Normalen
			continue
		var v := vs[vi]
		var px := roundi(v.x)
		var pz := roundi(v.z)
		if absf(v.x - px) > 0.001 or absf(v.z - pz) > 0.001:
			continue
		var pi := (px - x0) + (pz - z0) * P
		if pi >= 0 and pi < P * P and px - x0 <= CHUNK and absf(py[pi] - v.y) < 0.02:
			ns[vi] = pn[pi]
			continue
		var s := Vector3.ZERO
		# Zellen um den Punkt (Index der Ecke, die auf dem Punkt liegt)
		for q in 4:
			var cx: int = px - (1 if q == 1 or q == 2 else 0)
			var cz: int = pz - (1 if q >= 2 else 0)
			var i := cx - x0 + 1
			var j := cz - z0 + 1
			if i < 0 or j < 0 or i >= W or j >= W:
				continue
			var c: PackedFloat32Array = cn[i + j * W]
			if absf(c[q] - v.y) < 0.02:
				s += fn[i + j * W]
		if s.length() > 0.001:
			ns[vi] = s.normalized()
	arr[Mesh.ARRAY_NORMAL] = ns
	return arr


func _chunk_has_cave(x0: int, z0: int) -> bool:
	for m in mines:
		if m.hi.x + 2 >= x0 and m.lo.x - 2 < x0 + CHUNK and m.hi.y + 2 >= z0 and m.lo.y - 2 < z0 + CHUNK:
			return true
	return false


func _make_terrain() -> void:
	_cave_warp_prep()
	var holder := Node3D.new()
	holder.name = "Terrain"
	add_child(holder)
	_build_corner_cache()
	# Dreiecke auf allen Kernen rechnen, dann der Reihe nach einsetzen; Stücke mit Höhlen in einem eigenen
	# Durchgang, weil dort alle Wände verbogen werden
	for cave in [false, true]:
		var todo := []
		for cz in range(-HALF, HALF, CHUNK):
			for cx in range(-HALF, HALF, CHUNK):
				if _chunk_has_cave(cx, cz) == cave:
					todo.append(Vector2i(cx, cz))
		var done := []
		done.resize(todo.size())
		_warp_on = cave
		_parallel(todo.size(), func(i): done[i] = _chunk_arrays(todo[i].x, todo[i].y, cave),
			[] if cave else _sample_places().map(func(p): return todo.find(Vector2i(floori(float(p.x + HALF) / CHUNK), floori(float(p.y + HALF) / CHUNK)) * CHUNK - Vector2i(HALF, HALF))))
		_warp_on = false
		for i in todo.size():
			_install_chunk(holder, todo[i].x, todo[i].y, _tri_mesh(done[i]), true, done[i][Mesh.ARRAY_VERTEX])


var chunks := {}   # Vector2i(x0, z0) -> MeshInstance3D eines Geländestücks


## Glattes Gelände über dem Blockraster: Die Höhen bleiben ganze Blöcke (Bauen, Wege, Graben),
## aber die sichtbare/begehbare Oberfläche verbindet Nachbarn mit höchstens 1 Block Unterschied
## als sanfte Rampe. Eckhöhe = Mittel der Zellen an dieser Ecke, die höchstens 1 Block von der
## eigenen Höhe abweichen. Feste Zellen (Höhle, Dungeon) bleiben eckig; Zellen mit Bauwerk oder
## Acker bleiben eben, und ihre Nachbarn schließen auf deren Höhe an.
var _hard_cache := PackedByteArray()      # 0 = unbekannt, 1 = weich, 2 = fest (Höhle/Dungeon)
var _corner_cache := PackedFloat32Array()  # 4 Eckhöhen je Zelle, NAN = noch nicht berechnet


## Sicher weder Höhle noch Gewölbe (schnell nachgeschlagen, sobald das Gelände einmal durchgerechnet ist).
func _soft_cell(x: int, z: int) -> bool:
	if _hard_cache.is_empty() or x < -HALF or x >= HALF or z < -HALF or z >= HALF:
		return false
	return _hard_cache[(x + HALF) + (z + HALF) * SIZE] == 1


func _hard_cell(x: int, z: int) -> bool:
	if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
		return false
	if _hard_cache.is_empty():
		_hard_cache.resize(SIZE * SIZE)
	var i := (x + HALF) + (z + HALF) * SIZE
	if _hard_cache[i] == 0:
		_hard_cache[i] = 2 if not mine_at(x, z).is_empty() or not dungeon_cell(x, z).is_empty() else 1
	return _hard_cache[i] == 2


## Dünne Bauten (Palisaden, Spitzpfähle) halten das Gelände nicht flach: sie stehen auf dem glatten Hang
## und ragen an der hohen Seite etwas in den Boden. So entsteht unter ihnen keine Blockstufe.
const THIN := ["palisade", "spikes", "path", "fence"]


## Steinmauern stehen wie die Palisaden auf dem glatten Hang (kleine Höhensprünge statt 1-m-Stufen).
const FOLLOW := ["stone_wall", "rampart"]
## Tragwerke ohne Boden darunter
const SPAN := ["beam", "bracket", "rope_bridge"]


func _pins(s) -> bool:
	return s != null and is_instance_valid(s) and not (s.id in THIN) and not (s.id in FOLLOW) and not (s.id in SPAN)


func _pinned_cell(x: int, z: int, h: int) -> bool:
	return _pins(structures.get(Vector3i(x, h, z))) or farmland.has(Vector2i(x, z))


const _CORNERS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]   # a, b, c, d wie in _quad


## Höhen der vier Ecken einer Zelle (Reihenfolge a=(x,z), b=(x+1,z), c=(x+1,z+1), d=(x,z+1)).
func cell_corners(x: int, z: int) -> PackedFloat32Array:
	var inside := x >= -HALF and x < HALF and z >= -HALF and z < HALF
	var ci := ((x + HALF) + (z + HALF) * SIZE) * 4
	if inside:
		if _corner_cache.is_empty():
			_corner_cache.resize(SIZE * SIZE * 4)
			_corner_cache.fill(NAN)
		if not is_nan(_corner_cache[ci]):
			return _corner_cache.slice(ci, ci + 4)
	var out := _calc_corners(x, z)
	if inside:
		for k in 4:
			_corner_cache[ci + k] = out[k]
	return out


## Alle Eckhöhen auf einmal: Der Normalfall (vier weiche, unbebaute Zellen an einer Ecke, höchstens
## 1 Block Unterschied) ist für alle vier Zellen derselbe Mittelwert; nur Sonderfälle einzeln rechnen.
func _build_corner_cache() -> void:
	var n := SIZE * SIZE
	var rows := []
	_hard_cache = PackedByteArray()
	var hard := PackedByteArray()
	hard.resize(n)
	hard.fill(1)
	for m in mines:
		for q: Vector2i in m.cells:
			if q.x >= -HALF and q.x < HALF and q.y >= -HALF and q.y < HALF:
				hard[(q.x + HALF) + (q.y + HALF) * SIZE] = 2
	for d in dungeons:   # nur rund um das Gewölbe suchen
		var rr: int = _dg_len(d) + _dg_hw(d) + DG_RAMP + 4
		for z in range(maxi(-HALF, d.origin.y - rr), mini(HALF, d.origin.y + rr)):
			for x in range(maxi(-HALF, d.origin.x - rr), mini(HALF, d.origin.x + rr)):
				if not dungeon_cell(x, z).is_empty():
					hard[(x + HALF) + (z + HALF) * SIZE] = 2
	_hard_cache = hard
	var pin := PackedByteArray()
	pin.resize(n)
	for c in structures:
		if c.y == h_at(c.x, c.z) and _pins(structures[c]) and c.x >= -HALF and c.x < HALF and c.z >= -HALF and c.z < HALF:
			pin[(c.x + HALF) + (c.z + HALF) * SIZE] = 1
	for c in farmland:
		if c.x >= -HALF and c.x < HALF and c.y >= -HALF and c.y < HALF:
			pin[(c.x + HALF) + (c.y + HALF) * SIZE] = 1
	var rough := pin.duplicate()   # 1 = zählt für die weite Glättung nicht mit (Höhle, Bauwerk, Acker, abgegraben); 2 = Bach
	for i in n:
		if hard[i] == 2:
			rough[i] = 1
	for c in dug:
		if c.x >= -HALF and c.x < HALF and c.y >= -HALF and c.y < HALF:
			rough[(c.x + HALF) + (c.y + HALF) * SIZE] = 1
	var wet := PackedByteArray()
	wet.resize(n)
	for c in stream_cells:
		if c.x >= -HALF and c.x < HALF and c.y >= -HALF and c.y < HALF:
			wet[(c.x + HALF) + (c.y + HALF) * SIZE] = 1
	for c in bank_cells:
		if c.x >= -HALF and c.x < HALF and c.y >= -HALF and c.y < HALF:
			wet[(c.x + HALF) + (c.y + HALF) * SIZE] = 1
	# Eckpunkte (SIZE+1)^2: Mittelwert oder NAN (Sonderfall)
	var S1 := SIZE + 1
	var pt := PackedFloat32Array()
	rows.clear()
	rows.resize(S1)
	_parallel(S1, func(i): rows[i] = _corner_pt_row(i, pin, rough, wet), _sample_places().map(func(p): return p.y + HALF))
	for r in rows:
		pt.append_array(r)
	rows.clear()
	rows.resize(SIZE)
	_parallel(SIZE, func(i): rows[i] = _corner_row(i - HALF, pin, pt), _sample_places().map(func(p): return p.y + HALF))
	_corner_cache = PackedFloat32Array()
	for r in rows:
		_corner_cache.append_array(r)


func _corner_pt_row(pz: int, pin: PackedByteArray, rough: PackedByteArray, wet: PackedByteArray) -> PackedFloat32Array:
		var row := PackedFloat32Array()
		row.resize(SIZE + 1)
		if pz == 0 or pz == SIZE:
			return row
		for px in range(1, SIZE):
			var i00 := (px - 1) + (pz - 1) * SIZE
			var i10 := i00 + 1
			var i01 := i00 + SIZE
			var i11 := i01 + 1
			var a: int = heights[i00]
			var b: int = heights[i10]
			var c: int = heights[i01]
			var d: int = heights[i11]
			var lo := mini(mini(a, b), mini(c, d))
			var hi := maxi(maxi(a, b), maxi(c, d))
			var lim := SMOOTH_STEP
			if not dug.is_empty():
				var gx := px - 1 - HALF
				var gz := pz - 1 - HALF
				if dug.has(Vector2i(gx, gz)) or dug.has(Vector2i(gx + 1, gz)) or dug.has(Vector2i(gx, gz + 1)) or dug.has(Vector2i(gx + 1, gz + 1)):
					lim = -1   # Sonderfall: _calc_corners
			if SMOOTH_TERRAIN and hi - lo <= lim and _hard_cache[i00] == 1 and _hard_cache[i10] == 1 and _hard_cache[i01] == 1 and _hard_cache[i11] == 1 					and pin[i00] == 0 and pin[i10] == 0 and pin[i01] == 0 and pin[i11] == 0 and wet[i00] + wet[i10] + wet[i01] + wet[i11] == 0:
				# wie _wide_corner, aber mit den vorbereiteten Karten
				var inner := (a + b + c + d) * 0.25
				var sum := inner * 8.0
				var w := 8.0
				for rz in range(pz - 2, pz + 2):
					for rx in range(px - 2, px + 2):
						if (rx == px - 1 or rx == px) and (rz == pz - 1 or rz == pz):
							continue
						var hh := 0
						if rx >= 0 and rz >= 0 and rx < SIZE and rz < SIZE:
							var ri := rx + rz * SIZE
							if rough[ri] == 1:
								continue
							hh = heights[ri]
						if absf(hh - inner) > 2.0:
							continue
						sum += hh
						w += 1.0
				row[px] = sum / w + _jit(px - HALF, pz - HALF)
			else:
				row[px] = NAN
		return row


func _corner_row(z: int, pin: PackedByteArray, pt: PackedFloat32Array) -> PackedFloat32Array:
		var S1 := SIZE + 1
		var row := PackedFloat32Array()
		row.resize(SIZE * 4)
		for x in range(-HALF, HALF):
			var i := (x + HALF) + (z + HALF) * SIZE
			var ci := (x + HALF) * 4
			var h: float = heights[i]
			if _hard_cache[i] == 2 and pin[i] == 0 and not mine_at(x, z).is_empty():
				var mc := _calc_corners(x, z)
				for k in 4:
					row[ci + k] = mc[k]
				continue
			if _hard_cache[i] == 2 or pin[i] == 1:
				row[ci] = h
				row[ci + 1] = h
				row[ci + 2] = h
				row[ci + 3] = h
				continue
			var px := x + HALF
			var pz := z + HALF
			var v0 := pt[px + pz * S1] if px > 0 and pz > 0 else NAN
			var v1 := pt[px + 1 + pz * S1] if px + 1 < SIZE and pz > 0 else NAN
			var v2 := pt[px + 1 + (pz + 1) * S1] if px + 1 < SIZE and pz + 1 < SIZE else NAN
			var v3 := pt[px + (pz + 1) * S1] if px > 0 and pz + 1 < SIZE else NAN
			if is_nan(v0) or is_nan(v1) or is_nan(v2) or is_nan(v3):
				var cc := _calc_corners(x, z)
				for k in 4:
					row[ci + k] = cc[k]
			else:
				row[ci] = v0
				row[ci + 1] = v1
				row[ci + 2] = v2
				row[ci + 3] = v3
		return row


const SMOOTH_TERRAIN := true   # false = altes Stufengelände
## Bis zu diesem Höhenunterschied zwischen Nachbarzellen wird geglättet (steile Hügel ohne Stufenwände).
## Gegrabene Zellen glätten nur 1 Block: Gruben behalten ihre Kanten.
const SMOOTH_STEP := 4


func _calc_corners(x: int, z: int) -> PackedFloat32Array:
	var h := h_at(x, z)
	var out := PackedFloat32Array([h, h, h, h])
	if SMOOTH_TERRAIN and _hard_cell(x, z):
		# Höhlengang: Boden glätten, aber nur mit Gangzellen derselben Höhle und höchstens 1 Stufe Unterschied
		# (aus Treppen werden Rampen; die Felswände zur Umgebung bleiben senkrecht)
		var mm := mine_at(x, z)
		if mm.is_empty():
			return out
		for k in 4:
			var c: Vector2i = _CORNERS[k]
			var sum := 0.0
			var cnt := 0
			var inside := 0
			for dz in [c.y - 1, c.y]:
				for dx in [c.x - 1, c.x]:
					var q := Vector2i(x + dx, z + dz)
					if not mm.cells.has(q):
						continue
					inside += 1
					var hn := h_at(q.x, q.y)
					if absi(hn - h) > 2:   # auch Zweierstufen werden zur Rampe (Aufstieg ohne Hängenbleiben)
						continue
					sum += hn
					cnt += 1
			# an der Felswand steigt der Boden an: runder Übergang (Mulde) statt Kante zwischen Boden und Wand
			out[k] = sum / cnt + (CAVE_COVE if inside < 4 and h < mm.h0 - 1 else 0.0)
		return out
	if not SMOOTH_TERRAIN or _hard_cell(x, z) or _pinned_cell(x, z, h) or dug.has(Vector2i(x, z)):
		return out   # Gegrabenes und Aufgeschüttetes liegt genau auf seiner Höhe; die Böschungen macht _spade_top
	for k in 4:
		var c: Vector2i = _CORNERS[k]
		var sum := 0.0
		var cnt := 0
		var pin := -9999
		var pins_ok := true
		var spade := 0   # gegrabene Nachbarn zählen nicht mit: die Wiese daneben bleibt, wie sie ist
		for dz in [c.y - 1, c.y]:
			for dx in [c.x - 1, c.x]:
				var hn := h_at(x + dx, z + dz)
				var lim := SMOOTH_STEP
				if not dug.is_empty() and _spade(x + dx, z + dz):
					spade += 1
					continue
				if absi(hn - h) > lim or _hard_cell(x + dx, z + dz):
					continue
				sum += hn
				cnt += 1
				if (dx != 0 or dz != 0) and _pinned_cell(x + dx, z + dz, hn):
					if pin != -9999 and pin != hn:
						pins_ok = false
					pin = hn
		if pin != -9999 and pins_ok:
			out[k] = float(pin)
		else:
			# am Bach nicht weit glätten: sonst füllt der Ring aus Ufer und Umland das schmale Bett auf und das Wasser schwebt
			out[k] = _wide_corner(x + c.x, z + c.y, sum / cnt) + _jit(x + c.x, z + c.y) if cnt + spade == 4 and pin == -9999 and not _stream_corner(x + c.x, z + c.y) else sum / cnt
	return out


func _stream_corner(px: int, pz: int) -> bool:
	if stream_cells.is_empty():
		return false
	for q in [Vector2i(px - 1, pz - 1), Vector2i(px, pz - 1), Vector2i(px - 1, pz), Vector2i(px, pz)]:
		if stream_cells.has(q) or bank_cells.has(q):
			return true
	return false


## Weichere Hügel: Eckhöhe zusätzlich mit dem äußeren Ring (12 Zellen) mitteln, innere 4 Zellen zählen doppelt.
## Nur weiche, unbebaute, nicht gegrabene Zellen, die höchstens 2 Blöcke abweichen.
func _wide_corner(px: int, pz: int, inner: float) -> float:
	var sum := inner * 8.0
	var w := 8.0
	for z in range(pz - 2, pz + 2):
		for x in range(px - 2, px + 2):
			if (x == px - 1 or x == px) and (z == pz - 1 or z == pz):
				continue
			var h := h_at(x, z)
			if absf(h - inner) > 2.0 or _hard_cell(x, z) or _pinned_cell(x, z, h) or dug.has(Vector2i(x, z)):
				continue
			sum += h
			w += 1.0
	return sum / w


## Mikrorelief: feste, kleine Höhenabweichung je Eckpunkt (Welle über einige Meter plus Körnung je Ecke).
## Nur wo vier weiche Zellen zusammenstoßen; Gebäudeflächen, Äcker, Höhlen und Kanten bleiben exakt.
const MICRO_RELIEF := 0.5

func _jit(x: int, z: int) -> float:
	var hsh := fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0)
	return MICRO_RELIEF * ((hsh - 0.5) * 0.1 + sin(x * 0.31 + z * 0.17) * sin(z * 0.23 - x * 0.11) * 0.12)


## Höhe der sichtbaren Oberfläche an einer beliebigen Stelle (für Bäume, Gras, Ablagen …).
func ground_y(px: float, pz: float) -> float:
	var x := floori(px)
	var z := floori(pz)
	var cn := cell_corners(x, z)
	var fx := px - x
	var fz := pz - z
	# wie die zwei Dreiecke des Vierecks (a,b,c) und (a,c,d)
	if fx >= fz:
		return cn[0] + (cn[1] - cn[0]) * fx + (cn[2] - cn[1]) * fz
	return cn[0] + (cn[2] - cn[3]) * fx + (cn[3] - cn[0]) * fz


## Tiefste Ecke einer Zelle: Blöcke (Baumstamm, Felsen) stehen dort, damit nichts schwebt.
func ground_min(x: int, z: int) -> float:
	var cn := cell_corners(x, z)
	return minf(minf(cn[0], cn[1]), minf(cn[2], cn[3]))


## Geländestücke rund um eine Zelle neu bauen (nach Graben, Bauen, Abreißen).
func refresh_terrain_at(x: int, z: int) -> void:
	if _site_cells.has(Vector2i(x, z)):
		forget_sites()
	if not _corner_cache.is_empty():
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var cx := x + dx
				var cz := z + dz
				if cx >= -HALF and cx < HALF and cz >= -HALF and cz < HALF:
					_corner_cache[((cx + HALF) + (cz + HALF) * SIZE) * 4] = NAN
	for dz in [-2, 0, 2]:
		for dx in [-2, 0, 2]:
			var key := Vector2i(floori(float(x + dx + HALF) / CHUNK) * CHUNK - HALF, floori(float(z + dz + HALF) / CHUNK) * CHUNK - HALF)
			if chunks.has(key):
				if _terrain_dirty.is_empty():
					_flush_terrain.call_deferred()
				_terrain_dirty[key] = true


var _terrain_dirty := {}   # Geländestücke, die am Ende des Frames neu gebaut werden (gesammelt, z. B. beim Laden)


func _flush_terrain() -> void:
	for key in _terrain_dirty:
		if chunks.has(key) and is_instance_valid(chunks[key]):
			var holder: Node = chunks[key].get_parent()
			if _terrain_live:
				_rebuild_chunk_spread(holder, key)   # im Spiel: über mehrere Frames, kein Ruckler
				continue
			chunks[key].queue_free()
			_make_chunk(holder, key.x, key.y)
	_terrain_dirty.clear()


var _terrain_live := false   # ab dem ersten Frame: Geländestücke verteilt neu bauen
var _chunk_busy := {}        # Geländestück wird gerade neu gebaut -> true = inzwischen wieder geändert
const CHUNK_ROWS := 4        # Zeilen je Frame (ganzes Stück auf einmal: ~170 ms Ruckler)


## Geländestück neu bauen, verteilt auf mehrere Frames; das alte bleibt so lange stehen.
func _rebuild_chunk_spread(holder: Node3D, key: Vector2i) -> void:
	if _chunk_busy.has(key):
		_chunk_busy[key] = true   # läuft schon: danach gleich noch einmal
		return
	_chunk_busy[key] = false
	var warp := _cave_noise != null and _chunk_has_cave(key.x, key.y)   # Höhle: Wände verbiegen (nur während der Teilschritte an)
	var bands := []   # je Streifen (CHUNK_ROWS Zeilen) die fertigen Dreiecke
	while true:
		bands.clear()
		var z := key.y
		while z < key.y + CHUNK:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_warp_on = warp
			_chunk_rows(st, key.x, key.y, z, mini(z + CHUNK_ROWS, key.y + CHUNK))
			_warp_on = false
			bands.append(st.commit_to_arrays())
			z += CHUNK_ROWS
			await get_tree().process_frame
			if not is_inside_tree() or not is_instance_valid(holder):
				return
		if not _chunk_busy.get(key, false):
			break
		_chunk_busy[key] = false   # während des Baus wieder verändert: von vorn
	# Streifen zu einem Stück zusammenlegen (ein Zeichenaufruf), Kanten glätten
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var us := PackedVector2Array()
	for b in bands:
		if b[Mesh.ARRAY_VERTEX] == null:
			continue
		vs.append_array(b[Mesh.ARRAY_VERTEX])
		ns.append_array(b[Mesh.ARRAY_NORMAL])
		cs.append_array(b[Mesh.ARRAY_COLOR])
		us.append_array(b[Mesh.ARRAY_TEX_UV])
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_TEX_UV] = us
	arr = _smooth_top_normals(arr, key.x, key.y)
	if warp:
		arr = _smooth_cave_normals(arr)
	var mesh := _tri_mesh(arr)
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(holder):
		return
	# neues Aussehen sofort; Kollision Streifen für Streifen (am Stück ~35 ms), solange trägt die alte
	var old = chunks.get(key)
	var mi := _install_chunk(holder, key.x, key.y, mesh, false)
	if old != null and is_instance_valid(old):
		old.visible = false
	var body := StaticBody3D.new()
	mi.add_child(body)
	for b in bands:
		if b[Mesh.ARRAY_VERTEX] == null or b[Mesh.ARRAY_VERTEX].is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(b[Mesh.ARRAY_VERTEX])
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if old != null and is_instance_valid(old):
		old.queue_free()
	var again: bool = _chunk_busy.get(key, false)
	_chunk_busy.erase(key)
	if again:   # währenddessen noch verändert
		_rebuild_chunk_spread(holder, key)


## Bauwerk/Acker auf dem Boden dieser Zellen: Gelände darunter eben machen bzw. wieder glätten.
func _terrain_cells_changed(cells: Array) -> void:
	for c in cells:
		if c is Vector3i and c.y == h_at(c.x, c.z):
			refresh_terrain_at(c.x, c.z)


## Nicht bebaubarer Bereich: dort bleibt das Gelände unveränderlich (Graben und Aufschütten).
## Ein Feld Rand, weil eine Zelle ihre Eckhöhen mit den Nachbarn teilt.
func terrain_locked(x: int, z: int) -> String:
	if x >= -SAFE_ZONE - 1 and x < SAFE_ZONE + 1 and z >= -SAFE_ZONE - 1 and z < SAFE_ZONE + 1:
		return "In the camp the ground stays as it is."
	if absi(x) > HALF - 3 or absi(z) > HALF - 3:
		return "The ground is too hard here."
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not dungeon_cell(x + d.x, z + d.y).is_empty():
			return "The ground is too hard here (vault)."
	if _near_site(x + 0.5, z + 0.5, false) or _near_ruin(x + 0.5, z + 0.5, 12.0):
		return "The ground is too hard here (cave, camp or ruin)."
	if _near_water(x, z, 2, true):
		return "At the shore the ground stays as it is."
	return ""


## Schaufel: oberste Erdschicht an dieser Zelle abgraben. Gibt "" oder einen Grund zurück.
func dig(x: int, z: int) -> String:
	var h := h_at(x, z)
	if h <= 1:
		return "Solid rock is underneath."
	var lk := terrain_locked(x, z)
	if lk != "":
		return lk
	var on := _struct_at(Vector3i(x, h, z))
	if on != null and not (on.id == "drawbridge" and on.get_meta("up", false)) or farmland.has(Vector2i(x, z)):   # unter der hochgezogenen Brücke darf man graben
		return "Something is standing on it."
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
		if c.is_in_group("player") or c.is_in_group("workers") or c is AnimatableBody3D and c.get_parent().rotation.x < -1.0:   # die hochgezogene Zugbrücke
			continue
		return "Something is standing on it."
	net_send("dig", [x, z, h - 1])
	_dig_apply(x, z, h - 1)
	return ""


## Gelände mit einem Erdklumpen um eine Stufe anheben. Nur sanft: höchstens eine Stufe über dem
## niedrigsten Nachbarn, damit keine Türme oder Mauern aus Erde entstehen.
func raise_ground(x: int, z: int) -> String:
	var h := h_at(x, z)
	var lk := terrain_locked(x, z)
	if lk != "":
		return lk
	if structures.has(Vector3i(x, h, z)) or structures.has(Vector3i(x, h + 1, z)) or farmland.has(Vector2i(x, z)):
		return "Something is standing on it."
	var low := 9999
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		low = mini(low, h_at(x + d.x, z + d.y))
	if h + 1 > low + 2:   # höchstens zwei Stufen über dem niedrigsten Nachbarn
		return "It can't go higher here – fill up next to it first."
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.6, 0.8)
	q.shape = box
	q.transform = Transform3D(Basis(), Vector3(x + 0.5, h + 0.9, z + 0.5))
	q.collision_mask = 1 | 2
	for r in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var c: Node = r.collider
		if c.get_parent() is MeshInstance3D and c.get_parent().get_parent() and c.get_parent().get_parent().name == "Terrain":
			continue
		return "Something or someone is in the way."
	net_send("dig", [x, z, h + 1])
	_dig_apply(x, z, h + 1)
	return ""


var reed_at := {}   # Zelle -> [[MultiMesh-Knoten, Index, Fuß], ...]: Schilf


## Schilf, dem der Boden weggegraben oder das zugeschüttet wurde, verschwindet (auch nebenan, dort wird es schräg).
func _drop_reeds(c: Vector2i) -> void:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var q := c + Vector2i(dx, dz)
			if reed_at.has(q):
				reed_at[q] = reed_at[q].filter(func(r):
					if absf(ground_y(r[2].x, r[2].z) - r[2].y) < 0.25:
						return true
					_hide_tuft(r[0], r[1])
					return false)


func _dig_apply(x: int, z: int, new_h: int) -> void:
	live_water.hold()
	heights[(x + HALF) + (z + HALF) * SIZE] = new_h
	dig_log[Vector2i(x, z)] = new_h
	# oberste Schicht war Gras (noch nie gegraben, keine Steinhöhe): Gras verschwindet
	var had_tufts := _remove_grass(Vector2i(x, z))
	last_dig_grass = had_tufts or not dug.has(Vector2i(x, z))
	dug[Vector2i(x, z)] = true
	if player:
		support_lost([Vector3i(x, new_h, z)])   # Balken, die hier auf dem Boden lagen
	if soil_img != null:
		_soil_dug(Vector2i(x, z))
		soil_tex.update(soil_img)
	refresh_terrain_at(x, z)
	_drop_reeds(Vector2i(x, z))
	live_water.ground_changed(Vector2i(x, z))
	nav_rev += 1
	nav_cache.clear()
	nav_wet.clear()
	enemy_nav.clear()
	if road:
		road.dug(Vector2i(x, z), new_h)


func _make_chunk(holder: Node3D, x0: int, z0: int) -> void:
	var cave := _cave_noise != null and _chunk_has_cave(x0, z0)
	_warp_on = cave
	var arr := _chunk_arrays(x0, z0, cave)
	_warp_on = false
	_install_chunk(holder, x0, z0, _tri_mesh(arr), true, arr[Mesh.ARRAY_VERTEX])


## Fertige Dreiecke eines Geländestücks (läuft beim Laden auf mehreren Kernen; _warp_on setzt der Aufrufer).
func _chunk_arrays(x0: int, z0: int, cave: bool) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_chunk_rows(st, x0, z0, z0, z0 + CHUNK)
	var arr := _smooth_top_normals(st.commit_to_arrays(), x0, z0)
	return _smooth_cave_normals(arr) if cave else arr


func _tri_mesh(arr: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	if arr[Mesh.ARRAY_VERTEX] != null and not arr[Mesh.ARRAY_VERTEX].is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Normalfall: weiche Zelle ohne sichtbare Seitenflächen – nur die Oberseite. false = Sonderfall, der ganze Weg ist nötig.
func _chunk_soft(st: SurfaceTool, x: int, z: int, h: int) -> bool:
	if x <= -HALF or z <= -HALF or x >= HALF - 1 or z >= HALF - 1:
		return false
	var i := (x + HALF) + (z + HALF) * SIZE
	if _hard_cache[i] != 1:
		return false
	if not dug.is_empty() and dug.has(Vector2i(x, z)):
		return false
	var i4 := i * 4
	var w := SIZE * 4
	var a := _corner_cache[i4]
	var b := _corner_cache[i4 + 1]
	var c := _corner_cache[i4 + 2]
	var d := _corner_cache[i4 + 3]
	# Nachbarn (rechts, links, hinten, vorn) schließen bündig an? (NAN vergleicht immer falsch)
	if not (b <= _corner_cache[i4 + 4] + 0.01 and c <= _corner_cache[i4 + 7] + 0.01 and d <= _corner_cache[i4 - 2] + 0.01 and a <= _corner_cache[i4 - 3] + 0.01):
		return false
	if not (c <= _corner_cache[i4 + w + 1] + 0.01 and d <= _corner_cache[i4 + w] + 0.01 and a <= _corner_cache[i4 - w + 3] + 0.01 and b <= _corner_cache[i4 - w + 2] + 0.01):
		return false
	var th := h + SMOOTH_STEP
	if heights[i - 1] > th or heights[i + 1] > th or heights[i - SIZE] > th or heights[i + SIZE] > th \
			or heights[i - SIZE - 1] > th or heights[i - SIZE + 1] > th or heights[i + SIZE - 1] > th or heights[i + SIZE + 1] > th:
		return false   # Wand daneben: mit Eckschatten
	var va := Vector3(x, a, z)
	var vc := Vector3(x + 1, c, z + 1)
	var n := (vc - va).cross(Vector3(x + 1, b, z) - Vector3(x, d, z + 1)).normalized()
	st.set_normal(-n if n.y < 0.0 else n)
	st.set_color(Color.WHITE)
	const U0 := (Tex.GRASS_TOP + 0.001) / TILES
	const U1 := (Tex.GRASS_TOP + 0.999) / TILES
	# die Kachel wird wie in _quad über die größte Ausdehnung gespannt (steile Zellen zeigen nur einen Teil davon)
	var f := 1.0 / maxf(1.0, maxf(maxf(a, b), maxf(c, d)) - minf(minf(a, b), minf(c, d)))
	var u1 := U1 if f >= 1.0 else (Tex.GRASS_TOP + clampf(f, 0.001, 0.999)) / TILES
	var v1 := clampf(f, 0.001, 0.999)
	st.set_uv(Vector2(U0, 0.001))
	st.add_vertex(va)
	st.set_uv(Vector2(u1, 0.001))
	st.add_vertex(Vector3(x + 1, b, z))
	st.set_uv(Vector2(u1, v1))
	st.add_vertex(vc)
	st.set_uv(Vector2(U0, 0.001))
	st.add_vertex(va)
	st.set_uv(Vector2(u1, v1))
	st.add_vertex(vc)
	st.set_uv(Vector2(U0, v1))
	st.add_vertex(Vector3(x, d, z + 1))
	return true


## Zeilen za..zb eines Geländestücks in st schreiben.
func _chunk_rows(st: SurfaceTool, x0: int, _z0: int, za: int, zb: int) -> void:
	for z in range(za, zb):
		for x in range(x0, x0 + CHUNK):
			var h := h_at(x, z)
			if not _warp_on and _chunk_soft(st, x, z, h):
				continue
			var mm := mine_at(x, z)
			var cave: bool = not mm.is_empty() and h < mm.h0 - 1
			var top_tex := _cave_tex(x, h, z) if cave else Tex.GRASS_TOP   # Höhlenboden aus Stein; abgegraben/Bach: Bodenkarte "soil"
			var dgc := dungeon_cell(x, z)
			if not dgc.is_empty() and h < dgc.d.h:   # Dungeon: Boden aus Pflaster bzw. Kies
				cave = true
				top_tex = DG_INFO[dgc.d.kind].floor if dgc.d.kind == "temple" or _hash01(x, h, z) < 0.6 else Tex.CAVE_STONE
			var cn := cell_corners(x, z)
			var ta := Vector3(x, cn[0], z)
			var tb := Vector3(x + 1, cn[1], z)
			var tc := Vector3(x + 1, cn[2], z + 1)
			var td := Vector3(x, cn[3], z + 1)
			var tn := (tc - ta).cross(tb - td).normalized()
			if tn.y < 0.0:
				tn = -tn
			var spade := not dug.is_empty() and _spade(x, z)
			if spade:
				_spade_top(st, x, z, h)
				continue
			_quad(st, ta, tb, tc, td, tn, Color.WHITE.darkened(0.25 if cave else 0.0), top_tex, _top_ao(x, z, h))   # keine Helligkeit je Zelle: sonst sieht man das Raster
			if mm.is_empty():   # Nachbarzellen einer Höhle zählen für die Wandfarbe mit
				for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					mm = mine_at(x + nb.x, z + nb.y)
					if not mm.is_empty():
						break
			var wd := 0.2 if not mm.is_empty() else (0.12 if not dgc.is_empty() else 0.0)   # Höhlenwände etwas dunkler
			# Seitenflächen: von der eigenen Kante hinunter zur Kante des Nachbarn (nur wo er tiefer liegt).
			# Bei sanften Rampen gibt es keine, bei Klippen/Höhlen/Gebäudesockeln Blockwände in Scheiben je Block.
			var gk := [0.1 + wd, 0.1 + wd, 0.2 + wd, 0.2 + wd] if mm.is_empty() else [0.15 + wd, 0.15 + wd, 0.15 + wd, 0.15 + wd]   # Höhle: keine Helligkeitsstufe je Wandrichtung
			var nbs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			var nrm := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
			for k in 4:
				var nb: Vector2i = nbs[k]
				var nx := x + nb.x
				var nz := z + nb.y
				var nin := nx >= -HALF and nx < HALF and nz >= -HALF and nz < HALF
				if nin and not dug.is_empty() and _spade(nx, nz):
					continue   # die Böschung liegt im gegrabenen Feld
				var nci := ((nx + HALF) + (nz + HALF) * SIZE) * 4
				if nin and not is_nan(_corner_cache[nci]) and h_at(nx, nz) >= h:
					# Nachbar gleich hoch oder höher: Wand nur, falls eine eigene Ecke über seiner liegt
					var o0: float = cn[[1, 3, 2, 0][k]]
					var o1: float = cn[[2, 0, 3, 1][k]]
					var m0: float = _corner_cache[nci + [0, 2, 1, 3][k]]
					var m1: float = _corner_cache[nci + [3, 1, 0, 2][k]]
					if o0 <= m0 + 0.01 and o1 <= m1 + 0.01:
						continue
				var nc := cell_corners(nx, nz)
				# Kante als Punktpaar (p0, p1) in Blickrichtung von außen gegen den Uhrzeigersinn, mit Ecken-Indizes
				var e0: Vector2
				var e1: Vector2
				var t0: float
				var t1: float
				var b0: float
				var b1: float
				match k:
					0:
						e0 = Vector2(x + 1, z); e1 = Vector2(x + 1, z + 1); t0 = cn[1]; t1 = cn[2]; b0 = nc[0]; b1 = nc[3]
					1:
						e0 = Vector2(x, z + 1); e1 = Vector2(x, z); t0 = cn[3]; t1 = cn[0]; b0 = nc[2]; b1 = nc[1]
					2:
						e0 = Vector2(x + 1, z + 1); e1 = Vector2(x, z + 1); t0 = cn[2]; t1 = cn[3]; b0 = nc[1]; b1 = nc[0]
					_:
						e0 = Vector2(x, z); e1 = Vector2(x + 1, z); t0 = cn[0]; t1 = cn[1]; b0 = nc[3]; b1 = nc[2]
				b0 = minf(b0, t0)
				b1 = minf(b1, t1)
				if t0 - b0 < 0.01 and t1 - b1 < 0.01:
					continue
				if _warp_on:
					# Höhle: Wand in gleichmäßige Reihen zwischen Unter- und Oberkante teilen, damit Ober- und
					# Unterkante genau auf den (geteilten) Bodenkanten liegen – sonst Risse nach dem Verbiegen
					var rows := maxi(1, ceili(maxf(t0 - b0, t1 - b1) - 0.001))
					for ri in rows:
						var f0 := float(ri) / rows
						var f1 := float(ri + 1) / rows
						var ry := floori(lerpf(minf(b0, b1), maxf(t0, t1), (f0 + f1) * 0.5))
						_quad(st, Vector3(e0.x, lerpf(b0, t0, f0), e0.y), Vector3(e0.x, lerpf(b0, t0, f1), e0.y), Vector3(e1.x, lerpf(b1, t1, f1), e1.y),
							Vector3(e1.x, lerpf(b1, t1, f0), e1.y), nrm[k], Color.WHITE.darkened(gk[k]), _wall_tex(dgc, x, ry, z, h, mm),
							PackedFloat32Array([0.7 if ri == 0 else 1.0, 1.0, 1.0, 0.7 if ri == 0 else 1.0]))
					continue
				var y := floori(minf(b0, b1))
				while y < maxf(t0, t1):
					var lo0 := clampf(y, b0, t0)   # beide Enden in ihrer Wandhöhe halten: sonst ragen schräge Wände als Zacken heraus
					var lo1 := clampf(y, b1, t1)
					var hi0 := clampf(y + 1, b0, t0)
					var hi1 := clampf(y + 1, b1, t1)
					if hi0 > lo0 + 0.001 or hi1 > lo1 + 0.001:
						var lo_k := 0.7 if y == floori(minf(b0, b1)) else 1.0
						_quad(st, Vector3(e0.x, lo0, e0.y), Vector3(e0.x, hi0, e0.y), Vector3(e1.x, hi1, e1.y), Vector3(e1.x, lo1, e1.y), nrm[k],
							Color.WHITE.darkened(gk[k]), _wall_tex(dgc, x, y, z, h, mm), PackedFloat32Array([lo_k, 1.0, 1.0, lo_k]))
					y += 1


## Gegrabenes oder aufgeschüttetes Feld ohne Höhle, Gewölbe oder Bauwerk darauf: bekommt weiche Böschungen.
func _spade(x: int, z: int) -> bool:
	return dug.has(Vector2i(x, z)) and not _hard_cell(x, z) and not _pinned_cell(x, z, h_at(x, z))


## Höhe eines Eckpunkts zwischen gegrabenen und anderen Feldern: Höhe der anderen, sonst der Mittelwert.
func _spade_corner(px: int, pz: int) -> float:
	var sum := 0.0
	var top := -INF
	for k in 4:
		var q: Vector2i = Vector2i(px, pz) - _CORNERS[k]
		if _spade(q.x, q.y):
			sum += h_at(q.x, q.y)
		else:
			top = maxf(top, cell_corners(q.x, q.y)[k])
	return top if top > -INF else sum * 0.25


const BANK := 0.17   # so breit ist die Böschung am Rand des Feldes


## Oberseite eines gegrabenen Feldes: innen genau auf seiner Höhe, am Rand eine Böschung zum Nachbarn (gleich hoch: eben).
func _spade_top(st: SurfaceTool, x: int, z: int, h: int) -> void:
	var v: Array[float] = []
	for k in 4:
		v.append(_spade_corner(x + _CORNERS[k].x, z + _CORNERS[k].y))
	var t := [0.0, BANK, 1.0 - BANK, 1.0]
	var ns := PackedVector3Array()   # weiche Normalen: Mittel der angrenzenden Flächen, am Rand auch der Wiese daneben
	ns.resize(16)
	var y := PackedFloat32Array()   # 4 x 4 Punkte
	y.resize(16)
	y.fill(h)
	y[0] = v[0]
	y[3] = v[1]
	y[15] = v[2]
	y[12] = v[3]
	# [Nachbar, Ecken von/bis, Punkte dazwischen, Ecken des Nachbarn an dieser Kante]
	for e in [[Vector2i(0, -1), 0, 1, [1, 2], [3, 2]], [Vector2i(1, 0), 1, 2, [7, 11], [0, 3]], [Vector2i(0, 1), 3, 2, [13, 14], [0, 1]], [Vector2i(-1, 0), 0, 3, [4, 8], [1, 2]]]:
		var n: Vector2i = Vector2i(x, z) + e[0]
		var v0: float = v[e[1]]
		var v1: float = v[e[2]]
		if _spade(n.x, n.y):
			for k in 2:
				y[e[3][k]] = (h + h_at(n.x, n.y)) * 0.5
			continue
		for k in 2:
			y[e[3][k]] = lerpf(v0, v1, t[k + 1])
			ns[e[3][k]] = Vector3.UP * 0.5
			ns[[0, 3, 15, 12][e[1 + k]]] = Vector3.UP * 0.5
		var nc := cell_corners(n.x, n.y)   # Nachbar liegt tiefer als die gemeinsame Ecke (Klippe, Sockel): senkrechte Wand bis zu ihm hinunter
		var b0: float = minf(nc[e[4][0]], v0)
		var b1: float = minf(nc[e[4][1]], v1)
		if v0 - b0 > 0.01 or v1 - b1 > 0.01:
			var p0 := Vector3(x + _CORNERS[e[1]].x, 0, z + _CORNERS[e[1]].y)
			var p1 := Vector3(x + _CORNERS[e[2]].x, 0, z + _CORNERS[e[2]].y)
			_quad(st, p0 + Vector3.UP * b0, p0 + Vector3.UP * v0, p1 + Vector3.UP * v1, p1 + Vector3.UP * b1, Vector3(e[0].x, 0, e[0].y),
				Color.WHITE.darkened(0.15), Tex.DIRT, PackedFloat32Array([1.0, 1.0, 1.0, 1.0]))
	var pt := PackedVector3Array()
	for j in 4:
		for i in 4:
			pt.append(Vector3(x + t[i], y[i + j * 4], z + t[j]))
	for j in 3:
		for i in 3:
			var a := i + j * 4
			var n := (pt[a + 5] - pt[a]).cross(pt[a + 1] - pt[a + 4]).normalized()
			if n.y < 0.0:
				n = -n
			for q in [a, a + 1, a + 4, a + 5]:
				ns[q] += n
	const U := (Tex.GRASS_TOP + 0.5) / TILES
	st.set_uv(Vector2(U, 0.5))
	for j in 3:
		for i in 3:
			var a := i + j * 4
			var flip := (i + j) % 2 == 1   # Eckstücke: Kante von der hohen Ecke zum Boden
			for q in ([a, a + 1, a + 4, a + 1, a + 5, a + 4] if flip else [a, a + 1, a + 5, a, a + 5, a + 4]):
				var deep := clampf((maxf(maxf(v[0], v[1]), maxf(v[2], v[3])) - pt[q].y) * 0.14, 0.0, 0.32)   # unten in der Grube dunkler
				st.set_normal(ns[q].normalized())
				st.set_color(Color.WHITE.darkened(deep))
				st.set_uv(Vector2(U, 0.5))
				st.add_vertex(pt[q])


func _install_chunk(holder: Node3D, x0: int, z0: int, mesh: ArrayMesh, collide := true, faces = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _terrain_material()
	holder.add_child(mi)
	chunks[Vector2i(x0, z0)] = mi
	if not collide:
		return mi
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	if mesh.get_surface_count() > 0:
		shape.set_faces(faces)
	shape.backface_collision = true   # Seitenflächen von beiden Seiten fest
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)
	return mi


## Umgebungsverdeckung der Oberseite: jede Ecke wird dunkler, je mehr der drei Nachbarzellen
## an dieser Ecke höher sind (wie in Voxelspielen). Reihenfolge der Ecken wie in _quad: a, b, c, d.
const AO_K := [1.0, 0.8, 0.66, 0.55]


func _top_ao(x: int, z: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var hard := _hard_cell(x, z)
	var th := h if hard and mine_at(x, z).is_empty() else (h + 1 if hard or dug.has(Vector2i(x, z)) else h + SMOOTH_STEP)   # sanfte Rampen werfen keinen Schatten, nur echte Wände
	for cr in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		var s1 := 1 if h_at(x + cr.x, z) > th else 0
		var s2 := 1 if h_at(x, z + cr.y) > th else 0
		var dg := 1 if h_at(x + cr.x, z + cr.y) > th else 0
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


## Gelände: eigenes Material (gleicher Shader), damit nur der Boden das Bauraster zeigt.
var terrain_mat: ShaderMaterial
## Bodentexturen (assets/ground, tools/make_ground_tex.py) und welche Atlas-Kacheln sie im Gelände ersetzen
const GROUND_LAYERS := {"grass": [Tex.GRASS_TOP], "dirt": [Tex.DIRT, Tex.GRASS_SIDE], "gravel": [Tex.GRAVEL], "moss": [Tex.MOSS],
	"leaf": [Tex.LEAF_LITTER], "path": [Tex.PATH], "rock": [Tex.CAVE_STONE, Tex.STONE], "dead": [Tex.DEAD_GRASS_TOP],
	"barren": [Tex.BARREN_TOP, Tex.BARREN_SIDE, Tex.DEAD_GRASS_SIDE], "tar": [Tex.TAR_SOIL]}
var _grid_frame := -1

func _terrain_material() -> ShaderMaterial:
	if terrain_mat == null:
		var bm := _block_material()
		terrain_mat = ShaderMaterial.new()
		terrain_mat.shader = preload("res://shaders/terrain.gdshader")
		for p in ["atlas", "pbr", "tiles", "texel"]:
			terrain_mat.set_shader_parameter(p, bm.get_shader_parameter(p))
		terrain_mat.set_shader_parameter("world_half", float(HALF))
		terrain_mat.set_shader_parameter("world_size", float(SIZE))
		var cols: Array[Image] = []
		var nrms: Array[Image] = []
		for k in GROUND_LAYERS:
			cols.append((load("res://assets/ground/%s_c.webp" % k) as Texture2D).get_image())
			nrms.append((load("res://assets/ground/%s_n.webp" % k) as Texture2D).get_image())
		var ca := Texture2DArray.new()
		ca.create_from_images(cols)
		var na := Texture2DArray.new()
		na.create_from_images(nrms)
		terrain_mat.set_shader_parameter("ground_c", ca)
		terrain_mat.set_shader_parameter("ground_n", na)
		var layer := PackedFloat32Array()
		layer.resize(TILES)
		layer.fill(-1.0)
		for i in GROUND_LAYERS.size():
			for t in GROUND_LAYERS.values()[i]:
				layer[t] = i
		terrain_mat.set_shader_parameter("layer", layer)
		if _biome_n == 0:
			_build_biomes()
		terrain_mat.set_shader_parameter("biome_map", biome_tex)
		var ids := {"t_grass": Tex.GRASS_TOP, "t_dirt": Tex.DIRT, "t_stone": Tex.STONE, "t_gravel": Tex.GRAVEL,
			"t_moss": Tex.MOSS, "t_leaf": Tex.LEAF_LITTER, "t_path": Tex.PATH,
			"t_dead": Tex.DEAD_GRASS_TOP, "t_barren": Tex.BARREN_TOP, "t_tar": Tex.TAR_SOIL, "t_cave": Tex.CAVE_STONE}
		for k in ids:
			terrain_mat.set_shader_parameter(k, float(ids[k]))
	return terrain_mat


# ---------------------------------------------------------------- Bodenkarte (Splatmap)
## Ein Pixel je Rasterzelle über die ganze Welt, im Shader bilinear gefiltert (weiche Übergänge über Zellgrenzen):
## R = Laubstreu unter Bäumen, G = Trampelpfad (Lager und wo Spieler/Arbeiter oft laufen), B = Feuchte (Moos am Wasser, im Wald),
## A = Pechboden (0, 1/3 absterbendes Gras, 2/3 kahle Erde, 1 Pech). So laufen auch diese Böden rund und ausgefranst aus
## statt an den Zellkanten.
var splat_img: Image
var soil_img: Image     # zweite Karte: R = Bachbett, G = abgegrabene Erde
var soil_tex: ImageTexture
var _base_g := PackedFloat32Array()   # G ohne Laufspuren und Bauplätze
var pad_g := {}          # Vector2i -> Array[float]: festgetretener Boden rund um planierte Gebäude
var splat_tex: ImageTexture
var tree_cells: Array[Vector2i] = []
var map_trees := {}                    # dieselben Felder zum Nachschlagen (Karte)
var map_dirty: Array[Vector2i] = []    # hier kam ein Baum dazu oder weg, seit die Karte zuletzt gemalt wurde
var _leaf_fade := {}    # Vector2i -> Sekunden seit dem Fällen: das Laub darunter verblasst langsam
var _leaf_t := 0.0
const LEAF_DELAY := 120.0   # so lange bleibt der braune Fleck nach dem Fällen ganz
const LEAF_FADE := 120.0    # danach wächst in dieser Zeit wieder Gras darüber
var wear := {}          # Vector2i -> 0..255: wie oft hier gelaufen wurde (wird gespeichert)
var _wear_dirty := false
var _wear_t := 0.0
var _wear_up := 0.0
const WEAR_STEP := 4    # je halbe Sekunde auf derselben Zelle; ab ~30 Durchgängen sieht man einen Pfad


func _stamp(arr: PackedFloat32Array, c: Vector2i, r: float, v: float) -> void:
	var ri := ceili(r)
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			var x := c.x + dx
			var z := c.y + dz
			if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
				continue
			var k := 1.0 - sqrt(float(dx * dx + dz * dz)) / r
			if k > 0.0:
				var i := (x + HALF) + (z + HALF) * SIZE
				arr[i] = maxf(arr[i], v * minf(1.0, k * 1.6))


func _build_splat() -> void:
	var n := SIZE * SIZE
	var lr := PackedFloat32Array()
	var lg := PackedFloat32Array()
	var lb := PackedFloat32Array()
	lr.resize(n)
	lg.resize(n)
	lb.resize(n)
	for t in tree_cells:
		_stamp(lr, t, 3.6, 1.0)
		_stamp(lb, t, 3.0, 0.45)
	for c in stream_cells:
		_stamp(lb, c, 2.5, 0.9)
	if river:   # schlammiges Flussbett und Ufer
		for x in SIZE:
			var reach := ceili((river_hw[x] + 4.0) / river_cos[x])
			for z in range(floori(river_z[x]) - reach, floori(river_z[x]) + reach + 1):
				var i := x + (z + HALF) * SIZE
				lb[i] = maxf(lb[i], 0.95 * smoothstep(3.5, 0.5, river_out(x - HALF + 0.5, z + 0.5) + (_hash01(x, 31, z) - 0.5) * 1.2))
	for l in lakes:
		var rr := ceili(l.r * LAKE_WOB + 4.0)
		for dz in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var x := floori(l.center.x) + dx
				var z := floori(l.center.y) + dz
				if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
					continue
				var d: float = lake_d(l, x + 0.5, z + 0.5) - l.r
				if d > -1.0 and d < 4.0:
					var i := (x + HALF) + (z + HALF) * SIZE
					lb[i] = maxf(lb[i], 1.0 - maxf(d, 0.0) / 4.0)
	# Lager: festgetretener Ring um die Feuerstelle
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			var d := Vector2(dx + 0.5, dz + 0.5).length()
			if d > 1.5 and d < 5.0:
				lg[(dx + HALF) + (dz + HALF) * SIZE] = 0.85 - absf(d - 3.2) * 0.25
	# Feindlager und Ruinen: festgetretener Boden innen, ausgefranst nach außen
	for r in camps:
		var cc := Vector2(r.center) + Vector2(0.5, 0.5)
		for dz in range(-CAMP_HALF - 3, CAMP_HALF + 4):
			for dx in range(-CAMP_HALF - 3, CAMP_HALF + 4):
				var x: int = r.center.x + dx
				var z: int = r.center.y + dz
				if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
					continue
				var d := Vector2(x + 0.5, z + 0.5).distance_to(cc)
				var i := (x + HALF) + (z + HALF) * SIZE
				lg[i] = maxf(lg[i], clampf((CAMP_HALF + 1.5 - d) / 4.0, 0.0, 0.7))
	for r in ruins:
		_stamp(lg, Vector2i(roundi(r.center.x), roundi(r.center.y)), RUIN_FLAT, 0.55)
	for lm in landmarks:
		_stamp(lg, lm.center, 11.0 if lm.kind == "rival" else 4.5, 0.6)
	_base_g = lg.duplicate()
	for c in pad_g:
		var i: int = (c.x + HALF) + (c.y + HALF) * SIZE
		for v in pad_g[c]:
			lg[i] = maxf(lg[i], v)
	var la := PackedFloat32Array()
	la.resize(n)
	for ps in pitch_spots:
		var rr := ceili(PITCH_R + 14)
		for dz in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var x: int = ps.center.x + dx
				var z: int = ps.center.y + dz
				if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
					continue
				la[(x + HALF) + (z + HALF) * SIZE] = pitch_soil(x, z) / 3.0
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	for i in n:
		bytes[i * 4] = int(clampf(lr[i], 0.0, 1.0) * 255.0)
		bytes[i * 4 + 1] = int(clampf(lg[i], 0.0, 1.0) * 255.0)
		bytes[i * 4 + 2] = int(clampf(lb[i], 0.0, 1.0) * 255.0)
		bytes[i * 4 + 3] = int(la[i] * 255.0)
	splat_img = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, bytes)
	for c in wear:
		_wear_pixel(c)
	splat_tex = ImageTexture.create_from_image(splat_img)
	_terrain_material().set_shader_parameter("splat", splat_tex)
	soil_img = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for c in stream_cells:
		if c.x >= -HALF and c.x < HALF and c.y >= -HALF and c.y < HALF:
			# Kiesbett; zum See hin ausgeblendet, sonst liegt ein eckiges helles Kiesrechteck unter dem Seewasser
			var gl := _lake_zone_at(c.x + 0.5, c.y + 0.5, 4.0)
			var g := 1.0
			if not gl.is_empty():
				var dl := Vector2(c.x + 0.5 - gl.center.x, c.y + 0.5 - gl.center.y).length()
				g = clampf((dl - gl.r) / 4.0, 0.0, 1.0)
			soil_img.set_pixel(c.x + HALF, c.y + HALF, Color(g, 0, 0, g))
	for c in dug:
		_soil_dug(c)
	for c in washed:
		_soil_dug(c)
	# Lagerfeuer: rundherum festgetretene Erde statt Gras (zum Rand hin ausgefranst)
	for dz in range(-5, 5):
		for dx in range(-5, 5):
			var fd := Vector2(dx + 0.5, dz + 0.5).length()
			var fg := clampf((3.6 - fd) / 1.4, 0.0, 1.0)
			if fg > 0.0:
				var fp := soil_img.get_pixel(dx + HALF, dz + HALF)
				fp.g = maxf(fp.g, fg)
				fp.a = 1.0
				soil_img.set_pixel(dx + HALF, dz + HALF, fp)
	soil_tex = ImageTexture.create_from_image(soil_img)
	_terrain_material().set_shader_parameter("soil", soil_tex)


func _soil_dug(c: Vector2i) -> void:
	if soil_img == null or c.x < -HALF or c.x >= HALF or c.y < -HALF or c.y >= HALF:
		return
	var px := soil_img.get_pixel(c.x + HALF, c.y + HALF)
	px.g = 1.0
	px.a = 1.0
	soil_img.set_pixel(c.x + HALF, c.y + HALF, px)


func _wear_pixel(c: Vector2i) -> void:
	if splat_img == null or c.x < -HALF or c.x >= HALF or c.y < -HALF or c.y >= HALF:
		return
	var px := splat_img.get_pixel(c.x + HALF, c.y + HALF)
	var g: float = _base_g[(c.x + HALF) + (c.y + HALF) * SIZE] if not _base_g.is_empty() else 0.0
	g = maxf(g, minf(1.0, wear.get(c, 0) / 255.0 * 1.4))
	for v in pad_g.get(c, []):
		g = maxf(g, v)
	if absf(g - px.g) > 0.002:
		px.g = g
		splat_img.set_pixel(c.x + HALF, c.y + HALF, px)
		_wear_dirty = true


## Bauplatz: rund um ein planiertes Gebäude ist der Boden festgetreten (Pfad), außen ausgefranst.
## Abstand zum Rechteck euklidisch: runde Ecken. add = false nimmt den Beitrag beim Abriss wieder weg.
func _pad_splat(lo: Vector2i, hi: Vector2i, add: bool) -> void:
	for z in range(lo.y - 3, hi.y + 4):
		for x in range(lo.x - 3, hi.x + 4):
			var qx := maxf(maxf(lo.x - (x + 0.5), (x + 0.5) - (hi.x + 1)), 0.0)
			var qz := maxf(maxf(lo.y - (z + 0.5), (z + 0.5) - (hi.y + 1)), 0.0)
			var d := Vector2(qx, qz).length()
			var v := snappedf(clampf(0.75 - d * 0.17, 0.0, 0.75), 0.01)
			if v <= 0.0:
				continue
			var c := Vector2i(x, z)
			var arr: Array = pad_g.get(c, [])
			if add:
				arr.append(v)
			else:
				arr.erase(v)
			if arr.is_empty():
				pad_g.erase(c)
			else:
				pad_g[c] = arr
			_wear_pixel(c)
	if splat_tex != null:
		splat_tex.update(splat_img)
		_wear_dirty = false


## Baum gefällt: sein Laubfleck (Bodenkarte R) verschwindet nach einer Weile langsam.
func tree_felled(pos: Vector3) -> void:
	var c := Vector2i(floori(pos.x), floori(pos.z))
	if tree_cells.has(c):
		tree_cells.erase(c)
		map_trees.erase(c)
		map_dirty.append(c)
		_leaf_fade[c] = 0.0


func _leaf_tick(delta: float) -> void:
	if _leaf_fade.is_empty():
		return
	_leaf_t += delta
	if _leaf_t < 2.0:
		return
	var dt := _leaf_t
	_leaf_t = 0.0
	var changed := false
	_leaf_set = {}   # stehende Bäume als Menge: Nachbarn nachschlagen statt alle Bäume durchgehen
	for t in tree_cells:
		_leaf_set[t] = true
	for c in _leaf_fade.keys():
		_leaf_fade[c] += dt
		if _leaf_fade[c] < LEAF_DELAY:
			continue
		_leaf_region(c)
		changed = true
		if _leaf_fade[c] >= LEAF_DELAY + LEAF_FADE:
			_leaf_fade.erase(c)
			_leaf_region(c)
	if changed:
		splat_tex.update(splat_img)


## Laubstärke rund um c neu: stehende Bäume voll, gefällte je nach Verblassen.
var _leaf_set := {}


func _leaf_region(c: Vector2i) -> void:
	var src := []
	if _leaf_set.is_empty():
		for t in tree_cells:
			_leaf_set[t] = true
	for dz in range(-8, 9):
		for dx in range(-8, 9):
			var t := Vector2i(c.x + dx, c.y + dz)
			if _leaf_set.has(t):
				src.append([t, 1.0])
	for t in _leaf_fade:
		if absi(t.x - c.x) < 9 and absi(t.y - c.y) < 9:
			src.append([t, clampf(1.0 - (_leaf_fade[t] - LEAF_DELAY) / LEAF_FADE, 0.0, 1.0)])
	for dz in range(-4, 5):
		for dx in range(-4, 5):
			var x := c.x + dx
			var z := c.y + dz
			if x < -HALF or x >= HALF or z < -HALF or z >= HALF:
				continue
			var v := 0.0
			for e in src:
				var k := 1.0 - Vector2(x - e[0].x, z - e[0].y).length() / 3.6
				if k > 0.0:
					v = maxf(v, e[1] * minf(1.0, k * 1.6))
			var px := splat_img.get_pixel(x + HALF, z + HALF)
			if px.r > v + 0.002:   # nur verblassen, nie neues Laub malen
				px.r = v
				splat_img.set_pixel(x + HALF, z + HALF, px)


## Neues Haus: ein Trampelpfad führt von selbst zum Lagerfeuer (leicht geschwungen, ~1,5 Felder breit).
var house_paths := {}      # Haus (erste Zelle als Text) -> {Zelle: [gemalter Wert, Wert vorher]}
var _paths_wait := 0.3   # kurz sammeln, falls mehrere Bauteile auf einmal kommen
var _paths_dirty := false  # Mauern/Tore/Häuser geändert: Hauswege neu legen (beim nächsten Lagertakt)


## Alle Hauswege neu legen: per Wegsuche wie die Arbeiter, also um Palisaden und Mauern herum
## und durch die Tore. Alte Wege werden vorher wieder zu Gras (wo sie niemand festgetreten hat).
func rebuild_house_paths() -> void:
	_paths_dirty = false
	if splat_img == null:
		return
	var houses := {}
	for n in structures.values():
		if is_instance_valid(n) and n.id in Game.HOUSE_BEDS and not n.cells.is_empty() and not n.has_meta("rival"):
			houses[str(n.cells[0])] = n
	for key in house_paths.keys():
		_erase_house_path(key)
	if not _house_paths_saved:   # einmalig: die früher gerade gemalten Wege wegnehmen
		_house_paths_saved = true
		for key in houses:
			_erase_legacy_path(houses[key].global_position)
	nav_obst_t = -100.0   # Hindernisse frisch einlesen
	nav_cache.clear()
	for key in houses:
		_house_path(houses[key], key)
	_market_earth()
	splat_tex.update(splat_img)
	_wear_dirty = false


var _house_paths_saved := false   # Spielstand kannte schon gespeicherte Hauswege (sonst alte gerade Wege wegnehmen)


func _erase_house_path(key: String) -> void:
	var rec: Dictionary = house_paths.get(key, {})
	for c in rec:
		if wear.get(c, 0) == rec[c][0]:   # nur, wenn seitdem niemand darüber gelaufen ist
			if rec[c][1] > 0:
				wear[c] = rec[c][1]
			else:
				wear.erase(c)
			_wear_pixel(c)
	house_paths.erase(key)


## Der Marktplatz ist festgetreten: ohne Gras zwischen den Pflastersteinen.
func _market_earth() -> void:
	var c := market_center()
	if c == Vector3.INF:
		return
	var r := MarketLook.radius(camp_level)
	var rec := {}
	for x in range(floori(c.x - r), ceili(c.x + r)):
		for z in range(floori(c.z - r), ceili(c.z + r)):
			var q := Vector2i(x, z)
			var d := Vector2(x + 0.5 - c.x, z + 0.5 - c.z).length()
			var v := roundi(200.0 * clampf((r - d) / 1.5 + 0.3, 0.0, 1.0))
			if d < r and wear.get(q, 0) < v and water_level(x + 0.5, z + 0.5) == -INF:
				rec[q] = [v, wear.get(q, 0)]
				wear[q] = v
				_wear_pixel(q)
	house_paths["market"] = rec


## Ältere Spielstände: der früher gerade gemalte Weg vom Haus zum Feuer verschwindet wieder.
func _erase_legacy_path(from: Vector3) -> void:
	var a := Vector2(from.x, from.z)
	var dist := a.length()
	if dist < 6.0:
		return
	var dir := -a / dist
	var side := Vector2(-dir.y, dir.x)
	var bend := 1.0 if hash(Vector2i(floori(a.x), floori(a.y))) % 2 == 0 else -1.0
	var t := 1.5
	while t < dist - 4.5:
		var k := t / dist
		var p := a + dir * t + side * sin(k * PI) * minf(3.0, dist * 0.12) * bend
		for o in [0.0, 0.7, -0.7]:
			var q: Vector2 = p + side * o
			var c := Vector2i(floori(q.x), floori(q.y))
			if wear.get(c, 0) in [190, 120]:
				wear.erase(c)
				_wear_pixel(c)
		t += 0.5


## Weg von der Haustür bis an den festgetretenen Ring ums Lagerfeuer.
func _house_path(hn: Node3D, key: String) -> void:
	_nav_obstacles()
	var hc := hn.global_position
	var door := Vector2(sin(hn.rotation.y), cos(hn.rotation.y))
	# erstes freies Feld vor der Tür (das Haus selbst ist ein Hindernis)
	var start := Vector3.INF
	for r in range(1, 7):
		var best_s := INF
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var c := Vector2i(floori(hc.x) + dx, floori(hc.z) + dz)
				if nav_h(c) == NAV_BLOCK:
					continue
				var off := Vector2(dx, dz).normalized()
				var sc := -off.dot(door) * 2.0 + Vector2(c.x, c.y).length() * 0.05
				if sc < best_s:
					best_s = sc
					start = Vector3(c.x + 0.5, nav_h(c), c.y + 0.5)
		if start != Vector3.INF:
			break
	if start == Vector3.INF or Vector2(start.x, start.z).length() < 6.0:
		return
	var pts: Array = find_path(start, Vector3(0, h_at(0, 0), 0), 4.5)
	if pts.is_empty():
		return
	var rec := {}
	var prev := Vector2(start.x, start.z)
	for pt in pts:
		var nxt := Vector2(pt.x, pt.z)
		var seg := nxt - prev
		var ln := seg.length()
		var side := Vector2(-seg.y, seg.x) / maxf(ln, 0.001)
		var t := 0.0
		while t <= ln:
			var p := prev + seg / maxf(ln, 0.001) * t
			if p.length() < 4.5:
				break
			for o in [0.0, 0.3, -0.3]:   # schmal: Mitte kräftig, knapp daneben nur ein Hauch
				var q: Vector2 = p + side * o
				var c := Vector2i(floori(q.x), floori(q.y))
				var v := 170 if o == 0.0 else 70
				if water_level(c.x + 0.5, c.y + 0.5) > -INF or (rec.has(c) and rec[c][0] >= v):
					continue
				var before: int = rec[c][1] if rec.has(c) else wear.get(c, 0)
				if wear.get(c, 0) < v:
					rec[c] = [v, before]
					wear[c] = v
					_wear_pixel(c)
			t += 0.4
		prev = nxt
	house_paths[key] = rec


## Trampelpfade: wo Spieler und Arbeiter oft gehen, tritt sich der Boden fest.
func _wear_tick(delta: float) -> void:
	if splat_img == null:
		return
	_leaf_tick(delta)
	_wear_t += delta
	_wear_up += delta
	if _wear_t >= 0.5:
		_wear_t = 0.0
		var walkers: Array = get_tree().get_nodes_in_group("workers")
		if player:
			walkers.append(player)
		walkers.append_array(Net.remotes.values())
		for wk in walkers:
			if not is_instance_valid(wk) or not wk.is_inside_tree():
				continue
			# am Weg gemessen, nicht an velocity: im Mehrspieler sind die anderen nur Figuren ohne eigene Bewegung
			var at: Vector3 = wk.global_position
			var way: float = at.distance_to(wk.get_meta("trod", at))
			wk.set_meta("trod", at)
			var c := Vector2i(floori(at.x), floori(at.z))
			if way < 0.25 or way > 8.0 or farmland.has(c) or absf(at.y - ground_y(at.x, at.z)) > 0.4:
				continue
			wear[c] = mini(255, wear.get(c, 0) + WEAR_STEP)
			_wear_pixel(c)
	if _wear_dirty and _wear_up >= 0.5:   # Pfade sofort zeigen (früher nur alle 3 s)
		_wear_up = 0.0
		_wear_dirty = false
		splat_tex.update(splat_img)


## Bauvorschau: Raster um den Bauplatz einblenden (jedes Bild neu aufrufen, sonst geht es aus).
func set_build_grid(id: String, cell: Vector3i, ok: bool, rot := 0) -> void:
	var m := _terrain_material()
	var lo := Vector2(cell.x, cell.z)
	var hi := lo + Vector2.ONE
	for c in _cells_for(id, cell, rot):
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.z))
		hi = Vector2(maxf(hi.x, c.x + 1), maxf(hi.y, c.z + 1))
	m.set_shader_parameter("grid_on", 1.0)
	m.set_shader_parameter("grid_center", (lo + hi) * 0.5)
	m.set_shader_parameter("grid_radius", 7.0 + (hi - lo).length())
	m.set_shader_parameter("grid_fp", Vector4(lo.x, lo.y, hi.x, hi.y))
	m.set_shader_parameter("grid_falloff", float(FLAT_FALLOFF) if flattens(id) else 0.0)
	m.set_shader_parameter("grid_ok", 1.0 if ok else 0.0)
	_grid_frame = Time.get_ticks_msec()


## Schaufel und Erde: zeigt das Feld, das der nächste Klick verändert.
func mark_cell(c: Vector2i, ok: bool) -> void:
	var m := _terrain_material()
	m.set_shader_parameter("grid_on", 1.0)
	m.set_shader_parameter("grid_center", Vector2(c) + Vector2(0.5, 0.5))
	m.set_shader_parameter("grid_radius", 0.01)   # nur das Feld, kein Raster ringsum
	m.set_shader_parameter("grid_fp", Vector4(c.x, c.y, c.x + 1, c.y + 1))
	m.set_shader_parameter("grid_falloff", 0.0)
	m.set_shader_parameter("grid_ok", 1.0 if ok else 0.0)
	_grid_frame = Time.get_ticks_msec()


func _grid_tick() -> void:
	if _grid_frame >= 0 and Time.get_ticks_msec() - _grid_frame > 150:
		_grid_frame = -1
		_terrain_material().set_shader_parameter("grid_on", 0.0)


## Je Kachel: [Höhen-Kontrast, Grundrauheit, Erz-Metall]. Höhe kommt aus der Helligkeit des Pixels
## gegenüber dem Kachelmittel: dunkle Fugen, Risse und Lücken liegen tiefer, helle Steine höher.
const PBR_TILE := {
	Tex.PLAIN: [0.0, 1.0, 0.0], Tex.GRASS_TOP: [1.4, 0.92, 0.0], Tex.GRASS_SIDE: [1.6, 0.9, 0.0], Tex.DIRT: [1.8, 0.95, 0.0],
	Tex.STONE: [2.6, 0.78, 0.0], Tex.LEAVES: [2.2, 0.8, 0.0], Tex.BARK: [2.4, 0.9, 0.0], Tex.IRON_ORE: [2.2, 0.75, 0.75],
	Tex.CAVE_STONE: [2.4, 0.82, 0.0], Tex.GRAVEL: [2.6, 0.88, 0.0], Tex.COPPER_ORE: [2.2, 0.75, 0.8],
	Tex.DEAD_GRASS_TOP: [1.4, 0.95, 0.0], Tex.DEAD_GRASS_SIDE: [1.6, 0.93, 0.0], Tex.BARREN_TOP: [1.8, 0.95, 0.0],
	Tex.BARREN_SIDE: [1.8, 0.95, 0.0], Tex.TAR_SOIL: [1.6, 0.45, 0.0], Tex.PLANKS: [2.2, 0.82, 0.0],
	Tex.MOSSY_STONE: [2.4, 0.85, 0.0], Tex.CRACKED_BRICK: [2.6, 0.8, 0.0], Tex.COBBLE: [2.8, 0.72, 0.0],
	Tex.BIRCH_BARK: [1.2, 0.95, 0.0], Tex.NEEDLES: [2.2, 0.85, 0.0], Tex.CUT_STONE: [2.4, 0.7, 0.0],
	Tex.MOSS: [1.6, 0.97, 0.0], Tex.LEAF_LITTER: [2.0, 0.9, 0.0], Tex.PATH: [2.2, 0.93, 0.0],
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
## Biome: Norden (-Z) Schnee, Süden (+Z) Wüste, dazwischen Wiesen und Wälder.
## Die Grenze wellt sich (gleiche Formel wie shaders/terrain.gdshader, dort noch weich verrauscht).
const SNOW_LINE := -190.0
const SAND_LINE := 190.0
const BIOME_MEADOW := 0
const BIOME_SNOW := 1
const BIOME_DESERT := 2



## Wüste: Kakteen (vorläufige Grafik: Zylinder). Feste Plätze aus dem Hash, kein Welt-Zufall.
func _make_cacti(taken: Dictionary) -> void:
	var parts := {"trunk": [], "arm": [], "up": []}
	var models := []   # Kaktus1/Kaktus2 (vereinfacht): [Mesh, Maßstab je Meter, Versatz]
	for f in ["res://assets/models/Kaktus1_lp.glb", "res://assets/models/Kaktus2_lp.glb"]:   # volle Pfade, damit sie in die Zip kommen
		var mm: Mesh = _glb_mesh(f)
		if mm != null:
			for si in mm.get_surface_count():   # Modell kommt mit Alpha-Mischung: im Spiel deckend (sonst Löcher/halb durchsichtig)
				var sm := mm.surface_get_material(si)
				if sm is BaseMaterial3D:
					sm = sm.duplicate()
					sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					sm.cull_mode = BaseMaterial3D.CULL_DISABLED   # vereinfachtes Modell hat umgedrehte Dreiecke: von nah sonst Löcher
					mm.surface_set_material(si, sm)
			var ab := mm.get_aabb()
			models.append([mm, 1.0 / maxf(ab.size.y, 0.01), Vector3(-ab.get_center().x, -ab.position.y, -ab.get_center().z), []])
	var holder := Node3D.new()
	holder.name = "Cacti"
	add_child(holder)
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 2.6
	for z in range(-HALF + 6, HALF - 6, 3):
		for x in range(-HALF + 6, HALF - 6, 3):
			var cx := x + int(_hash01(x, 91, z) * 3.0)
			var cz := z + int(_hash01(x, 92, z) * 3.0)
			if biome(cx, cz) != BIOME_DESERT or _hash01(cx, 93, cz) > 0.07:
				continue
			if taken.has(Vector2i(cx, cz)) or not is_grass(cx, cz) or _near_water(cx, cz, 2) or _near_ruin(cx, cz, 6) or _near_site(cx, cz):
				continue
			var y := top_y(cx + 0.5, cz + 0.5)
			var hgt := 1.6 + _hash01(cx, 94, cz) * 1.6
			var rot := _hash01(cx, 95, cz) * TAU
			var base := Transform3D(Basis(Vector3.UP, rot), Vector3(cx + 0.5, y, cz + 0.5))
			if not models.is_empty():   # echtes Modell: eine von zwei Formen, verschieden hoch
				var md: Array = models[int(_hash01(cx, 97, cz) * models.size()) % models.size()]
				var k: float = md[1] * hgt
				md[3].append(base * Transform3D(Basis().scaled(Vector3.ONE * k), md[2] * k - Vector3(0, 0.05, 0)))
			else:
				parts.trunk.append(base * Transform3D(Basis().scaled(Vector3(1, hgt, 1)), Vector3(0, hgt * 0.5, 0)))
			for side in [-1.0, 1.0]:   # Arme: kurz waagrecht, dann nach oben (nur Ersatzgrafik)
				if not models.is_empty() or _hash01(cx, 96 + int(side), cz) < 0.35:
					continue
				var ay := hgt * (0.35 + 0.3 * _hash01(cx, 98 + int(side), cz))
				parts.arm.append(base * Transform3D(Basis(Vector3.FORWARD, PI / 2).scaled(Vector3(0.5, 0.75, 0.75)), Vector3(side * 0.3, ay, 0)))
				var uh := 0.5 + 0.5 * _hash01(cx, 99 + int(side), cz)
				parts.up.append(base * Transform3D(Basis().scaled(Vector3(0.75, uh, 0.75)), Vector3(side * 0.58, ay + uh * 0.5 - 0.05, 0)))
			var body := StaticBody3D.new()
			body.add_to_group("cacti")   # stachelig: Berühren tut weh (player.gd)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.position.y = 1.3
			body.add_child(cs)
			holder.add_child(body)
			body.global_position = Vector3(cx + 0.5, y, cz + 0.5)
			taken[Vector2i(cx, cz)] = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.32, 0.13)
	mat.roughness = 0.85
	for k in parts:
		if parts[k].is_empty():
			continue
		var cy := CylinderMesh.new()
		cy.top_radius = 0.24
		cy.bottom_radius = 0.27
		cy.height = 1.0
		cy.radial_segments = 8
		cy.rings = 1
		cy.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cy
		mm.instance_count = parts[k].size()
		for i in parts[k].size():
			mm.set_instance_transform(i, parts[k][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		holder.add_child(mmi)
	for md in models:
		if md[3].is_empty():
			continue
		# Modelle in 24-m-Feldern: jedes Feld wird für sich weggelassen, wenn es außer Sicht ist.
		var chunks := {}
		for xf in md[3]:
			var key := Vector2i(floori(xf.origin.x / 24.0), floori(xf.origin.z / 24.0))
			if not chunks.has(key):
				chunks[key] = []
			chunks[key].append(xf)
		for key in chunks:
			var list: Array = chunks[key]
			var org := Vector3(key.x * 24.0 + 12.0, 0.0, key.y * 24.0 + 12.0)   # Knoten in die Feldmitte: Sichtweite zählt ab dort
			var mmm := MultiMesh.new()
			mmm.transform_format = MultiMesh.TRANSFORM_3D
			mmm.mesh = md[0]
			mmm.instance_count = list.size()
			for i in list.size():
				mmm.set_instance_transform(i, list[i].translated(-org))
			var mi := MultiMeshInstance3D.new()
			mi.position = org
			mi.multimesh = mmm
			mi.visibility_range_end = 280.0   # echte Modelle bis weit weg (Fernbilder sahen halb durchsichtig aus)
			holder.add_child(mi)
		cacti_count += md[3].size()
	cacti_count += parts.trunk.size()


var cacti_count := 0
var palm_count := 0


func palm_mesh() -> Mesh:
	var mesh := _glb_mesh("res://assets/models/palm.glb")
	if mesh == null:
		return null
	for si in mesh.get_surface_count():   # Wedel: Fiedern ausgestanzt, von beiden Seiten sichtbar, Sonne scheint durch
		var fm := mesh.surface_get_material(si) as BaseMaterial3D
		if fm and fm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			fm.alpha_scissor_threshold = 0.35
			fm.cull_mode = BaseMaterial3D.CULL_DISABLED
			fm.backlight_enabled = true
			fm.backlight = Color(0.25, 0.3, 0.1)
	return mesh


## Oase: Palmen in lockeren Gruppen rund um die Wüstenseen. Feste Plätze aus dem Hash, kein Welt-Zufall.
func _make_palms(taken: Dictionary, built: Array) -> void:
	var mesh := palm_mesh()
	if mesh == null:
		return
	var shape := CylinderShape3D.new()
	shape.radius = 0.28
	shape.height = 5.0
	for l in lakes:
		if l.get("frozen", false) or biome_amount(l.center.x, l.center.y, BIOME_DESERT) < 0.5:
			continue
		var at := Vector3(l.center.x, l.h, l.center.y)
		var list: Array[Transform3D] = []
		var rr := ceili(l.r * LAKE_WOB) + 7
		for z in range(floori(l.center.y) - rr, floori(l.center.y) + rr + 1):
			for x in range(floori(l.center.x) - rr, floori(l.center.x) + rr + 1):
				var ld: float = lake_d(l, x + 0.5, z + 0.5) - l.r
				# Büschel: Zellen von 7 m mit viel oder wenig Palmen; am Ufer dichter als weiter weg
				var thick := 0.03 + 0.2 * _hash01(floori(x / 7.0), 101, floori(z / 7.0))
				if ld < 1.4 or ld > 7.0 or _hash01(x, 102, z) > thick * (1.0 - ld / 9.0):
					continue
				if not is_grass(x, z) or _near_ruin(x, z, 6) or _near_site(x, z, false) or road_cells.has(Vector2i(x, z)):
					continue
				if range(-1, 2).any(func(a): return range(-1, 2).any(func(b): return taken.has(Vector2i(x + a, z + b)))):
					continue
				if built.any(func(s): return Vector2(s.cell.x - x, s.cell.z - z).length() < 4.0):
					continue   # Spielstand von früher: nicht in Bauten hinein
				taken[Vector2i(x, z)] = true
				var pos := Vector3(x + 0.5, top_y(x + 0.5, z + 0.5), z + 0.5)
				var to_lake := atan2(at.x - pos.x, at.z - pos.z)
				var b := Basis(Vector3.UP, _hash01(x, 103, z) * TAU).scaled(Vector3.ONE * (0.75 + 0.5 * _hash01(x, 104, z)))
				b = Basis(Vector3(cos(to_lake), 0, -sin(to_lake)), 0.16 * _hash01(x, 105, z)) * b   # neigt sich leicht zum Wasser
				list.append(Transform3D(b, pos - at - Vector3(0, 0.08, 0)))
				var body := StaticBody3D.new()
				body.add_to_group("palms")
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.position.y = 2.5
				body.add_child(cs)
				add_child(body)
				body.global_position = pos
		if list.is_empty():
			continue
		palm_count += list.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Palms"
		mi.multimesh = mm
		mi.position = at
		mi.visibility_range_end = 280.0
		add_child(mi)


func biome_edge(x: float, z: float) -> float:
	return z + 25.0 * sin(x * 0.031) + 15.0 * sin(x * 0.077 + 1.3)


## Biomkarte (2 m je Pixel): R = Schnee, G = Wüste (0..1, weich). Die Grenze franst aus:
## große Rauschbuchten, dazu Schneeinseln vor der Schneegrenze und Sandflecken vor der Wüste.
const BIOME_RES := 2
var _biome_snow := PackedFloat32Array()
var _biome_sand := PackedFloat32Array()
var _biome_n := 0
var _biome_e := PackedFloat32Array()    # Grenzkoordinate je Pixel (für die wandernden Jahreszeit-Grenzen)
var _biome_pn := PackedFloat32Array()
var biome_tex: ImageTexture


func _build_biomes() -> void:
	_biome_n = SIZE / BIOME_RES
	_biome_snow.resize(_biome_n * _biome_n)
	_biome_sand.resize(_biome_n * _biome_n)
	_biome_e.resize(_biome_n * _biome_n)
	_biome_pn.resize(_biome_n * _biome_n)
	var big := FastNoiseLite.new()
	big.seed = world_seed + 9101
	big.frequency = 0.008
	big.fractal_octaves = 3
	var patch := FastNoiseLite.new()
	patch.seed = world_seed + 9102
	patch.frequency = 0.045
	patch.fractal_octaves = 3
	var img := Image.create(_biome_n, _biome_n, false, Image.FORMAT_RGBA8)
	for j in _biome_n:
		for i in _biome_n:
			var x := (i + 0.5) * BIOME_RES - HALF
			var z := (j + 0.5) * BIOME_RES - HALF
			var e := biome_edge(x, z) + big.get_noise_2d(x, z) * 45.0
			if river and z > 20.0:   # Nordufer Wiese, Südufer Wüste
				var rx := clampi(floori(x) + HALF, 0, SIZE - 1)
				e = lerpf(e, SAND_LINE + (z - river_z[rx]) * river_cos[rx] * 2.2, smoothstep(20.0, 110.0, z))
			var pn := patch.get_noise_2d(x, z)
			# Übergangszone ~45 m: dort entscheiden Flecken, je näher an der Grenze desto mehr
			var sn := clampf((SNOW_LINE - e) / 45.0 + 0.5 + pn * 0.9, 0.0, 1.0)
			var sa := clampf((e - SAND_LINE) / 45.0 + 0.5 + pn * 0.9, 0.0, 1.0)
			sn = smoothstep(0.35, 0.65, sn)
			sa = smoothstep(0.35, 0.65, sa)
			_biome_snow[i + j * _biome_n] = sn
			_biome_sand[i + j * _biome_n] = sa
			# B/A: Grenzkoordinate und Flecken, auf 8 Bit gerundet (der Shader rechnet damit die Jahreszeit-Grenzen)
			var eb := roundf(clampf((e + 512.0) / 1024.0, 0.0, 1.0) * 255.0)
			var pb := roundf(clampf(pn * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			_biome_e[i + j * _biome_n] = eb / 255.0 * 1024.0 - 512.0
			_biome_pn[i + j * _biome_n] = pb / 255.0 * 2.0 - 1.0
			img.set_pixel(i, j, Color(sn, sa, eb / 255.0, pb / 255.0))
	biome_tex = ImageTexture.create_from_image(img)


## Sand bzw. Schnee rund um einen Platz ausbreiten, mit fransigem Rand (Lager am Rand ihres Landstrichs stehen sonst halb auf der Wiese).
func spread_biome(at: Vector2i, r: float, kind: int) -> void:
	if _biome_n == 0:
		_build_biomes()
	var img := biome_tex.get_image()
	for j in range(maxi(int((at.y - r + HALF) / BIOME_RES), 0), mini(int((at.y + r + HALF) / BIOME_RES) + 1, _biome_n)):
		for i in range(maxi(int((at.x - r + HALF) / BIOME_RES), 0), mini(int((at.x + r + HALF) / BIOME_RES) + 1, _biome_n)):
			var k := i + j * _biome_n
			var d := Vector2((i + 0.5) * BIOME_RES - HALF - at.x, (j + 0.5) * BIOME_RES - HALF - at.y).length()
			var on := smoothstep(r, r - 9.0, d - _biome_pn[k] * 10.0 + 3.0)
			_biome_snow[k] = maxf(_biome_snow[k], on) if kind == BIOME_SNOW else minf(_biome_snow[k], 1.0 - on)
			_biome_sand[k] = maxf(_biome_sand[k], on) if kind == BIOME_DESERT else minf(_biome_sand[k], 1.0 - on)
			var c := img.get_pixel(i, j)
			img.set_pixel(i, j, Color(_biome_snow[k], _biome_sand[k], c.b, c.a))
	biome_tex.update(img)


## 0..1: wie sehr hier Schnee (Art BIOME_SNOW) bzw. Wüste liegt.
func biome_amount(x: float, z: float, kind: int) -> float:
	if _biome_n == 0:
		_build_biomes()
	var i := clampi(int((x + HALF) / BIOME_RES), 0, _biome_n - 1)
	var j := clampi(int((z + HALF) / BIOME_RES), 0, _biome_n - 1)
	return _biome_snow[i + j * _biome_n] if kind == BIOME_SNOW else _biome_sand[i + j * _biome_n]


func biome(x: float, z: float) -> int:
	if biome_amount(x, z, BIOME_SNOW) > 0.5:
		return BIOME_SNOW
	if biome_amount(x, z, BIOME_DESERT) > 0.5:
		return BIOME_DESERT
	return BIOME_MEADOW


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
	if id == "stone_block":   # gesetzter Steinblock: eigene Textur (behauene Quader)
		side = Tex.CUT_STONE
		top = Tex.CUT_STONE
		bottom = Tex.CUT_STONE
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
						# Blätterbüschel: runde Tupfen in mehreren Grüntönen, Licht oben links, dunkle Lücken
						var lx := fposmod(px + (py / 4) * 2.0, 4.0) - 1.5
						var ly := fposmod(py, 4.0) - 1.5
						var lb := Vector2(lx, ly).length()
						var shade := float((px / 4 * 3 + py / 4 * 5) % 4) * 0.07
						c = C_LEAF.lightened(0.22 - shade).darkened(n * 0.18 + lb * 0.12)
						if lx < -0.4 and ly < -0.4:
							c = c.lightened(0.18)   # Glanz auf dem Blatt
						if lb > 2.0 or n > 0.9:
							c = C_LEAF.darkened(0.55 + n * 0.1)   # Lücken zwischen den Blättern
						elif n < 0.05:
							c = Color(0.45, 0.62, 0.25)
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
						# Eichenrinde: senkrechte, leicht wellige Furchen zwischen rauen Platten
						var wob := int(round(sin(py * 0.9 + px * 0.5) * 0.8))
						var fur := (px + wob) % 5
						c = C_BARK.lightened(0.14).darkened(n * 0.16 + float(py / 3 % 2) * 0.04)
						if fur == 0:
							c = C_BARK.darkened(0.5)
						elif fur == 1:
							c = C_BARK.darkened(0.18)
						elif fur == 3 and n > 0.6:
							c = C_BARK.lightened(0.3)   # helle Kante der Platte
						if n > 0.96:
							c = Color(0.3, 0.38, 0.18)   # etwas Moos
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
					Tex.BIRCH_BARK:
						# Birke: warmweiße Rinde mit wenigen schwarzen Querstrichen (Lentizellen)
						c = Color(0.94, 0.9, 0.8).darkened(n * 0.06)
						var dash := (px + py * 7) % 11
						if py % 6 == 2 and dash < 4:
							c = Color(0.16, 0.14, 0.12)
						elif py % 6 == 3 and dash > 0 and dash < 3:
							c = Color(0.45, 0.42, 0.38)   # weicher Rand unter dem Strich
						elif py % 6 == 5 and (px * 3 + py) % 13 == 0:
							c = Color(0.22, 0.2, 0.18)
					Tex.NEEDLES:
						# Fichte: dunkle blaugrüne Nadeln, schräge Striche
						var nd := (px + py) % 3 == 0 or (px - py + 16) % 4 == 0
						c = Color(0.12, 0.3, 0.2).darkened(n * 0.25)
						if nd:
							c = Color(0.2, 0.42, 0.28).darkened(n * 0.2)
						if n > 0.9:
							c = Color(0.06, 0.14, 0.1)
						elif n < 0.05:
							c = Color(0.3, 0.5, 0.32)
					Tex.CUT_STONE:
						# gesetzter Steinblock (vom Spieler gebaut): glatt behauene, hellere Quader mit Kante und
						# Eisenklammern – sieht anders aus als gewachsener Fels, den man abbauen kann
						var row := py / 8
						var jx := (px + row * 8) % 16
						c = Color(0.66, 0.64, 0.6).darkened(n * 0.08 + 0.04 * row)
						if py % 8 == 7 or jx == 15:
							c = Color(0.3, 0.29, 0.28)   # Fuge
						elif py % 8 == 0 or jx == 0:
							c = Color(0.78, 0.76, 0.72)   # Licht auf der Kante
						elif py % 8 == 6 or jx == 14:
							c = Color(0.5, 0.48, 0.45)   # Schatten auf der Kante
						elif (jx == 7 or jx == 8) and py % 8 == 3:
							c = Color(0.28, 0.27, 0.3)   # Eisenklammer
					Tex.MOSS:
						# Moospolster: weiche dunkelgrüne Kissen mit hellen Spitzen (feuchter Boden, Waldrand)
						var cush := 0.5 + 0.5 * sin(px * 1.3 + sin(py * 0.7) * 2.0) * sin(py * 1.1 + px * 0.3)
						c = Color(0.16, 0.3, 0.14).darkened(n * 0.2 + (1.0 - cush) * 0.25)
						if n > 0.94:
							c = Color(0.34, 0.5, 0.22)
						elif n < 0.08:
							c = Color(0.1, 0.17, 0.08)
					Tex.LEAF_LITTER:
						# Laubstreu: braune, ockerfarbene und gelbe Blätter auf dunkler Walderde
						c = _dirt_px(n, px, py).darkened(0.25)
						var lf := (px / 3 * 5 + py / 3 * 7 + int(n * 3.0)) % 6
						if lf < 4 and (px + py * 2) % 3 != 0:
							c = [Color(0.6, 0.34, 0.13), Color(0.72, 0.52, 0.2), Color(0.46, 0.27, 0.11), Color(0.56, 0.5, 0.22)][lf].darkened(n * 0.2)
						if n > 0.96:
							c = Color(0.3, 0.42, 0.18)   # ein Grashalm dazwischen
					Tex.PATH:
						# Trampelpfad: festgetretene helle Erde mit Kieseln und feinen Spuren
						c = Color(0.56, 0.46, 0.33).darkened(n * 0.16)
						if py % 7 == 3 and n > 0.3:
							c = c.darkened(0.12)   # Fußspur
						if n > 0.92:
							c = Color(0.66, 0.63, 0.58)   # Kiesel
						elif n < 0.06:
							c = Color(0.36, 0.3, 0.22)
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
## skip: verdeckte Seiten weglassen (Bits: 1 oben, 2 unten, 4 +X, 8 -X, 16 +Z, 32 -Z).
func _cube(st: SurfaceTool, p: Vector3, col: Color, s := 1.0, tex := Tex.PLAIN, top_tex := -1, skip := 0) -> void:
	var o := p + Vector3.ONE * (1.0 - s) * 0.5
	var a := o
	var b := o + Vector3(s, 0, 0)
	var c := o + Vector3(s, 0, s)
	var d := o + Vector3(0, 0, s)
	var up := Vector3(0, s, 0)
	if not skip & 1:
		_quad(st, a + up, b + up, c + up, d + up, Vector3.UP, col, tex if top_tex < 0 else top_tex)
	if not skip & 2:
		_quad(st, a, d, c, b, Vector3.DOWN, col.darkened(0.3), tex)
	if not skip & 4:
		_quad(st, b, b + up, c + up, c, Vector3.RIGHT, col.darkened(0.1), tex)
	if not skip & 8:
		_quad(st, d, d + up, a + up, a, Vector3.LEFT, col.darkened(0.1), tex)
	if not skip & 16:
		_quad(st, c, c + up, d + up, d, Vector3.BACK, col.darkened(0.15), tex)
	if not skip & 32:
		_quad(st, a, a + up, b + up, b, Vector3.FORWARD, col.darkened(0.15), tex)


const _NB := [[Vector3i.UP, 1], [Vector3i.DOWN, 2], [Vector3i.RIGHT, 4], [Vector3i.LEFT, 8], [Vector3i.BACK, 16], [Vector3i.FORWARD, 32]]


## Welche Seiten einer Zelle an eine belegte Nachbarzelle stoßen (die sieht man nie).
static func _hidden_sides(cells: Dictionary, c: Vector3i) -> int:
	var m := 0
	for nb in _NB:
		if cells.has(c + nb[0]):
			m |= nb[1]
	return m


## Liegt der Punkt in einem See (mit Ufer) oder an einer Höhle?
## Abstand zum nächsten Steinbruch (INF ohne).
func quarry_d(x: float, z: float) -> float:
	var best := INF
	for q in quarries:
		best = minf(best, Vector2(q.center).distance_to(Vector2(x, z)))
	return best


## Ring rund um den Steinbruch: beginnt unter dem Fuß des Felsrands und läuft flach in den Boden aus. Er deckt die graue
## Platte am Modellrand zu. Das Geländematerial malt ihn wie den Boden daneben (Weltkoordinaten), man sieht keinen Übergang.
## faces in Metern um die Modellmitte.
func _quarry_bank(faces: PackedVector3Array) -> ArrayMesh:
	const SEG := 180
	var ground := QUARRY_RIM * QUARRY_S
	var foot := PackedFloat32Array()   # je Richtung: so weit außen ragt der Fels noch aus dem Boden
	foot.resize(SEG)
	for i in range(0, faces.size(), 3):
		if maxf(faces[i].y, maxf(faces[i + 1].y, faces[i + 2].y)) < ground:
			continue
		for k in 3:
			var a := faces[i + k]
			var b := faces[i + (k + 1) % 3]
			if maxf(a.y, b.y) < ground or maxf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length()) < QUARRY_S * 0.8:
				continue
			for s in 5:   # auch auf den Kanten, sonst bleiben Richtungen leer
				var p := a.lerp(b, s / 4.0)
				if p.y > ground + 0.06:
					var j := posmod(roundi(atan2(p.z, p.x) / TAU * SEG), SEG)
					foot[j] = maxf(foot[j], Vector2(p.x, p.z).length())
	var rock := PackedFloat32Array()   # 1 = Fels in dieser Richtung, 0 = offene Einfahrt: dort taucht die Böschung unter den Boden
	for j in SEG:
		rock.append(1.0 if foot[j] > 0.0 else 0.0)
	for j in SEG:
		var o := 1
		while rock[j] == 0.0 and foot[j] == 0.0 and o < SEG / 2:
			foot[j] = maxf(foot[posmod(j - o, SEG)] * rock[posmod(j - o, SEG)], foot[(j + o) % SEG] * rock[(j + o) % SEG])
			o += 1
	var ring := func(j: int, k: int) -> Vector3:
		var r := 0.0
		var w := 1.0
		for d in range(-2, 3):   # geglättet
			r += foot[posmod(j + d, SEG)] / 5.0
			w = minf(w, rock[posmod(j + d, SEG)])
		var t: float = [0.0, 0.0, 0.3, 0.65, 1.0][k]
		r += -0.9 if k == 0 else t * (2.3 + 0.45 * sin(j * TAU * 6.0 / SEG) + 0.3 * sin(j * TAU * 17.0 / SEG + 1.0))
		var a := (j % SEG) * TAU / SEG
		return Vector3(cos(a) * r, lerpf(ground - 0.1 + 0.4 * w, ground - 0.1, smoothstep(0.0, 1.0, t)), sin(a) * r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in SEG:
		for k in 4:
			var a: Vector3 = ring.call(j, k)
			var b: Vector3 = ring.call(j + 1, k)
			var c: Vector3 = ring.call(j + 1, k + 1)
			var d: Vector3 = ring.call(j, k + 1)
			for p in [a, c, b, a, d, c]:
				st.set_uv(Vector2((Tex.GRASS_TOP + 0.5) / TILES, 0.5))
				st.set_color(Color.WHITE)
				st.add_vertex(p)
	st.index()
	st.generate_normals()
	return st.commit()


## Steinbruch: Modell mit Kollision (Treppen begehbar), Grube mit unerschöpflichen Steinen in der Mitte,
## ringsum festgetretener, erdiger Boden als Übergang zum Gelände.
func _make_quarries() -> void:
	if quarries.is_empty():
		return
	var mesh := _glb_mesh(QUARRY_MODEL)
	if mesh == null:
		return
	var faces := mesh.get_faces()
	for i in faces.size():
		faces[i] *= QUARRY_S
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var mat := _block_material()
	var rock_look: Array[ShaderMaterial] = []
	for i in mesh.get_surface_count():
		rock_look.append(_rock_shader(mesh.surface_get_material(i), {"grain": 1.7, "moss": 0.8 if i == 0 else 0.0, "foot": QUARRY_PIT * QUARRY_S, "damp_h": 1.3 if i == 0 else 0.3}))
	var bank_mesh := _quarry_bank(faces)
	var bank_shape := bank_mesh.create_trimesh_shape()
	for qi in quarries.size():
		var q: Dictionary = quarries[qi]
		var oy: float = q.h - QUARRY_RIM * QUARRY_S
		var body := StaticBody3D.new()
		body.name = "Quarry%d" % (qi + 1)
		body.position = Vector3(q.center.x, oy, q.center.y)
		body.rotation.y = floorf(_hash01(q.center.x, 41, q.center.y) * 4.0) * PI * 0.5   # Vierteldrehung: Quadrat passt aufs Raster
		add_child(body)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.scale = Vector3.ONE * QUARRY_S
		for i in rock_look.size():
			mi.set_surface_override_material(i, rock_look[i])
		var bx: Array[Transform3D] = []
		var br := RandomNumberGenerator.new()
		br.seed = qi + 77
		for b in QUARRY_SHRUBS:
			bx.append(Transform3D(Basis(Vector3.UP, br.randf() * TAU).scaled(Vector3.ONE * b[3]), Vector3(b[0], b[1], b[2]) * QUARRY_S - Vector3(0, 0.08, 0)))
		var white: Array[Color] = []
		white.resize(bx.size())
		white.fill(Color.WHITE)
		var shrubs := _add_multimesh(_undergrowth()[2], bx, white, Vector3.ZERO, {"shrub": true})
		shrubs.reparent(body, false)
		shrubs.visibility_range_end = 120.0
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		var bank := MeshInstance3D.new()   # Böschung aus Gelände um den Rand: keine Kante, kein Blick unter das Modell
		bank.mesh = bank_mesh
		bank.material_override = _terrain_material()
		body.add_child(bank)
		var bs := CollisionShape3D.new()
		bs.shape = bank_shape
		body.add_child(bs)
		var fy := oy + QUARRY_PIT * QUARRY_S
		for li in 5:   # Steinquelle wie früher in der Steinhöhle: nie leer
			var a := li * TAU / 5.0 + body.rotation.y
			var o := Vector2.from_angle(a) * (0.0 if li == 0 else 0.85)   # dicht beisammen: in Lücken blieben Arbeiter stecken
			var vein := _rock_lump(mat, Vector3(q.center.x + o.x, fy, q.center.y + o.y), 0.9 if li == 0 else 0.62, "stone", li * 1.7)
			vein.endless = true
			vein.hp = 1000
			vein.set_meta("quarry", qi)
		for dz in range(-20, 20):
			for dx in range(-20, 20):
				var c := Vector2i(q.center.x + dx, q.center.y + dz)
				var qm := _quarry_mark(q, c.x, c.y)
				# festgetretener Boden nur noch dicht am Rand, ausgefranst; dahinter wächst Gras
				var v: float = {"o": 0.8, "1": 0.55, "2": 0.25}.get(qm, 0.0)
				if qm != "o" and v > 0.0:
					v = snappedf(clampf(v + (_hash01(c.x, 43, c.y) - 0.5) * 0.3, 0.0, 0.85), 0.01)
				if v > 0.0:
					var arr: Array = pad_g.get(c, [])
					arr.append(v)
					pad_g[c] = arr
					_wear_pixel(c)
	if splat_tex != null:
		splat_tex.update(splat_img)
		_wear_dirty = false


func _near_site(x: float, z: float, with_water := true) -> bool:
	if road_cells.has(Vector2i(floori(x), floori(z))):
		return true   # Karawanenstraße
	if quarry_d(x, z) < QUARRY_S * 1.4 + 2.0:
		return true   # Steinbruch
	for m in mines:
		if m.zone.has(Vector2i(floori(x), floori(z))):
			return true
	for l in lakes:
		if (with_water or l.get("frozen", false)) and lake_d(l, x, z) < l.r + 4:
			return true
	for c in caves:
		if maxf(absf(x - c.center.x), absf(z - c.center.y)) < castle_style(c).r + (20 if c.get("style", "") == "citadel" else 8):   # vor der Endburg freies Feld
			return true
	for c in camps:
		if maxf(absf(x - c.center.x), absf(z - c.center.y)) < CAMP_RING + 3:
			return true
	for p in pitch_spots:
		if Vector2(x - p.center.x, z - p.center.y).length() < 6:
			return true
	for lm in landmarks:   # Steinkreise, Brunnen, Pyramiden und Gräber bleiben frei
		if Vector2(x - lm.center.x - 0.5, z - lm.center.y - 0.5).length() < lm.get("r", 6.0) + 1.5:
			return true
	if with_water and stream_cells.has(Vector2i(floori(x), floori(z))):
		return true
	for dg in dungeons:
		var l := _dg_local(dg, floori(x), floori(z))
		if l.x >= -DG_RAMP - 7 and l.x <= _dg_len(dg) + 6 and absi(l.y) <= _dg_hw(dg) + 7:
			return true
	return false



const DG_GRASS_ON_TOP := true   # false = wie früher: über dem ganzen Dungeon kein Gras
## Gras wächst bis dicht an Höhlen, Lager, Ruinen und Brunnen heran (nicht nur weit weg wie bei _near_site).
## Was auf Erde, Pfad oder Stein steht, blendet der Grasshader ohnehin aus.
func _grass_blocked(x: float, z: float) -> bool:
	var c := Vector2i(floori(x), floori(z))
	if stream_cells.has(c) or (coast_d(x, z) > HALF - SEA_BAND - 4 and h_at(c.x, c.y) <= 1):
		return true   # Bach, Strand und Meeresgrund
	if quarry_edge(c.x, c.y) < 1.0:
		return true   # Steinbruch: Gras bis an den Rand des Modells
	for m in mines:
		if m.cells.has(c) and not _mine_lid(m).has(c):
			return true   # offener Gang (Eingang); über der Decke wächst Gras
		if Vector2(m.start).distance_to(Vector2(c)) < 1.6:
			return true
	for l in lakes:
		if _lake_near(l, x, z, 1.0) and lake_d(l, x, z) < l.r + 1:
			return true
	for cv in caves:
		if maxf(absf(x - cv.center.x), absf(z - cv.center.y)) < castle_style(cv).r + 1:
			return true
	for cp in camps:
		if maxf(absf(x - cp.center.x), absf(z - cp.center.y)) < CAMP_RING:
			return true
	for pt in pitch_spots:
		if Vector2(x - pt.center.x, z - pt.center.y).length() < 4.5:
			return true
	for lm in landmarks:
		if Vector2(x - lm.center.x - 0.5, z - lm.center.y - 0.5).length() < lm.get("r", 6.0) - 2.0:
			return true
	for dg in dungeons:
		var l := _dg_local(dg, c.x, c.y)
		if l.x >= -DG_RAMP - 1 and l.x <= (1 if DG_GRASS_ON_TOP else _dg_len(dg) + 1) and absi(l.y) <= _dg_hw(dg) + 1:   # über dem Gewölbe wächst Gras, nur am Treppenabgang nicht
			return true
	return false


# ---------------------------------------------------------------- Seen
## Meer rund um die Welt: Küste fällt in den letzten SEA_BAND Zellen ab, draußen Meeresgrund und
## eine unsichtbare Grenze ein Stück vor der Küste (SEA_BORDER hinter dem Kartenrand).
const SEA_Y := 0.85
const SEA_BAND := 20.0   # ab hier kann Meer sein (der Strand läuft bei HALF-18 ins Wasser)
const SEA_FLOOR := -5.0
const SEA_BORDER := 60.0
## Abstand zur Küste wie bei einem Quadrat, aber mit runden Ecken (Radius ISLAND_ROUND): die Insel hat keine spitzen Ecken.
const ISLAND_ROUND := 110.0
const BAY := 14.0       # so weit greift das Meer höchstens ins Land
var bays := false       # Buchten und Landzungen statt gerader Küste


const River := preload("res://scripts/river.gd")
var river := false       # großer Fluss zwischen Wiese und Wüste (nur neue Welten), geplant in river.gd
var river_z := PackedFloat32Array()     # je Spalte x: Mitte, Schrägfaktor, halbe Breite
var river_cos := PackedFloat32Array()
var river_hw := PackedFloat32Array()


## Meter bis zum Wasser des großen Flusses (im Wasser negativ).
func river_out(x: float, z: float) -> float:
	var i := clampi(floori(x) + HALF, 0, SIZE - 1)
	return absf(z - river_z[i]) * river_cos[i] - river_hw[i]


## Wie nah am Meer: ab HALF - 18 liegt Wasser. Der große Fluss zählt als Meeresarm (sea_d: nur das offene Meer).
func coast_d(x: float, z: float) -> float:
	var d := sea_d(x, z)
	return maxf(d, HALF - 18.0 - river_out(x, z)) if river else d


func sea_d(x: float, z: float) -> float:
	var d := _coast_plain(x, z)
	if not bays or d < HALF - 80.0 or d > HALF + 4.0:
		return d
	var ph := fmod(world_seed * 0.0137, TAU)
	var b := 3.0 + 6.0 * sin(x * 0.029 + z * 0.025 + ph) + 4.5 * sin(x * 0.061 - z * 0.057 + ph * 2.0) + 2.2 * sin(x * 0.137 + z * 0.149 + ph * 3.0)
	return d + clampf(b, -8.0, BAY) * smoothstep(HALF - 80.0, HALF - 50.0, d) * (1.0 - smoothstep(HALF - 6.0, HALF + 4.0, d))


func _coast_plain(x: float, z: float) -> float:
	var k := HALF - ISLAND_ROUND
	var ax := absf(x)
	var az := absf(z)
	if ax > k and az > k:
		return k + Vector2(ax - k, az - k).length()
	return maxf(ax, az)


func _make_sea() -> void:
	var inner := HALF - SEA_BAND - BAY   # darunter liegt überall Land (>= 1), die Fläche verschwindet dort im Boden
	var outer := HALF + 900.0      # bis zum Horizont
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.0, 1.0, 0.0, 1.0))   # kein Uferschaum, keine Strömung; Kennung "Meer" für den Shader
	var k := HALF - ISLAND_ROUND   # runde Inselecken: dort liegt Meer auch innerhalb von inner
	var line := [-outer, -inner, -k, k, inner, outer]
	var line_z := line.duplicate()
	if river:   # feineres Gitter, wo er fließt: seine Zellen liegen genau an denen des Meeres an
		for t in range(-int(k), int(k) + 1, 6):
			line.append(float(t))
		for t in range(int(k), int(inner) + 1, 6):
			line.append_array([float(t), -float(t)])
		for t in range(int(River.LO) - 30, int(River.HI) + 31, 6):
			line_z.append(float(t))
		for l in [line, line_z]:
			l.sort()
			for t in range(l.size() - 1, 0, -1):
				if l[t] - l[t - 1] < 0.5 and not l[t] in [k, -k, inner, -inner]:
					l.remove_at(t)
				elif l[t] - l[t - 1] < 0.5:
					l.remove_at(t - 1)
	for i in line.size() - 1:   # ein gemeinsames Gitter: ungleiche Ecken an der Naht flimmerten als Punktlinie durchs Wasser
		for j in line_z.size() - 1:
			var mx: float = absf(line[i] + line[i + 1]) * 0.5
			var mz: float = (line_z[j] + line_z[j + 1]) * 0.5
			var open: bool = mx > inner or absf(mz) > inner or mx > k and absf(mz) > k
			if not open and not (river and river_out((line[i] + line[i + 1]) * 0.5, mz) < 9.0):
				continue
			for v in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var at := Vector3(line[i + v[0]], SEA_Y, line_z[j + v[1]])
				if river:   # im Fluss: Strömung statt Brandung (Farben wie _flow_col), an der Mündung geht es ineinander über
					var rv := absf(at.x) < inner - 1.0 and sea_d(at.x, at.z) < HALF - 24.0 and river_out(at.x, at.z) < 16.0
					var fl := River.flow(self, at.x, at.z)
					st.set_color(Color(0.3, fl.x * 0.5 + 0.5, fl.y * 0.5 + 0.5, 0.0) if rv else Color(0.0, 1.0, 0.0, 1.0))
				st.add_vertex(at)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Meeresgrund außerhalb der Karte (sandig) und die Grenze
	var fst := SurfaceTool.new()
	fst.begin(Mesh.PRIMITIVE_TRIANGLES)
	# außerhalb der Karte fällt der Grund schräg ab (nur zu sehen, die Grenze bleibt), weiter draußen flach und tief
	var floor_y := func(x: float, z: float) -> float:
		var d := maxf(absf(x), absf(z)) - HALF
		return SEA_FLOOR - minf(maxf(d, 0.0) * 0.22, 45.0)
	const FS := 16.0
	var fn := ceili(outer / FS)
	for iz in range(-fn, fn):
		for ix in range(-fn, fn):
			var x0 := ix * FS
			var z0 := iz * FS
			if x0 >= -HALF and x0 + FS <= HALF and z0 >= -HALF and z0 + FS <= HALF:
				continue   # unter der Karte liegt das Gelände
			for v in [Vector2(x0, z0), Vector2(x0 + FS, z0), Vector2(x0 + FS, z0 + FS), Vector2(x0, z0), Vector2(x0 + FS, z0 + FS), Vector2(x0, z0 + FS)]:
				fst.add_vertex(Vector3(v.x, floor_y.call(v.x, v.y), v.y))
	fst.generate_normals()
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = fst.commit()
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.62, 0.56, 0.4)
	floor_mi.material_override = fm
	add_child(floor_mi)
	var body := StaticBody3D.new()
	body.name = "SeaBounds"
	add_child(body)
	var lim := HALF + SEA_BORDER
	var box := func(c: Vector3, size: Vector3) -> void:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = c
		body.add_child(cs)
	var span := 2.0 * lim + 4.0
	var w := lim - HALF + 2.0   # Grund draußen: nur der Rahmen um die Karte (innen reichen Höhlen tiefer)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var fz := Vector3(w, 2.0, span) if d.x != 0 else Vector3(span, 2.0, w)
		box.call(d * (HALF + w * 0.5) + Vector3(0, SEA_FLOOR - 1.0, 0), fz)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:   # Grenze, ein Stück draußen im Meer
		var sz := Vector3(2.0, 80.0, span) if d.x != 0 else Vector3(span, 80.0, 2.0)
		box.call(d * (lim + 1.0) + Vector3(0, 30.0, 0), sz)


func _make_lakes() -> void:
	water_mat = ShaderMaterial.new()   # Wellen, Lichtreflexe, Uferschaum (shaders/water.gdshader)
	water_mat.shader = preload("res://shaders/water.gdshader")
	water_mat.set_shader_parameter("world_half", float(HALF))   # Wintereis nicht in der Wüste (Biomkarte)
	water_mat.set_shader_parameter("world_size", float(SIZE))
	if _biome_n == 0:
		_build_biomes()
	water_mat.set_shader_parameter("biome_map", biome_tex)
	water_mat.set_shader_parameter("mirror", 1.0 if Game.gfx_quality() == 2 else 0.0)
	for l in lakes:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var y: float = l.h - WATER_DROP
		var rr := ceili(l.r * LAKE_WOB) + 2
		for z in range(floori(l.center.y) - rr, floori(l.center.y) + rr + 1):
			for x in range(floori(l.center.x) - rr, floori(l.center.x) + rr + 1):
				var dl := lake_d(l, x + 0.5, z + 0.5)
				var edge := clampf((dl - (l.r - 1.6)) / 1.6, 0.0, 1.0)   # rot = Ufernähe (Schaum)
				var sc := Vector2i(x, z)
				if dl < l.r + 2.5 and _is_mouth(sc, l):
					pass   # Mündung auf Seehöhe: hier zeichnet allein der See – eine Fläche, eine Uferlinie
				elif stream_cells.has(sc):
					continue   # Bachzelle: dort zeichnet der Bach das Wasser
				elif dl >= l.r and _near_stream(sc):
					continue   # Bachufer außerhalb des Sees: zeichnet der Bach (sonst doppelt, heller Zickzackrand)
				var lc := PackedColorArray([_lake_col_at(l, x, z), _lake_col_at(l, x + 1, z), _lake_col_at(l, x + 1, z + 1), _lake_col_at(l, x, z + 1)])
				if dl < l.r:
					_clip_water4(st, x, z, PackedFloat32Array([-99, -99, -99, -99]), PackedFloat32Array([y, y, y, y]), Color(edge, edge, edge), lc)
				elif dl < l.r + 2.5:
					# Uferring: Wasserfläche genau bis zur Höhenlinie des glatten Geländes zuschneiden –
					# die Uferlinie ist dann rund und folgt dem Hang statt den Rasterkanten
					var gc := cell_corners(x, z)
					var wy := PackedFloat32Array([y, y, y, y])
					for k in 4:   # Außenkante des Rings unter dem Boden (keine schwebende Platte)
						for o in [Vector2(0.5, 0.5), Vector2(-0.5, 0.5), Vector2(0.5, -0.5), Vector2(-0.5, -0.5)]:
							var g: Vector2 = Vector2(x, z) + Vector2(_CORNERS[k]) + o
							if lake_d(l, g.x, g.y) >= l.r + 2.5 and not _by_stream(Vector2i(x, z) + _CORNERS[k]):
								wy[k] = minf(y, gc[k] - 0.03)
					_clip_water4(st, x, z, gc, wy, Color(edge, edge, edge), lc)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = water_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if l.get("frozen", false):   # Eis: hell, glatt, man kann darüber laufen
			mi.material_override = _ice_material()
			mi.position.y = 0.1
			var ib := StaticBody3D.new()
			var ics := CollisionShape3D.new()
			ics.shape = mi.mesh.create_trimesh_shape()
			ib.add_child(ics)
			mi.add_child(ib)
		else:
			_make_fish(l)
			if biome(l.center.x, l.center.y) != BIOME_DESERT:
				l["mi_w"] = mi   # friert im Winter zu (_freeze_lakes)


var _ice_mat: StandardMaterial3D
var _ice_smat: ShaderMaterial


## Eis mit Rissen und Glitzern (shaders/ice.gdshader).
func _ice_material() -> ShaderMaterial:
	if _ice_smat == null:
		_ice_smat = ShaderMaterial.new()
		_ice_smat.shader = preload("res://shaders/ice.gdshader")
	return _ice_smat


## Altes Eis (ohne Shader): bleibt als Rückfall erhalten.
func _ice_material_old() -> StandardMaterial3D:
	if _ice_mat == null:
		_ice_mat = StandardMaterial3D.new()
		_ice_mat.albedo_color = Color(0.78, 0.88, 0.95)
		_ice_mat.roughness = 0.12
		_ice_mat.metallic_specular = 0.8
		var nt := NoiseTexture2D.new()   # Risse und Schlieren im Eis
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.05
		nt.noise = n
		nt.seamless = true
		nt.width = 256
		nt.height = 256
		_ice_mat.albedo_texture = nt
		_ice_mat.uv1_triplanar = true
		_ice_mat.uv1_world_triplanar = true
		_ice_mat.uv1_scale = Vector3(0.15, 0.15, 0.15)
	return _ice_mat


func _near_ruin(x: float, z: float, r: float) -> bool:
	for ru in ruins:
		if Vector2(x - ru.center.x, z - ru.center.y).length() < r:
			return true
	return false


# ---------------------------------------------------------------- Bäume & Felsen
## Vegetation: > FOREST = dichter Wald, < MEADOW = offene Wiese, dazwischen vereinzelte Bäume.
const FOREST := 0.2
const MEADOW := -0.12


## Baummodelle aus Blender (Sapling): Eiche, Birke, Fichte, Buche je 2 Varianten. Laub mit Alpha-Maske, beidseitig.
const TREE_NAMES := ["oak", "birch", "spruce", "beech"]
var _tree_models := {}

# ---------------------------------------------------------------- ferne Bäume als Bild (Impostor)
## Jede Baumart wird einmal von der Seite gerendert; ab IMP_NEAR zeigt ein MultiMesh das Bild (ein Zeichenaufruf je Art)
## statt tausender Einzelmodelle – so reichen Bäume bis zur vollen Sichtweite.
const IMP_NEAR := 60.0
const IMP_TEX_W := 384
var _imp := {}       # Mesh -> {"mm": MultiMesh, "mat": ShaderMaterial, "base": Vector3}
var _imp_t := 0.0
var _imp_n := -1
var _imp_age := 0.0


func _imp_for(mesh: Mesh) -> Dictionary:
	if _imp.has(mesh):
		return _imp[mesh]
	var ab := mesh.get_aabb()
	var w := maxf(ab.size.x, ab.size.z)
	var h := ab.size.y
	var c := ab.get_center()
	var vp := _imp_view(mesh)
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	quad.center_offset = Vector3(0, h / 2.0, 0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/tree_impostor.gdshader")
	mat.set_shader_parameter("tex", vp.get_texture())
	mat.set_shader_parameter("near_d", IMP_NEAR)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	var d := {"mm": mm, "mat": mat, "base": Vector3(c.x, ab.position.y, c.z), "autumn": autumn_k}
	_imp[mesh] = d
	_imp_bake.call_deferred(vp, mat)
	return d


## Das Laub färbt sich im Herbst: die Bilder dann neu aufnehmen, sonst behalten ferne Bäume die Farbe der ersten Aufnahme.
## Höchstens eins je Takt (alle 2 s); das alte Bild bleibt, bis das neue fertig ist.
func _imp_season() -> void:
	for m in _imp:
		if absf(float(_imp[m].autumn) - autumn_k) > (0.08 if autumn_k > 0.01 and autumn_k < 0.99 else 0.005):
			_imp[m].autumn = autumn_k
			_imp_bake.call_deferred(_imp_view(m), _imp[m].mat)
			return


## Kleine eigene Szene, die den Baum einmal von der Seite aufnimmt.
func _imp_view(mesh: Mesh) -> SubViewport:
	var ab := mesh.get_aabb()
	var w := maxf(ab.size.x, ab.size.z)
	var h := ab.size.y
	var c := ab.get_center()
	var vp := SubViewport.new()
	vp.size = Vector2i(IMP_TEX_W, clampi(int(IMP_TEX_W * h / w), 64, 1024))
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = h
	cam.position = Vector3(c.x, c.y, ab.end.z + 5.0)
	cam.far = ab.size.z + 20.0
	vp.add_child(cam)
	var sl := DirectionalLight3D.new()
	sl.rotation = Vector3(-0.7, 0.5, 0.0)
	sl.light_energy = 1.1
	vp.add_child(sl)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_CLEAR_COLOR
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.75, 0.8, 0.85)
	we.environment.ambient_light_energy = 0.7
	vp.add_child(we)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.lod_bias = 100.0   # volle Detailstufe fürs Bild
	vp.add_child(mi)
	add_child(vp)
	return vp


## Nach dem Rendern: Bild mit Mipmaps übernehmen (flimmert in der Ferne nicht), Viewport weg.
func _imp_bake(vp: SubViewport, mat: ShaderMaterial) -> void:
	for i in 3:
		await get_tree().process_frame
	var img := vp.get_texture().get_image()
	if img and not img.is_empty():
		img.generate_mipmaps()
		mat.set_shader_parameter("tex", ImageTexture.create_from_image(img))
	vp.queue_free()


var _wake_t := 0.0


## Schlafende Wächter (enemy.gd hält sie ganz an) wecken: Spieler in 70 m, getroffen oder alarmiert.
func _wake_foes(delta: float) -> void:
	_wake_t -= delta
	if _wake_t > 0.0:
		return
	_wake_t = 0.4
	var ps := players()
	for e in get_tree().get_nodes_in_group("sleeping_foes"):
		var wake: bool = e.alerted or e.hp != e.sleep_hp
		for p in ps:
			if not wake and is_instance_valid(p) and e.global_position.distance_squared_to(p.global_position) < e.SLEEP_DIST * e.SLEEP_DIST:
				wake = true
		if wake:
			e.remove_from_group("sleeping_foes")
			e.process_mode = Node.PROCESS_MODE_INHERIT


## Bild-Bäume neu verteilen, wenn Bäume gefällt wurden oder nachwachsen (und alle 30 s für wachsende).
func _imp_tick(delta: float) -> void:
	_imp_t -= delta
	if _imp_t > 0.0:
		return
	_imp_t = 2.0
	var lt: float = sun.light_energy / SUN_MAX if sun and sun.visible else 0.15
	for m in _imp:
		_imp[m].mat.set_shader_parameter("light", clampf(lt, 0.15, 1.2))
	_imp_season()
	var trees := get_tree().get_nodes_in_group("harvest_wood")
	_imp_age += 2.0
	if trees.size() == _imp_n and _imp_age < 30.0:
		return
	_imp_n = trees.size()
	_imp_age = 0.0
	var per := {}
	for t in trees:
		if not is_instance_valid(t) or t.is_queued_for_deletion() or not t.is_visible_in_tree():
			continue
		for ch in t.get_children():
			if ch is MeshInstance3D and ch.has_meta("imp"):
				if not per.has(ch.mesh):
					per[ch.mesh] = []
				per[ch.mesh].append(ch)
	for m in _imp:
		if not per.has(m) and not _imp[m].get("static", false):
			_imp[m].mm.instance_count = 0
	for m in per:
		var d := _imp_for(m)
		var list: Array = per[m]
		d.mm.instance_count = list.size()
		for i in list.size():
			var tm: MeshInstance3D = list[i]
			var gt := tm.global_transform
			d.mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * gt.basis.get_scale().x), gt * d.base))
			d.mm.set_instance_color(i, Color(1, 1, 1, 1.0 if tm.has_meta("snow") else 0.0))

## Neue Baummodelle (vereinfacht, *_lod.glb): ersetzen Eiche, Birke und Fichte; Eiche und Buche: tools/make_leaf_tree.py.
const NEW_TREES := {0: "eiche", 1: "birke3", 2: "fichte2", 3: "buche"}
# Rinde je Baumart leicht umgefärbt: Eiche warm graubraun, Birke kühles Weiß, Fichte rötlich, Buche silbergrau
const BARK_TINT := {0: Color(1.0, 0.92, 0.8), 1: Color(1.0, 0.99, 0.96), 2: Color(1.12, 1.1, 1.06), 3: Color(1.0, 0.95, 0.87)}
const NEW_TREE_STANDIN := {0: 1, 3: 2}   # Eiche fehlt noch: Eichen werden Birken, Buchen Fichten
const NEW_TREE_H := {0: 7.5, 1: 8.5, 2: 9.5, 3: 7.5}   # Höhe in Metern (vor der Zufallsgröße)


## Birke: die Flächen "Far_0"/"FarLeaf" werden die Fernfassung (LOD) von "Material_0"/"Leaf". Godots eigene Vereinfachung
## verklebt die Blattkarten zu großen Fetzen und zieht Kanten in den Stamm, deshalb eine von Hand gebaute.
const TREE_LOD_EDGE := 0.016   # etwa ab 30 m
func _join_far(m: Mesh) -> ArrayMesh:
	var by := {}
	for i in m.get_surface_count():
		by[m.surface_get_material(i).resource_name] = i
	var out := ArrayMesh.new()
	for pair in [["Material_0", "Far_0"], ["Leaf", "FarLeaf"]]:
		var a := m.surface_get_arrays(by[pair[0]])
		var b := m.surface_get_arrays(by[pair[1]])
		var n: int = a[Mesh.ARRAY_VERTEX].size()
		var far := PackedInt32Array()
		for k: int in b[Mesh.ARRAY_INDEX]:
			far.append(k + n)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
			if a[k] != null and b[k] != null:
				a[k].append_array(b[k])
			else:
				a[k] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {TREE_LOD_EDGE: far})
		out.surface_set_material(out.get_surface_count() - 1, m.surface_get_material(by[pair[0]]))
	return out


func _new_tree_model(kind: int) -> Mesh:
	var key := "new_%d" % kind
	if _tree_models.has(key):
		return _tree_models[key]
	var path := "res://assets/models/baum_%s.glb" % NEW_TREES[kind]
	if not ResourceLoader.exists(path) and NEW_TREE_STANDIN.has(kind):
		path = "res://assets/models/baum_%s.glb" % NEW_TREES[NEW_TREE_STANDIN[kind]]
	var lp := path.replace(".glb", "_lp.glb")   # vereinfachte Fassung (tools/make_tree_lp.py): deutlich weniger Dreiecke
	if ResourceLoader.exists(lp) and OS.get_environment("BD_TREE_FULL") == "":
		path = lp
	var out: Mesh = null
	var bark_surfs := []
	if ResourceLoader.exists(path):
		out = _glb_mesh(path)   # unverändert lassen: Godots Detailstufen (LOD) aus dem Import bleiben erhalten
		if not "_lp" in path and not path.contains("fichte."):
			out = _join_far(out)
		elif out != null and not path.contains(NEW_TREES[kind]):
			out = out.duplicate()   # Ersatzmodell: eigene Kopie, damit die Rinde ihre eigene Tönung bekommt
		if out != null:
			for i in out.get_surface_count():
				var mat := out.surface_get_material(i) as BaseMaterial3D
				if mat and not mat.resource_name.begins_with("Leaf") and mat.albedo_texture:   # Stamm/Äste: kachelbare Rinde (tools/make_bark.gd)
					var bm := ShaderMaterial.new()
					bm.shader = preload("res://shaders/tree_bark.gdshader")
					bm.set_shader_parameter("atlas", mat.albedo_texture)
					bm.set_shader_parameter("bark", load("res://assets/textures/bark_%s.png" % ("birch2" if "birke" in path else ("beech" if "buche" in path else ("scale" if "fichte" in path else "ridge")))))   # ridge/scale: tools/make_bark_plates.py
					bm.set_shader_parameter("scale", 9.0 if "birke" in path else 7.0)
					bm.set_shader_parameter("brown_mask", not ("birke" in path or "fichte2" in path))
					bm.set_shader_parameter("depth", 0.035 if "birke" in path or "buche" in path else 0.05)
					bm.set_shader_parameter("tint", BARK_TINT.get(kind, Color.WHITE))
					if "birke" in path:   # schlanker Fuß: weit ausladend sah der weiße Stamm von fern wie ein Tuch aus
						bm.set_shader_parameter("flare", 0.3)
						bm.set_shader_parameter("dark_foot", 1.0)
					out.surface_set_material(i, bm)
					bark_surfs.append(i)
					var sm := bm.duplicate() as ShaderMaterial   # Fassung mit Schnee (Schneegebiet)
					sm.set_shader_parameter("snow", 1.0)
					if not _tree_snow.has(kind):
						_tree_snow[kind] = {}
					_tree_snow[kind][i] = sm
					continue
				if mat:
					mat.roughness = 0.9
					if mat.resource_name.begins_with("Leaf") and mat.albedo_texture:
						# Laub: Herbstfarben, wo der Winter hingewandert ist kahl (shaders/tree_leaf_card.gdshader)
						var lc := ShaderMaterial.new()
						lc.shader = preload("res://shaders/tree_leaf_card.gdshader")
						lc.set_shader_parameter("albedo_tex", mat.albedo_texture)
						lc.set_shader_parameter("albedo", mat.albedo_color)
						if "fichte" in path:   # immergrün: kein Herbst, im Winter Schnee auf den Zweigen
							lc.set_shader_parameter("evergreen", 1.0)
							var ls := lc.duplicate() as ShaderMaterial
							ls.set_shader_parameter("snow", 1.0)
							if not _tree_snow.has(kind):
								_tree_snow[kind] = {}
							_tree_snow[kind][i] = ls
						out.surface_set_material(i, lc)
						continue
					if mat.resource_name.begins_with("Leaf"):   # Laubkarten: ausgestanzt, beidseitig, kein Sortieren
						mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						mat.alpha_scissor_threshold = 0.45
						mat.cull_mode = BaseMaterial3D.CULL_DISABLED
						mat.backlight_enabled = true   # Licht scheint durch: innere Blätter und Rückseiten nicht mehr schwarz
						mat.backlight = Color(0.22, 0.26, 0.14)
						mat.disable_receive_shadows = false   # Kronen behalten Tiefe
			var ab := out.get_aabb()
			_tree_norm[kind] = {"k": NEW_TREE_H[kind] / maxf(ab.size.y, 0.01),
				"off": Vector3(-ab.get_center().x, -ab.position.y, -ab.get_center().z)}
			var tk := _trunk_size(out, bark_surfs, ab, _tree_norm[kind].k)
			if tk.is_empty() and NEW_TREE_STANDIN.has(kind) and _tree_norm.has(NEW_TREE_STANDIN[kind]):   # Ersatzmodell schon geladen: dessen Stamm (gleiches Modell)
				var src: Dictionary = _tree_norm[NEW_TREE_STANDIN[kind]]
				var f: float = _tree_norm[kind].k / src.k
				tk = {"trunk_r": src.get("trunk_r", 0.4) * f, "trunk_c": src.get("trunk_c", Vector2.ZERO) * f} if src.has("trunk_r") else {}
			_tree_norm[kind].merge(tk)
			if _tree_norm[kind].has("trunk_r"):   # Wurzelanlauf dort, wo der Stamm aus dem Boden kommt (0,7 m steckt er darin, siehe spawn_tree)
				var nk: float = _tree_norm[kind].k
				var tcx: Vector2 = _tree_norm[kind].trunk_c / nk + Vector2(ab.get_center().x, ab.get_center().z)
				var foot := Vector4(tcx.x, tcx.y, ab.position.y + 0.65 / nk, 1.0 / nk)
				var tms := bark_surfs.map(func(i): return out.surface_get_material(i))
				for i in bark_surfs:
					if _tree_snow.has(kind) and _tree_snow[kind].has(i):
						tms.append(_tree_snow[kind][i])
				for fm in tms:
					fm.set_shader_parameter("foot", foot)
	_tree_models[key] = out
	return out


var _tree_snow := {}   # Art -> {Fläche: Material mit Schnee}


## Stamm des Modells für die Hitbox: Rinde in zwei Höhenbändern (2,5–9 % und 6–22 % der Höhe), das dünnere zählt
## (unten stört bei der Birke der Wurzelansatz, weiter oben bei der Fichte die Äste). Mitte (xz, zur Modellmitte)
## und Halbmesser (85 % der Rindenpunkte darin), schon in Metern (mal k).
func _trunk_size(m: Mesh, surfs: Array, ab: AABB, k: float) -> Dictionary:
	var best := {}
	for band in [Vector2(0.025, 0.09), Vector2(0.06, 0.22)]:
		var pts: Array[Vector2] = []
		for i in surfs:
			var v: PackedVector3Array = m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for q in v:
				var t := (q.y - ab.position.y) / ab.size.y
				if t > band.x and t < band.y:
					pts.append(Vector2(q.x, q.z))
		if pts.size() < 8:
			continue
		var mid := Vector2.ZERO
		for q in pts:
			mid += q
		mid /= pts.size()
		var rs: Array[float] = []
		for q in pts:
			rs.append(q.distance_to(mid))
		rs.sort()
		var r: float = rs[int(rs.size() * 0.85)] * k
		if best.is_empty() or r < best.trunk_r:
			best = {"trunk_r": r, "trunk_c": (mid - Vector2(ab.get_center().x, ab.get_center().z)) * k}
	return best
var _tree_norm := {}   # Art -> Maßstab und Versatz, damit das neue Modell mit dem Fuß auf dem Boden steht


func _tree_model(kind: int, v: int) -> Mesh:
	var nm := _new_tree_model(kind)
	if nm != null:
		return nm
	var key := "%s_%d" % [TREE_NAMES[kind], v]
	if _tree_models.has(key):
		return _tree_models[key]
	var m: Mesh = _glb_mesh("res://assets/models/tree_%s.glb" % key)
	if m != null:
		m = m.duplicate()
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i) as BaseMaterial3D
			if mat == null:
				continue
			mat = mat.duplicate()
			mat.roughness = 0.9
			if i == 1:   # Laub: eigener Shader (runde Krone, keine Kartenkanten)
				var ab := AABB()
				var vs: PackedVector3Array = m.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
				if not vs.is_empty():
					ab = AABB(vs[0], Vector3.ZERO)
					for p in vs:
						ab = ab.expand(p)
				var lm := ShaderMaterial.new()
				lm.shader = preload("res://shaders/tree_leaves.gdshader")
				lm.set_shader_parameter("leaf_tex", mat.albedo_texture)
				lm.set_shader_parameter("tint", mat.albedo_color)
				lm.set_shader_parameter("crown_center", ab.get_center())
				lm.set_shader_parameter("crown_radius", (ab.size * 0.5).max(Vector3.ONE * 0.5))
				m.surface_set_material(i, lm)
				continue
			m.surface_set_material(i, mat)
	_tree_models[key] = m
	return m


## Ein fällbarer Baum (eigener Körper) auf Feld x/z.
## Bäume: Schläge und Holz (Holz = BONUS + (HP - 1) / 2). Normal 10 Schläge = 7 Holz,
## große alte Bäume (jeder fünfte, keine Birken) 28 Schläge = 19 Holz und fast doppelt so groß.
const TREE_HP := 10
const TREE_BONUS := 3
const BIG_TREE_HP := 28
const BIG_TREE_BONUS := 6
const BIG_TREE_SCALE := 1.8


## kind_override: feste Art (Setzling), growth >= 0: junger Baum, der von da an wächst.
func spawn_tree(x: int, z: int, kind_override := -1, growth := -1.0) -> StaticBody3D:
	tree_cells.append(Vector2i(x, z))
	map_trees[Vector2i(x, z)] = true
	map_dirty.append(Vector2i(x, z))
	if _shroom_mesh and _hash01(x, 33, z) < SHROOM_REGROW:   # nachgewachsener Baum: manchmal Pilze am Fuß
		spawn_shrooms.call_deferred(Vector3(x + 0.5, 0, z + 0.5))
	var h := h_at(x, z)
	# Baumart fest aus dem Platz (gleich bei Host und Mitspielern): Eiche, Birke, Fichte, Buche
	var hv := absi(hash(Vector2i(x, z) * 7919))
	var kind := hv % 4 if kind_override < 0 else kind_override
	if kind_override < 0 and _hash01(x, 8, z) < biome_amount(x, z, BIOME_SNOW) * 1.3:
		kind = 2   # im Schnee nur Fichten, am Übergang immer mehr
	var th := rng.randi_range(4, 6)
	for i in 16:   # Welt-Zufall genauso weiterzählen wie früher (alte Spielstände behalten dieselbe Welt)
		rng.randf()
	var trng := RandomNumberGenerator.new()
	trng.seed = hv
	var bark_tex := Tex.BARK
	var bark_col := Color.WHITE
	var leaf_col := Color.WHITE
	var leaf_tex := Tex.LEAVES
	# manchmal ein großer, alter Baum (nicht bei Birken): größer, mehr Schläge, mehr Holz
	var big := kind != 1 and (hv / 16) % 5 == 0 and growth < 0.0
	match kind:
		1:   # Birke: schlank, weißer Stamm, helles Laub
			th += 1
			bark_tex = Tex.BIRCH_BARK
			leaf_col = Color(1.0, 1.0, 0.55)
		2:   # Fichte: hoch, dunkel, spitz
			th += 2
			leaf_tex = Tex.NEEDLES
		3:   # Buche: breite runde Krone
			leaf_col = Color(0.95, 0.85, 0.55)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var model := _tree_model(kind, (hv / 4) % 2)
	if model != null:   # realistischer Baum (Sapling, assets/models/tree_<art>_<n>.glb); Hitbox wie beim Klötzchenbaum
		# Größe bestimmt den Holzertrag (Fläche ~ Größe²); vom Spieler gepflanzte Bäume werden zufällig groß
		var sz := 1.05 + float((hv / 8) % 5) * 0.07
		if growth >= 0.0:
			sz = 0.8 + _hash01(x, 97, z) * 0.9
		var wf := pow(sz / 1.19, 2.0)
		var mb := _make_harvestable(st, null, Vector3(x + 0.5, ground_min(x, z) - 0.1, z + 0.5), Vector3(1, th, 1), "wood", maxi(2, roundi((BIG_TREE_HP if big else TREE_HP) * wf)), maxi(1, roundi((BIG_TREE_BONUS if big else TREE_BONUS) * wf)))
		for c in mb.get_children():
			if c is MeshInstance3D:
				mb.remove_child(c)
				c.queue_free()
		var tm := MeshInstance3D.new()
		tm.mesh = model
		tm.rotation.y = float(hv % 360) * 0.0174533
		tm.position.y = -0.7   # Stamm reicht sicher in den Boden (auch am Hang, wo eine Ecke tiefer liegt)
		tm.scale = Vector3.ONE * sz   # etwas größer als früher
		if _tree_norm.has(kind) and model == _new_tree_model(kind):
			tm.scale *= _tree_norm[kind].k
			tm.position += tm.transform.basis * _tree_norm[kind].off
			if _tree_snow.has(kind) and biome(x, z) == BIOME_SNOW:
				for si in _tree_snow[kind]:
					tm.set_surface_override_material(si, _tree_snow[kind][si])
		tm.visibility_range_end = IMP_NEAR + 2.0   # weiter weg steht ein Bild (Impostor) statt des Modells
		tm.set_meta("imp", true)
		if biome(x, z) == BIOME_SNOW:
			tm.set_meta("snow", true)
		if kind == 2:
			mb.set_meta("evergreen", true)
		tm.lod_bias = 0.35   # schneller auf die vereinfachten Detailstufen (mehr FPS)
		mb.add_child(tm)
		if _tree_norm.has(kind) and _tree_norm[kind].has("trunk_r") and model == _new_tree_model(kind):
			# Hitbox nur so dick wie der echte Stamm (vorher 1 × 1 m), dort, wo der Stamm steht
			var cs: CollisionShape3D = mb.get_children().filter(func(n): return n is CollisionShape3D)[0]
			var w: float = clampf(_tree_norm[kind].trunk_r * sz * 2.0 + 0.1, 0.3, 1.0)
			cs.shape.size = Vector3(w, cs.shape.size.y, w)
			var tc: Vector2 = _tree_norm[kind].trunk_c * sz
			cs.position += Basis(Vector3.UP, tm.rotation.y) * Vector3(tc.x, 0, tc.y)
		if big:
			mb.scale = Vector3.ONE * BIG_TREE_SCALE
			mb.chip_h *= BIG_TREE_SCALE
		if growth >= 0.0:
			mb.start_grow(growth)
		return mb
	var vox := {}   # Zelle -> [Farbe, Textur]; innen liegende Würfelseiten werden nicht erzeugt
	for y in th:
		vox[Vector3i(0, y, 0)] = [_grey(x, y, z) * bark_col, bark_tex]
	var lo := th - 2
	var hi := th + 2
	if kind == 2:
		lo = 2
		hi = th + 2
	elif kind == 3:
		lo = th - 2
		hi = th + 2
	for ly in range(lo, hi):
		var r := 2 if ly < th else 1
		if kind == 1:
			r = 1 if ly < th + 1 else 0
		elif kind == 2:   # Kegel: unten breit, oben spitz
			r = clampi(int((hi - ly) * 0.55), 0, 2)
		elif kind == 3:
			r = 3 if ly in [th - 1, th] else 2
		for lx in range(-r, r + 1):
			for lz in range(-r, r + 1):
				if r > 0 and abs(lx) == r and abs(lz) == r and (kind != 2 or r > 1) and trng.randf() < (0.95 if kind == 3 else 0.7):
					continue
				if lx == 0 and lz == 0 and ly < th:
					continue
				vox[Vector3i(lx, ly, lz)] = [_grey(x + lx, ly, z + lz) * leaf_col, leaf_tex]
	for c: Vector3i in vox:
		_cube(st, Vector3(c.x - 0.5, c.y, c.z - 0.5), vox[c][0], 1.0, vox[c][1], -1, _hidden_sides(vox, c))
	if tree_mat == null:
		tree_mat = _block_material().duplicate()
		tree_mat.set_shader_parameter("sway", 1.0)
	if not big:
		return _make_harvestable(st, tree_mat, Vector3(x + 0.5, ground_min(x, z), z + 0.5), Vector3(1, th, 1), "wood", TREE_HP, TREE_BONUS)
	var tb := _make_harvestable(st, tree_mat, Vector3(x + 0.5, ground_min(x, z), z + 0.5), Vector3(1, th, 1), "wood", BIG_TREE_HP, BIG_TREE_BONUS)
	tb.scale = Vector3.ONE * BIG_TREE_SCALE
	tb.chip_h *= BIG_TREE_SCALE
	return tb


# ---------------------------------------------------------------- Äcker & Setzlinge
var farmland := {}     # Vector2i -> Ackerfeld (Node3D)
var planted := {}      # Vector2i -> gesätes Gemüse auf diesem Acker
var wild_picked: Array = []   # Plätze (Vector3) des schon geernteten wilden Gemüses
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
	for g in ["harvest_wood", "harvest_stone", "harvest_iron", "harvest_iron_ore", "harvest_copper_ore", "saplings"]:
		for t in get_tree().get_nodes_in_group(g):
			if g != "saplings" and t.hp <= 0:
				continue
			if Vector2(t.global_position.x, t.global_position.z).distance_to(c) < clearance:
				return false
	return true


func can_till(cx: int, cz: int) -> bool:
	return not farmland.has(Vector2i(cx, cz)) and _ground_free(cx, cz) and (near_water(cx, cz) >= 0 or near_flow(cx, cz) or near_farm(cx, cz))


const WATER_REACH := 2.0   # so weit vom Teichufer dürfen Felder höchstens liegen


## Index des Teichs, an dessen Ufer (bis WATER_REACH Blöcke) diese Zelle liegt, sonst -1.
## Das Ufer richtet sich nach dem echten Wasser (Boden unter der Wasserfläche), nicht nach dem
## Teichradius: seit dem weichen Gelände reicht das Wasser weiter hinaus als der Radius.
func near_water(cx: int, cz: int) -> int:
	var c := Vector2(cx + 0.5, cz + 0.5)
	for i in lakes.size():
		var l: Dictionary = lakes[i]
		if c.distance_to(Vector2(l.center)) > l.r + 8.0 + WATER_REACH:
			continue
		var surf: float = l.h - WATER_DROP
		if _cell_wet(cx, cz, surf):
			return -1   # im Wasser selbst kein Feld
		var reach := ceili(WATER_REACH)
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				if dx * dx + dz * dz <= WATER_REACH * WATER_REACH + 0.5 and _cell_wet(cx + dx, cz + dz, surf):
					return i
	return -1


## Fließt bis WATER_REACH Blöcke neben dieser Zelle Wasser: Bach, Fluss oder ein selbst gegrabener Kanal?
func near_flow(cx: int, cz: int) -> bool:
	var reach := ceili(WATER_REACH)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			if dx * dx + dz * dz <= WATER_REACH * WATER_REACH + 0.5 and (_drinkable(Vector2i(cx + dx, cz + dz)) or river and river_out(cx + dx + 0.5, cz + dz + 0.5) < 0.0):
				return true
	return false


## Steht diese Zelle (teilweise) unter Wasser? (eine Ecke unter der Wasserfläche)
func _cell_wet(x: int, z: int, surf: float) -> bool:
	if live_water.running:
		var lv: float = live_water.level(Vector2i(x, z))
		if not is_nan(lv):
			return lv > -INF
	for v in cell_corners(x, z):
		if v < surf - 0.02:
			return true
	return false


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
		if ResourceLoader.exists("res://assets/models/fish.glb"):   # dasselbe Fischmodell wie beim Springen
			var fm: Node3D = load("res://assets/models/fish.glb").instantiate()
			# Modell schaut nach +Z wie der Schwimmknoten
			f.add_child(fm)
		else:
			f.add_child(_mesh_box(Vector3(0.1, 0.12, 0.34), _part_mat_plain(col), Vector3.ZERO))
			f.add_child(_mesh_box(Vector3(0.03, 0.14, 0.1), _part_mat_plain(col.darkened(0.25)), Vector3(0, 0, -0.2)))
		add_child(f)
		fishes.append({"node": f, "lake": l, "a": rng.randf() * TAU, "r": rng.randf_range(1.0, maxf(1.5, l.r - 1.5)),
			"spd": rng.randf_range(0.25, 0.6) * (1 if rng.randf() < 0.5 else -1), "y": rng.randf_range(0.35, 0.8)})


func _swim_fish(delta: float) -> void:
	var pp: Vector3 = player.global_position if player else Vector3.INF
	for f in fishes:
		var l: Dictionary = f.lake
		var n: Node3D = f.node
		if pp != Vector3.INF and Vector2(l.center.x - pp.x, l.center.y - pp.z).length() > l.r + 70.0:
			continue   # so weit weg sieht sie keiner
		# Spieler kommt zu nah: Fisch flitzt davon (schneller, vom Spieler weg, etwas tiefer)
		var scare: float = f.get("scare", 0.0)
		if pp != Vector3.INF and Vector2(n.position.x - pp.x, n.position.z - pp.z).length() < 4.5 and absf(pp.y - n.position.y) < 3.0:
			if scare <= 0.0:
				var away := Vector2(n.position.x - pp.x, n.position.z - pp.z)
				var tang := Vector2(-sin(f.a), cos(f.a)) * signf(f.spd)
				if tang.dot(away) < 0.0:
					f.spd = -f.spd   # in die Richtung weg vom Spieler
			scare = 2.5
		scare = maxf(0.0, scare - delta)
		f.scare = scare
		var fast := 1.0 + 4.0 * minf(1.0, scare)
		var ri: float = f.r
		var raw := Vector2(cos(f.a), sin(f.a)) * ri
		var shape := ri / maxf(0.01, lake_d(l, l.center.x + raw.x, l.center.y + raw.y))   # Ufer ist buchtig: im Wasser bleiben
		ri = minf(ri, (l.r - 1.5) * shape)
		f.a += f.spd * fast * delta / maxf(0.5, ri)
		n.visible = not l.frozen
		n.position = Vector3(l.center.x + cos(f.a) * ri, l.h - WATER_DROP - f.y - 0.35 * minf(1.0, scare) + sin(t * 2.0 + f.r) * 0.05, l.center.y + sin(f.a) * ri)
		if live_water.running:   # lebendiger See: mit dem Wasser hinab, ohne Wasser kein Fisch
			var fl: float = live_water.level(Vector2i(floori(n.position.x), floori(n.position.z)))
			if not is_nan(fl):
				var bed := h_at(floori(n.position.x), floori(n.position.z))
				n.visible = fl - bed > 0.35
				n.position.y = maxf(bed + 0.12, minf(n.position.y, fl - 0.2))
		var tangent := Vector3(-sin(f.a), 0, cos(f.a)) * signf(f.spd)
		n.rotation.y = atan2(tangent.x, tangent.z)


var fish_taken := {}   # Zelle -> Angler, damit nicht zwei auf einem Platz stehen


## Trockener Stehplatz am nächsten fließenden Wasser (gegrabener Graben, umgeleiteter Bach) bis r Blöcke, sonst Vector3.INF.
func _drinkable(c: Vector2i) -> bool:
	return live_water.depth(c) >= 0.05 or (stream_cells.has(c) and water_level(c.x + 0.5, c.y + 0.5) > -INF)


func ditch_spot(from: Vector3, r: float) -> Vector3:
	var o := Vector2i(floori(from.x), floori(from.z))
	for k in range(0, ceili(r)):   # Ringe von innen nach außen
		var best := Vector3.INF
		for z in range(-k, k + 1):
			for x in range(-k, k + 1, 1 if absi(z) == k else maxi(1, 2 * k)):
				var c := o + Vector2i(x, z)
				if maxi(absi(c.x), absi(c.y)) >= HALF - 2 or not _drinkable(c):
					continue
				var top := water_level(c.x + 0.5, c.y + 0.5)
				if top == -INF:   # flaches Rinnsal: zählt sonst nicht als Wasser
					top = live_water.g[live_water._idx(c)] + live_water.depth(c)
				for q: Vector2i in [c + Vector2i(1, 0), c + Vector2i(-1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1)]:
					var h := h_at(q.x, q.y)
					if _drinkable(q) or absf(h - top) > 2.0 or farmland.has(q) or structures.has(Vector3i(q.x, h, q.y)):
						continue
					var p := Vector3(q.x + 0.5, h, q.y + 0.5)
					if p.distance_squared_to(from) < best.distance_squared_to(from):
						best = p
		if best != Vector3.INF:
			return best
	return Vector3.INF


## Ein Platz am Ufer (Land direkt neben Wasser) für einen Angler, möglichst nahe an from.
## Gibt {"pos": Stehplatz, "water": Punkt auf dem Wasser} oder {} zurück.
func fishing_spot(lake: int, from: Vector3, who: Node = null) -> Dictionary:
	if lake < 0 or lake >= lakes.size():
		return {}
	var l: Dictionary = lakes[lake]
	var best := {}
	var best_d := INF
	var rr := ceili(l.r * LAKE_WOB) + 2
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
			if wet.x == 999999 or absf(h_at(x, z) - (l.h - WATER_DROP)) > 2.0:
				continue
			var d2 := Vector2(x + 0.5 - from.x, z + 0.5 - from.z).length()
			if d2 < best_d:
				best_d = d2
				var into := Vector2(wet - c).normalized() * 2.2
				best = {"cell": c, "pos": Vector3(x + 0.5, h_at(x, z), z + 0.5), "water": Vector3(wet.x + 0.5 + into.x, l.h - WATER_DROP, wet.y + 0.5 + into.y)}
	return best


## Hacke: Acker auf dem Feld unter p anlegen.
func till(p: Vector3) -> bool:
	var cx := floori(p.x)
	var cz := floori(p.z)
	if absf(p.y - h_at(cx, cz)) > 0.65 or not can_till(cx, cz):
		return false
	var cell := Vector2i(cx, cz)
	_make_plot(cell)
	net_send("till", [cell])
	return true


## Beet wieder einebnen (X halten); was darauf wächst, geht verloren.
func untill(cell: Vector2i) -> void:
	var plot = farmland.get(cell)
	if plot == null:
		return
	farmland.erase(cell)
	if planted.has(cell):
		planted[cell].queue_free()
	preload("res://scripts/fx.gd").burst(self, plot.position + Vector3.UP * 0.2, Color(0.35, 0.24, 0.12), 14, 2.4, 0.06)
	plot.queue_free()


static var _field_mesh: Mesh


## Ein Beet (1x1 m, alle Beete teilen es): geharkte Furchen mit Krumen. Das Muster wiederholt sich genau je Meter,
## darum schließen Nachbarbeete nahtlos an; ringsum ein Saum nach unten gegen Lücken am Hang.
static func field_mesh() -> Mesh:
	if _field_mesh:
		return _field_mesh
	const N := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ridge := func(z: int) -> float: return 0.5 + 0.5 * sin(TAU * 3.0 * z / N - PI / 2.0)
	var hgt := func(x: int, z: int) -> float:
		var h := float(hash(Vector2i(posmod(x, N), posmod(z, N))) % 1000) / 1000.0
		return 0.03 + 0.085 * ridge.call(z) + 0.03 * (h - 0.5)
	for z in range(-1, N + 2):
		for x in range(-1, N + 2):
			var cx := clampi(x, 0, N)
			var cz := clampi(z, 0, N)
			var rim := x != cx or z != cz
			var y: float = hgt.call(cx, cz)
			st.set_color(Color(ridge.call(cz) if not rim else 0.2, 0, 0))
			st.set_normal(Vector3(hgt.call(cx - 1, cz) - hgt.call(cx + 1, cz), 2.0 / N, hgt.call(cx, cz - 1) - hgt.call(cx, cz + 1)).normalized())
			st.add_vertex(Vector3(float(cx) / N - 0.5, y - (0.3 if rim else 0.0), float(cz) / N - 0.5))
	var W := N + 3
	for z in N + 2:
		for x in N + 2:
			var a := z * W + x
			for i in [a, a + 1, a + W, a + 1, a + W + 1, a + W]:
				st.add_index(i)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/field.gdshader")
	m.set_shader_parameter("soil_c", load("res://assets/ground/dirt_c.webp"))
	m.set_shader_parameter("soil_n", load("res://assets/ground/dirt_n.webp"))
	st.set_material(m)
	_field_mesh = st.commit()
	return _field_mesh


func _make_plot(cell: Vector2i) -> void:
	var cx := cell.x
	var cz := cell.y
	var plot := Node3D.new()
	plot.position = Vector3(cx + 0.5, h_at(cx, cz), cz + 0.5)
	plot.add_to_group("farmland")
	plot.set_meta("cell", cell)
	var soil := MeshInstance3D.new()
	soil.mesh = field_mesh()
	soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	soil.visibility_range_end = 140.0
	plot.add_child(soil)
	add_child(plot)
	farmland[cell] = plot
	_remove_grass(cell)   # kein Gras im Beet
	refresh_terrain_at(cx, cz)
	preload("res://scripts/fx.gd").burst(self, plot.position + Vector3.UP * 0.2, Color(0.35, 0.24, 0.12), 8, 2.0, 0.05)


## Äcker ohne Pflanze.
func empty_plots() -> Array:
	var out := []
	for cell in farmland:
		if not planted.has(cell):
			out.append(farmland[cell])
	return out


## Felder am Bauernhof: so viele Kacheln rings um das Gebäude gehören dazu.
const FARM_REACH := 5
var _farm_full := {}   # Bauernhof -> Zeitpunkt, ab dem wieder nach Platz gesucht wird


## Abstand in Kacheln zur Grundfläche eines Bauernhofs (0 = im Gebäude).
func _farm_gap(f: Node, c: Vector2i) -> int:
	var o: Vector3i = f.cells[0]
	var s: Vector2i = RECT.farmhouse
	return maxi(maxi(o.x - c.x, c.x - (o.x + s.x - 1)), maxi(maxi(o.z - c.y, c.y - (o.z + s.y - 1)), 0))


func near_farm(cx: int, cz: int) -> bool:
	for f in get_tree().get_nodes_in_group("farmhouses"):
		if not f.cells.is_empty() and _farm_gap(f, Vector2i(cx, cz)) <= FARM_REACH:
			return true
	return false


## Wo ein Bauer den nächsten Acker anlegen soll: rings um den nächsten Bauernhof, von der Hauswand nach außen,
## der Platz vor dem Tor bleibt frei. Vector2i(99999, 0) = kein Platz.
func next_plot_cell(from := Vector3.ZERO) -> Vector2i:
	var farms := get_tree().get_nodes_in_group("farmhouses").filter(func(f): return not f.cells.is_empty() and _farm_full.get(f.get_instance_id(), -1.0) <= t)
	farms.sort_custom(func(a, b): return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	for f in farms:
		var o: Vector3i = f.cells[0]
		var s: Vector2i = RECT.farmhouse
		var front: Vector3 = f.global_transform.basis.z   # Tor zeigt nach +z des Modells
		var cells := []
		var n := 0
		for x in range(o.x - FARM_REACH, o.x + s.x + FARM_REACH):
			for z in range(o.z - FARM_REACH, o.z + s.y + FARM_REACH):
				var c := Vector2i(x, z)
				if farmland.has(c) or till_marks.has(c):
					n += 1
					continue
				var gap := _farm_gap(f, c)
				if gap < 1 or pasture.has(c) or in_safe_zone(Vector3i(x, 0, z)) or absi(h_at(x, z) - o.y) > 1:
					continue
				var d := Vector2(x + 0.5 - f.global_position.x, z + 0.5 - f.global_position.z)
				if d.y * front.z > s.y / 2.0 and absf(d.x) < s.x / 2.0:
					continue   # Platz vor dem Tor
				var hs := [ground_y(x + 0.05, z + 0.05), ground_y(x + 0.95, z + 0.05), ground_y(x + 0.05, z + 0.95), ground_y(x + 0.95, z + 0.95)]
				var steep: bool = hs.max() - hs.min() > 0.45   # Böschung: das Feld läge in einem Loch, nur wenn sonst nichts frei ist
				cells.append([gap * 100.0 + d.length() + (1000.0 if steep else 0.0), c])
		if n < MAX_PLOTS:
			cells.sort_custom(func(a, b): return a[0] < b[0])
			for e in cells:
				if can_till(e[1].x, e[1].y):
					return e[1]
		_farm_full[f.get_instance_id()] = t + 20.0   # voll oder zugebaut: erst später wieder suchen
	return Vector2i(99999, 0)


func farm_full() -> bool:
	return get_tree().get_nodes_in_group("farmhouses").all(func(f): return _farm_full.get(f.get_instance_id(), -1.0) > t)


## Gesätes Gemüse auf einen Acker setzen. Gibt false zurück, wenn der Platz nicht passt.
## perks: Forschungs-Bits des Pflanzers (-1 = eigene); "farming" lässt schneller wachsen.
func plant_crop(item: String, p: Vector3, perks := -1) -> bool:
	var cell := Vector2i(floori(p.x), floori(p.z))
	if not farmland.has(cell) or planted.has(cell):
		return false   # nur auf freien Äckern
	var crop := StaticBody3D.new()
	crop.set_script(CropScript)
	crop.item = item
	crop.planted = true
	crop.farm_perk = (Game.my_perks() if perks < 0 else perks) & Game.PERK_BITS.farming != 0
	crop.position = Vector3(cell.x + 0.5, h_at(cell.x, cell.y) + 0.05, cell.y + 0.5)
	add_child(crop)
	planted[cell] = crop
	crop.tree_exiting.connect(func(): planted.erase(cell))
	return true


## Liegt Bach oder See näher als d Felder? (Bäume halten etwas Abstand zum Ufer)
func _near_water(x: int, z: int, d: int, only_sea := false) -> bool:   # only_sea: an Bach und See darf man graben
	for l in lakes:
		if not only_sea and lake_d(l, x + 0.5, z + 0.5) < l.r + d:
			return true
	for dx in range(-d, d + 1):
		for dz in range(-d, d + 1):
			if not only_sea and stream_cells.has(Vector2i(x + dx, z + dz)):
				return true
			if h_at(x + dx, z + dz) < SEA_Y + 0.4 and coast_d(x + dx, z + dz) > HALF - SEA_BAND - 4.0:   # Höhe zuerst: schnell nachgeschlagen
				return true   # Strand/Meer: keine Bäume unter Wasser
	return false


## Setzling pflanzen; wächst nach einer Weile zu einem Baum heran.
## Grasboden: keine Höhle, nicht abgegraben, kein Pechboden, nicht im Wasser.
func is_grass(x: int, z: int) -> bool:
	if not mine_at(x, z).is_empty() or dug.has(Vector2i(x, z)) or washed.has(Vector2i(x, z)) or pitch_soil(x, z) > 0 or stream_cells.has(Vector2i(x, z)):
		return false
	if quarry_edge(x, z) <= 1.0:
		return false
	for l in lakes:
		if lake_d(l, x + 0.5, z + 0.5) < l.r + 1.0:
			return false
	return true


func plant_sapling(p: Vector3) -> bool:
	var cx := floori(p.x)
	var cz := floori(p.z)
	if absf(p.y - h_at(cx, cz)) > 0.65 or farmland.has(Vector2i(cx, cz)) or not is_grass(cx, cz) or not _ground_free(cx, cz, 2.2):
		return false
	# junger Baum einer zufälligen Art (Eiche, Birke, Fichte; fest aus dem Platz, gleich bei allen Mitspielern),
	# der stetig wächst – und mit ihm Schläge und Holz
	_plant_tree(Vector2i(cx, cz), 0.0)
	return true


## Gepflanzter Baum mit Alter in Sekunden (< 0: ausgewachsen). Steht dort noch ein Baum der Welt, ersetzt er ihn.
func _plant_tree(c: Vector2i, age: float) -> void:
	if tree_cells.has(c):
		for old in get_tree().get_nodes_in_group("harvest_wood"):
			if Vector2i(floori(old.global_position.x), floori(old.global_position.z)) == c:
				tree_felled(old.global_position)
				old.queue_free()
	var t := spawn_tree(c.x, c.y, absi(hash(c * 1013)) % 3, 0.0 if age >= 0.0 else -1.0)
	if age > 0.0:
		t.age = age
	t.set_meta("planted", c)
	t.add_to_group("planted_trees")


## Host -> Mitspieler: Alter aller jungen Bäume und wachsenden Pflanzen, damit sie bei allen gleich groß sind.
func _plant_state() -> Array:
	var trees := []
	for t in get_tree().get_nodes_in_group("planted_trees"):
		if t.hp > 0 and t.age >= 0.0:
			trees.append([t.get_meta("planted"), t.age])
	var crops := []
	for c in get_tree().get_nodes_in_group("crops"):
		if not c.ripe and not c.is_queued_for_deletion():
			crops.append([c.global_position, c.grow_left])
	return [trees, crops]


func _apply_plants(trees: Array, crops: Array) -> void:
	var have := {}
	for t in get_tree().get_nodes_in_group("planted_trees"):
		have[t.get_meta("planted")] = t
	for e in trees:
		if not have.has(e[0]):   # z. B. vom Arbeiter beim Host gepflanzt
			_plant_tree(e[0], e[1])
		elif have[e[0]].age >= 0.0:
			have[e[0]].age = e[1]
	var growing := {}
	for c in get_tree().get_nodes_in_group("crops"):
		if not c.ripe:
			growing[Vector2i(floori(c.global_position.x), floori(c.global_position.z))] = c
	for e in crops:
		var c = growing.get(Vector2i(floori(e[0].x), floori(e[0].z)))
		if c:
			c.grow_left = e[1]


const GRASS_RANGE := 55.0   # Leistung: Gras und Blumen nur so weit (vorher 70 m)


## Leistung: kleine Teile in der Ferne nicht mehr zeichnen (der Nebel verschluckt sie ohnehin).
## Kleinkram (< 1,5 m) ab 70 m, Mittelgroßes (< 4 m) ab 120 m; Großes, Gelände und Netze mit eigener Sichtweite bleiben.
func _apply_view_ranges() -> void:
	var n_small := 0
	var far_roots: Array = find_children("*", "", true, false).filter(func(n): return n.has_meta("far_view"))
	for gi in find_children("*", "GeometryInstance3D", true, false):
		if gi.visibility_range_end > 0.0 or (player and player.is_ancestor_of(gi)):
			continue
		if far_roots.any(func(r): return r == gi or r.is_ancestor_of(gi)):
			continue   # Lagerfeuer: von weit her zu sehen
		var ext: float = (gi.global_transform * gi.get_aabb()).size.length()
		if ext < 1.5:
			gi.visibility_range_end = 70.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # Leistung: Kleinkram wirft keinen Schatten (spart Schatten-Durchgänge)
		elif ext < 4.0:
			gi.visibility_range_end = 120.0
		else:
			continue
		gi.visibility_range_end_margin = 5.0
		n_small += 1
	print("View distances set: ", n_small)


## save: Spielstand; stehen Bäume und Felsen darin, wird nur der Zufall gleich weitergezählt und dann genau das hingestellt.
func _make_trees_and_rocks(save := {}) -> void:
	var saved: bool = save.has("trees")
	var mat := _block_material()
	veg_noise = FastNoiseLite.new()
	veg_noise.seed = rng.randi()
	veg_noise.frequency = 0.008
	var taken := {}   # Stammpositionen, damit sich Baumkronen im Wald nicht durchdringen
	var placed := 0
	var tries := 0
	while placed < 3200 and tries < 110000:
		tries += 1
		var x := rng.randi_range(-HALF + 6, HALF - 7)
		var z := rng.randi_range(-HALF + 6, HALF - 7)
		if Vector2(x, z).length() < CAMP_FLAT + 3 or _near_ruin(x, z, 10) or _near_site(x, z) or not is_grass(x, z) or _near_water(x, z, 3):
			continue
		var v := veg_noise.get_noise_2d(x, z)
		if rng.randf() >= (1.0 if v > FOREST else (0.0 if v < MEADOW else 0.1)):
			continue
		if biome_amount(x, z, BIOME_DESERT) > 0.12:
			continue   # Wüste: keine Bäume
		var crowded := false
		var gap := 2.2 if v > FOREST + 0.05 else 2.9   # im Wald enger zusammen (Kronen berühren sich)
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				if taken.has(Vector2i(x + dx, z + dz)) and Vector2(dx, dz).length() < gap:
					crowded = true
		if crowded:
			continue
		taken[Vector2i(x, z)] = true
		if saved:   # so viele Zufallszahlen, wie spawn_tree braucht
			rng.randi_range(4, 6)
			for i in 16:
				rng.randf()
		else:
			spawn_tree(x, z)
		placed += 1
	if saved:
		var keep := rng.state
		var cells: PackedInt32Array = save.trees
		for i in range(0, cells.size() - 1, 2):
			spawn_tree(cells[i], cells[i + 1])
		rng.state = keep
		var hurt := {}
		for e in save.get("trees_hurt", []):
			hurt[e[0]] = e[1]
		if not hurt.is_empty():
			for t in get_tree().get_nodes_in_group("harvest_wood"):
				t.hp = mini(t.hp, hurt.get(Vector2i(floori(t.position.x), floori(t.position.z)), t.hp))
	_make_palms(taken, save.get("structures", []))
	_make_cacti(taken)
	preload("res://scripts/biome_deco.gd").build(self, taken, save.get("structures", []))
	var shore := preload("res://scripts/shore.gd").new()
	shore.name = "Shore"
	add_child(shore)
	shore.build(self, taken, save.get("structures", []))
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
			if saved:
				rng.randf()
				continue
			var gh := h_at(x + c.x, z + c.y)
			var low := _rock_cube(mat, x + c.x, gh, z + c.y)   # Kupfer gibt es hier nur als Beifang beim Steinabbau
			low.add_to_group("field_rocks")
			if rng.randf() < 0.45:
				var up := _rock_cube(mat, x + c.x, gh + 1, z + c.y)
				up.add_to_group("field_rocks")
				low.set_meta("above", up)
		rocks += 1
	if saved:
		_load_rocks(save.get("rocks", []))
		_rock_goal = save.get("rock_goal", 0)
		return
	_rock_goal = get_tree().get_nodes_in_group("field_rocks").size()


## Wiesen: hohes Gras und bunte Blumen (nur Deko, MultiMesh = billig zu zeichnen).
## Weltrand: unsichtbare, hohe Wände – niemand fällt aus der Welt.
func _make_border() -> void:
	var body := StaticBody3D.new()
	body.name = "Edge of the world"
	add_child(body)
	for i in 4:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(SIZE + 8.0, 400.0, 4.0) if i < 2 else Vector3(4.0, 400.0, SIZE + 8.0)
		cs.shape = box
		var o := HALF - 6.0   # etwas innerhalb, auf dem Hügelrand
		cs.position = [Vector3(0, 100, -o - 2.0), Vector3(0, 100, o + 2.0), Vector3(-o - 2.0, 100, 0), Vector3(o + 2.0, 100, 0)][i]
		body.add_child(cs)


## Blüte: sechs rundliche, leicht schalenförmig aufgebogene Blütenblätter um eine gewölbte Mitte.
## UV.x = 1 markiert die Mitte (der Grasshader färbt sie gelb), UV.y läuft von innen (0) nach außen (1).
func _flower_head_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 6
	const SEG := 8
	for i in N:
		var a := i * TAU / N
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var tilt := 0.32 if i % 2 == 0 else 0.5   # abwechselnd steiler: wirkt räumlicher
		var ln := 0.075
		var wd := 0.034
		var base := out * 0.012
		var nrm := (Vector3.UP - out * 0.35).normalized()
		var rows := []   # je Abschnitt: [links, rechts, u]
		for k in SEG + 1:
			var u := float(k) / SEG
			var w := wd * pow(sin(PI * minf(u * 0.9 + 0.1, 1.0)), 0.7) if k < SEG else 0.0   # rund, vorne zu
			var c := base + out * ln * u
			c.y = ln * u * tan(tilt) * 0.6 + ln * ln * u * u * 2.2   # nach außen hin aufgebogen
			rows.append([c - side * w, c + side * w, u])
		for k in SEG:
			var r0: Array = rows[k]
			var r1: Array = rows[k + 1]
			for v in [[r0[0], r0[2]], [r0[1], r0[2]], [r1[1], r1[2]], [r0[0], r0[2]], [r1[1], r1[2]], [r1[0], r1[2]]]:
				st.set_normal(nrm)
				st.set_uv(Vector2(0.0, v[1]))
				st.add_vertex(v[0])
	# gewölbte Mitte
	const M := 8
	var top := Vector3(0, 0.022, 0)
	for k in M:
		var a0 := k * TAU / M
		var a1 := (k + 1) * TAU / M
		for q in [top, Vector3(cos(a0) * 0.024, 0.008, sin(a0) * 0.024), Vector3(cos(a1) * 0.024, 0.008, sin(a1) * 0.024)]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(q)
	return st.commit()


## Neues Gras (tools/make_grass_assets.py): Büschel aus gebogenen 3D-Halmen und drei Wiesenblumen aus Blender,
## Trampeln mit Zurückfedern, Wolkenschatten. false = das alte Gras (Büschel aus dem Code, Blumen aus Stiel + Blüte).
const NEW_GRASS := true
const GRASS_FADE := Vector2(34.0, 52.0)   # neues Gras wächst zwischen diesen Abständen weich aus dem Boden (statt aufzuploppen)
const GRASS_FAR := Vector2(100.0, 125.0)   # dahinter: wenige breite Karten mit fertigem Grasbild, bis hierhin sichtbar
const GRASS_FAR_STEP := 4   # je so viele Büschel eine Fernkarte
const GRASS_CARDS := true   # Rasen aus Gras-Karten (Shader zeichnet die Halme), false = Blender-Büschel
const TUFT_GLBS := ["res://assets/models/grass_tuft_a.glb", "res://assets/models/grass_tuft_b.glb"]
const FLOWER_GLBS := ["res://assets/models/flower_daisy.glb", "res://assets/models/flower_buttercup.glb", "res://assets/models/flower_poppy.glb"]
const BLOSSOM_TEX := "res://assets/textures/blossoms.png"   # 8 Foto-Blüten (tools/make_blossoms.py): Margerite, Mohn, Löwenzahn, Kornblume, Klee, Hahnenfuß, Ringelblume, Stiefmütterchen
const BLOSSOM_COLS := [Color(0.95, 0.95, 0.92), Color(0.9, 0.3, 0.2), Color(0.95, 0.85, 0.2), Color(0.4, 0.5, 0.95), Color(0.8, 0.5, 0.75), Color(0.97, 0.85, 0.15), Color(0.98, 0.6, 0.15), Color(0.55, 0.35, 0.8)]   # Kartenpunkte
var bloom_noise: FastNoiseLite


## 0..1: wie sehr hier eine Blumenwiese ist (außerhalb davon nur Gras). Eigener Zufall: Welt bleibt gleich.
const BLOOM := Vector2(0.16, 0.42)   # ab hier einzelne Blumen .. volle Blumenwiese


func bloom_at(x: float, z: float) -> float:
	if bloom_noise == null:
		bloom_noise = FastNoiseLite.new()
		bloom_noise.seed = world_seed + 5150
		bloom_noise.frequency = 0.02
	return smoothstep(BLOOM.x, BLOOM.y, bloom_noise.get_noise_2d(x, z))


## Welche Blüte auf dieser Wiese vorherrscht (jede Wiese hat ihre zwei Hauptsorten).
func bloom_species(x: float, z: float, r: float) -> int:
	var s := int((bloom_noise.get_noise_2d(x * 0.37 + 900.0, z * 0.37) * 0.5 + 0.5) * 8.0) % 8
	return s if r < 0.55 else ((s + 3) % 8 if r < 0.85 else int(r * 97.0) % 8)


## Blume: Stiel aus zwei gekreuzten schmalen Flächen, oben eine schräge Blüte aus dem Atlas (Feld i von 8).
func _blossom_mesh(i: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	const SH := 0.48   # kurzer Stängel: Blüte sitzt zwischen den Grasspitzen, wirkt nicht wie ein Bild am Stab
	st.set_color(Color(0.16, 0.42, 0.08))   # grasgrün: der Stängel geht zwischen den Halmen unter
	for q in 2:
		var s := Vector3(cos(q * PI / 2.0), 0, sin(q * PI / 2.0)) * 0.012
		for p in [[-1.0, 0.0], [1.0, 0.0], [1.0, 1.0], [-1.0, 0.0], [1.0, 1.0], [-1.0, 1.0]]:
			st.set_uv(Vector2(0.5, 0.5))
			st.set_uv2(Vector2(p[1], 0.0))
			st.add_vertex(s * p[0] + Vector3.UP * SH * p[1])
	st.set_color(Color.WHITE)
	var r := 0.07
	var b := Basis(Vector3.RIGHT, -0.55)   # leicht zur Seite geneigt: von vorn und von oben gut zu sehen
	var rim := [Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0)]
	for k in 8:   # flache Schale: die Blütenblätter stehen außen hoch
		for p: Vector2 in [Vector2.ZERO, rim[k], rim[(k + 1) % 8]]:
			st.set_uv(Vector2((i + (p.x * 0.5 + 0.5)) / 8.0, p.y * 0.5 + 0.5))
			st.set_uv2(Vector2(1.0, 1.0))
			st.set_color(Color.WHITE if p != Vector2.ZERO else Color(0.78, 0.78, 0.78))
			st.add_vertex(Vector3(0, SH, 0) + b * Vector3(p.x * r, 0.28 * r * p.length(), p.y * r))
	return st.commit()


## Globale Shaderwerte fürs Gras, falls project.godot sie (noch) nicht kennt.
func _grass_globals() -> void:
	var have := RenderingServer.global_shader_parameter_get_list()
	for g in [["trample_tex", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, null], ["trample_area", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO],
			["cloud_shadow", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO], ["sun_glow", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4.ZERO]]:
		if not have.has(StringName(g[0])):
			RenderingServer.global_shader_parameter_add(g[0], g[1], g[2])


const UNDERGROWTH := "res://assets/textures/undergrowth.png"   # tools/make_undergrowth.py: Zweige, Farnwedel, breites Blatt
## Büsche im Steinbruch, wo im Modell Stachelbüsche saßen (tools/quarry_bushes.py): Modellmaß x, y (Boden dort), z, Größe
const QUARRY_SHRUBS := [[0.336, 0.070, -0.738, 1.36], [0.225, 0.011, -0.899, 1.27], [0.252, 0.010, -0.901, 1.03], [0.377, 0.074, -0.772, 1.16], [0.818, 0.058, 0.552, 1.63], [0.863, 0.018, 0.487, 1.35], [0.845, 0.043, 0.450, 1.39], [0.620, 0.067, -0.664, 1.04], [0.670, 0.064, -0.665, 1.16], [0.696, 0.050, -0.665, 1.01], [-0.164, 0.008, -0.980, 1.35], [-0.245, 0.008, -0.920, 1.23], [-0.134, 0.010, -0.886, 1.10], [-0.167, 0.048, -0.846, 1.56], [-0.305, 0.011, -0.885, 1.56], [-0.135, 0.125, -0.436, 1.17], [-0.218, 0.059, -0.364, 1.06], [-0.078, 0.120, -0.459, 1.67], [-0.842, 0.044, 0.496, 1.39], [-0.859, 0.041, 0.476, 1.47], [-0.813, 0.080, 0.447, 1.16], [-0.640, 0.072, 0.732, 1.48], [-0.641, 0.080, 0.751, 1.56], [-0.688, 0.036, -0.700, 1.56], [-0.670, 0.069, -0.668, 1.43], [-0.614, 0.067, -0.640, 1.51], [0.840, 0.029, -0.275, 1.50], [0.843, 0.022, -0.256, 1.39], [-0.829, 0.017, -0.129, 1.22], [-0.837, 0.018, -0.225, 1.29], [-0.814, 0.035, -0.132, 1.65], [-0.777, 0.070, -0.371, 1.13], [-0.742, 0.062, -0.429, 1.28], [-0.875, 0.061, 0.262, 1.58], [-0.869, 0.057, 0.231, 1.18], [-0.836, 0.080, 0.233, 1.07], [-0.581, 0.006, 0.348, 1.31], [-0.601, 0.005, 0.342, 1.14], [0.758, 0.033, 0.672, 1.62], [0.762, 0.037, 0.661, 1.47]]
var _under: Array[Mesh] = []   # Farn, Wegerich, Busch
var _shrub_mat: ShaderMaterial


## Blattrosette aus gebogenen Karten: Farn (lange, überhängende Wedel) oder flaches Kraut. UV2 = (Höhe, 1) wie bei den Blüten.
func _rosette_mesh(n: int, ln: float, wd: float, rise: float, uv0: Vector2, sd: int) -> Mesh:
	var r := RandomNumberGenerator.new()
	r.seed = sd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in n:
		var a := i * TAU / n + r.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * wd * 0.5
		var l := ln * r.randf_range(0.75, 1.15)
		var up := rise * r.randf_range(0.8, 1.2)
		var tone := r.randf_range(0.8, 1.1)
		var p := func(t: float) -> Vector3: return out * l * (t * 0.9 + 0.03) + Vector3.UP * l * up * (t * 2.0 - t * t * 1.45)
		for s in 4:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var t: float = (s + q[1]) / 4.0
				st.set_color(Color(tone, tone, tone))
				st.set_uv(uv0 + Vector2(q[0] * 0.5, 0.5 - t * 0.5))
				st.set_uv2(Vector2(minf(1.0, t * up * 1.5), 1.0))
				st.add_vertex(p.call(t) + side * (q[0] * 2.0 - 1.0) + Vector3.UP * absf(q[0] - 0.5) * wd * 0.3)
	return st.commit()


## Busch: belaubte Zweige als Karten, vom Fuß nach allen Seiten; innen dunkler. Etwa 1 m hoch, 1,3 m breit.
func _shrub_mesh() -> Mesh:
	var r := RandomNumberGenerator.new()
	r.seed = 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 44:
		var a := i * 2.399963
		var el := lerpf(0.12, 1.45, pow((i + 0.5) / 44.0, 0.8))
		var d := Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el))
		var from := Vector3(d.x * 0.16, 0.02 + 0.22 * r.randf(), d.z * 0.16)
		var l := r.randf_range(0.5, 0.68)
		var side := d.cross(Vector3.UP).normalized().rotated(d, r.randf_range(-0.9, 0.9)) * l * 0.5
		var q0 := 0.5 * (i % 2)
		var tone := r.randf_range(0.8, 1.15)
		for s in 2:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var t: float = (s + q[1]) / 2.0
				var k := tone * lerpf(0.45, 1.0, t)
				st.set_color(Color(k, k, k))
				st.set_normal((d + Vector3.UP * 0.5).normalized())
				st.set_uv(Vector2(q0 + q[0] * 0.5, 0.5 - t * 0.5))
				st.add_vertex(from + d * l * t - Vector3.UP * 0.16 * t * t * l + side * (q[0] * 2.0 - 1.0))
	return st.commit()


func _undergrowth() -> Array[Mesh]:
	if _under.is_empty():
		_under = [_rosette_mesh(9, 0.72, 0.3, 0.75, Vector2(0.0, 0.5), 3), _rosette_mesh(7, 0.2, 0.1, 0.5, Vector2(0.5, 0.5), 4), _shrub_mesh()]
		_shrub_mat = ShaderMaterial.new()
		_shrub_mat.shader = preload("res://shaders/tree_leaf_card.gdshader")
		_shrub_mat.set_shader_parameter("albedo_tex", load(UNDERGROWTH))
	return _under


func _make_meadows() -> void:
	_undergrowth()
	_grass_globals()
	var new_tufts: Array = []
	var new_flowers: Array = []
	if NEW_GRASS:
		for p in ([] if GRASS_CARDS else TUFT_GLBS):
			var m := _glb_mesh(p)
			if m:
				new_tufts.append(m)
		if ResourceLoader.exists(BLOSSOM_TEX):   # Blumenwiesen mit Foto-Blüten statt der drei Blender-Blumen
			for i in 8:
				new_flowers.append(_blossom_mesh(i))
		else:
			for p in FLOWER_GLBS:
				var m := _glb_mesh(p)
				if m:
					new_flowers.append(m)
		if GRASS_CARDS:
			new_tufts.append(_grass_card_mesh())
		if new_tufts.is_empty():
			new_flowers.clear()   # Modelle fehlen: altes Gras
		else:
			var tr := preload("res://scripts/grass_trample.gd").new()
			tr.name = "GrassTrample"
			tr.world = self
			add_child(tr)
	# Grasbüschel: elf spitz zulaufende, leicht gebogene Halme verschiedener Länge
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brng := RandomNumberGenerator.new()
	brng.seed = 4242   # eigene Zufallsfolge: die Welt bleibt gleich
	for i in 11:
		var a := i * TAU / 11.0 + brng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var base := out * brng.randf_range(0.02, 0.14)
		var hgt := brng.randf_range(0.28, 0.55)
		var lean := brng.randf_range(0.06, 0.18)
		var w := brng.randf_range(0.03, 0.045)
		# zwei Abschnitte: unten breit, oben spitz, nach außen geneigt
		var p0 := base
		var p1 := base + out * lean * 0.4 + Vector3.UP * hgt * 0.55
		var p2 := base + out * lean + Vector3.UP * hgt
		st.set_normal(Vector3.UP)
		for v in [p0 - side * w, p0 + side * w, p1 + side * w * 0.6, p0 - side * w, p1 + side * w * 0.6, p1 - side * w * 0.6]:
			st.add_vertex(v)
		for v in [p1 - side * w * 0.6, p1 + side * w * 0.6, p2]:
			st.add_vertex(v)
	var tuft_mesh := st.commit()
	# Blumen: Stiel + Blüte; die Blütenfarbe kommt pro Exemplar
	var stem := BoxMesh.new()
	stem.size = Vector3(0.03, 0.4, 0.03)
	var head := _flower_head_mesh()
	var petals := [Color(0.95, 0.9, 0.3), Color(0.95, 0.95, 0.95), Color(0.85, 0.3, 0.35), Color(0.65, 0.45, 0.9), Color(0.4, 0.6, 1.0)]
	var up := Transform3D(Basis(), Vector3(0.12, 0, 0.05))
	# Dicht und großflächig, aber in Stücken mit Sichtweite: gezeichnet wird nur das Gras in der Nähe (keine FPS-Kosten
	# für die ganze Welt). Ob an einer Stelle Gras oder Erde/Kies/Pfad liegt, entscheidet der Grasshader genau wie das Gelände.
	const GC := GRASS_CHUNK
	var rock_cells := {}   # kein Gras, das durch Felsbrocken sticht
	for r in get_tree().get_nodes_in_group("field_rocks"):
		var rp: Vector3 = r.position
		rock_cells[Vector2i(floori(rp.x), floori(rp.z))] = true
	biome_amount(0, 0, BIOME_SNOW)   # Karten und Rauschen anlegen, bevor mehrere Kerne sie lesen
	bloom_at(0, 0)
	for m in mines:
		_mine_lid(m)
	for i in SIZE * SIZE:
		if is_nan(_corner_cache[i * 4]):
			cell_corners(i % SIZE - HALF, i / SIZE - HALF)
	var blossoms := ResourceLoader.exists(BLOSSOM_TEX)
	if _far_card == null and GRASS_CARDS:
		_far_card = _grass_far_mesh()
	var parts := []   # Wiesenstücke: auf allen Kernen gewürfelt, danach der Reihe nach eingesetzt
	var per := SIZE / GC
	parts.resize(per * per)
	_parallel(parts.size(), func(i):
		var part := _meadow_part(i % per * GC - HALF, i / per * GC - HALF, GC, rock_cells, petals, up, blossoms)
		if not new_tufts.is_empty() and not (part.tufts.is_empty() and part.under.all(func(u): return u[0].is_empty())):
			part.groups = _meadow_groups(new_tufts, new_flowers, part)
		var bare := PackedByteArray()   # Zellen ohne Gras: dort läuft die Wiese niedrig aus
		bare.resize(GC * GC)
		bare.fill(255)
		for c in part.tcell:
			bare[c.x + HALF - i % per * GC + (c.y + HALF - i / per * GC) * GC] = 0
		part.bare = bare
		parts[i] = part, _sample_places().map(func(p): return (p.x + HALF) / GC + (p.y + HALF) / GC * per))
	_gap_img = Image.create(SIZE, SIZE, false, Image.FORMAT_R8)
	for i in parts.size():
		_gap_img.blit_rect(Image.create_from_data(GC, GC, false, Image.FORMAT_R8, parts[i].bare), Rect2i(0, 0, GC, GC), Vector2i(i % per * GC, i / per * GC))
	_gap_tex = ImageTexture.create_from_image(_gap_img)
	for part in parts:
			var tufts: Array[Transform3D] = part.tufts
			var tcols: Array[Color] = part.tcols
			var tcell: Array[Vector2i] = part.tcell
			var flowers: Array[Transform3D] = part.flowers
			var fcols: Array[Color] = part.fcols
			var fcell: Array[Vector2i] = part.fcell
			if tufts.is_empty() and not part.has("groups"):
				continue
			if not new_tufts.is_empty():
				for grp in part.groups:
					var mmi := _add_multimesh(grp[0], [] as Array[Transform3D], [] as Array[Color], Vector3.ZERO, grp[3], grp[1])
					mmi.visibility_range_begin = grp[4]
					mmi.visibility_range_end = grp[5]
					mmi.set_meta("reach", Vector2(grp[4], grp[5]))
					mmi.add_to_group("grass_mm")
					mmi.visibility_range_end_margin = 0.0
					var key: Vector2i = part.key
					if not _grass_src.has(key):
						_grass_src[key] = []
					_grass_src[key].append([mmi, grp[2]])
				continue
			var tm := _add_multimesh(tuft_mesh, tufts, tcols, Vector3.ZERO, {"height": 0.5})
			tm.visibility_range_end = GRASS_RANGE
			tm.visibility_range_end_margin = 8.0
			for i in tufts.size():
				_grass_entry(tcell[i], tm, i)
			if flowers.is_empty():
				continue
			var green: Array[Color] = []
			green.resize(flowers.size())
			green.fill(Color(0.3, 0.55, 0.2))
			var sm := _add_multimesh(stem, flowers, green, Vector3(0, 0.2, 0), {"lift": 0.2, "height": 0.42})
			var hm := _add_multimesh(head, flowers, fcols, Vector3(0, 0.42, 0), {"lift": 0.42, "height": 0.42, "shade": 0.0})
			for m in [sm, hm]:
				m.visibility_range_end = GRASS_RANGE
				m.visibility_range_end_margin = 8.0
			for i in flowers.size():
				_grass_entry(fcell[i], sm, i)
				_grass_entry(fcell[i], hm, i)


## Büschel und Blumen eines Wiesenstücks auswürfeln (läuft auf mehreren Kernen: nur lesen, eigener Zufall je Stück).
func _meadow_part(cx: int, cz: int, gc: int, rock_cells: Dictionary, petals: Array, up: Transform3D, blossoms: bool) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = hash(Vector3i(world_seed + 4077, cx, cz))   # eigene Folge: verändert die übrige Welt nicht
	var tufts: Array[Transform3D] = []
	var tcols: Array[Color] = []
	var tcell: Array[Vector2i] = []
	var flowers: Array[Transform3D] = []
	var fcols: Array[Color] = []
	var fcell: Array[Vector2i] = []
	var veg: FastNoiseLite = veg_noise.duplicate()   # eigene Kopien und keine Aufrufe auf der Welt: sonst bremsen sich die Kerne
	var bloomn: FastNoiseLite = bloom_noise.duplicate()
	var bn := _biome_n
	var ug := RandomNumberGenerator.new()   # Farn, Kräuter und Büsche: eigener Zufall, die Wiese bleibt wie sie war
	ug.seed = g.seed + 1
	var under := []
	for i in 3:
		under.append([[] as Array[Transform3D], [] as Array[Color], []])
	for z in range(cz, cz + gc):
		for x in range(cx, cx + gc):
			if absi(x) > HALF - 4 or absi(z) > HALF - 4:
				continue
			var mx := x + 0.5
			var mz := z + 0.5
			var v := veg.get_noise_2d(mx, mz)
			var wood := v > FOREST - 0.06
			var clump := bloomn.get_noise_2d(mx * 3.0 + 400.0, mz * 3.0)   # Farn und Kräuter in Nestern
			var kind := -1
			var ur := ug.randf()
			var thick := not wood and bloomn.get_noise_2d(mx * 1.7 - 700.0, mz * 1.7) > 0.24   # Buschgruppen im offenen Land
			if wood and ur < 0.012 or not wood and ur < (0.07 if thick else 0.0012):
				kind = 2
			elif wood and clump > 0.05 and ur < 0.4:
				kind = 0
			elif not wood and clump > 0.1 and ur < 0.35:
				kind = 1
			var ux := x + ug.randf()
			var uz := z + ug.randf()
			var us := ug.randf_range(0.7, 1.3)
			if thick and kind == 2:
				us *= 1.35
			var ua := ug.randf() * TAU
			if kind >= 0 and Vector2(mx, mz).length() > CAMP_FLAT + 3.0:
				var ub := int((mx + HALF) / BIOME_RES) + int((mz + HALF) / BIOME_RES) * bn
				if maxf(_biome_snow[ub], _biome_sand[ub]) < 0.2 and not rock_cells.has(Vector2i(x, z)) and water_level(mx, mz) == -INF and not _grass_blocked(mx, mz) and not _near_ruin(mx, mz, 4):
					under[kind][0].append(Transform3D(Basis(Vector3.UP, ua).scaled(Vector3.ONE * us), Vector3(ux, top_y(ux, uz) - 0.02, uz)))
					under[kind][1].append(Color.WHITE)
					under[kind][2].append(Vector2i(x, z))
			if v > FOREST + 0.1 or Vector2(mx, mz).length() < CAMP_FLAT + 1.0:
				continue
			var bi := int((mx + HALF) / BIOME_RES) + int((mz + HALF) / BIOME_RES) * bn
			var bsn := _biome_snow[bi]
			var bsa := _biome_sand[bi]
			if fposmod(sin(x * 12.9898 + 5 * 78.233 + z * 37.719) * 43758.5453, 1.0) < maxf(bsn * 1.15, bsa * 1.15 - 0.01):
				continue   # kein Gras im Schnee, in der Wüste vereinzelt; am Übergang immer lichter
			var dens := 5 if v < MEADOW + 0.06 else (3 if v < FOREST else 1)   # Wiese dicht, offenes Land locker, Waldrand spärlich
			if NEW_GRASS:
				dens = 8 if v < MEADOW + 0.06 else (6 if v < FOREST else 2)   # neues Gras: dichter Rasen (feine Halme)
				if GRASS_CARDS:   # eine Karte deckt fast einen Quadratmeter; 3,6 bzw. 1,2 je Zelle
					var df := 3.6 if v < FOREST else 1.2
					dens = int(df) + (1 if g.randf() < df - int(df) else 0)
			if rock_cells.has(Vector2i(x, z)) or water_level(mx, mz) > -INF or _grass_blocked(mx, mz) or _near_ruin(mx, mz, 4):
				continue
			var tint := Color(0.3, 0.55, 0.2).lerp(Color(0.5, 0.66, 0.24), g.randf())
			var c := Vector2i(x, z)
			var ci := (x + HALF) + (z + HALF) * SIZE
			var soft := _hard_cache[ci] == 1   # nicht über einem Gang: Bodenhöhe direkt aus den Eckhöhen
			var y0 := _corner_cache[ci * 4]
			var y1 := _corner_cache[ci * 4 + 1]
			var y2 := _corner_cache[ci * 4 + 2]
			var y3 := _corner_cache[ci * 4 + 3]
			# hohes, strohiges Gras in Wellen neben kurzem Rasen
			var tall := smoothstep(-0.3, 0.45, bloomn.get_noise_2d(mx * 1.3 + 70.0, mz * 1.3 - 210.0))
			var hk := lerpf(0.68, 1.22, tall)
			tint = tint.lerp(Color(0.92, 0.74, 0.34), 0.8 * smoothstep(0.55, 0.95, tall))
			var sx := clampf((y1 - y0 + y2 - y3) * 0.5, -1.8, 1.8)   # Hangneigung: die breiten Karten werden mitgeschert, sonst stehen sie am Hang wie waagrechte Bretter in der Luft
			var sz := clampf((y3 - y0 + y2 - y1) * 0.5, -1.8, 1.8)
			for k in dens:
				var qx := x + g.randf()
				var qz := z + g.randf()
				var qy := 0.0
				if not soft:
					qy = top_y(qx, qz)
				elif qx - x >= qz - z:
					qy = y0 + (y1 - y0) * (qx - x) + (y2 - y1) * (qz - z)
				else:
					qy = y0 + (y2 - y3) * (qx - x) + (y3 - y0) * (qz - z)
				var tr := Transform3D(Basis(Vector3.UP, g.randf() * TAU).scaled(Vector3.ONE * g.randf_range(0.75, 1.35)), Vector3(qx, qy, qz))
				tr.basis.x.y = tr.basis.x.x * sx + tr.basis.x.z * sz
				tr.basis.z.y = tr.basis.z.x * sx + tr.basis.z.z * sz
				tufts.append(tr.scaled_local(Vector3(1.0, hk, 1.0)))
				tcols.append(tint.lerp(Color(0.38, 0.62, 0.18), g.randf() * 0.45))
				tcell.append(c)
				var fch := (0.07 if GRASS_CARDS else (0.025 if NEW_GRASS else 0.05))   # dichteres Gras: gleich viele Blumen je Fläche
				if GRASS_CARDS and blossoms:   # Blumen nur auf Blumenwiesen, dort reichlich
					fch = 0.012 + 1.1 * pow(smoothstep(BLOOM.x, BLOOM.y, bloomn.get_noise_2d(qx, qz)), 1.6) if v < FOREST else 0.0   # wie bloom_at
				for fi in (2 if fch > 1.0 and g.randf() < fch - 1.0 else (1 if g.randf() < fch else 0)):
					flowers.append(tr * up if fi == 0 else tr.translated_local(Vector3(-0.3, 0, 0.25)))
					fcols.append(petals[g.randi() % petals.size()])
					fcell.append(c)
	return {"key": Vector2i(cx, cz), "tufts": tufts, "tcols": tcols, "tcell": tcell, "flowers": flowers, "fcols": fcols, "fcell": fcell, "g": g, "under": under}


## Ein Gras-Stück mit den Blender-Modellen: Büschel abwechselnd aus den Varianten, Blumen nach Sorte getrennt.
## Ergebnis je Sorte: [Modell, Puffer für das MultiMesh, Zellen, Shaderwerte, sichtbar ab, sichtbar bis]
func _meadow_groups(tmeshes: Array, fmeshes: Array, part: Dictionary) -> Array:
	var tufts: Array[Transform3D] = part.tufts
	var tcols: Array[Color] = part.tcols
	var tcell: Array[Vector2i] = part.tcell
	var flowers: Array[Transform3D] = part.flowers
	var fcell: Array[Vector2i] = part.fcell
	var g: RandomNumberGenerator = part.g
	var groups := []   # [Modell, Transformationen, Farben, Zellen, Shaderwerte]
	for m in tmeshes:
		groups.append([m, [] as Array[Transform3D], [] as Array[Color], [], {"uv2h": 1.0, "height": 0.5, "cards": GRASS_CARDS}])
	for i in tufts.size():
		var grp: Array = groups[i % tmeshes.size()]
		grp[1].append(tufts[i])
		grp[2].append(tcols[i])
		grp[3].append(tcell[i])
	var fg := []
	var blossoms := fmeshes.size() == 8
	for m in fmeshes:
		fg.append([m, [] as Array[Transform3D], [] as Array[Color], [], {"uv2h": 1.0, "height": 0.48, "square": 0.0, "blossom": blossoms}])
	for i in flowers.size():
		if fg.is_empty():
			break
		var fo := flowers[i].origin
		var grp: Array = fg[bloom_species(fo.x, fo.z, g.randf())] if blossoms else fg[g.randi() % fg.size()]
		grp[1].append(flowers[i].scaled_local(Vector3.ONE * g.randf_range(0.85, 1.2)))
		grp[2].append(Color.WHITE)
		grp[3].append(fcell[i])
	var out := []
	for grp in groups + fg:
		if not grp[1].is_empty():
			# der Shader lässt jedes Stück selbst weich im Boden versinken (GRASS_FADE); das Stück fällt erst weg,
			# wenn auch seine fernste Ecke dahinter liegt (32-m-Stück: halbe Diagonale ~23 m)
			out.append([grp[0], _mm_buffer(grp[1], grp[2]), grp[3], grp[4], 0.0, GRASS_FADE.y + 24.0])
	for i in 3:
		var u: Array = part.under[i]
		if not u[0].is_empty():
			var look := {"shrub": true} if i == 2 else {"uv2h": 1.0, "height": 0.5, "square": 0.0, "blossom": true, "tex": UNDERGROWTH, "wild": 1.0}
			out.append([_under[i], _mm_buffer(u[0], u[1]), u[2], look, 0.0, 95.0 if i == 2 else GRASS_FADE.y + 24.0])
	if GRASS_CARDS and not tufts.is_empty():
		var fx: Array[Transform3D] = []
		var fcols: Array[Color] = []
		var fc := []
		for i in tufts.size():
			var bs := tufts[i].basis
			var steep := absf(bs.x.y) + absf(bs.z.y) > 0.4   # am Hang sieht man von vorn auf die Fläche: dort doppelt so dicht, sonst klafft der Boden
			if i % (GRASS_FAR_STEP / 2 if steep else GRASS_FAR_STEP) != 0:
				continue
			fx.append(tufts[i])
			fcols.append(tcols[i])
			fc.append(tcell[i])
		out.append([_far_card, _mm_buffer(fx, fcols), fc, {"uv2h": 1.0, "height": 0.5, "cards": true, "far_card": 1.0}, maxf(0.0, GRASS_FADE.x - 4.0 - 24.0), GRASS_FAR.y + 24.0])
	return out


var _far_card: Mesh


## Fernkarte: zwei gekreuzte, breite Flächen; das Bild zeigt je zwei Rasenkarten nebeneinander.
func _grass_far_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.set_color(Color.WHITE)
	for q in 2:
		var side := Vector3(cos(q * PI / 2 + 0.3), 0, sin(q * PI / 2 + 0.3)) * 1.0
		for p in [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 0.0], [1.0, 1.0], [0.0, 1.0]]:
			st.set_uv(Vector2(p[0], p[1]))
			st.set_uv2(Vector2(p[1], 0))
			st.add_vertex(side * (p[0] * 2.0 - 1.0) + Vector3.UP * p[1] * 0.5)
	return st.commit()


## Gras-Karte: drei senkrechte, über Kreuz stehende Flächen (je drei Abschnitte zum Biegen im Wind).
## UV.x quer, UV.y und UV2.x = Höhe 0..1; die Halme selbst zeichnet shaders/grass_cards.gdshader.
func _grass_card_mesh() -> Mesh:
	const W := 0.5    # halbe Breite einer Fläche
	const H := 0.5    # Höhe
	const SEG := 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.set_color(Color.WHITE)
	for q in 3:
		var a := q * PI / 3.0 + 0.3
		var side := Vector3(cos(a), 0, sin(a)) * W
		for s in SEG:
			var v0 := float(s) / SEG
			var v1 := float(s + 1) / SEG
			var quad := [[0.0, v0], [1.0, v0], [1.0, v1], [0.0, v0], [1.0, v1], [0.0, v1]]
			for p in quad:
				st.set_uv(Vector2(p[0], p[1]))
				st.set_uv2(Vector2(p[1], 0))
				st.add_vertex(side * (p[0] * 2.0 - 1.0) + Vector3.UP * p[1] * H)
	return st.commit()


## Lagen und Farben als fertiger MultiMesh-Puffer (16 Zahlen je Exemplar): einmal übergeben statt je Büschel zwei Aufrufe.
func _mm_buffer(xf: Array[Transform3D], cols: Array[Color]) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(xf.size() * 16)
	var k := 0
	for i in xf.size():
		var t := xf[i]
		var c := cols[i]
		var bx := t.basis.x
		var by := t.basis.y
		var bz := t.basis.z
		var o := t.origin
		b[k] = bx.x; b[k + 1] = by.x; b[k + 2] = bz.x; b[k + 3] = o.x
		b[k + 4] = bx.y; b[k + 5] = by.y; b[k + 6] = bz.y; b[k + 7] = o.y
		b[k + 8] = bx.z; b[k + 9] = by.z; b[k + 10] = bz.z; b[k + 11] = o.z
		b[k + 12] = c.r; b[k + 13] = c.g; b[k + 14] = c.b; b[k + 15] = c.a
		k += 16
	return b


const GRASS_CHUNK := 32
var _grass_src := {}   # Wiesenstück -> [[MultiMesh-Knoten, Zelle je Exemplar], ...]: kommt erst bei Bedarf in grass_at


## Büschel des Wiesenstücks, in dem diese Zelle liegt, in grass_at eintragen (erst wenn dort gegraben oder gemäht wird).
func _grass_load(c: Vector2i) -> void:
	var key := Vector2i(floori(float(c.x + HALF) / GRASS_CHUNK) * GRASS_CHUNK - HALF, floori(float(c.y + HALF) / GRASS_CHUNK) * GRASS_CHUNK - HALF)
	if not _grass_src.has(key):
		return
	for e in _grass_src[key]:
		for i in e[1].size():
			_grass_entry(e[1][i], e[0], i)
	_grass_src.erase(key)


func _grass_entry(c: Vector2i, mmi: MultiMeshInstance3D, i: int) -> void:
	if not grass_at.has(c):
		grass_at[c] = []
	grass_at[c].append([mmi, i])


var grass_at := {}   # Zelle -> [[MultiMesh-Knoten, Index], ...]: Grasbüschel und Blumen darauf
var dug := {}        # Zellen, deren Grasschicht schon abgegraben ist
var washed := {}     # Zellen, auf denen Wasser das Gras weggeschwemmt hat (Erde, Höhe bleibt)
var last_dig_grass := false   # letzter Spatenstich nahm Gras mit


## Gras und Blumen auf dieser Zelle verschwinden (beim Abgraben).
## Grasbüschel an dieser Stelle (oder direkt daneben) abmähen. true = es war Gras da.
func cut_grass(p: Vector3) -> bool:
	var ok := _cut_grass(p)
	if ok:
		net_send("grass", [p])
	return ok


func _cut_grass(p: Vector3) -> bool:
	# nur die Büschel direkt am Treffpunkt (die Wiese ist dicht: sonst verschwände die ganze Zelle mit 5 Büscheln)
	var c := Vector2i(floori(p.x), floori(p.z))
	var hit := []   # [Abstand, Zelle, Eintrag]
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var n: Vector2i = c + Vector2i(dx, dz)
			_grass_load(n)
			if not grass_at.has(n):
				continue
			for g in grass_at[n]:
				var mmi: MultiMeshInstance3D = g[0]
				var o: Vector3 = mmi.global_transform * mmi.multimesh.get_instance_transform(g[1]).origin
				var d := Vector2(o.x - p.x, o.z - p.z).length()
				if d < 0.55:
					hit.append([d, n, g])
	if hit.is_empty():
		return false
	hit.sort_custom(func(a, b): return a[0] < b[0])
	var near: float = hit[0][0]
	for h in hit:
		if h[0] > near + 0.25:   # der nächste Büschel und was direkt daneben steht (Blume auf dem Büschel)
			break
		var g: Array = h[2]
		_hide_tuft(g[0], g[1])
		grass_at[h[1]].erase(g)
		if grass_at[h[1]].is_empty():
			grass_at.erase(h[1])
			_grass_gap(h[1])
	return true


## Büschel unsichtbar machen: an Ort und Stelle auf Null schrumpfen. (Früher weit nach unten geschoben –
## das blähte den Rahmen des ganzen Gras-Stücks auf, und die Sichtweite blendete dann viele Quadratmeter aus.)
func _hide_tuft(mmi: MultiMeshInstance3D, i: int) -> void:
	var o: Vector3 = mmi.multimesh.get_instance_transform(i).origin
	mmi.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), o))


## Gras unter einem Bauwerk: auf dem Feld und die Büschel dicht daneben, deren Halme sonst hineinragen.
func _grass_clear(c: Vector2i) -> void:
	_remove_grass(c)
	var r := Rect2(c.x - 0.25, c.y - 0.25, 1.5, 1.5)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var n := c + Vector2i(dx, dz)
			_grass_load(n)
			if not grass_at.has(n):
				continue
			for g in grass_at[n].duplicate():
				var o: Vector3 = g[0].global_transform * g[0].multimesh.get_instance_transform(g[1]).origin
				if r.has_point(Vector2(o.x, o.z)):
					_hide_tuft(g[0], g[1])
					grass_at[n].erase(g)
			if grass_at[n].is_empty():
				grass_at.erase(n)
				_grass_gap(n)


func _remove_grass(c: Vector2i) -> bool:
	_grass_load(c)
	if not grass_at.has(c):
		return false
	for g in grass_at[c]:
		_hide_tuft(g[0], g[1])
	grass_at.erase(c)
	_grass_gap(c)
	return true


var _gap_img: Image         # 255 = Zelle ohne Gras (grass_body.gdshaderinc: Büschel daneben werden niedrig und rund)
var _gap_tex: ImageTexture
var _gap_new := false


func _grass_gap(c: Vector2i) -> void:
	if _gap_img == null or absi(c.x) >= HALF or absi(c.y) >= HALF:
		return
	_gap_img.set_pixel(c.x + HALF, c.y + HALF, Color.WHITE)
	if not _gap_new:   # viele Zellen auf einmal: nur ein Hochladen
		_gap_new = true
		(func():
			_gap_new = false
			_gap_tex.update(_gap_img)).call_deferred()


## Wasser über der Wiese: Gras und Blumen schwemmt es weg, zurück bleibt Erde (Höhe bleibt, kein Spatenstich).
## Im Mehrspieler entscheidet der Host und schickt die Felder ("wash"): bei allen dieselben Stellen.
func wash_grass(cells: Array) -> void:
	if Net.is_client() and not net_quiet:
		return
	var new := []
	for c: Vector2i in cells:
		if washed.has(c) or dug.has(c):
			continue
		washed[c] = true
		_remove_grass(c)
		_soil_dug(c)
		new.append(c)
	if not new.is_empty():
		if soil_tex != null:
			soil_tex.update(soil_img)
		net_send("wash", [new])


var grass_mats: Array = []   # Wind-Shader der Wiesen (Stärke folgt dem Wetter)
var _grass_mat_cache := {}   # Wind-Werte -> gemeinsames Material


## wind: Werte für den Gras-Wind-Shader (lift/height/shade); leer = einfaches Material ohne Wiegen.
func _add_multimesh(mesh: Mesh, xforms: Array[Transform3D], cols: Array[Color], offset := Vector3.ZERO, wind := {}, buffer := PackedFloat32Array()) -> MultiMeshInstance3D:
	var mat: Material
	if wind.has("shrub"):
		mat = _shrub_mat
	elif wind.is_empty():
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 1.0
		mat = sm
	elif _grass_mat_cache.has(str(wind)):   # ein Material je Sorte, auch bei vielen Gras-Stücken
		mat = _grass_mat_cache[str(wind)]
	else:
		var gm := ShaderMaterial.new()
		gm.shader = preload("res://shaders/grass_cards.gdshader") if wind.get("cards", false) else (preload("res://shaders/grass_blossom.gdshader") if wind.get("blossom", false) else preload("res://shaders/grass.gdshader"))
		for k in wind:
			if k not in ["cards", "blossom", "tex"]:
				gm.set_shader_parameter(k, wind[k])
		if wind.get("blossom", false):
			gm.set_shader_parameter("blossom_tex", load(wind.get("tex", BLOSSOM_TEX)))
		# Bodenkarten und Kachelnummern wie im Geländeshader: Gras nur, wo der Boden Gras zeigt
		var tmat := _terrain_material()
		for k in ["splat", "soil", "texel", "world_half", "world_size", "biome_map", "variation", "slope_dirt", "slope_rock",
				"t_grass", "t_dirt", "t_stone", "t_gravel", "t_moss", "t_leaf", "t_path", "t_dead", "t_barren", "t_tar", "t_cave", "t_rock"]:
			var v = tmat.get_shader_parameter(k)
			if v != null:
				gm.set_shader_parameter(k, v)
		gm.set_shader_parameter("ground_check", 1.0 if tmat.get_shader_parameter("splat") != null else 0.0)
		gm.set_shader_parameter("fade", GRASS_FADE if NEW_GRASS else Vector2(1e5, 1e5 + 1.0))
		if wind.has("far_card"):
			gm.set_shader_parameter("fade", GRASS_FAR)
			gm.set_shader_parameter("fade_in", Vector2(GRASS_FADE.x - 4.0, GRASS_FADE.y - 8.0))
			gm.set_shader_parameter("far_tex", load("res://assets/textures/grass_far.png"))
		gm.set_shader_parameter("gap", _gap_tex)
		grass_mats.append(gm)
		_grass_mat_cache[str(wind)] = gm
		mat = gm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size() if buffer.is_empty() else buffer.size() / 16
	if not buffer.is_empty():
		mm.buffer = buffer
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i].translated_local(offset))
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


const ROCK_STEP := 0.62   # so weit sitzt der obere Stein über dem unteren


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
		b = _make_harvestable(st, mat, Vector3(x + 0.5, y, z + 0.5), Vector3(1, 1, 1), "iron_ore", 6, 1)
		b.every = 3
	else:     # 4 Schläge, insgesamt 2 Stein
		b = _make_harvestable(st, mat, Vector3(x + 0.5, y, z + 0.5), Vector3(1, 1, 1), "stone", 4, 1)
	b.chip_h = 0.5
	b.set_meta("cell", Vector3i(x, y, z))   # für den Spielstand
	_rock_look(b, Vector3(1, 1, 1), x * 73 + y * 31 + z * 17, "copper" if copper else ("iron" if ore else "stone"), y > h_at(x, z))
	if _rock_mesh != null and y - h_at(x, z) in [0, 1]:   # auf der sichtbaren, schrägen Oberfläche statt auf der Rasterhöhe (Erz in Dungeons bleibt, wo es ist)
		b.position.y = ground_y(x + 0.5, z + 0.5) + (ROCK_STEP if y > h_at(x, z) else 0.0)
	return b


## Felsmodell (stone_rock.glb, aus deinem Stein.glb): statt des Würfels 2–3 verschieden große, gedrehte Steine,
## die zusammen die Hitbox füllen. Erz: Stein mit Farbstich. Ohne Modell bleibt der Würfel.
var _rock_mesh: Mesh = null
var _rock_mats := {}
var _rock_tried := false

func _rock_look(b: StaticBody3D, size: Vector3, seed: int, kind: String, upper := false) -> void:
	if not _rock_tried:
		_rock_tried = true
		_rock_mesh = _glb_mesh("res://assets/models/stone_rock.glb")
	if _rock_mesh == null:
		return
	if not _rock_mats.has(kind):
		var col: Color = {"stone": Color(1, 1, 1), "iron": Color(1.0, 0.72, 0.58), "copper": Color(1.0, 0.78, 0.5), "cave": Color(0.78, 0.78, 0.8), "silver": Color(0.92, 0.96, 1.0)}[kind]
		_rock_mats[kind] = _rock_shader(_rock_mesh.surface_get_material(0), {"tint": col, "grain": 0.8, "damp_h": 0.3,
			"moss": 1.0 if kind == "stone" else (0.4 if kind in ["iron", "copper"] else 0.0),
			"metal": 0.7 if kind == "silver" else 0.0, "rough": 0.3 if kind == "silver" else 0.9})   # Silberadern glänzen
	for c in b.get_children():
		if c is MeshInstance3D:
			b.remove_child(c)
			c.queue_free()
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var n := r.randi_range(3, 4)
	var sink := 0.2 if upper else 0.07   # oberer Stein sitzt in den unteren, untere liegen auf dem Boden
	var top := 0.3
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = _rock_mesh
		mi.material_override = _rock_mats[kind]
		var big := i == 0
		# ein breiter, flacher Hauptstein und kleinere, gekippte Steine, die in ihn und in die Nachbarfelder ragen:
		# zusammen ein Haufen statt einzelner Kugeln je Feld
		var s := size.x * (r.randf_range(1.25, 1.5) if big else r.randf_range(0.55, 0.85))
		var hs := size.y * (r.randf_range(0.95, 1.2) if big else r.randf_range(0.7, 1.05))   # Modell ist ~0,71 hoch
		var off := Vector3(r.randf_range(-0.12, 0.12), 0, r.randf_range(-0.12, 0.12)) * size.x if big else Vector3(r.randf_range(-0.55, 0.55), r.randf_range(-0.2, 0.0) if upper else r.randf_range(0.0, 0.25), r.randf_range(-0.55, 0.55)) * size.x
		var bas := Basis(Vector3.UP, r.randf() * TAU)
		bas = Basis(Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized(), r.randf_range(0.0, 0.25 if big else 0.6)) * bas
		mi.transform = Transform3D(bas.scaled(Vector3(s, hs, s)), off - Vector3(0, sink * size.y, 0))
		mi.visibility_range_end = FAR
		mi.visibility_range_end_margin = 10.0
		b.add_child(mi)
		if big:
			top = (mi.transform * _rock_mesh.get_aabb()).end.y * 0.92   # gekippte Hülle ist etwas zu hoch
	for c in b.get_children():   # Hitbox so hoch wie der Stein
		if c is CollisionShape3D:
			(c.shape as BoxShape3D).size.y = top + 0.1
			c.position.y = top * 0.5 - 0.05


var _rock_shaders: Array[ShaderMaterial] = []   # für die Nässe bei Regen


## Fels mit feinen Rissen, Moos und feuchtem Fuß (shaders/rock.gdshader) aus dem Material eines Modells.
func _rock_shader(from: Material, values: Dictionary) -> ShaderMaterial:
	var b := from as BaseMaterial3D
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/rock.gdshader")
	m.set_shader_parameter("base_tex", b.albedo_texture)
	m.set_shader_parameter("normal_tex", b.normal_texture)
	for k in ["rock_c", "rock_n", "moss_c"]:
		m.set_shader_parameter(k, load("res://assets/ground/%s.webp" % k))
	for k in values:
		m.set_shader_parameter(k, values[k])
	_rock_shaders.append(m)
	return m


## Steinklumpen für den Haufen im Höhlenende: kleiner, schief liegend, dunkel wie Höhlengestein.
func _rock_lump(mat: Material, pos: Vector3, s: float, ore: String, turn: float) -> StaticBody3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tex := Tex.COPPER_ORE if ore == "copper" else (Tex.IRON_ORE if ore in ["iron", "silver"] else Tex.STONE)
	var col := Color(0.42, 0.41, 0.43) if ore == "stone" else Color(0.6, 0.58, 0.58)
	_cube(st, Vector3(-s / 2.0, 0, -s / 2.0), col, s, tex)
	var item: String = {"copper": "copper_ore", "iron": "iron_ore", "silver": "silver_ore"}.get(ore, "stone")
	var b := _make_harvestable(st, mat, pos, Vector3(s, s, s), item, {"copper": 5, "iron": 6, "silver": 7}.get(ore, 4), 1)
	b.every = {"copper": 2, "iron": 3, "silver": 3}.get(ore, 2)
	b.chip_h = s * 0.5
	b.rotation = Vector3(0.12 * sin(turn), turn, 0.1 * cos(turn * 1.3))
	_rock_look(b, Vector3(s, s, s) * 1.15, int(turn * 1000.0) + int(pos.x * 7.0), ore if ore != "stone" else "cave")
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
const RUIN_FLAT := 10.5   # ebener Grund um die Ruine (äußere Mauer steht bei ±7)


## Ruinen aus den Modellen des Spielers (Ruine1/Ruine2, verkleinert) statt Blöcken; Truhe und Wächter bleiben.
const USE_RUIN_MODELS := true
const Ivy := preload("res://scripts/ivy.gd")
const RUIN_MODELS := ["res://assets/models/ruin_model1.glb", "res://assets/models/ruin_model2.glb", "res://assets/models/ruin_model3.glb"]


func _make_ruins() -> void:
	var mat := _block_material()
	for ri in ruins.size():
		var r: Dictionary = ruins[ri]
		var cx: int = r.center.x
		var cz: int = r.center.y
		var h: int = r.h
		var dr := RandomNumberGenerator.new()   # eigener Zufall für die neuen Teile: übrige Welt bleibt gleich
		dr.seed = world_seed + 5150 + ri * 977
		var roofed := dr.randf() < 0.55   # Halle mit (teils eingestürztem) Dach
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
				var old_wh := wh
				if roofed:   # Halle: Mauern tragen das Dach (Ecken ragen als Türmchen darüber)
					wh = 5 if abs(i) == 4 else 4
				for y in wh:
					# alte Mauer: unten oft bemoost, sonst rissige Ziegel oder Bruchstein
					var roll := rng.randf() if y < old_wh else dr.randf()   # Hauptzufall wie vorher (Welt bleibt gleich)
					if roofed and abs(i) < 4 and ((y == 2 and posmod(i, 3) == 0) or (y == 3 and _hash01(x, y, z) < 0.3)):
						continue   # Fensterloch / bröckelnde Mauerkrone
					var mossy := roll < (0.55 if y == 0 else 0.25)
					var tex := Tex.MOSSY_STONE if mossy else (Tex.CRACKED_BRICK if _hash01(x, y, z) < 0.6 else Tex.CAVE_STONE)
					_ruin_block(st, body, Vector3(x, h + y, z), _grey(x, y, z, 0.05), tex)
		# Bodenplatten im Hof
		for i in 14:
			var x := cx + rng.randi_range(-3, 3)
			var z := cz + rng.randi_range(-3, 3)
			_cube(st, Vector3(x, h - 0.85, z), _grey(x, 0, z, 0.1), 1.0, Tex.COBBLE)   # Pflastersteine im Hof
		_ruin_extras(st, body, dr, cx, cz, h, roofed)
		if USE_RUIN_MODELS:   # Blöcke wurden nur für den gleichen Weltzufall gebaut: weg damit, Modell hin
			body.free()
			var rm := Node3D.new()
			rm.name = "Ruin"
			rm.position = Vector3(cx + 0.5, h - 0.1, cz + 0.5)
			rm.rotation.y = dr.randi_range(0, 3) * PI / 2.0
			add_child(rm)
			_fit_model(rm, RUIN_MODELS[ri % RUIN_MODELS.size()], Vector3(15.0, 7.0, 15.0))
			for m: MeshInstance3D in rm.find_children("*", "MeshInstance3D", true, false):
				m.create_trimesh_collision()
			var clime := biome(cx, cz)
			mossy(rm, 0.12 if clime == BIOME_DESERT else 0.3, Color(1.15, 1.0, 0.78) if clime == BIOME_DESERT else Color(0.92, 0.93, 0.9))
			for m: MeshInstance3D in rm.find_children("*", "MeshInstance3D", true, false):
				if m.material_override is ShaderMaterial:
					var sm: ShaderMaterial = m.material_override
					sm.set_shader_parameter("courses", 1.0)
					sm.set_shader_parameter("stone", preload("res://assets/textures/wall_stone.png"))
					sm.set_shader_parameter("stone_n", preload("res://assets/textures/wall_stone_n.png"))
					if clime != BIOME_DESERT:
						sm.set_shader_parameter("moss_tint", Vector3(0.72, 0.68, 0.55))
				if clime != BIOME_DESERT:
					Ivy.grow(rm, m, dr.seed, 8 if clime == BIOME_SNOW else 16, 4.5)
			far_cull(rm, 160.0)
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mat
			body.add_child(mi)
		_make_chest(Vector3(cx + 0.5, h, cz + 0.5), _pool_loot("ruin", Vector3(cx, h, cz), ri), r.blueprint)
		r.chest = get_child(-1).key()
		for i in r.guards.size():
			var a: float = TAU * i / r.guards.size()
			var pos := Vector3(cx + cos(a) * 2.5, h + 0.3, cz + sin(a) * 2.5)
			var e = _spawn_enemy(r.guards[i], pos)
			e.guard = true
			e.home = Vector3(cx + 0.5, h, cz + 0.5)   # Ruinenmitte: dort wandern sie herum
			_site_guard(e, "ruins", ri)


## Mehr Ruine: zerfallene Außenmauer (±7) mit Torpfeilern, Säulenstümpfe, Schutt;
## bei einer Halle ein gestuftes Steindach mit eingebrochenem Loch und Trümmern darunter.
func _ruin_extras(st: SurfaceTool, body: StaticBody3D, dr: RandomNumberGenerator, cx: int, cz: int, h: int, roofed: bool) -> void:
	var stone := func(x: int, y: int, z: int) -> int:
		var k := _hash01(x, y + 7, z)
		return Tex.MOSSY_STONE if k < 0.35 else (Tex.CRACKED_BRICK if k < 0.75 else Tex.CAVE_STONE)
	var gate := dr.randi_range(0, 3)   # Seite mit Tor in der Außenmauer
	for i in range(-7, 8):
		for side in 4:
			var x := cx + (i if side < 2 else (-7 if side == 2 else 7))
			var z := cz + ((-7 if side == 0 else 7) if side < 2 else i)
			if side == gate and absi(i) <= 1:
				continue   # Tor
			var wh := dr.randi_range(0, 2) if dr.randf() < 0.7 else 0
			if side == gate and absi(i) == 2:
				wh = 3   # Torpfeiler
			for y in wh:
				_ruin_block(st, body, Vector3(x, h + y, z), _grey(x, y, z, 0.05), stone.call(x, y, z))
	if roofed:
		var hole := Vector2(dr.randf_range(-2.5, 2.5), dr.randf_range(-2.5, 2.5))   # eingestürzte Stelle
		var hole_r := dr.randf_range(2.6, 3.6)
		for layer in 3:   # gestuftes Dach: 9x9, 7x7, 5x5
			var e := 4 - layer
			for dx in range(-e, e + 1):
				for dz in range(-e, e + 1):
					if layer < 2 and absi(dx) < e and absi(dz) < e:
						continue   # nur der Rand jeder Stufe, oben die Platte
					var d := Vector2(dx, dz).distance_to(hole)
					if d < hole_r + _hash01(cx + dx, layer, cz + dz) * 1.2:
						continue   # Loch im Dach
					var x := cx + dx
					var z := cz + dz
					var y := 4 + layer
					_ruin_block(st, body, Vector3(x, h + y, z), _grey(x, y, z, 0.06), Tex.CRACKED_BRICK if _hash01(x, y, z) < 0.7 else Tex.MOSSY_STONE)
		for k in 5:   # heruntergefallene Dachsteine unter dem Loch
			var x := cx + roundi(hole.x + dr.randf_range(-1.5, 1.5))
			var z := cz + roundi(hole.y + dr.randf_range(-1.5, 1.5))
			if absi(x - cx) <= 3 and absi(z - cz) <= 3 and not (x == cx and z == cz):
				_ruin_block(st, body, Vector3(x, h, z), _grey(x, 0, z, 0.08), Tex.CRACKED_BRICK)
	else:
		for corner in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2)]:   # Säulenstümpfe im Hof
			var ph := dr.randi_range(1, 4)
			for y in ph:
				var x: int = cx + corner.x
				var z: int = cz + corner.y
				_ruin_block(st, body, Vector3(x, h + y, z), _grey(x, y, z, 0.04), Tex.CAVE_STONE if y < ph - 1 or ph < 3 else Tex.CRACKED_BRICK)
	for k in 10:   # Schutt zwischen den Mauern
		var a := dr.randf() * TAU
		var rr := dr.randf_range(5.0, 6.2)
		var x := cx + roundi(cos(a) * rr)
		var z := cz + roundi(sin(a) * rr)
		if absi(x - cx) != 7 and absi(z - cz) != 7 and absi(x - cx) != 4 and absi(z - cz) != 4:
			_ruin_block(st, body, Vector3(x, h, z), _grey(x, 0, z, 0.08), stone.call(x, 0, z))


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
# ---------------------------------------------------------------- Steinkreise, verlassene Brunnen, Bäche
## Eigener Zufall (aus dem Seed), damit der übrige Weltaufbau gleich bleibt.
var landmarks: Array = []      # {"kind": "circle"/"well", "center": Vector2i, "h": int, "looted": bool}
var stream_cells := {}         # Bachzelle (Vector2i) -> Wasserspiegel (Blockhöhe)
var bank_cells := {}           # Felder direkt am Bach: genau auf Uferhöhe, nicht weit geglättet
var bank_keep := {}            # Felder an Bauten aus älteren Spielständen: Ufer dort nicht anheben
var streams: Array = []         # je Bach {"cells": Feld -> Wasserspiegel, "hi", "lo": Seenummern}
var mount_streams := true        # Quellen am Hang mit einem Bach zum See (mountain_streams.gd)
var oasis := true                # in der Wüste liegen immer zwei Oasen (nur neue Welten)
var high_lake := true            # der See am Dorf liegt höher als das Dorf (nur neue Welten)
var water_fx: Node3D = preload("res://scripts/water_fx.gd").new()   # Strömung, Spritzer, Ringe
var live_water: Node3D          # lebendiges Wasser, sobald jemand am Ufer gräbt (live_water.gd)
var stream_dir := {}           # Bachzelle -> Fließrichtung (Vector2, vom höheren zum tieferen See)
const RivalScript := preload("res://scripts/rival.gd")
var diplo: Node = preload("res://scripts/diplomacy.gd").new()   # Ruf und Verträge
var tax: Node3D = preload("res://scripts/tax.gd").new()   # Abgaben an den König
var rivals: Node3D      # fremde Lager (rival.gd)
var heating: Node       # Heizen mit Holz und Kohle (heating.gd)
const LandmarkScript := preload("res://scripts/landmark.gd")


func _fade_light(n: Node) -> void:
	if not n is OmniLight3D or n == fire_light:
		return
	var l: OmniLight3D = n
	if l.distance_fade_enabled:
		return
	l.distance_fade_enabled = true
	l.distance_fade_begin = 26.0 + l.omni_range
	l.distance_fade_length = 8.0
	l.shadow_enabled = false


func _set_h(c: Vector2i, h: int) -> void:
	if c.x < -HALF or c.x >= HALF or c.y < -HALF or c.y >= HALF:
		return
	heights[(c.x + HALF) + (c.y + HALF) * SIZE] = maxi(1, h)


## Frei von Lager, Ruinen, Burgen, Feindlagern, Höhlen, Gewölben, Pechquellen und Landmarken?
func _wild_free(c: Vector2i, margin: float) -> bool:
	var p := Vector2(c.x + 0.5, c.y + 0.5)
	if p.length() < CAMP_FLAT + 10.0 + margin or coast_d(p.x, p.y) > HALF - 14:
		return false
	if river and river_out(p.x, p.y) < River.BANK + margin:
		return false
	if _near_ruin(p.x, p.y, 12.0 + margin) or quarry_d(p.x, p.y) < QUARRY_S + 10.0 + margin:
		return false
	for cv in caves:
		if maxf(absf(p.x - cv.center.x), absf(p.y - cv.center.y)) < castle_style(cv).r + 10.0 + margin:
			return false
	for cp in camps:
		if maxf(absf(p.x - cp.center.x), absf(p.y - cp.center.y)) < CAMP_RING + 8.0 + margin:
			return false
	for m in mines:
		for o in [Vector2i.ZERO, Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
			if m.zone.has(c + o):
				return false
		if Vector2(m.start).distance_to(p) < 10.0 + margin:
			return false
	for dg in dungeons:
		if Vector2(dg.center).distance_to(p) < 30.0 + margin:
			return false
	for o in [Vector2i.ZERO, Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
		if not dungeon_cell(c.x + o.x, c.y + o.y).is_empty():
			return false
	for ps in pitch_spots:
		if Vector2(ps.center).distance_to(p) < 10.0 + margin:
			return false
	for lm in landmarks:
		if Vector2(lm.center).distance_to(p) < lm.get("r", 6.0) + 3.0 + margin:
			return false
	return true


func _plan_landmarks(save := {}) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + 1337
	landmarks = []
	for kind in ["circle", "well", "circle", "well", "well", "circle"]:
		for attempt in 120:
			var a := r.randf() * TAU
			var d := r.randf_range(_sp(45.0), _sp(205.0))
			var c := Vector2i(roundi(cos(a) * d), roundi(sin(a) * d))
			if not _wild_free(c, 20.0):
				continue
			var near_lake := false
			for l in lakes:
				if Vector2(l.center).distance_to(Vector2(c)) < l.r + 12.0:
					near_lake = true
			if near_lake:
				continue
			var lo := 999
			var hi := -999
			for dx in range(-5, 6):
				for dz in range(-5, 6):
					var h := h_at(c.x + dx, c.y + dz)
					lo = mini(lo, h)
					hi = maxi(hi, h)
			if hi - lo > 3:
				continue   # zu steil
			landmarks.append({"kind": kind, "center": c, "h": h_at(c.x, c.y), "looted": false})
			break
	# Wüste: Pyramiden und Wüstengräber (eigener Zufall, nach den übrigen Orten: der Rest der Welt bleibt gleich)
	var dr := RandomNumberGenerator.new()
	dr.seed = world_seed + 2468
	for kind in ["pyramid", "tomb", "tomb", "pyramid", "tomb"]:
		var rad := (PYR_R if ResourceLoader.exists(PYR_MODEL) else 11.0) if kind == "pyramid" else 6.5
		for attempt in 250:
			var c := Vector2i(roundi(dr.randf_range(-HALF + 30, HALF - 30)), roundi(dr.randf_range(SAND_LINE + 10.0, HALF - 26.0)))
			if biome_amount(c.x, c.y, BIOME_DESERT) < 0.8 or not _wild_free(c, 14.0 + rad):
				continue
			if lakes.any(func(l): return Vector2(l.center).distance_to(Vector2(c)) < l.r + rad + 8.0):
				continue
			var lo := 999
			var hi := -999
			var ri := int(rad)
			for dx in range(-ri, ri + 1, 2):
				for dz in range(-ri, ri + 1, 2):
					var hh := h_at(c.x + dx, c.y + dz)
					lo = mini(lo, hh)
					hi = maxi(hi, hh)
			if hi - lo > (7 if kind == "pyramid" else 4):
				continue
			landmarks.append({"kind": kind, "center": c, "h": h_at(c.x, c.y), "looted": false, "r": rad, "face": dr.randi() % 4})
			break
	RivalScript.plan(self, save)   # vier fremde Lager mit eigener KI
	# ebener Platz mit sanftem Übergang
	for lm in landmarks:
		var c: Vector2i = lm.center
		var h0: int = lm.h
		var r0: float = lm.get("r", 6.0)
		var bl: float = lm.get("blend", 4.0)
		var ro := ceili(r0 + bl)
		for dx in range(-ro, ro + 1):
			for dz in range(-ro, ro + 1):
				var rd := Vector2(dx, dz).length()
				var n := c + Vector2i(dx, dz)
				if rd < r0:
					_set_h(n, h0)
				elif rd < r0 + bl:
					_set_h(n, roundi(lerpf(h0, h_at(n.x, n.y), (rd - r0) / bl)))


## Manche Seen werden größer (bis doppelt), wo Platz ist und das Gelände ringsum flach genug.
## Entscheidung aus dem Platz (Hash), ohne den Welt-Zufall zu verstellen.
func _grow_lakes(noise: FastNoiseLite) -> void:
	for l in lakes:
		var c: Vector2 = Vector2(l.center)
		var hv := _hash01(roundi(c.x), 77, roundi(c.y))
		if hv > 0.6 or c.length() < 70.0:
			continue
		var reach := 0.0
		var nr: float = l.r
		for f in [2.0, 1.75, 1.5, 1.3]:   # so groß, wie Platz ist (höchstens doppelt)
			nr = l.r * f
			reach = nr * LAKE_WOB
			var free := true
			for o in ruins + caves + camps + lakes + dungeons:
				if o != l and o.has("center") and Vector2(o.center).distance_to(c) < reach + o.get("r", 6.0) * (LAKE_WOB if o in lakes else 1.0) + 6.0:
					free = false
			for m in mines:
				if Vector2(m.start).distance_to(c) < reach + 12.0:
					free = false
			if quarry_d(c.x, c.y) < reach + QUARRY_S + 8.0:
				free = false
			if free:
				break
			nr = l.r
		if nr <= l.r or coast_d(c.x, c.y) > HALF - SEA_BAND - 30.0 - reach:
			continue
		var lo := 999.0
		var hi := -999.0
		for k in 16:   # Ring um den neuen Uferrand: flach und kein Berg
			var q := c + Vector2.from_angle(k * TAU / 16.0) * (reach + 3.0)
			var hh := _noise_h(noise, q.x, q.y)
			lo = minf(lo, hh)
			hi = maxf(hi, hh)
		if hi - lo <= 7.0 and hi <= l.h + 6.0:
			l.r = nr


## Bäche: jeder See ist mit seinen zwei nächsten Nachbarn verbunden (wenn nah genug und der Weg frei ist).
## Das Wasser fließt vom höheren See zum tieferen, folgt dem Gelände nach unten und stürzt
## an Stufen als kleiner Wasserfall hinab. Die Ufer werden flach abgeböscht (begehbar).
const MountainStreams := preload("res://scripts/mountain_streams.gd")


func _carve_streams() -> void:
	stream_cells = {}
	streams = []
	_mouth_cache = {}
	stream_dir = {}
	var pairs := []
	for i in lakes.size():
		var near := []   # [Abstand, j]
		for j in lakes.size():
			if j == i:
				continue
			var d: float = Vector2(lakes[i].center).distance_to(Vector2(lakes[j].center))
			if d < 210.0:   # längere Bäche als früher (125 m)
				near.append([d, j])
		near.sort_custom(func(p, q): return p[0] < q[0])
		for k in mini(2, near.size()):
			var best: int = near[k][1]
			var pr := Vector2i(mini(i, best), maxi(i, best))
			if not pr in pairs:
				pairs.append(pr)
	for pr in pairs:
		_carve_stream(lakes[pr.x], lakes[pr.y])
	if mount_streams:
		MountainStreams.carve(self)
	_level_banks()


## Ufer auch in der Breite auf gleicher Höhe: zwei Felder neben dem Bach mindestens so hoch wie die Uferstufe, danach
## höchstens eine Stufe je Feld hinab. Sonst fiele das Land gleich hinter dem Ufer ab und das Wasser schaute dort wieder heraus.
func _level_banks() -> void:
	bank_cells = {}
	var near := {}   # Feld -> [Abstand² zum nächsten Bachfeld, dessen Uferhöhe]
	for c in stream_cells:
		for dx in range(-4, 5):
			for dz in range(-4, 5):
				var n: Vector2i = c + Vector2i(dx, dz)
				if stream_cells.has(n):
					continue
				var d := dx * dx + dz * dz
				var o = near.get(n)
				if o == null or d < o[0] or (d == o[0] and stream_cells[c] > o[1]):
					near[n] = [d, stream_cells[c]]
	for n in near:
		var d: float = sqrt(near[n][0])
		if d < 1.5:
			bank_cells[n] = true
		var want: int = near[n][1] - maxi(0, ceili(d - 2.9))
		if h_at(n.x, n.y) >= want or bank_keep.has(n) or _in_lake(n, 0.0) or not _wild_free(n, 0.0):
			continue
		var l := _lake_zone_at(n.x + 0.5, n.y + 0.5, 3.0)
		if not l.is_empty() and l.h < want:   # kein Wall am tieferen See
			continue
		_set_h(n, want)


func _keep_bank(c: Vector2i) -> void:
	for dx in [-2, -1, 0, 1, 2]:
		for dz in [-2, -1, 0, 1, 2]:
			bank_keep[c + Vector2i(dx, dz)] = true


func _in_lake(c: Vector2i, grow := 0.0) -> bool:
	for l in lakes:
		if _lake_near(l, c.x + 0.5, c.y + 0.5, grow) and lake_d(l, c.x + 0.5, c.y + 0.5) < l.r + grow:
			return true
	return false


func _carve_stream(a: Dictionary, b: Dictionary) -> void:
	var hi: Dictionary = a if a.h >= b.h else b
	var lo: Dictionary = b if hi == a else a
	var from: Vector2 = Vector2(hi.center)
	var to: Vector2 = Vector2(lo.center)
	var dir := (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var p0: Vector2 = from + dir * (hi.r - 1.0)
	var p1: Vector2 = to - dir * (lo.r - 1.0)
	var length := p0.distance_to(p1)
	if length < 6.0:
		return
	var hv := absi(hash(Vector2i(roundi(from.x * 3.0), roundi(to.y * 7.0))))
	var amp := length * (0.05 + (hv % 5) * 0.012) * (1.0 if hv % 2 == 0 else -1.0)
	var waves := 1.0 + float(hv % 3)
	var order: Array = []
	var seen := {}
	var steps := ceili(length / 0.3)
	var tang := {}
	var qprev := p0
	for k in steps + 1:
		var t := float(k) / steps
		var q: Vector2 = p0.lerp(p1, t) + side * sin(t * PI * waves) * amp * sin(t * PI)
		var tg: Vector2 = (q - qprev).normalized() if k > 0 else dir
		qprev = q
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var c := Vector2i(floori(q.x) + dx, floori(q.y) + dz)
				if seen.has(c) or Vector2(c.x + 0.5, c.y + 0.5).distance_to(q) > 0.95:
					continue
				seen[c] = true
				order.append(c)
				tang[c] = tg
	var plan := {}
	var s: int = hi.h
	for c in order:
		var ph := Vector2(c.x + 0.5, c.y + 0.5)
		if ph.distance_to(from) < hi.r - 0.4 or ph.distance_to(to) < lo.r - 0.4:
			continue   # schon im See
		for l in lakes:
			if l != hi and l != lo and Vector2(l.center).distance_to(ph) < l.r + 4.0:
				return
		if not _wild_free(c, 0.0):
			return
		var th := h_at(c.x, c.y)
		if ph.distance_to(from) < hi.r + 1.0:
			th = maxi(th, hi.h)   # Abfluss: auf Seehöhe beginnen, nicht auf dem tieferen Seegrund (sonst Wall zwischen See und Bach)
		s = clampi(mini(s, th), lo.h, hi.h)
		if th - s > 4 or s - th > 1:
			return   # sehr tiefe Schlucht (bis 4 wird durchgestochen) oder Damm: lieber kein Bach – sonst fließt er sichtbar über dem Land
		plan[c] = s
	if plan.size() < 6:
		return
	for c in plan:
		if stream_cells.has(c):
			return   # kreuzt einen anderen Bach
	plan = _reach_lakes(plan, hi, lo, p0, p1, dir)
	for c in plan:
		stream_cells[c] = plan[c]
		stream_dir[c] = tang.get(c, dir)
		_set_h(c, plan[c] - 1)
	streams.append({"cells": plan, "hi": lakes.find(hi), "lo": lakes.find(lo)})
	# Ufer: ein Feld daneben genau auf Wasserhöhe, weiter weg höchstens eine Stufe pro Feld
	for c in plan:
		var sv: int = plan[c]
		for dx in range(-5, 6):   # breit genug, damit auch ein tiefer Durchstich flach abgeböscht ist
			for dz in range(-5, 6):
				var n: Vector2i = c + Vector2i(dx, dz)
				if stream_cells.has(n) or _in_lake(n, 0.0):   # auch an der Mündung: kein Wall zwischen Bach und See
					continue
				var d := maxi(absi(dx), absi(dz))
				var h := h_at(n.x, n.y)
				var ml := _lake_zone_at(n.x + 0.5, n.y + 0.5, 4.0)
				if not ml.is_empty() and ml.h == sv and d <= 3:
					# Mündung: der Bach öffnet sich trichterförmig in den See – Seegrund statt eckiger Uferblöcke
					if h > sv:
						_set_h(n, sv)   # nur auf Wasserhöhe kappen (tiefer gibt 2-Block-Wände = eckige Treppen), nie aufschütten
					continue
				var top := sv - 1 + d
				if not ml.is_empty():
					top = maxi(top, ml.h)   # den Damm eines höheren Sees nicht abtragen
				if h > top:
					_set_h(n, top)
				elif d == 1 and h < sv:
					_set_h(n, sv)


## Seen sind buchtig (lake_d), der Lauf oben rechnet mit runden: hier reicht er wirklich bis ans Ufer. In einer Einbuchtung
## fehlende Felder kommen dazu, Felder mitten im See fallen weg (dort klaffte ein Loch im Seespiegel).
func _reach_lakes(plan: Dictionary, hi: Dictionary, lo: Dictionary, p0: Vector2, p1: Vector2, dir: Vector2) -> Dictionary:
	var out := {}
	var ends := [[hi, p0, -dir, hi.h], [lo, p1, dir, plan.values()[-1]]]
	for e in 2:
		var l: Dictionary = ends[e][0]
		var add := {}
		var q: Vector2 = ends[e][1]
		var ok := true
		while lake_d(l, q.x, q.y) > l.r - 1.0:
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var c := Vector2i(floori(q.x) + dx, floori(q.y) + dz)
					var m := Vector2(c.x + 0.5, c.y + 0.5)
					if plan.has(c) or m.distance_to(q) > 0.95 or lake_d(l, m.x, m.y) < l.r - 0.4:
						continue
					if stream_cells.has(c) or not _wild_free(c, 0.0):
						ok = false
					add[c] = ends[e][3]
			q += ends[e][2] * 0.3
		if e == 0:   # Reihenfolge = Fließrichtung
			var keys := add.keys()
			keys.reverse()
			if ok:
				for c in keys:
					out[c] = add[c]
			for c in plan:
				var m := Vector2(c.x + 0.5, c.y + 0.5)
				if lake_d(hi, m.x, m.y) >= hi.r - 0.4 and lake_d(lo, m.x, m.y) >= lo.r - 0.4:
					out[c] = hi.h if plan[c] == hi.h - 1 and lake_d(hi, m.x, m.y) < hi.r + 0.8 else plan[c]   # Abfluss auf Seehöhe
		elif ok:
			out.merge(add)
	return out


func landmark_looted(i: int, quiet := false) -> void:
	if i < 0 or i >= landmarks.size():
		return
	landmarks[i].looted = true
	if not quiet:
		Game.add_xp("digging", 10.0)   # Wahrzeichen entdeckt und geplündert
		net_send("lmloot", [i])


func _make_landmarks() -> void:
	var mat := _block_material()
	for i in landmarks.size():
		var lm: Dictionary = landmarks[i]
		if lm.kind == "rival":
			continue
		var c: Vector2i = lm.center
		var h: int = lm.h
		var body := StaticBody3D.new()
		body.name = {"circle": "Steinkreis%d", "pyramid": "Pyramide%d", "tomb": "Wuestengrab%d"}.get(lm.kind, "Brunnen%d") % i
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hv := absi(hash(c * 31))
		if lm.kind in ["pyramid", "tomb"]:
			_desert_build(st, body, lm)
		elif lm.kind == "circle" and ResourceLoader.exists(CIRCLE_MODEL):
			# Steinkreis (Modell Steinkreis.glb, gut 10 m breit) mit Kollision aus dem Modell; Runen auf dem Altar
			var cm := Node3D.new()
			cm.position = Vector3(c.x + 0.5, h, c.y + 0.5)
			cm.rotation.y = float(hv % 360) * PI / 180.0
			body.add_child(cm)
			_fit_model(cm, CIRCLE_MODEL, Vector3(10.4, 4.0, 10.4))
			mossy(cm, 0.4, Color(0.8, 0.8, 0.78))
			var faces := PackedVector3Array()
			var altar_top := -1000.0
			var altar_bot := 1000.0
			for mi in cm.find_children("*", "MeshInstance3D", true, false):
				var t: Transform3D = cm.transform
				var chain := []
				var n: Node = mi
				while n != cm:
					chain.push_front(n)
					n = n.get_parent()
				for nn in chain:
					t = t * (nn as Node3D).transform
				for f in mi.mesh.get_faces():
					var w: Vector3 = t * f
					faces.append(w)
					var d := Vector2(w.x - (c.x + 0.5), w.z - (c.y + 0.5)).length()
					if d < 0.7:
						altar_top = maxf(altar_top, w.y - h)
					if d < 1.1:
						altar_bot = minf(altar_bot, w.y)
			# der Altar soll auf dem Boden stehen (das Modell ist unten nicht eben): ganzes Modell absenken
			var sink := altar_bot - ground_y(c.x + 0.5, c.y + 0.5) + 0.04 if altar_bot < 999.0 else 0.0
			if sink > 0.0:
				cm.position.y -= sink
				altar_top -= sink
				for fi in faces.size():
					faces[fi].y -= sink
			if altar_top < 0.05:
				altar_top = 1.0
			var ccs := CollisionShape3D.new()
			var cps := ConcavePolygonShape3D.new()
			cps.set_faces(faces)
			ccs.shape = cps
			body.add_child(ccs)
			_altar_runes(body, Vector3(c.x + 0.5, h + altar_top + 0.01, c.y + 0.5))
		elif lm.kind == "circle":   # alter Block-Steinkreis, falls das Modell fehlt
			# acht Steinsäulen im Kreis (2-3 Blöcke, bemoost), zwei davon mit Deckstein
			var n := 8
			var tall := []
			for k in n:
				var ang := k * TAU / n + (hv % 7) * 0.1
				var px := roundi(cos(ang) * 4.6)
				var pz := roundi(sin(ang) * 4.6)
				var sh := 2 + int((hv >> k) % 2)
				if (hv >> (k + 3)) % 5 == 0:
					sh = 1   # umgestürzt/abgebrochen
				tall.append(sh)
				for y in sh:
					var tex := Tex.MOSSY_STONE if (y == sh - 1 or _hash01(c.x + px, y, c.y + pz) < 0.4) else Tex.STONE
					_ruin_block(st, body, Vector3(c.x + px, h + y, c.y + pz), Color(0.85, 0.85, 0.82), tex)
			# Altarstein in der Mitte (Kollision/Interaktion über den Körper des Steinkreises)
			_ruin_block(st, body, Vector3(c.x, h, c.y), Color(0.75, 0.75, 0.78), Tex.CRACKED_BRICK)
			_altar_runes(body, Vector3(c.x + 0.5, h + 1.006, c.y + 0.5))
		elif ResourceLoader.exists("res://assets/models/well_model.glb"):
			# Verlassener Brunnen (Dorfbrunnen, verwittert: Moos, schief, Löcher im Dach); fester Kasten, damit man nicht hineinfällt und ihn anklicken kann
			var wm := Node3D.new()
			wm.add_child(load("res://assets/models/well_model.glb").instantiate())
			mossy(wm, 0.42, Color(0.86, 0.85, 0.8), 2.45)
			wm.position = Vector3(c.x + 0.5, h - 0.12, c.y + 0.5)
			wm.rotation = Vector3(0.05, float(hash(c) % 4) * PI / 2, 0.045)
			body.add_child(wm)
			var wcs := CollisionShape3D.new()
			var wbox := BoxShape3D.new()
			wbox.size = Vector3(2.3, 1.3, 2.3)
			wcs.shape = wbox
			wcs.position = Vector3(c.x + 0.5, h + 0.65, c.y + 0.5)
			body.add_child(wcs)
			body.set_script(LandmarkScript)
			body.kind = "well"
		else:
			# Brunnen: Ring aus bemoostem Mauerwerk (teils eingefallen), Pfosten, schiefes Dach
			for o in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
				var bh := 1 if (hash(c + o) % 3 == 0) else 2
				for y in bh:
					_ruin_block(st, body, Vector3(c.x + o.x, h + y, c.y + o.y), Color(0.8, 0.8, 0.78), Tex.MOSSY_STONE if y == bh - 1 else Tex.COBBLE)
			# Loch mit dunklem Wasser tief unten
			var hole := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(1.0, 1.0)
			qm.orientation = PlaneMesh.FACE_Y
			hole.mesh = qm
			var hm := StandardMaterial3D.new()
			hm.albedo_color = Color(0.01, 0.015, 0.02)
			hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hole.material_override = hm
			hole.position = Vector3(c.x + 0.5, h + 0.02, c.y + 0.5)
			body.add_child(hole)
			var cs := CollisionShape3D.new()   # damit man nicht hineinfällt und ihn anklicken kann
			var box := BoxShape3D.new()
			box.size = Vector3(1, 1.0, 1)
			cs.shape = box
			cs.position = Vector3(c.x + 0.5, h + 0.5, c.y + 0.5)
			body.add_child(cs)
			var wood := Color(0.36, 0.25, 0.15)
			body.add_child(_part_box(Vector3(0.14, 1.9, 0.14), wood, Vector3(c.x - 0.45, h + 1.95, c.y + 0.5)))
			var post2 := _part_box(Vector3(0.14, 1.5, 0.14), wood, Vector3(c.x + 1.45, h + 1.6, c.y + 0.5))
			post2.rotation.z = -0.25
			body.add_child(post2)
			var bar := _part_box(Vector3(2.1, 0.1, 0.1), wood, Vector3(c.x + 0.5, h + 2.55, c.y + 0.5))
			bar.rotation.z = -0.12
			body.add_child(bar)
			var roof := _part_box(Vector3(2.4, 0.06, 1.2), Color(0.3, 0.2, 0.12), Vector3(c.x + 0.4, h + 2.85, c.y + 0.1))
			roof.rotation = Vector3(0.55, 0, -0.18)
			body.add_child(roof)
			body.add_child(_part_cyl(0.015, 0.015, 1.3, Color(0.6, 0.5, 0.3), Vector3(c.x + 0.5, h + 1.9, c.y + 0.5)))
			var bucket := _part_cyl(0.2, 0.16, 0.3, Color(0.4, 0.28, 0.15), Vector3(c.x + 2.3, h + 0.12, c.y - 0.6))
			bucket.rotation.x = PI / 2
			body.add_child(bucket)
			body.set_script(LandmarkScript)
			body.kind = "well"
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _sand_material() if lm.kind in ["pyramid", "tomb"] else mat
		body.add_child(mi)
		if body.get_script():
			body.index = i
		add_child(body)
		far_cull(body, (480.0 if ResourceLoader.exists(PYR_MODEL) else 220.0) if lm.kind == "pyramid" else 140.0)
		if lm.kind == "pyramid" and not ResourceLoader.exists(PYR_MODEL):
			mi.visibility_range_end = 150.0   # weiter weg: schlichte Stufenform (ein Zeichenaufruf, kaum Dreiecke)
			body.add_child(_pyramid_lod(lm))


## Steinkreise: jede Nacht um 0 Uhr schlägt der Blitz ein. Die Wächter vom Vortag vergehen, neue erscheinen.
## Wer den Kreis freikämpft, darf den Altar einmal berühren (Belohnung oder Fluch, siehe landmark.gd).
const CIRCLE_POOL := [["skeleton", "skeleton", "wraith"], ["skeleton", "skeleton", "wraith", "cultist"],
	["skeleton", "wraith", "wraith", "cultist", "witch"], ["wraith", "wraith", "wraith", "cultist", "cultist", "witch", "skeleton", "skeleton"]]

func _circle_midnight() -> void:
	for i in landmarks.size():
		if landmarks[i].kind == "circle":
			_circle_strike(i, true)


func _circle_pos(i: int) -> Vector3:
	var lm: Dictionary = landmarks[i]
	return Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)


func _circle_strike(i: int, bolt: bool) -> void:
	var pos := _circle_pos(i)
	if bolt:
		lightning_bolt(pos + Vector3.UP * 1.0)
	if Net.is_client() or player == null:
		return
	for e in get_tree().get_nodes_in_group("circle_foes"):
		if e.get_meta("circle", -1) == i and is_instance_valid(e) and not e.is_queued_for_deletion():
			preload("res://scripts/fx.gd").burst(self, e.global_position + Vector3.UP, Color(0.5, 0.75, 1.0), 20, 2.5, 0.06)
			e.remove_from_group("circle_foes")
			e.queue_free()   # vom Blitz verbrannt
	# Die neuen Wächter erscheinen erst, wenn jemand in die Nähe kommt (_circle_wake): spart Gegner, die keiner sieht.
	_circle_pending[i] = CIRCLE_POOL[clampi((day_count - 1) / 4, 0, CIRCLE_POOL.size() - 1)].duplicate()
	for k in mini((day_count - 1) / 3, 5):   # dazu alle drei Nächte ein Wächter mehr
		_circle_pending[i].append(["skeleton", "wraith", "cultist"][k % 3])


var _circle_pending := {}   # Kreis -> Wächterarten, die noch erscheinen müssen (nur beim Host)
var _circle_wake_t := 0.0
const CIRCLE_WAKE_R := 60.0


func _circle_wake(delta: float) -> void:
	_circle_wake_t -= delta
	if _circle_wake_t > 0.0 or _circle_pending.is_empty() or Net.is_client():
		return
	_circle_wake_t = 0.5
	for i in _circle_pending.keys():
		var pos := _circle_pos(i)
		for p in players():
			if p.global_position.distance_squared_to(pos) < CIRCLE_WAKE_R * CIRCLE_WAKE_R:
				var kinds: Array = _circle_pending[i]
				_circle_pending.erase(i)
				for k in kinds.size():
					var a: float = TAU * k / kinds.size() + i
					_circle_guard(i, kinds[k], pos + Vector3(cos(a) * 3.2, 0.3, sin(a) * 3.2))
				break


func _circle_guard(i: int, kind: String, at: Vector3) -> void:
	var e = _guard_at(kind, at)
	e.add_to_group("circle_foes")
	e.circle_mark(i)
	e.set_level(e.level + day_count - 1)   # jede Nacht eine Stufe stärker
	e.aggro_range = 14.0


## Wie viele Wächter des Kreises leben noch (in der Nähe des Kreises)? Beim Mitspieler: die Abbilder (Kreis kommt im Snap mit).
func circle_foes_left(i: int) -> int:
	var pos := _circle_pos(i)
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.hp > 0 and e.get_meta("circle", -1) == i and e.global_position.distance_squared_to(pos) < 18.0 * 18.0:
			n += 1
	return n + _circle_pending.get(i, []).size()


## Fluch: n Untote erheben sich um den Altar.
func circle_summon(i: int, n: int) -> void:
	if Net.is_client():
		net_send("csum", [i, n])
		return
	var pos := _circle_pos(i)
	for k in n:
		var a := randf() * TAU
		_circle_guard(i, "wraith" if k % 2 == 0 else "skeleton", pos + Vector3(cos(a) * 3.0, 0.3, sin(a) * 3.0))


## Blitzschlag (nur Optik und Schaden am eigenen Spieler): gezackter Strahl aus dem Himmel, Lichtblitz, Donner.
func lightning_bolt(at: Vector3) -> void:
	var far: float = player.global_position.distance_to(at) if player else 0.0
	if far > 160.0:
		return   # niemand in Sichtweite: nichts bauen (spart Knoten, kein Krach im Lager)
	_scorch(at)
	var root := Node3D.new()
	add_child(root)
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.7, 0.85, 1.0)
	lt.light_energy = 8.0
	lt.omni_range = 30.0
	lt.position = at + Vector3.UP * 3.0
	root.add_child(lt)
	var tw := root.create_tween()
	tw.tween_property(lt, "light_energy", 0.0, 0.45)
	tw.tween_callback(root.queue_free)
	preload("res://scripts/fx.gd").burst(self, at, Color(0.6, 0.8, 1.0), 40, 4.0, 0.08)
	if storm:
		storm.near_bolt(at)
	if player and far < 60.0:
		flash = maxf(flash, 1.0 - far / 60.0)
	if player and player.global_position.distance_to(at) < 4.0:
		player.take_damage(25.0, at)


## Verbrannter Boden am Einschlag: dunkler Fleck, verblasst in etwa einem halben Spieltag.
func _scorch(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.2, 3.2)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var gt := GradientTexture2D.new()   # runder, weicher Rand
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color(1, 1, 1, 1))
	gt.gradient.set_color(1, Color(1, 1, 1, 0))
	m.albedo_texture = gt
	m.albedo_color = Color(0.05, 0.04, 0.03, 0.85)
	m.roughness = 1.0
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(at.x, ground_y(at.x, at.z) + 0.04, at.z)
	mi.rotation.y = randf() * TAU
	add_child(mi)
	var tw := mi.create_tween()
	tw.tween_interval(120.0)
	tw.tween_property(m, "albedo_color:a", 0.0, 300.0)
	tw.tween_callback(mi.queue_free)


## Sandstein-Bauten in der Wüste. Pyramide: gestufte Hülle (innen hohl = Grabkammer), Eingang 1 x 2 an einer Seite.
## Wüstengrab (nur ohne Modell, sonst _tomb_model): flacher Kasten mit Kammer, Tür vorn, zwei Obelisken am Eingang.
const SANDSTONE := Color(1.0, 0.92, 0.8)   # Vertexfarbe (höchstens 1); den Sandton gibt _sand_material
var _sand_mat: ShaderMaterial

## Blockmaterial, sandfarben verstärkt (Vertexfarben können nicht über 1, die graue Quadertextur braucht mehr Gelb).
func _sand_material() -> ShaderMaterial:
	if _sand_mat == null:
		_sand_mat = _block_material().duplicate()
		_sand_mat.set_shader_parameter("albedo_color", Color(1.55, 1.2, 0.72))
	return _sand_mat

## Ferne Pyramide: 8 Stufen als einfache Kästen, sandfarben, ab 150 m bis 450 m.
func _pyramid_lod(lm: Dictionary) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: Vector2i = lm.center
	for k in 8:
		var side := 2.0 * (7 - k) + 1.0
		var bm := BoxMesh.new()
		bm.size = Vector3(side, 1.0, side)
		st.append_from(bm, 0, Transform3D(Basis(), Vector3(c.x + 0.5, lm.h + k + 0.5, c.y + 0.5)))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.82, 0.68, 0.46)
	m.roughness = 1.0
	mi.material_override = m
	mi.visibility_range_begin = 150.0
	mi.visibility_range_end = 450.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Pyramide aus dem Modell (pyramid_game.glb, ~46 m breit, 25 m hoch, Tür auf +Z). Kollision aus dem groben "Col"-Netz.
## Innen (pyramid_inside.glb): Gang von der Tür bis zur Halle (13 x 13, 6 hoch, vier Säulen), links und rechts je eine Grabkammer.
const PYR_MODEL := "res://assets/models/pyramid_game.glb"
const PYR_R := 30.0      # Halbmesser fürs Planen (Platz frei, Boden eben – auch unter den Ecken, 32 m vom Mittelpunkt)
const PYR_DOOR := 21     # so weit vorn (Felder) liegt die Tür
const PYR_HALL := 7      # Halle: -7..7


## Kollision innen: Kästen von (x, y, z) bis (x, y, z), vorn = +Z; was nicht mittig liegt, gilt gespiegelt auch links.
const PYR_WALLS := [
	[-7.5, 6, -7.5, 7.5, 7, 7.5], [-7.5, 0, -7.5, 7.5, 6, -6.5], [1.5, 0, 6.5, 7.5, 6, 7.5], [-1.5, 4, 6.5, 1.5, 6, 7.5],   # Halle: Decke, hinten, vorn mit Tür
	[6.5, 0, -7.5, 7.5, 6, -1.5], [6.5, 0, 1.5, 7.5, 6, 7.5], [6.5, 3, -1.5, 7.5, 6, 1.5],   # Seiten mit Durchgang
	[3.5, 0, 3.5, 4.5, 6, 4.5], [3.5, 0, -4.5, 4.5, 6, -3.5],   # Säulen
	[1.5, 0, 7.5, 2.5, 4, 20.5], [-2.5, 4, 7.5, 2.5, 5, 19.7],   # Gang
	[7.5, 3, -3.5, 13.5, 4, 3.5], [12.5, 0, -3.5, 13.5, 3, 3.5], [7.5, 0, 2.5, 12.5, 3, 3.5], [7.5, 0, -3.5, 12.5, 3, -2.5],   # Grabkammern
	[10.6, 0, -1.3, 11.8, 1.05, 1.3]]   # Sarkophage
const PYR_LAMPS := [Vector3(1.2, 2.23, 17), Vector3(-1.2, 2.23, 12.5), Vector3(3.28, 2.53, 4), Vector3(-3.28, 2.53, 4), Vector3(3.28, 2.53, -4), Vector3(-3.28, 2.53, -4),
	Vector3(12.2, 2.03, 0), Vector3(-12.2, 2.03, 0)]


func _pyr_mat(gold: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	if gold:
		m.metallic = 0.75
		m.roughness = 0.38
		return m
	m.albedo_texture = load("res://assets/ground/rock_c.webp")
	m.albedo_color = Color(2.0, 1.75, 1.5)   # der Fels ist grau und dunkel
	m.normal_enabled = true
	m.normal_texture = load("res://assets/ground/rock_n.webp")
	m.normal_scale = 0.7
	m.roughness = 0.95
	m.uv1_scale = Vector3.ONE * 0.45
	return m


func _pyramid_model(body: StaticBody3D, lm: Dictionary) -> void:
	var c: Vector2i = lm.center
	var fw: Vector2i = _desert_frame(lm)[0]
	var sd: Vector2i = _desert_frame(lm)[1]
	var root: Node3D = load(PYR_MODEL).instantiate()
	root.position = Vector3(c.x + 0.5, lm.h - 0.4, c.y + 0.5)   # etwas eingesenkt: kein Spalt unter dem Rand
	root.rotation.y = atan2(fw.x, fw.y)
	body.add_child(root)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Col"):
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_trimesh_shape()
			cs.transform = root.transform * mi.transform
			body.add_child(cs)
			mi.visible = false
		else:
			mi.visibility_range_end = 480.0
	var inside: Node3D = load("res://assets/models/pyramid_inside.glb").instantiate()   # tools/make_pyramid_inside.py
	inside.position = Vector3(c.x + 0.5, lm.h, c.y + 0.5)
	inside.rotation.y = root.rotation.y
	body.add_child(inside)
	for mi: MeshInstance3D in inside.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _pyr_mat(mi.name.begins_with("Gold"))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 110.0
	for r in PYR_WALLS:   # beide Seiten gleich: jeder Kasten auch gespiegelt
		for m in ([1.0] if is_equal_approx(r[0], -r[3]) else [1.0, -1.0]):
			var lo := Vector3(r[0], r[1], r[2])
			var hi := Vector3(r[3], r[4], r[5])
			var mid := (lo + hi) * 0.5
			var cs := CollisionShape3D.new()
			cs.shape = BoxShape3D.new()
			cs.shape.size = hi - lo
			cs.transform = inside.transform * Transform3D(Basis(), Vector3(mid.x * m, mid.y, mid.z))
			body.add_child(cs)
	for p in PYR_LAMPS:
		var fl: Node3D = TorchFlame.new()
		fl.size = 0.55
		fl.with_light = false
		fl.position = p
		inside.add_child(fl)
	# Öllichter: Gang, Halle, Kammern
	var H := PYR_HALL
	var lights := [Vector2(0, PYR_DOOR - 4), Vector2(0, H + 4), Vector2(0, -3), Vector2(0, 3), Vector2(-(H + 3), 0), Vector2(H + 3, 0)]
	for l in lights:
		var q: Vector2 = Vector2(c) + Vector2(0.5, 0.5) + Vector2(sd) * l.x + Vector2(fw) * l.y
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.65, 0.3)
		lt.light_energy = 1.0
		lt.omni_range = 8.0
		lt.position = Vector3(q.x, lm.h + 2.6, q.y)
		body.add_child(lt)


## Glühender Kreis auf dem Altar und Runen auf den Steinen: beides wird nachts heller (landmark.gd).
func _altar_runes(body: StaticBody3D, at: Vector3) -> void:
	var rm := ShaderMaterial.new()
	rm.shader = preload("res://shaders/rune_circle.gdshader")
	rm.set_shader_parameter("glow", Color(0.35, 0.65, 1.0))
	var disc := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.1, 1.1)
	disc.mesh = pm
	disc.material_override = rm
	disc.position = at
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(disc)
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.45, 0.7, 1.0)
	lt.light_energy = 0.0
	lt.omni_range = 9.0
	lt.position = at + Vector3.UP * 0.8
	lt.visible = false
	body.add_child(lt)
	body.set_script(LandmarkScript)
	body.kind = "circle"
	body.rune_mats = [rm]
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		if m and m.shader == preload("res://shaders/mossy.gdshader"):
			m.set_shader_parameter("rune_at", Vector3(at.x, at.y + 0.55, at.z))
			body.rune_mats.append(m)
	body.rune_light = lt


## Wüstengrab aus dem Modell (tomb_game.glb, 12,4 m breit, Tür auf +Z), innen eine Grabkammer (tomb_inside.glb).
const TOMB_MODEL := "res://assets/models/tomb_game.glb"   # tools/make_tomb.py und make_tomb_inside.py
## Kollision: [x0, x1, z0, z1, y0, y1], die Außenseiten laufen schräg zu (_tomb_out). Gespiegelt, wenn x0 > 0.
const TOMB_WALLS := [["side", 3.6, 9, -9, 9, 0, 4.0], ["back", -3.6, 3.6, -9, -1.8, 0, 4.0], ["front", 0.73, 3.6, 1.4, 9, 0, 4.0],
	["roof", -4.75, 4.75, -2.2, 2.1, 4.0, 5.0], ["door", -0.73, 0.73, 1.4, 2.1, 3.45, 4.0], ["pillar", 1.2, 2.0, 2.0, 2.85, 0, 3.7],
	["coffin", 1.95, 3.15, -1.5, 1.1, 0, 1.05]]
const TOMB_LAMPS := [Vector3(-3.3, 2.03, -0.2), Vector3(3.3, 2.23, -0.2)]


func _tomb_model(body: StaticBody3D, lm: Dictionary) -> void:
	var fw: Vector2i = _desert_frame(lm)[0]
	var root := Node3D.new()
	root.position = Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
	root.rotation.y = atan2(fw.x, fw.y)
	body.add_child(root)
	var shell: Node3D = load(TOMB_MODEL).instantiate()
	shell.position.y = -0.07   # kein Spalt unter dem Sandrand
	root.add_child(shell)
	mossy(shell, -1.0)
	for mi: MeshInstance3D in shell.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is ShaderMaterial:
			mi.material_override.set_shader_parameter("sand", 0.8)
	var inside: Node3D = load("res://assets/models/tomb_inside.glb").instantiate()
	root.add_child(inside)
	for mi: MeshInstance3D in inside.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _pyr_mat(mi.name.begins_with("Gold"))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for r in TOMB_WALLS:
		var pts := PackedVector3Array()
		for y: float in [r[5], r[6]]:   # Außenmaße in dieser Höhe
			for x: float in [r[1], minf(r[2], 6.07 - 0.35 * y)]:
				for z: float in [maxf(r[3], -2.88 + 0.175 * y), minf(r[4], 2.38 - 0.1 * y) if r[0] != "pillar" else r[4]]:
					pts.append(Vector3(x, y, z))
		for m in ([1.0, -1.0] if r[1] > 0.0 and r[0] != "coffin" else [1.0]):
			var cs := CollisionShape3D.new()
			var sh := ConvexPolygonShape3D.new()
			var q := PackedVector3Array()
			for p in pts:
				q.append(p * Vector3(m, 1, 1))
			sh.points = q
			cs.shape = sh
			cs.transform = root.transform
			body.add_child(cs)
	for p in TOMB_LAMPS:
		var fl: Node3D = TorchFlame.new()
		fl.size = 0.5
		fl.with_light = false
		fl.position = p
		root.add_child(fl)
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.65, 0.3)
		lt.light_energy = 1.0
		lt.omni_range = 5.0
		lt.position = p * Vector3(0.75, 1.0, 1.0) + Vector3(0, 0.3, 0)
		root.add_child(lt)


func _desert_frame(lm: Dictionary) -> Array:
	var f: Vector2i = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)][lm.get("face", 0)]
	return [f, Vector2i(-f.y, f.x)]   # vorn, seitlich


func _desert_build(st: SurfaceTool, body: StaticBody3D, lm: Dictionary) -> void:
	var c: Vector2i = lm.center
	var h: int = lm.h
	var fr := _desert_frame(lm)
	var fw: Vector2i = fr[0]
	var sd: Vector2i = fr[1]
	var put := func(u: int, v: int, y: int, tex: int, shade := 1.0) -> void:
		var q: Vector2i = c + sd * u + fw * v
		var col := SANDSTONE.darkened(0.06 * _hash01(q.x, y, q.y)) * shade
		col.a = 1.0
		_ruin_block(st, body, Vector3(q.x, h + y, q.y), col, tex)
	if lm.kind == "pyramid" and ResourceLoader.exists(PYR_MODEL):
		_pyramid_model(body, lm)
	elif lm.kind == "tomb" and ResourceLoader.exists(TOMB_MODEL):
		_tomb_model(body, lm)
		return   # Lichter und Kollision sind schon da
	elif lm.kind == "pyramid":
		for k in 8:
			var hs := 7 - k
			for u in range(-hs, hs + 1):
				for v in range(-hs, hs + 1):
					if maxi(absi(u), absi(v)) != hs:
						continue   # nur die Hülle
					if u == 0 and v == hs and k < 2:
						continue   # Eingang
					put.call(u, v, k, Tex.CUT_STONE if (u + v + k) % 5 else Tex.CRACKED_BRICK)
		# Türsturz und Pfeiler am Eingang (etwas dunkler)
		put.call(-1, 8, 0, Tex.CUT_STONE, 0.85)
		put.call(1, 8, 0, Tex.CUT_STONE, 0.85)
		put.call(-1, 8, 1, Tex.CUT_STONE, 0.85)
		put.call(1, 8, 1, Tex.CUT_STONE, 0.85)
		put.call(0, 8, 2, Tex.CUT_STONE, 0.85)
		put.call(-1, 8, 2, Tex.CUT_STONE, 0.85)
		put.call(1, 8, 2, Tex.CUT_STONE, 0.85)
	else:
		for y in 3:
			for u in range(-3, 4):
				for v in range(-2, 3):
					if absi(u) != 3 and absi(v) != 2:
						continue
					if u == 0 and v == 2 and y < 2:
						continue   # Tür
					put.call(u, v, y, Tex.CUT_STONE if (u * 3 + v + y) % 4 else Tex.CRACKED_BRICK)
		for u in range(-3, 4):   # Dach
			for v in range(-2, 3):
				put.call(u, v, 3, Tex.CUT_STONE, 0.95)
		for u in range(-2, 3):
			for v in range(-1, 2):
				put.call(u, v, 4, Tex.CUT_STONE, 0.9)
		for s in [-2, 2]:   # Obelisken
			for y in 4:
				put.call(s, 4, y, Tex.CUT_STONE if y < 3 else Tex.CRACKED_BRICK, 0.92)
	# schwaches Öllicht in der Kammer
	var back: Vector2i = c - fw * (4 if lm.kind == "pyramid" else 1)
	if lm.kind == "pyramid" and ResourceLoader.exists(PYR_MODEL):
		return   # Lichter setzt _pyramid_model
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.65, 0.3)
	lt.light_energy = 0.9
	lt.omni_range = 7.0 if lm.kind == "pyramid" else 4.0
	lt.position = Vector3(back.x + 0.5, h + 1.6, back.y + 0.5)
	body.add_child(lt)


## Was in den Truhen liegt, je Art des Bauwerks: gold = [von, bis], rolls = so viele verschiedene Sachen aus items
## ([Gegenstand, von, bis, Gewicht]), sure = immer dabei, ring = Chance auf einen der rings.
## Baupläne stehen fest beim Bauwerk (die braucht man), der Rest wird je Truhe gewürfelt (_pool_loot).
const LOOT_POOLS := {
	"ruin": {"gold": [10, 35], "rolls": 3, "ring": 0.15, "rings": ["ring_life", "ring_stamina"], "items": [["wood", 5, 12, 3], ["stone", 5, 14, 3], ["stick", 4, 10, 2],
		["iron", 2, 5, 2], ["bread", 2, 4, 2], ["arrow", 8, 16, 2], ["nail", 4, 9, 2], ["hide", 2, 4, 2], ["seed_carrot", 3, 6, 1], ["copper_ore", 3, 6, 2], ["feather", 4, 8, 1]]},
	"camp": {"gold": [25, 45], "rolls": 3, "ring": 0.35, "rings": ["ring_stamina", "ring_swift", "ring_archer"], "items": [["wood", 12, 24, 2], ["arrow", 12, 22, 3], ["feather_arrow", 8, 14, 2],
		["cooked_meat", 3, 6, 3], ["iron", 4, 8, 3], ["pitch", 2, 5, 2], ["hide", 3, 6, 2], ["plank", 6, 12, 2], ["nail", 8, 16, 2], ["stone", 12, 22, 2]]},
	"castle": {"gold": [60, 110], "rolls": 3, "ring": 1.0, "rings": ["ring_strength", "ring_guard", "ring_archer", "ring_swift", "ring_gold"], "items": [["iron", 10, 18, 4], ["copper_bar", 5, 9, 3],
		["silver_ore", 3, 7, 2], ["stone_brick", 12, 24, 2], ["stone", 25, 40, 2], ["nail", 12, 24, 2], ["beam", 3, 6, 1], ["pitch", 4, 8, 2], ["silver_bar", 1, 3, 1]]},
	"supply": {"gold": [0, 0], "rolls": 4, "items": [["wood", 22, 38, 3], ["stone", 22, 38, 3], ["arrow", 16, 28, 3], ["feather_arrow", 10, 18, 2], ["bread", 3, 6, 2],
		["cooked_meat", 4, 7, 2], ["plank", 10, 20, 2], ["stone_ball", 6, 12, 1], ["wheat", 8, 16, 1], ["hide", 4, 8, 1]]},
	"royal": {"gold": [260, 360], "rolls": 4, "sure": {"iron": 20}, "ring": 0.6, "rings": ["ring_gold", "ring_guard", "ring_strength"], "items": [["iron", 10, 18, 2], ["copper_bar", 10, 16, 3],
		["silver_bar", 4, 8, 3], ["silver_ore", 8, 14, 2], ["stone_brick", 25, 40, 2], ["beam", 6, 12, 1], ["pitch", 8, 14, 1]]},
	"pyramid": {"gold": [140, 200], "rolls": 3, "ring": 1.0, "rings": ["ring_swift", "ring_strength", "ring_life", "ring_gold"], "items": [["iron", 8, 14, 3], ["copper_bar", 5, 9, 3],
		["silver_ore", 4, 8, 3], ["silver_bar", 2, 4, 2], ["feather_arrow", 14, 24, 2], ["pitch", 4, 8, 2]]},
	"tomb": {"gold": [40, 70], "rolls": 2, "ring": 0.1, "rings": ["ring_swift", "ring_stamina"], "items": [["iron", 3, 7, 3], ["copper_bar", 2, 5, 3], ["feather_arrow", 8, 14, 3],
		["pitch", 2, 4, 2], ["silver_ore", 2, 4, 2], ["copper_ore", 5, 9, 2], ["torch", 2, 4, 1]]},
	"temple": {"gold": [80, 110], "rolls": 3, "items": [["iron", 10, 16, 3], ["copper_bar", 6, 10, 3], ["silver_bar", 2, 4, 2], ["silver_ore", 4, 8, 2], ["pitch", 4, 8, 2], ["feather", 8, 14, 1]]},
	"dwarf": {"gold": [80, 110], "rolls": 3, "sure": {"iron": 12}, "items": [["iron", 8, 14, 2], ["copper_bar", 8, 14, 3], ["stone", 25, 40, 2], ["stone_brick", 14, 26, 2], ["nail", 14, 26, 2], ["silver_ore", 4, 8, 2]]},
	"pitch": {"gold": [20, 35], "rolls": 1, "sure": {"pitch": 3}, "items": [["pitch", 1, 3, 2], ["arrow", 8, 14, 2], ["torch", 2, 4, 1], ["hide", 2, 4, 1]]},
}


## Inhalt einer Truhe aus dem Vorrat ihres Bauwerks. Eigener Zufall aus Weltzahl und Ort: bei allen Mitspielern und nach dem
## Laden gleich, und der übrige Weltaufbau (rng) bleibt unverändert. tier: weiter draußen liegt mehr (je Stufe +35 %).
func _pool_loot(kind: String, pos: Vector3, tier := 0) -> Dictionary:
	var pool: Dictionary = LOOT_POOLS[kind]
	var r := RandomNumberGenerator.new()
	r.seed = hash([world_seed, kind, roundi(pos.x), roundi(pos.z)])
	var k := 1.0 + tier * 0.35
	var out: Dictionary = pool.get("sure", {}).duplicate()
	var gold := roundi(r.randi_range(pool.gold[0], pool.gold[1]) * k)
	if gold > 0:
		out["gold"] = gold
	var left: Array = pool["items"].duplicate()
	for i in int(pool.rolls):
		var sum := 0.0
		for e in left:
			sum += float(e[3])
		var x := r.randf() * sum
		for e in left:
			x -= float(e[3])
			if x <= 0.0 or e == left[-1]:
				out[e[0]] = int(out.get(e[0], 0)) + roundi(r.randi_range(e[1], e[2]) * k)
				left.erase(e)
				break
	if r.randf() < float(pool.get("ring", 0.0)):
		var rings: Array = pool.rings
		out[rings[r.randi() % rings.size()]] = 1
	return out


const DESERT_GUARDS := {
	"pyramid": ["skeleton", "skeleton", "skeleton", "wraith", "wraith", "scorpion", "scorpion", "wraith"],
	"tomb": ["skeleton", "skeleton", "scorpion", "wraith"],
}

const AMBUSH := ["skeleton", "skeleton", "skeleton", "scorpion", "scorpion", "scorpion"]


## Hinterhalt vor dem Tor (Host): Gegner laufen hinein zur Kiste. mine = der Öffner ist dieser Spieler (gleich hinter ihm her),
## sonst (Mitspieler hat geöffnet) suchen sie an der Kiste nach ihm.
func chest_ambush(at: Vector3, fw: Vector3, chest_pos: Vector3, mine: bool) -> void:
	var side := Vector3(fw.z, 0, -fw.x)
	for i in AMBUSH.size():
		var p := at + side * (float(i % 3) - 1.0) * 1.6 + fw * float(i / 3) * 1.6
		var e := _guard_at(AMBUSH[i], p)
		e.home = chest_pos
		if mine:
			e.alerted = true
			e.provoked = 30.0
	Game.announce_all("Skeletons and spiders are coming from outside!")


## Truhen und Wächter der Wüstenbauten (nach dem Spieler: Wächter brauchen ihn als Ziel).
func _make_desert_tombs() -> void:
	var n := {"pyramid": 0, "tomb": 0}
	for lm in landmarks:
		if not lm.kind in ["pyramid", "tomb"]:
			continue
		var c: Vector2i = lm.center
		var fw: Vector2i = _desert_frame(lm)[0]
		var pyr: bool = lm.kind == "pyramid"
		var back: Vector2i = c - fw * (5 if pyr else 1)
		var cp := Vector3(back.x + 0.5, lm.h, back.y + 0.5)
		_make_chest(cp, _pool_loot(lm.kind, cp), "")
		lm.chest = get_child(-1).key()
		if pyr:   # Pyramidenkiste: beim Öffnen kommen Skelette und Spinnen von draußen herein (chest_ambush)
			var door := Vector2(c) + Vector2(0.5, 0.5) + Vector2(fw) * (PYR_DOOR + 5.0)
			get_child(-1).set_meta("ambush", [Vector3(door.x, lm.h + 0.3, door.y), Vector3(fw.x, 0, fw.y)])
		n[lm.kind] += 1
		var gs: Array = DESERT_GUARDS[lm.kind]
		for gi in gs.size():
			var inside := gi % 3 != 2   # die meisten in der Kammer, einige draußen
			var a := gi * 2.4
			var p := Vector2(c) + Vector2(0.5, 0.5)
			if inside:
				p += Vector2(cos(a), sin(a)) * (3.5 if pyr else 1.2)
			else:
				p += Vector2(fw) * (((PYR_DOOR + 6.0) if pyr else 6.0) + gi * 0.3) + Vector2(cos(a), sin(a)) * 1.5
			_guard_at(gs[gi], Vector3(p.x, lm.h + 0.3, p.y))


## Bäche sichtbar machen: Wasserfläche je Zelle, an Stufen ein Wasserfall mit Gischt.
const FLAT_STREAM := true   # Wasser quer eben (nur längs dem Lauf geneigt), ragt seitlich ins Ufer statt am Boden angehoben zu werden
const WATER_DROP := 0.4     # Wasserspiegel so weit unter der Uferstufe von Bach/See (vorher 0,15: Wasser wirkte schwebend)
const STREAM_DEPTH := 0.35  # so hoch steht Bachwasser höchstens über dem Boden an einer Ecke


## Vertexfarbe fürs Bachwasser: R = Ufernähe, G/B = Fließrichtung, A < 1 heißt "fließt" (Seen haben A = 1).
func _flow_col(c: Vector2i) -> Color:
	var d := Vector2.ZERO
	if stream_dir.has(c):
		d = stream_dir[c]
	else:
		for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if stream_dir.has(c + nb):
				d += stream_dir[c + nb]
		d = d.normalized()
	return Color(0.3, d.x * 0.5 + 0.5, d.y * 0.5 + 0.5, 0.0)


func _make_streams() -> void:
	if stream_cells.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fall := SurfaceTool.new()
	fall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foams: Array = []
	# Wasserhöhe je Gitterpunkt = Mittel der anliegenden Bachzellen: zwischen zwei Stufen fließt das Wasser
	# schräg hinab wie das geglättete Bachbett, statt als flache Platte über die Rampe hinauszuragen.
	var wl := func(px: int, pz: int, fallback: float) -> float:
		var s := 0.0
		var n := 0
		for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
			var q: Vector2i = Vector2i(px, pz) + d
			if stream_cells.has(q) and absf(stream_cells[q] - WATER_DROP - fallback) < 1.5:   # über einen Wasserfall hinweg nicht mitteln
				s += stream_cells[q] - WATER_DROP
				n += 1
		return s / n if n > 0 else fallback
	# Gitterpunkt am Ufer (eine anliegende Zelle ist weder Bach noch See): dort liegt das Wasser bündig
	# auf dem Boden, sonst sähe man an der Kante unter die Wasserfläche.
	var depth_at := func(px: int, pz: int) -> float:
		for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
			var q: Vector2i = Vector2i(px, pz) + d
			if not stream_cells.has(q) and not _in_lake(q, 0.0):
				return 0.02
		return STREAM_DEPTH
	var pts := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	# Mündung: Ecken in der Uferzone eines Sees auf gleicher Höhe nehmen genau den Seespiegel und die Seefarbe an,
	# nach außen hin geht die Bachfarbe (Strömung) stufenlos über. Ändert w4 und gibt die Eckfarben zurück.
	var mouth := func(c: Vector2i, w4: PackedFloat32Array, ref: float) -> Array:
		var out := PackedColorArray()
		var fc := _flow_col(c)
		for k in 4:
			var px: float = c.x + pts[k].x
			var pz: float = c.y + pts[k].y
			var l := _lake_zone_at(px, pz, 5.0)
			var col := fc
			if not l.is_empty() and absf(ref - (l.h - WATER_DROP)) < 0.7:
				var dl := lake_d(l, px, pz)
				if dl < l.r + 3.5:
					w4[k] = l.h - WATER_DROP
				# Ecke an einer vom See gezeichneten Zelle: genau Seefarbe, dann über zwei Felder zur Bachfarbe
				var touch := false
				for q in [Vector2i(px, pz), Vector2i(px - 1, pz), Vector2i(px, pz - 1), Vector2i(px - 1, pz - 1)]:
					if _is_mouth(q, l):
						touch = true
				var t := 1.0 if touch else clampf(1.0 - (dl - (l.r + 2.5)) / 2.0, 0.0, 1.0)
				col = fc.lerp(_lake_col_at(l, px, pz), t)
			out.append(col)
		return [w4, out]
	var rim := {}   # Uferzelle -> niedrigster anliegender Wasserspiegel (nie Wasser über tieferem Ufer)
	for c in stream_cells:
		var y: float = stream_cells[c] - WATER_DROP
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var n: Vector2i = c + Vector2i(dx, dz)
				if not stream_cells.has(n) and not _in_lake(n, 0.0):
					rim[n] = minf(rim.get(n, INF), y)
	for n in rim:
		var ry: float = rim[n]
		var rl := _lake_zone_at(n.x + 0.5, n.y + 0.5)
		if not rl.is_empty() and _is_mouth(n, rl):
			continue   # zeichnet der See
		var rc := cell_corners(n.x, n.y)
		# Ecke = Mittel der anliegenden Bachzellen (nicht der tiefste Spiegel ringsum): an Stufen bliebe sonst
		# am Ufer der oberen Zelle ein Keil freiliegender Hang (graue Lücke). Höher als das Ufer geht es unten nicht.
		var w4 := PackedFloat32Array([wl.call(n.x, n.y, ry), wl.call(n.x + 1, n.y, ry),
			wl.call(n.x + 1, n.y + 1, ry), wl.call(n.x, n.y + 1, ry)])
		for k in 4:   # nie als Platte über einem tiefer abfallenden Ufer schweben
			if not FLAT_STREAM:
				w4[k] = minf(w4[k], rc[k] + depth_at.call(n.x + pts[k].x, n.y + pts[k].y))
		var mr: Array = mouth.call(n, w4, ry)
		for k in 4:   # Außenkante des Uferfelds immer unter dem Boden: sonst endet das Wasser als Platte in der Luft
			if not _by_stream(n + pts[k]):
				mr[0][k] = minf(mr[0][k], rc[k] - 0.03)
		_clip_water4(st, n.x, n.y, rc, mr[0], _flow_col(n), mr[1])
	for c in stream_cells:
		var s: int = stream_cells[c]
		var y := s - WATER_DROP
		var cl := _lake_zone_at(c.x + 0.5, c.y + 0.5)
		var in_mouth := not cl.is_empty() and _is_mouth(c, cl)
		var w4 := PackedFloat32Array([wl.call(c.x, c.y, y), wl.call(c.x + 1, c.y, y), wl.call(c.x + 1, c.y + 1, y), wl.call(c.x, c.y + 1, y)])
		var bc := cell_corners(c.x, c.y)
		for k in 4:   # an Stufen folgt das Wasser dem Bachbett hinab statt waagrecht hinauszuragen
			if not FLAT_STREAM:
				w4[k] = minf(w4[k], bc[k] + depth_at.call(c.x + pts[k].x, c.y + pts[k].y))
		if not in_mouth:   # in der Mündung zeichnet der See
			var mc: Array = mouth.call(c, w4, y)
			var ccn := bc if not cl.is_empty() else PackedFloat32Array([-99, -99, -99, -99])
			_clip_water4(st, c.x, c.y, ccn, mc[0], _flow_col(c), mc[1])
		for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + nb
			var low := -999
			if stream_cells.has(n):
				low = stream_cells[n]
			elif _in_lake(n, 0.0):
				low = lake_h_at(n)
			if low == -999 or s - low < 2:
				continue   # eine Stufe überbrückt die schräge Wasserfläche; Wasserfall erst ab 2 Blöcken
			# senkrechte Wasserwand auf der Kante zwischen c und n
			var y0 := low - 0.15
			var ax: Vector3
			var bx: Vector3
			if nb.x != 0:
				var ex: int = c.x + (1 if nb.x > 0 else 0)
				ax = Vector3(ex, 0, c.y)
				bx = Vector3(ex, 0, c.y + 1)
			else:
				var ez: int = c.y + (1 if nb.y > 0 else 0)
				ax = Vector3(c.x, 0, ez)
				bx = Vector3(c.x + 1, 0, ez)
			var outn := Vector3(nb.x, 0, nb.y)
			_fall_quad(fall, ax + Vector3(0, y, 0), bx + Vector3(0, y, 0), bx + Vector3(0, y0, 0), ax + Vector3(0, y0, 0), outn, s - low)
			var at := (ax + bx) * 0.5 + Vector3(0, y0 + 0.05, 0) + outn * 0.25
			if foams.all(func(f): return f.distance_to(at) > 2.2):
				foams.append(at)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Baeche"
	add_child(mi)
	var fm := fall.commit()
	if fm.get_surface_count() > 0:
		var fmi := MeshInstance3D.new()
		fmi.mesh = fm
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/waterfall.gdshader")
		fmi.material_override = sm
		_fall_mat = sm
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fmi.name = "Wasserfaelle"
		add_child(fmi)
	for at in foams:
		add_child(_spray(at))
	MountainStreams.dress(self)


## Liegt an diesem Gitterpunkt eine Bachzelle?
func _by_stream(p: Vector2i) -> bool:
	return stream_cells.has(p) or stream_cells.has(p - Vector2i(1, 0)) or stream_cells.has(p - Vector2i(0, 1)) or stream_cells.has(p - Vector2i.ONE)


func lake_h_at(c: Vector2i) -> int:
	for l in lakes:
		if lake_d(l, c.x + 0.5, c.y + 0.5) < l.r:
			return l.h
	return -999


## Ein Stück Wasserfall: das Wasser schießt über die Kante und fällt im Bogen. UV.y = Fallzeit (0 Kante, 1 Fuß), UV2.x = Höhe.
func _fall_quad(st: SurfaceTool, a: Vector3, b: Vector3, _c: Vector3, _d: Vector3, n: Vector3, drop: float) -> void:
	const ROWS := 7
	var reach := minf(0.75, 0.34 * sqrt(drop))   # wie fall_reach im Shader
	var deep := a.y - _c.y
	for r in ROWS:
		for q in [[0, r], [1, r], [1, r + 1], [0, r], [1, r + 1], [0, r + 1]]:   # der Shader zeichnet beide Seiten
			var s := float(q[1]) / ROWS
			st.set_normal((n * 2.0 * deep * s + Vector3.UP * (reach + 0.05)).normalized())
			st.set_uv(Vector2(q[0], s))
			st.set_uv2(Vector2(drop, 0))
			st.add_vertex((b if q[0] else a) + n * (0.02 + reach * s) + Vector3.DOWN * deep * s * s)


var _spray_mat: StandardMaterial3D   # leuchtet nicht selbst: wird nachts mit dem Wasser dunkler


## Gischt am Fuß eines Wasserfalls.
func _spray(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = 26
	p.lifetime = 1.1
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.5, 0.05, 0.3)
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0, -1.5, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(0.24, 0.24)
	if _spray_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
		m.albedo_color = Color(0.92, 0.96, 1.0, 0.3)
		_spray_mat = m
	qm.material = _spray_mat
	p.mesh = qm
	p.visibility_range_end = 70.0
	return p


## Fensterscheibe mit Feuerschein dahinter: unten hell, zu den Rändern dunkler, flackert leise.
var _win_mat: ShaderMaterial

func _window_mat() -> ShaderMaterial:
	if _win_mat == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial; render_mode unshaded;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.62)) * vec2(1.5, 1.2);
	float fl = 0.93 + 0.05 * sin(TIME * 5.3 + NODE_POSITION_WORLD.x * 3.0) + 0.04 * sin(TIME * 9.7 + NODE_POSITION_WORLD.z * 5.0);
	ALBEDO = mix(vec3(1.0, 0.62, 0.2), vec3(0.75, 0.24, 0.05), smoothstep(0.1, 0.95, length(p))) * 1.5 * fl;
}"
		_win_mat = ShaderMaterial.new()
		_win_mat.shader = sh
	return _win_mat


## Schilf an Seeufern und Bächen, Seerosen auf den Seen (je See eine MultiMesh, sparsam).
func _make_water_plants() -> void:
	var stalk := BoxMesh.new()
	stalk.size = Vector3(0.035, 1.0, 0.035)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.42, 0.55, 0.22)
	sm.roughness = 0.9
	stalk.material = sm
	var head := CylinderMesh.new()
	head.top_radius = 0.035
	head.bottom_radius = 0.035
	head.height = 0.17
	head.radial_segments = 5
	head.rings = 1
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.36, 0.22, 0.12)
	head.material = hm
	var pad := CylinderMesh.new()
	pad.top_radius = 0.26
	pad.bottom_radius = 0.26
	pad.height = 0.015
	pad.radial_segments = 9
	pad.rings = 1
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.22, 0.45, 0.18)
	pad.material = pm
	var bloom := SphereMesh.new()
	bloom.radius = 0.08
	bloom.height = 0.1
	bloom.radial_segments = 6
	bloom.rings = 3
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1.0, 0.7, 0.85)
	bm.emission_enabled = true
	bm.emission = Color(0.4, 0.2, 0.3)
	bloom.material = bm
	# Modelle (Schilf.glb, Seerosen.glb): ein Rohrkolben je Halm, Blätter mit Blüte; die alten Formen bleiben als Ersatz
	var m_s: Mesh = stalk
	var m_h: Mesh = head
	var m_p: Mesh = pad
	var m_b: Mesh = bloom
	if reed_model:
		m_s = _glb_mesh("res://assets/models/reed.glb")
		m_h = _reed_leaves(m_s.get_aabb().size.y)
	if ResourceLoader.exists("res://assets/models/lily.glb"):
		m_p = _glb_mesh("res://assets/models/lily.glb")
		m_b = null
	var groups := []   # [Mittelpunkt, Schilf-Transforms, Kolben-Transforms, Blätter, Blüten]
	for l in lakes:
		var g := {"at": Vector3(l.center.x, l.h, l.center.y), "s": [], "h": [], "p": [], "b": []}
		var rr := ceili(l.r * LAKE_WOB) + 2
		for z in range(floori(l.center.y) - rr, floori(l.center.y) + rr + 1):
			for x in range(floori(l.center.x) - rr, floori(l.center.x) + rr + 1):
				var ld := lake_d(l, x + 0.5, z + 0.5)
				var hv := _hash01(x, 7, z)
				if ld > l.r - 1.0 and ld < l.r + 2.6 and hv < 0.5:   # Gürtel am Ufer (Halme nur auf trockenem Boden)
					_reed_tuft(g, x, z, h_at(x, z), hv, l.h - WATER_DROP)
				elif ld < l.r - 2.5 and ld > 2.0 and hv > 0.93:
					var wy: float = l.h - WATER_DROP + 0.012
					for k in 1 + int(hv * 1000.0) % 3:
						var off := Vector3(_hash01(x, k, z) - 0.5, 0, _hash01(z, k, x) - 0.5) * 0.7
						var lsc := (0.7 + _hash01(x + k, 3, z) * 0.6) * (0.8 if m_b == null else 1.0)
						var tr := Transform3D(Basis(Vector3.UP, hv * 40.0 + k).scaled(Vector3.ONE * lsc), Vector3(x + 0.5, wy, z + 0.5) + off)
						g.p.append(tr)
						if _hash01(x, k + 9, z) < 0.35:
							g.b.append(Transform3D(Basis(), tr.origin + Vector3(0, 0.04, 0)))
		groups.append(g)
	# Bäche: Schilf am Rand, nicht zu dicht
	var sg := {}
	for c in stream_cells:
		for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + nb
			if stream_cells.has(n) or _in_lake(n, 1.0):
				continue
			var hv := _hash01(n.x, 11, n.y)
			if hv < 0.45:
				var key := Vector2i(floori(n.x / 32.0), floori(n.y / 32.0))
				if not sg.has(key):
					sg[key] = {"at": Vector3(n.x, h_at(n.x, n.y), n.y), "s": [], "h": [], "p": [], "b": []}
				_reed_tuft(sg[key], n.x, n.y, h_at(n.x, n.y), hv, stream_cells[c] - WATER_DROP)
	if river:   # Schilfgürtel, in Flecken
		for x in range(-HALF + 30, HALF - 30):
			for s in [-1.0, 1.0]:
				if _hash01(floori(x / 9.0), 23 + int(s), 4) < 0.35:
					continue
				for o in range(-1, 3):
					var z := floori(river_z[x + HALF] + s * (river_hw[x + HALF] + o) / river_cos[x + HALF])
					var hv := _hash01(x, 12, z)
					if hv > 0.5 - o * 0.1 or road_cells.has(Vector2i(x, z)):
						continue
					var key := Vector2i(floori(x / 32.0), floori(z / 32.0))
					if not sg.has(key):
						sg[key] = {"at": Vector3(x, h_at(x, z), z), "s": [], "h": [], "p": [], "b": []}
					_reed_tuft(sg[key], x, z, h_at(x, z), hv)
	groups.append_array(sg.values())
	_make_wild_crops()
	for g in groups:
		for pair in [[m_s, g.s], [m_h, g.h], [m_p, g.p], [m_b, g.b]]:
			if pair[1].is_empty() or pair[0] == null:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = pair[0]
			mm.instance_count = pair[1].size()
			for k in pair[1].size():
				mm.set_instance_transform(k, pair[1][k])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 95.0
			mmi.visibility_range_end_margin = 6.0
			add_child(mmi)
			if pair[1] in [g.s, g.h]:
				for k in pair[1].size():
					var ro: Vector3 = pair[1][k].origin
					reed_at.get_or_add(Vector2i(floori(ro.x), floori(ro.z)), []).append([mmi, k, ro])
			var gi := groups.find(g)
			if gi < lakes.size() and pair[1] in [g.p, g.b]:
				lakes[gi]["pads"] = lakes[gi].get("pads", []) + [mmi]


## Leuchtpilze im Wald: kleine Gruppen am Stammfuß, tagsüber blass, nachts glimmen sie bläulich.
func _make_glow_shrooms() -> void:
	var stem := CylinderMesh.new()
	stem.top_radius = 0.025
	stem.bottom_radius = 0.03
	stem.height = 0.12
	stem.radial_segments = 5
	stem.rings = 1
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.85, 0.85, 0.78)
	stem.material = sm
	var cap := SphereMesh.new()
	cap.radius = 0.07
	cap.height = 0.07
	cap.is_hemisphere = true
	cap.radial_segments = 7
	cap.rings = 2
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.45, 0.28, 0.15)
	cap.material = cm
	var shroom: Mesh = null   # Modell (Pilz.glb), braun umgefärbt (tools/make_shroom_brown.gd)
	if ResourceLoader.exists("res://assets/models/glow_shroom.glb"):
		shroom = _glb_mesh("res://assets/models/glow_shroom.glb").duplicate()
		var gm := shroom.surface_get_material(0).duplicate() as BaseMaterial3D
		gm.albedo_texture = load("res://assets/textures/shroom_brown.png")
		gm.emission_enabled = false
		shroom.surface_set_material(0, gm)
	_shroom_mesh = shroom
	if shroom:   # Modell da: jede Pilzgruppe ist ein Sammelgegenstand (E = ernten)
		for t in get_tree().get_nodes_in_group("harvest_wood"):
			var tp: Vector3 = t.global_position
			if _hash01(floori(tp.x), 21, floori(tp.z)) <= 0.14 and veg_noise.get_noise_2d(floori(tp.x), floori(tp.z)) >= FOREST:
				spawn_shrooms(tp)
		return
	var groups := {}
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var p: Vector3 = t.global_position
		var x := floori(p.x)
		var z := floori(p.z)
		if _hash01(x, 21, z) > 0.14 or veg_noise.get_noise_2d(x, z) < FOREST:
			continue
		var key := Vector2i(floori(x / 32.0), floori(z / 32.0))
		if not groups.has(key):
			groups[key] = {"s": [], "c": []}
		for k in 2 + int(_hash01(z, 3, x) * 3.0):
			var a := _hash01(x, k, z) * TAU
			var d := 0.75 + _hash01(z, k, x) * 0.5
			var sc := 0.7 + _hash01(x + k, 5, z) * 0.7
			var at := Vector3(p.x + cos(a) * d, ground_y(p.x + cos(a) * d, p.z + sin(a) * d), p.z + sin(a) * d)
			var b := Basis.from_scale(Vector3.ONE * sc)
			if shroom:   # Modell: Fuß im Ursprung, 1 m hoch -> etwa 18 cm
				groups[key].s.append(Transform3D(Basis(Vector3.UP, a * 3.0) * Basis.from_scale(Vector3.ONE * sc * 0.18), at))
				continue
			groups[key].s.append(Transform3D(b, at + Vector3(0, 0.06 * sc, 0)))
			groups[key].c.append(Transform3D(b, at + Vector3(0, 0.12 * sc, 0)))
	for g in groups.values():
		for pair in ([[shroom, g.s]] if shroom else [[stem, g.s], [cap, g.c]]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = pair[0]
			mm.instance_count = pair[1].size()
			for k in pair[1].size():
				mm.set_instance_transform(k, pair[1][k])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 60.0
			add_child(mmi)


var _shroom_mesh: Mesh = null
const SHROOM_REGROW := 0.3   # so oft wachsen an einem frisch ausgewachsenen Baum Pilze


## Pilzgruppe (2-4 Stück) am Stammfuß: ein Sammelgegenstand, E erntet alle Pilze der Gruppe.
## Plätze aus dem Hash: beim Host und bei Mitspielern gleich.
func spawn_shrooms(tp: Vector3) -> void:
	if _shroom_mesh == null:
		return
	var x := floori(tp.x)
	var z := floori(tp.z)
	var n := 2 + int(_hash01(z, 3, x) * 3.0)
	var body := StaticBody3D.new()
	body.set_script(PickupScript)
	body.item_id = "mushroom"
	body.amount = n
	body.collision_layer = 2
	body.collision_mask = 0
	var a0 := _hash01(x, 0, z) * TAU
	var d0 := 0.75 + _hash01(z, 0, x) * 0.5
	var origin := Vector3(tp.x + cos(a0) * d0, 0, tp.z + sin(a0) * d0)
	origin.y = ground_y(origin.x, origin.z)
	body.position = origin
	for k in n:
		var a := _hash01(x, k, z) * TAU
		var d := 0.75 + _hash01(z, k, x) * 0.5
		var sc := 0.7 + _hash01(x + k, 5, z) * 0.7
		var at := Vector3(tp.x + cos(a) * d, 0, tp.z + sin(a) * d)
		at.y = ground_y(at.x, at.z)
		var mi := MeshInstance3D.new()
		mi.mesh = _shroom_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 60.0
		mi.transform = Transform3D(Basis(Vector3.UP, a * 3.0) * Basis.from_scale(Vector3.ONE * sc * 0.18), at - origin)
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.25
		cs.shape = sph
		cs.position = at - origin + Vector3(0, 0.1, 0)
		body.add_child(cs)
	add_child(body)


var reed_model := ResourceLoader.exists("res://assets/models/reed.glb")


## Wildes Gemüse wie Schilf: einzeln und locker verstreut am Ufer von Seen und Bächen (im Schnee keins).
## Am See beim Lager stehen sicher Weizen und Kartoffeln (Auftrag des Jungen).
func _make_wild_crops() -> void:
	var spots: Array[Vector2i] = []
	var seen := {}
	for l in lakes:
		if l.get("frozen", false):
			continue
		var rr := ceili(l.r * LAKE_WOB) + 4
		for z in range(floori(l.center.y) - rr, floori(l.center.y) + rr + 1):
			for x in range(floori(l.center.x) - rr, floori(l.center.x) + rr + 1):
				var ld := lake_d(l, x + 0.5, z + 0.5)
				if ld > l.r + 0.8 and ld < l.r + 3.5 and _hash01(x, 61, z) < 0.05:
					spots.append(Vector2i(x, z))
	for c in stream_cells:
		for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var n: Vector2i = c + d
			if not seen.has(n) and not stream_cells.has(n) and not _in_lake(n, 1.0) and _hash01(n.x, 62, n.y) < 0.03:
				seen[n] = true
				spots.append(n)
	var home_wp := 0
	for c in spots:
		if biome_amount(c.x, c.y, BIOME_SNOW) > 0.3 or _near_ruin(c.x, c.y, 6.0) or road_cells.has(c) or absi(c.x) > HALF - 8 or absi(c.y) > HALF - 8:
			continue
		var at_home: bool = not lakes.is_empty() and Vector2(c).distance_to(Vector2(lakes[0].center)) < lakes[0].r + 4.0 and home_wp < 4
		if not at_home and _hash01(c.x, 67, c.y) > 0.333:
			continue   # nur noch ein Drittel des wilden Gemüses (die Auftragspflanzen am Lagersee bleiben)
		var crop := StaticBody3D.new()
		crop.set_script(CropScript)
		crop.item = CROPS[int(_hash01(c.x, 63, c.y) * CROPS.size()) % CROPS.size()]
		if not lakes.is_empty() and Vector2(c).distance_to(Vector2(lakes[0].center)) < lakes[0].r + 4.0 and home_wp < 4:
			crop.item = ["wheat", "potato"][home_wp % 2]
			home_wp += 1
		var off := Vector2(_hash01(c.x, 64, c.y) - 0.5, _hash01(c.x, 65, c.y) - 0.5) * 0.6
		crop.position = Vector3(c.x + 0.5 + off.x, ground_y(c.x + 0.5 + off.x, c.y + 0.5 + off.y), c.y + 0.5 + off.y)
		crop.rotation.y = _hash01(c.x, 66, c.y) * TAU
		add_child(crop)
		far_cull(crop, 70.0)


## wl: Wasserspiegel daneben – Halme stehen nur dort, wo der Boden darüber liegt (Fuß in Erde/Gras, nicht im Wasser).
## Blätter eines Rohrkolbens: sechs lange, schmale Halme, die sich oben nach außen neigen.
func _reed_leaves(tall: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var a := i * 2.4
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP)
		var h := tall * (0.72 + 0.09 * (i % 4))
		var bow := 0.16 + 0.05 * (i % 3)
		for s in 4:
			var q := []
			for e in 2:
				var t := (s + e) / 4.0
				var mid := out * (0.03 + bow * t * t) + Vector3.UP * h * (t - 0.12 * t * t * t)
				var wide := side * 0.017 * (1.0 - t * t)
				for sg in [-1.0, 1.0]:
					q.append([mid + wide * sg, Color(0.16, 0.25, 0.08).lerp(Color(0.36, 0.46, 0.16), t)])
			for k in [0, 1, 2, 1, 3, 2]:
				st.set_color(q[k][1])
				st.set_normal((Vector3.UP + out * 0.5).normalized())   # Licht von oben wie das Gras
				st.add_vertex(q[k][0])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.75
	st.set_material(m)
	return st.commit()


func _reed_tuft(g: Dictionary, x: int, z: int, gy: int, hv: float, wl := -INF) -> void:
	if biome_amount(x, z, BIOME_SNOW) > 0.3:
		return   # im Schnee wächst kein Schilf
	var n := 3 + int(hv * 100.0) % 4
	for k in n:
		var ox := _hash01(x, k, z) - 0.5
		var oz := _hash01(z, k + 5, x) - 0.5
		var tall := 0.8 + _hash01(x + k, 2, z) * 0.7
		var lean := Basis(Vector3(oz, 0, -ox).normalized() if absf(ox) + absf(oz) > 0.01 else Vector3.RIGHT, (_hash01(x, k + 2, z) - 0.5) * 0.35)
		var b := lean * Basis.from_scale(Vector3(1, tall, 1))
		var base := Vector3(x + 0.5 + ox * 0.8, gy, z + 0.5 + oz * 0.8)
		base.y = ground_y(base.x, base.z) - 0.03   # auf der echten (schrägen) Oberfläche, Fuß knapp im Boden
		if base.y < wl + 0.08:
			continue
		if reed_model:   # Modell steht mit dem Fuß im Ursprung
			var turn := lean * Basis(Vector3.UP, hv * 50.0 + k)
			g.s.append(Transform3D(turn * Basis.from_scale(Vector3(0.6, 1.1, 0.6) * tall), base))   # schlanker als das Modell
			g.h.append(Transform3D(turn * Basis.from_scale(Vector3.ONE * tall), base))
			continue
		g.s.append(Transform3D(b, base + lean * Vector3(0, tall * 0.5, 0)))
		if _hash01(x, k + 7, z) < 0.45:
			g.h.append(Transform3D(lean, base + lean * Vector3(0, tall - 0.05, 0)))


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
		for dx in range(-5, 6):
			for dz in range(-5, 6):
				var dd := Vector2(c.x + dx + 0.5, c.y + dz + 0.5).distance_to(mid)
				if dd < PITCH_R:
					cells.append(Vector2i(c.x + dx, c.y + dz))
		preload("res://scripts/pitch.gd").make_pit(self, Vector3(mid.x, ps.h, mid.y), cells, ps.h - PITCH_SINK, ps)
		preload("res://scripts/pitch_deco.gd").decorate(self, ps, k == far)
		if k == far:
			var out := mid.normalized()
			var cp := mid + out * (PITCH_R + 1.2)
			_make_chest(Vector3(floori(cp.x) + 0.5, ground_y(floori(cp.x) + 0.5, floori(cp.y) + 0.5), floori(cp.y) + 0.5), _pool_loot("pitch", Vector3(cp.x, 0, cp.y)), "")
			for g in ["cultist", "wraith", "orc"]:
				var a := rng.randf() * TAU
				var e = _spawn_enemy(g, Vector3(mid.x + cos(a) * 5.0, ps.h + 0.3, mid.y + sin(a) * 5.0))
				e.guard = true
				e.home = Vector3(mid.x + cos(a) * 5.0, ps.h, mid.y + sin(a) * 5.0)   # am Rand wachen, nicht in der Grube


# ---------------------------------------------------------------- Burgen und Feindlager
## Burgen (frühere Kristallhöhlen): Ringmauer mit Wehrgang und Zinnen, vier Ecktürme,
## Torhaus, seitliche Treppen auf den Wehrgang, großer Bergfried mit Halle und Schießscharten,
## Spitzpfähle davor. Schützen auf Mauern und Türmen, viele Wächter im Hof, Endgegner in der Halle.
## Jede Burg gehört einer Sippe: Ork-Vorposten, Totenburg des Schwarzen Ritters, Kriegsfestung des Häuptlings.
const CASTLE_YARD := [
	["orc", "orc", "orc", "orc", "orc", "orc", "orc", "wolf", "wolf", "wolf"],
	["skeleton", "skeleton", "skeleton", "skeleton", "skeleton", "skeleton", "cultist", "cultist", "cultist", "wraith", "wraith", "wraith", "skeleton_small"],
	["orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc_archer", "orc_archer", "wolf", "wolf", "wolf", "troll", "troll", "troll"],
]
const CASTLE_HALL := [["orc", "troll", "troll"], ["skeleton", "wraith", "wraith", "dark_knight"], ["troll", "troll", "orc", "chief"]]


## Wer auf den Mauern schießt: in der Totenburg Kultisten, sonst Ork-Bogenschützen.
func _castle_shooter(tier: int) -> String:
	return "cultist" if tier == 1 else "orc_archer"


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
	var bowl := DungeonDeco.torch_bowl()
	bowl.position = pos
	add_child(bowl)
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
	"keep": {"name": "Fortified Castle", "r": 9, "wh": 4, "thick": 2, "corner": [1, 7], "gatehouse": false, "mid": false,
		"keep": [3, 12], "turrets": 0, "inner": 0, "dark": 0.2, "tex": Tex.CAVE_STONE},
	"stone": {"name": "Stone Castle", "r": 12, "wh": 5, "thick": 2, "corner": [2, 9], "gatehouse": true, "mid": false,
		"keep": [4, 16], "turrets": 0, "inner": 0, "dark": 0.1, "tex": Tex.STONE},
	"fortress": {"name": "Fortress", "r": 14, "wh": 6, "thick": 2, "corner": [3, 11], "gatehouse": true, "mid": true,
		"keep": [5, 18], "turrets": 3, "inner": 0, "dark": 0.0, "tex": Tex.STONE},
	"royal": {"name": "Royal Castle", "r": 21, "wh": 7, "thick": 3, "corner": [3, 14], "gatehouse": true, "mid": true,
		"keep": [6, 24], "turrets": 5, "inner": 14, "dark": -0.08, "tex": Tex.STONE},
	"citadel": {"name": "Citadel of the War Totems", "r": 27, "wh": 8, "thick": 3, "corner": [3, 16], "gatehouse": true, "mid": true,
		"keep": [7, 26], "turrets": 5, "inner": 0, "dark": 0.35, "tex": Tex.CAVE_STONE},
}
## Endburg (nur in neuen Welten): größer als die Königsburg. In ihr stehen alte Totems, die Gegner rufen, bis man sie
## zerstört hat (castle_gun.gd, Art "totem"); fällt das letzte, ist das Land frei.
const CITADEL_HALL := ["dark_knight", "chief", "troll", "chief", "dark_knight"]
var citadel := false
var citadel_done := false


func _plan_citadel() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = world_seed + 9911
	var royal := Vector2(caves[-1].center)
	var best := Vector2.ZERO
	var gap := -INF
	for t in 400:   # der Platz mit dem meisten Abstand zu allem anderen, möglichst weit weg von der Königsburg
		var p := Vector2.from_angle(r.randf() * TAU) * r.randf_range(228.0, 250.0)
		if coast_d(p.x, p.y) > HALF - SEA_KEEP - 34:
			continue
		var d := (p.distance_to(royal) - 60.0) * 0.5
		for o in ruins + caves + camps + lakes + mines + quarries + pitch_spots + dungeons:
			var c: Vector2 = Vector2(o.start) if o in mines else Vector2(o.center)
			d = minf(d, p.distance_to(c) - (25.0 if o in caves or o in dungeons or o in mines else 12.0))
		if d > gap:
			gap = d
			best = p
	caves.append({"style": "citadel", "center": Vector2i(roundi(best.x), roundi(best.y)), "blueprint": ""})


## Nach jedem zerstörten Totem (bei jedem Spieler selbst): war es das letzte?
func totem_down(pos: Vector3, ci: int) -> void:
	var left := castle_guns.filter(func(g): return is_instance_valid(g) and g.kind == "totem" and g.hp > 0).size()
	if left > 0:
		Game.announce("A war totem breaks – %d left" % left)
		return
	if citadel_done:
		return
	citadel_done = true
	_win_castle(ci, pos)
	Game.announce("The last war totem is broken!\nThe land is free – you are the new rulers!")
	_victory("The last page of the keeper's log is still blank. The fire is waiting for your decision.")


const ROYAL_YARD := ["orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc", "orc_archer",
	"wolf", "wolf", "wolf", "wolf", "orc_archer", "orc_archer", "troll", "troll", "troll", "troll"]
const ROYAL_INNER := ["orc", "orc", "troll", "troll", "troll", "orc_archer", "chief"]
const ROYAL_HALL := ["troll", "orc", "chief", "troll", "king"]


## Alle Burgen, auch die Königsburg: Burg-Modell statt Blöcken (scripts/castle_model.gd).
const USE_CASTLE_MODEL := true
const CastleModel := preload("res://scripts/castle_model.gd")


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
		if USE_CASTLE_MODEL:
			_castle_from_model(ci, cave, st, tier, k, wpos)
			continue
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
				_banner_pole(base)
				add_child(_flag(Vector2(2.4, 1.4), Color(0.55, 0.05, 0.05), base + Vector3(0, 3.2, 0)))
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
		_make_chest(Vector3(cw.x + 0.5, h, cw.y + 0.5), _pool_loot("castle", Vector3(cw.x, h, cw.y), tier), cave.blueprint)
		var yard := R - TH - 2
		var ylim := R + CH - TH - 2   # Hof innerhalb der schrägen Ecken: |x| + |z| <= ylim
		var yc := mini(yard, ylim / 2)
		var sw: Vector2i = to_world.call(-yc, -yc)
		_make_chest(Vector3(sw.x + 0.5, h, sw.y + 0.5), _pool_loot("supply", Vector3(sw.x, h, sw.y), tier), "")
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
			_guard_at(_castle_shooter(tier), wpos.call(p.x, WH + 0.3, p.y), true)
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				_guard_at(_castle_shooter(tier), wpos.call(sx * TC, st.corner[1] + 0.3, sz * TC), true)
				if INNER > 0:
					_guard_at(_castle_shooter(tier), wpos.call(sx * INNER, WH + 6.3, sz * INNER), true)
		for p in [Vector2(-2, kcz - 2), Vector2(2, kcz + 2)]:
			_guard_at(_castle_shooter(tier), wpos.call(p.x, KT + 0.3, p.y), true)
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


## Burg aus dem Modell: Mauern, Türme und Haupthaus kommen aus castle_model.glb; Wächter, Schützen,
## Geschütze, Truhen und Licht stehen an passenden Stellen des Modells (Modell-Meter, siehe castle_model.gd).
func _castle_from_model(ci: int, cave: Dictionary, st: Dictionary, tier: int, k: int, wpos: Callable) -> void:
	var R: int = st.r
	var s := (2.0 * R + 2.0) / CastleModel.BASE   # Breite wie die Block-Burg
	var dz := R - CastleModel.FRONT_Z * s           # Torseite liegt wie bei der Block-Burg bei z = R
	var cm := func(x: float, y: float, z: float) -> Vector3:   # Modell-Meter -> Welt
		return wpos.call(x * s, y * s, z * s + dz)
	var royal: bool = cave.get("style", "") == "royal"
	var end: bool = cave.get("style", "") == "citadel"
	var big := royal or end
	var model: Node3D = CastleModel.make(CastleModel.BASE * s, end)
	model.name = "Burg%d" % (ci + 1)
	model.position = wpos.call(0.0, -0.05, dz)
	model.rotation.y = -k * PI / 2.0
	add_child(model)
	if end:
		citadel_eyes = cm.call(-9.2, 19.3, -7.7)
		citadel_scale = s
	var YY := CastleModel.YARD_Y
	# Licht: Feuerschalen vor dem Tor, Fackeln im Hof, am Haupthaus
	for x in [-3.2, 3.2]:
		_torch_light(cm.call(x, 0.2, 8.0))
	for p in [Vector2(-4, 0), Vector2(6, 0)]:
		_torch_light(cm.call(p.x, YY + 2.5, p.y))
	_torch_light(cm.call(-5.5, YY + 3.0, -7.0), Color(1, 0.55, 0.25), 7.0)
	# Truhen: Schatz vor dem Haupthaus, Vorräte im Hof
	var treasure: Vector3 = cm.call(-5.2, YY, -8.6)
	var stock: Vector3 = cm.call(5.5, YY, 2.0)
	_make_chest(treasure, _pool_loot("royal", treasure), cave.blueprint)
	if royal:   # Banner auf dem Dachfirst des Haupthauses und den vorderen Türmen
		for bp in [Vector3(-9.0, 12.0, -7.0), Vector3(-10.0, 11.0, 6.3), Vector3(10.7, 11.0, 6.3)]:
			var base: Vector3 = cm.call(bp.x, bp.y - 0.4, bp.z)
			_banner_pole(base)
			add_child(_flag(Vector2(2.8, 1.5), Color(0.55, 0.05, 0.05), base + Vector3(0, 3.2, 0)))
	_make_chest(stock, _pool_loot("supply", stock, 2), "")
	# Wächter im Hof
	for kind in ROYAL_YARD if big else CASTLE_YARD[tier]:   # freier Hof (ohne Treppenpodest und Kisten)
		_guard_at(kind, cm.call(rng.randf_range(-4.0, 4.0), YY + 0.3, rng.randf_range(-2.0, 1.0)))   # nicht auf der Tortreppe (z > 1,5)
	if big:
		for n in ROYAL_INNER.size():
			_guard_at(ROYAL_INNER[n], cm.call(-4.5 + n * 9.0 / (ROYAL_INNER.size() - 1), YY + 0.3, -3.5))
	# Schützen auf dem Wehrgang (ringsum 5,4 m, am Modell gemessen: tests/probe_castle_spots.gd); hinten links steht das Haupthaus
	var WY := CastleModel.WALL_Y
	var posts := [Vector2(-5, 5.5), Vector2(5, 5.5), Vector2(10, 1.0), Vector2(10, -6.0), Vector2(3, -10), Vector2(-3, -10)]
	if big:
		posts += [Vector2(-1.5, 5.5), Vector2(1.5, 5.5), Vector2(10, 3.5), Vector2(10, -2.5), Vector2(0, -10), Vector2(-9, 2.5)]
	for p in posts:
		_guard_at(_castle_shooter(tier), cm.call(p.x, WY + 0.3, p.y), true)
	# Geschütze auf den Wehrgängen (nicht auf den Kegeldächern der Türme)
	var guns := [[-7.0, WY, 5.5, "ballista"], [7.0, WY, 5.5, "ballista"]]
	if big:   # 17 wie bei der Block-Burg: die Nummern der Lagergeschütze in alten Spielständen bleiben gleich
		for x in [-3.3, 3.3]:
			guns.append([x, WY, 5.5, "cannon"])
		for z in [2.3, -0.8, -4.2, -7.7]:
			guns.append([10.0, WY, z, "ballista" if z in [2.3, -4.2] else "cannon"])
		for x in [-4.5, -1.5, 1.5, 4.7, 7.0]:
			guns.append([x, WY, -10.0, "cannon" if x in [-1.5, 4.7] else "ballista"])
		guns.append([-9.0, WY, 0.0, "cannon"])
		for x in [-5.0, 0.0, 5.0]:   # Katapulte im Hof schießen über die Mauer
			guns.append([x, YY, 0.6, "catapult"])
	elif cave.get("style", "stone") != "keep":
		guns.append([5.5, WY, -10.0, "cannon" if cave.get("style", "") == "fortress" else "ballista"])
	for g in guns:
		var gun := StaticBody3D.new()
		gun.set_script(CastleGunScript)
		gun.kind = g[3]
		gun.castle = ci
		gun.idx = castle_guns.size()
		gun.position = cm.call(g[0], g[1], g[2])
		var out: Vector3 = gun.position - cm.call(0.0, g[1], -3.0)
		gun.rotation.y = atan2(-out.x, -out.z) if out.length() > 0.1 else 0.0
		add_child(gun)
		gun.setup(make_visual(g[3]))
		far_cull(gun, 140.0)
		castle_guns.append(gun)
	if end:   # alte Totems: zwei vor der Mauer, drei im Hof
		for p in [[-8.5, 0.0, 10.5], [8.5, 0.0, 10.5], [-4.6, YY, 1.4], [4.6, YY, -1.6], [0.8, YY, -4.6]]:
			var tot := StaticBody3D.new()
			tot.set_script(CastleGunScript)
			tot.kind = "totem"
			tot.castle = ci
			tot.idx = castle_guns.size()
			var tp: Vector3 = cm.call(p[0], p[1], p[2])
			if p[1] == 0.0:
				tp.y = ground_y(tp.x, tp.z)
			tot.position = tp
			tot.rotation.y = -k * PI / 2.0
			add_child(tot)
			tot.setup(Node3D.new())
			castle_guns.append(tot)
	# Vor dem Haupthaus: der Letzte ist der Burgherr
	var hall: Array = CITADEL_HALL if end else ROYAL_HALL if royal else CASTLE_HALL[tier]
	for n in hall.size():
		var g = _guard_at(hall[n], cm.call(-4.5, YY + 0.3, -7.4 + n * 4.4 / maxf(1, hall.size() - 1)))
		if n == hall.size() - 1 and not end:
			g.set_meta("castle", ci)   # Burgherr: fällt er, ist die Burg erobert
			g.make_castle_boss()


const USE_TENT_MODEL := true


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
		# Grundriss je Lager verschieden (fest aus der Lage, im Mehrspieler überall gleich):
		# 0 Quadrat, 1 Achteck, 2 rund, 3 schmales Rechteck, 4 Schild (hinten spitz), 5 Oval
		var shape: int = (ci + absi(camps[0].center.x * 31 + camps[0].center.y * 17)) % 6   # je Welt anders, Lager untereinander verschieden
		camp.shape = shape
		var side := Vector2i(-gd.y, gd.x)
		var inside := func(d: Vector2i) -> bool:
			var a: int = d.x * gd.x + d.y * gd.y   # vor (+, Tor) / zurück
			var b: int = d.x * side.x + d.y * side.y   # seitlich
			match shape:
				1: return maxi(absi(a), absi(b)) <= R and absi(a) + absi(b) <= 2 * R - 4
				2: return a * a + b * b <= (R + 0.45) * (R + 0.45)
				3: return absi(a) <= R and absi(b) <= R - 2
				4: return absi(a) <= R and absi(b) <= R - maxf(0.0, -a - 1) * 0.9
				5: return pow(a / (R + 0.45), 2) + pow(b / (R - 1.45), 2) <= 1.0
			return maxi(absi(a), absi(b)) <= R
		var ring := {}
		for dx in range(-R, R + 1):
			for dz in range(-R, R + 1):
				var d := Vector2i(dx, dz)
				if not inside.call(d):
					continue
				var edge := false   # Rand: ein Nachbar liegt draußen
				for n4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if not inside.call(d + n4):
						edge = true
				if not edge:
					continue
				var along: int = d.x * side.x + d.y * side.y   # Lage entlang der Torseite
				if (d.x * gd.x + d.y * gd.y) > 0 and absi(along) <= 1:
					continue   # Tor
				ring[cc + d] = true
		# Türme und Geschütze nach innen schieben, bis sie frei innerhalb der Palisade stehen
		var to_inside := func(q: Vector2i) -> Vector2i:
			for i in R:
				if inside.call(q - cc) and not ring.has(q):   # frei innen (gern direkt an der Palisade)
					return q
				var o := cc - q
				q += Vector2i(signi(o.x), 0) if absi(o.x) >= absi(o.y) else Vector2i(0, signi(o.y))
			return q
		var logs := StaticBody3D.new()
		logs.name = "Feindlager%d" % (ci + 1)
		add_child(logs)
		for q: Vector2i in ring:
			var arms := []
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if ring.has(q + d):
					arms.append(d)
			var base := Vector3(q.x + 0.5, h, q.y + 0.5)
			for d in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:   # schräge Kanten
				if ring.has(q + d) and not ring.has(q + Vector2i(d.x, 0)) and not ring.has(q + Vector2i(0, d.y)):
					arms.append(d)
			# Palisadenmodell wie beim baubaren Stück: gerade Reihe ganz, sonst je Arm ein halbes
			var cell := Node3D.new()
			cell.position = base
			logs.add_child(cell)
			var inner_v := Vector2(cc) - Vector2(q)
			var inner := Vector3(inner_v.x, 0, inner_v.y).normalized()
			if arms.size() == 2 and arms[0] == -arms[1] and absi(arms[0].x) + absi(arms[0].y) == 1:
				_pal_piece(cell, "palisade", Vector3(arms[0].x, 0, arms[0].y), inner)
			else:
				for d in arms:
					_pal_piece(cell, "palisade_half", Vector3(d.x, 0, d.y), inner)
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1, 2, 1)
			cs.shape = box
			cs.position = base + Vector3.UP
			logs.add_child(cs)
		merge_parts(logs)
		preload("res://scripts/camp_look.gd").weather(logs, h)
		# Bogentürme (wie der baubare) mit Ork-Schützen, die oben stehen bleiben
		var towers := [cc + gd * (R - 1) + side * 3, cc + gd * (R - 1) - side * 3]
		if camp.guards.size() >= 11:
			towers += [cc - gd * (R - 1) + side * (R - 1), cc - gd * (R - 1) - side * (R - 1)]
		for ti in towers.size():
			towers[ti] = to_inside.call(towers[ti])
		for tq: Vector2i in towers:
			var tw := StaticBody3D.new()
			tw.position = Vector3(tq.x + 0.5, h, tq.y + 0.5)
			tw.add_child(make_visual("watchtower"))   # dein Wachturm-Modell, Plattform auf TOWER_DECK
			for wall in [[Vector3(1, TOWER_DECK, 1), Vector3(0, TOWER_DECK / 2, 0)], [Vector3(0.08, 1.0, 1.3), Vector3(-0.6, 3.5, 0)],
					[Vector3(0.08, 1.0, 1.3), Vector3(0.6, 3.5, 0)], [Vector3(1.3, 1.0, 0.08), Vector3(0, 3.5, -0.62)]]:
				var tcs := CollisionShape3D.new()
				var tbox := BoxShape3D.new()
				tbox.size = wall[0]
				tcs.shape = tbox
				tcs.position = wall[1]
				tw.add_child(tcs)
			tw.rotation.y = atan2(float(-gd.x), float(-gd.y))   # offene Seite zur Lagermitte
			add_child(tw)
			merge_parts(tw)
			_guard_at("orc_archer", Vector3(tq.x + 0.5, h + TOWER_DECK + 0.1, tq.y + 0.5), true)
		# Geschützpodeste an den Seitenwänden: ein Armbrustgeschütz schießt über die Palisade
		# (große Lager zwei). Kommen hinter die Burggeschütze in castle_guns, Nummern bleiben gleich.
		var gun_spots := [to_inside.call(cc + side * (R - 1))]
		if camp.guards.size() >= 8:
			gun_spots.append(to_inside.call(cc - side * (R - 1)))
		for gq: Vector2i in gun_spots:
			var pod := StaticBody3D.new()
			pod.position = Vector3(gq.x + 0.5, h, gq.y + 0.5)
			# Podest aus deiner Steinmauer: 2 Felder (vorn das Geschütz, dahinter steht der Ork, der es bedient)
			var inward := Vector3(cc.x - gq.x, 0, cc.y - gq.y).normalized().round()
			for o: Vector3 in [Vector3.ZERO, inward]:
				var seg := Node3D.new()
				seg.position = o
				_model_parts(seg, "res://assets/models/stone_wall.glb")
				pod.add_child(seg)
				var pcs := CollisionShape3D.new()
				var pbox := BoxShape3D.new()
				pbox.size = Vector3(1.0, 2.0, 1.0)
				pcs.shape = pbox
				pcs.position = o + Vector3.UP
				pod.add_child(pcs)
			add_child(pod)
			merge_parts(pod)
			var gun := StaticBody3D.new()
			gun.set_script(CastleGunScript)
			gun.kind = "ballista"
			gun.castle = -1
			gun.display_name = "Camp Crossbow Turret"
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
			if USE_TENT_MODEL:   # Zelt-Modell des Spielers (Zelt1, verkleinert)
				_fit_model(tent, "res://assets/models/tent.glb", Vector3(3.0, 2.6, 3.0))
				add_child(tent)
				far_cull(tent, 120.0)
				continue
			var mat := _part_mat_plain(cloth[t % cloth.size()])
			for sgn in [-1, 1]:
				var cloth_side := _mesh_box(Vector3(0.06, 2.0, 2.6), mat, Vector3(sgn * 0.62, 0.8, 0))
				cloth_side.rotation.z = sgn * 0.62
				tent.add_child(cloth_side)
			tent.add_child(_mesh_box(Vector3(0.12, 1.75, 0.12), _part_mat_plain(Color(0.35, 0.24, 0.12)), Vector3(0, 0.87, 1.25)))
			add_child(tent)
		CampLook.dress(self, variant, c, h, gate_a, R, world_seed + 911 + ci)
		# Lagerfeuer in der Mitte
		var fire := Node3D.new()
		fire.position = Vector3(c.x, h, c.y)
		add_child(fire)
		fire.add_child(load("res://assets/models/campfire.glb").instantiate())   # dein Lagerfeuer-Modell
		fire.set_meta("far_view", true)
		_campfire_fx(fire)
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.55, 0.2)
		light.light_energy = 1.8
		light.omni_range = 10.0
		light.position = Vector3(0, 1.0, 0)
		fire.add_child(light)
		Sfx.loop(fire, "fire_loop", -10.0, 4.0)
		# Truhe hinten, gegenüber vom Tor
		var bp := c + Vector2(cos(gate_a + PI), sin(gate_a + PI)) * 6.3
		_make_chest(Vector3(floori(bp.x) + 0.5, h, floori(bp.y) + 0.5), _pool_loot("camp", Vector3(bp.x, h, bp.y), ci), camp.blueprint)
		camp.chest = get_child(-1).key()
		# Besatzung
		for kind in camp.guards:
			var a := rng.randf() * TAU
			var r := rng.randf_range(1.5, CAMP_RING - 1.5)
			var gx := c.x + cos(a) * r
			var gz := c.y + sin(a) * r
			var e = _spawn_enemy(kind, Vector3(gx, maxf(h, ground_y(gx, gz)) + 0.5, gz))   # auf dem echten Boden, nicht darin
			e.guard = true
			e.home = Vector3(c.x, h, c.y)
			_site_guard(e, "camps", camps.find(camp))


## Ein Feld Pflasterweg: runde, abgetretene Steine in versetzten Reihen auf festgetretenem Sand, an den Rändern greifen die Felder ineinander.
var _cobble_meshes := {}
var _cobble_mat: StandardMaterial3D


func _cobble_tile(kind: int) -> MeshInstance3D:
	if _cobble_mat == null:
		_cobble_mat = StandardMaterial3D.new()
		_cobble_mat.vertex_color_use_as_albedo = true
		_cobble_mat.vertex_color_is_srgb = true
		_cobble_mat.albedo_texture = Parts.GRAIN.stone
		_cobble_mat.albedo_color = Color(Parts.LIFT, Parts.LIFT, Parts.LIFT)
		_cobble_mat.uv1_triplanar = true
		_cobble_mat.uv1_scale = Vector3.ONE * 1.3
		_cobble_mat.roughness = 0.88
		_cobble_mat.metallic_specular = 0.3
	if not _cobble_meshes.has(kind):
		var rng := RandomNumberGenerator.new()
		rng.seed = 91 + kind
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in 4:
			var x := -0.5 - (0.13 if row % 2 else 0.0)
			while x < 0.46:
				var w := rng.randf_range(0.21, 0.31)
				var c := x + w / 2.0
				if c > -0.5 and c < 0.52:
					var stone := SphereMesh.new()
					stone.radius = 0.5
					stone.height = 1.0
					stone.radial_segments = 9
					stone.rings = 5
					var g := rng.randf_range(0.27, 0.44)
					var tone := Color(g, g * rng.randf_range(0.95, 1.0), g * rng.randf_range(0.86, 0.98))
					if rng.randf() < 0.12:
						tone = tone.lerp(Color(0.2, 0.25, 0.11), 0.5)   # etwas Moos
					var b := Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)) * Basis(Vector3.RIGHT, rng.randf_range(-0.05, 0.05)) * Basis.from_scale(Vector3(w * 1.1, 0.13, rng.randf_range(0.265, 0.295)))
					_paint(st, stone, Transform3D(b, Vector3(c, 0.025 + rng.randf_range(-0.008, 0.01), -0.375 + row * 0.25)), tone)
				x += w
		_cobble_meshes[kind] = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = _cobble_meshes[kind]
	mi.material_override = _cobble_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.y = PI * (randi() % 2) if kind > 0 else 0.0
	mi.visibility_range_end = 110.0
	return mi


## Form in eine Fläche mit Farbe je Punkt; oben glatt gelaufen, nach unten dunkler (Fuge).
func _paint(st: SurfaceTool, m: PrimitiveMesh, tr: Transform3D, col: Color) -> void:
	var a := m.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var nb := tr.basis.inverse().transposed()
	for i in a[Mesh.ARRAY_INDEX]:
		var v := vs[i]
		if m is SphereMesh:
			v.y = minf(v.y, 0.3)
			var sq := pow(absf(sin(2.0 * atan2(v.z, v.x))), 2.0) * 0.14 + 1.0   # eher eckig als rund: die Fugen bleiben schmal
			v.x *= sq
			v.z *= sq
		st.set_color(col * (1.0 if m is BoxMesh else lerpf(0.55, 1.0, clampf(v.y * 2.4 + 0.3, 0.0, 1.0))))
		st.set_normal((nb * (Vector3.UP if m is SphereMesh and vs[i].y > 0.3 else ns[i])).normalized())
		st.add_vertex(tr * v)


## Fahne am Mast (at = Mitte der Mastseite), weht nach +z (shaders/flag.gdshader).
var _flag_mats := []


## Bannermast: runder Stamm, oben dünner, mit Eisenringen und goldener Spitze.
func _banner_pole(base: Vector3) -> void:
	var wood := _part_mat_plain(Color(0.23, 0.15, 0.08))
	var n := Node3D.new()
	n.position = base
	add_child(n)
	for p in [[0.05, 0.085, 4.0, 2.0, wood], [0.1, 0.1, 0.07, 0.25, _part_mat_plain(Color(0.09, 0.09, 0.1))], [0.075, 0.075, 0.05, 2.4, _part_mat_plain(Color(0.09, 0.09, 0.1))], [0.09, 0.03, 0.06, 4.0, _part_mat_plain(Color(0.7, 0.48, 0.14))], [0.0, 0.06, 0.32, 4.19, _part_mat_plain(Color(0.7, 0.48, 0.14))]]:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = p[0]
		c.bottom_radius = p[1]
		c.height = p[2]
		c.radial_segments = 10
		c.rings = 1
		mi.mesh = c
		mi.material_override = p[4]
		mi.position.y = p[3]
		n.add_child(mi)


func _flag(size: Vector2, col: Color, at: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const NX := 14
	const NY := 4
	for i in NX:
		for j in NY:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u := float(i + q[0]) / NX
				var v := float(j + q[1]) / NY
				st.set_uv(Vector2(u, v))
				st.set_normal(Vector3.RIGHT)
				st.add_vertex(Vector3(0, (0.5 - v) * size.y, u * size.x))
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/flag.gdshader")
	m.set_shader_parameter("cloth", col)
	m.set_shader_parameter("len", size.x)
	_flag_mats.append(m)
	var mi := MeshInstance3D.new()
	mi.name = "Flag"
	mi.mesh = st.commit()
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3.ONE * -size.x, Vector3.ONE * size.x * 2.0)
	mi.position = at
	mi.visibility_range_end = 260.0
	return mi


func _make_mine(mine: Dictionary, index: int) -> void:
	var mat := _block_material()
	var h0: int = mine.h0
	var body := StaticBody3D.new()
	body.name = "Mine%d" % (index + 1)
	add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_st := SurfaceTool.new()   # Wiese über der Decke: Geländeshader wie ringsum
	top_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Decke als glatte Fläche: jede Ecke = Mittel der Deckenhöhen der anliegenden Gangzellen (gemeinsam
	# genutzt, also lückenlos). Keine Blockstufen mehr unter der Decke.
	var lid := {}
	for q: Vector2i in _mine_lid(mine):
		lid[q] = float(h0 + mine.cells[q].y)
	var top_c: Dictionary = mine.lid_top
	var cpt := func(px: int, pz: int) -> float:
		var s := 0.0
		var n := 0
		var inside := 0
		for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
			var qq: Vector2i = Vector2i(px, pz) + d
			if mine.cells.has(qq):
				inside += 1
			if lid.has(qq):
				s += lid[qq]
				n += 1
		# an der Felswand senkt sich die Decke: gewölbter Querschnitt
		return s / n - (CAVE_COVE if inside < 4 else 0.0)
	_warp_on = _cave_noise != null
	for q: Vector2i in lid:
		var c := [cpt.call(q.x, q.y), cpt.call(q.x + 1, q.y), cpt.call(q.x + 1, q.y + 1), cpt.call(q.x, q.y + 1)]
		var t := [top_c[q], top_c[q + Vector2i(1, 0)], top_c[q + Vector2i(1, 1)], top_c[q + Vector2i(0, 1)]]
		var fy := float(h0)
		_quad(st, Vector3(q.x, c[0], q.y), Vector3(q.x, c[3], q.y + 1), Vector3(q.x + 1, c[2], q.y + 1), Vector3(q.x + 1, c[1], q.y),
			Vector3.DOWN, Color.WHITE.darkened(0.25), Tex.CAVE_STONE)
		_quad(top_st, Vector3(q.x, t[0], q.y), Vector3(q.x + 1, t[1], q.y), Vector3(q.x + 1, t[2], q.y + 1), Vector3(q.x, t[3], q.y + 1),
			Vector3.UP, Color.WHITE, Tex.GRASS_TOP)
		# Seiten nur zu Nachbarn ohne Decke (Eingang, Fels): vom Deckenrand bis zur Wiese, in Scheiben je Block
		var nbs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		var nrm := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
		var ends := [[Vector2(q.x + 1, q.y), 1, Vector2(q.x + 1, q.y + 1), 2], [Vector2(q.x, q.y + 1), 3, Vector2(q.x, q.y), 0],
			[Vector2(q.x + 1, q.y + 1), 2, Vector2(q.x, q.y + 1), 3], [Vector2(q.x, q.y), 0, Vector2(q.x + 1, q.y), 1]]
		for k in 4:
			if lid.has(q + nbs[k]):
				continue
			var e0: Vector2 = ends[k][0]
			var e1: Vector2 = ends[k][2]
			var b0: float = c[ends[k][1]]
			var b1: float = c[ends[k][3]]
			var u0: float = t[ends[k][1]]
			var u1: float = t[ends[k][3]]
			var hi_t := maxf(u0, u1)
			# in gleichmäßigen Reihen vom Deckenrand bis zur Wiese (Kanten passen zur geteilten Decke, keine Risse)
			var rows := maxi(1, ceili(hi_t - minf(b0, b1) - 0.001))
			for ri in rows:
				var f0 := float(ri) / rows
				var f1 := float(ri + 1) / rows
				var y := floori(lerpf(minf(b0, b1), hi_t, (f0 + f1) * 0.5))
				var tex := Tex.GRASS_SIDE if y >= floori(hi_t) - 1 else (Tex.DIRT if y >= floori(hi_t) - 3 else Tex.CAVE_STONE)
				_quad(st, Vector3(e1.x, lerpf(b1, u1, f0), e1.y), Vector3(e1.x, lerpf(b1, u1, f1), e1.y), Vector3(e0.x, lerpf(b0, u0, f1), e0.y),
					Vector3(e0.x, lerpf(b0, u0, f0), e0.y), nrm[k], Color.WHITE.darkened(0.05 if y >= floori(hi_t) - 3 else 0.25), tex)
		var cy: float = (c[0] + c[1] + c[2] + c[3]) / 4.0
		var ty: float = (t[0] + t[1] + t[2] + t[3]) / 4.0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1, ty - cy, 1)
		cs.shape = box
		cs.position = Vector3(q.x + 0.5, (cy + ty) / 2.0, q.y + 0.5)
		body.add_child(cs)
	_warp_on = false
	var mi := MeshInstance3D.new()
	mi.mesh = _tri_mesh(_smooth_cave_normals(st.commit_to_arrays()))
	mi.material_override = preload("res://scripts/cave_deco.gd").rock()   # vorher Blockmuster: sah wie Mosaik aus
	body.add_child(mi)
	var tmi := MeshInstance3D.new()
	# weiche Normalen wie im Gelände ringsum: sonst liegt jedes Feld als eigenes Viereck im Licht
	var arr := top_st.commit_to_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var hy := func(px: int, pz: int) -> float:
		return top_c[Vector2i(px, pz)] if top_c.has(Vector2i(px, pz)) else ground_y(px, pz)
	for i in vs.size():
		var px := roundi(vs[i].x)
		var pz := roundi(vs[i].z)
		ns[i] = Vector3(hy.call(px - 1, pz) - hy.call(px + 1, pz), 2.0, hy.call(px, pz - 1) - hy.call(px, pz + 1)).normalized()
	arr[Mesh.ARRAY_NORMAL] = ns
	tmi.mesh = _tri_mesh(arr)
	tmi.material_override = _terrain_material()
	body.add_child(tmi)
	var lip: MeshInstance3D = preload("res://scripts/cave_lip.gd").build(self, mine, preload("res://scripts/den_look.gd").rock(biome(mine.start.x, mine.start.y)))
	if lip:
		body.add_child(lip)
	# _mine_rocks(mine, body)   # Felsbrocken am Eingang: ausgeblendet (gefiel nicht)
	# _mine_portal(mine, body)   # Höhleneingang nur noch an der Zwergenmine (_dg_entrance)
	# Dunkel (keine Lampen). In der Halle bewachen Gegner das Erz – sie kommen nur einmal.
	var hc: Vector2i = mine.path[-1]
	var crew: Array = {"stone": ["skeleton", "rat", "rat"], "copper": ["spider", "spider", "spider", "rat"],
		"iron": ["troll", "dwarf", "dwarf", "rat"], "silver": ["wraith", "wraith", "wraith", "skeleton", "skeleton"]}.get(mine.get("ore", "stone"), ["skeleton", "rat"])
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


## Höhleneingang natürlicher: Felsbrocken säumen den offenen Gang und rahmen die Öffnung ein,
## so verschwinden die geraden Kanten von Decke, Fassade und Graben. Nie in Gangzellen (Weg bleibt frei).
func _mine_rocks(mine: Dictionary, body: StaticBody3D) -> void:
	if not _rock_tried:
		_rock_tried = true
		_rock_mesh = _glb_mesh("res://assets/models/stone_rock.glb")
	if _rock_mesh == null:
		return
	var lid := _mine_lid(mine)
	var path: Array = mine.path
	var mouth := -1
	for i in path.size():
		if lid.has(path[i]):
			mouth = i
			break
	if mouth < 1:
		return
	var m := (_rock_mesh.surface_get_material(0) as BaseMaterial3D).duplicate() as BaseMaterial3D
	m.albedo_color = Color(0.8, 0.79, 0.78)
	var r := RandomNumberGenerator.new()
	r.seed = hash(mine.start)
	var add := func(x: float, y: float, z: float, s: float) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = _rock_mesh
		mi.material_override = m
		var bas := Basis(Vector3.UP, r.randf() * TAU)
		bas = Basis(Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized(), r.randf_range(0.05, 0.35)) * bas
		mi.transform = Transform3D(bas.scaled(Vector3(s, s * r.randf_range(0.75, 1.1), s)), Vector3(x, y, z))
		mi.visibility_range_end = FAR
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = s * 0.36
		cs.shape = sp
		cs.position = Vector3(x, y + s * 0.2, z)
		body.add_child(cs)
	for i in range(0, mini(mouth + 2, path.size())):   # entlang des offenen Gangs bis knapp hinter die Öffnung
		var q: Vector2i = path[i]
		var d := Vector2(path[mini(i + 2, path.size() - 1)] - path[maxi(i - 2, 0)]).normalized()
		var sd := Vector2(-d.y, d.x)
		for s in [-1.0, 1.0]:
			var w := Vector2.INF
			for dd in [2.4, 3.1, 3.8]:   # so nah wie möglich an den Gang, aber nie hinein
				var tw: Vector2 = Vector2(q) + Vector2(0.5, 0.5) + sd * s * (dd + r.randf_range(-0.2, 0.2))
				if not mine.cells.has(Vector2i(floori(tw.x), floori(tw.y))):
					w = tw
					break
			if w == Vector2.INF:
				continue
			var big := r.randf_range(1.5, 2.4) if i >= mouth - 1 else r.randf_range(1.0, 1.7)
			add.call(w.x, ground_y(w.x, w.y) - big * 0.25, w.y, big)
	# über der Öffnung: ein großer Deckstein, zwei kleinere daneben (sitzen in der Wiese über der Decke)
	var mq: Vector2i = path[mouth]
	var d0 := Vector2(path[mini(mouth + 2, path.size() - 1)] - path[maxi(mouth - 2, 0)]).normalized()
	var s0 := Vector2(-d0.y, d0.x)
	var top: Dictionary = mine.lid_top
	var ty: float = top.get(mq, ground_y(mq.x + 0.5, mq.y + 0.5))
	for k in [[0.0, 2.6], [-1.4, 1.7], [1.4, 1.7]]:
		var w: Vector2 = Vector2(mq) + Vector2(0.5, 0.5) + s0 * k[0] - d0 * 0.35   # auf der Kante über der Öffnung
		add.call(w.x, ty - k[1] * 0.55, w.y, k[1])


## Höhleneingang (Modell): Holzgalgen über dem Gang, wo die Decke beginnt; Vorderseite zeigt hinaus.
func _mine_portal(mine: Dictionary, body: Node3D) -> void:
	if not ResourceLoader.exists("res://assets/models/cave_entrance.glb"):
		return
	var path: Array = mine.path
	for i in range(1, path.size()):
		var q: Vector2i = path[i]
		if mine.cells.has(q) and mine.cells[q].y < 0:   # erste Zelle mit Decke
			var d := Vector2(q - path[maxi(0, i - 2)]).normalized()   # Richtung in den Gang
			var portal := Node3D.new()
			_model_parts(portal, "res://assets/models/cave_entrance.glb")
			var fy: float = mine.h0 + mine.cells[q].x
			portal.position = Vector3(q.x + 0.5 - d.x * 0.5, fy, q.y + 0.5 - d.y * 0.5)
			portal.rotation.y = atan2(-d.x, -d.y)   # Modell-Vorderseite (+Z) zeigt hinaus
			body.add_child(portal)
			return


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


const CHEST_MODEL := "res://assets/models/Truhe_lod.glb"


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
	if ResourceLoader.exists(CHEST_MODEL):   # Modell ist ein Stück (ohne eigenen Deckel): bleibt geschlossen
		var body := Node3D.new()
		body.rotation.y = PI   # Schloss nach vorn (-Z)
		_fit_model(body, CHEST_MODEL, Vector3(0.9, 0.65, 0.6))
		chest.add_child(body)
	else:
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


static var _globe: StandardMaterial3D


## Alter Globus: vergilbte See, dunkle Küsten.
func _globe_mat() -> StandardMaterial3D:
	if _globe == null:
		var n := FastNoiseLite.new()
		n.seed = 12
		n.frequency = 0.018
		var t := NoiseTexture2D.new()
		t.width = 256
		t.height = 128
		t.seamless = true
		t.noise = n
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 0.53, 0.56, 1.0])
		g.colors = PackedColorArray([Color(0.28, 0.42, 0.44), Color(0.36, 0.5, 0.49), Color(0.2, 0.14, 0.08), Color(0.7, 0.57, 0.34), Color(0.5, 0.42, 0.22)])
		t.color_ramp = g
		_globe = StandardMaterial3D.new()
		_globe.albedo_texture = t
		_globe.roughness = 0.6
	return _globe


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
const ANIMAL_COUNT := 58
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
		_to_herd(an)
		add_child(an)
		far_cull(an, 90.0)
		return


## Getragenes Tier außerhalb der Weide abgesetzt: es läuft wieder frei herum.
func release_animal(kind: String, at: Vector3) -> Node3D:
	var an := CharacterBody3D.new()
	an.set_script(AnimalScript)
	an.setup(kind)
	an.position = at + Vector3.UP * 0.2
	add_child(an)
	far_cull(an, 90.0)
	return an


## Rehe, Schafe und Hühner stehen in kleinen Herden: ein neues Tier kommt meist zu Artgenossen, die noch wenige sind.
func _to_herd(an: Node3D) -> void:
	if not an.kind in AnimalScript.GRAZERS or randf() < 0.3:
		return
	var same := get_tree().get_nodes_in_group("animals").filter(func(o): return o.get("kind") == an.kind and o.is_inside_tree() and not o.has_meta("owner"))
	same.shuffle()
	for o in same:
		if same.filter(func(q): return q.position.distance_squared_to(o.position) < 400.0).size() >= 6:
			continue
		for tries in 8:
			var p: Vector3 = o.position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(2.0, 6.0)
			var x := floori(p.x)
			var z := floori(p.z)
			if water_level(p.x, p.z) > -INF or _near_site(p.x, p.z) or absi(h_at(x, z) - floori(o.position.y)) > 2 or players().any(func(q): return q.global_position.distance_squared_to(p) < 3600.0):
				continue
			an.position = Vector3(p.x, h_at(x, z) + 0.3, p.z)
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
	# deine Modelle (assets/models/stick.glb, pebble.glb) statt Zylinder/Kugel; die alten bleiben als Ersatz
	var sm := _glb_mesh("res://assets/models/stick.glb")
	var pm := _glb_mesh("res://assets/models/pebble.glb")
	_pick_meshes = {"stick": [sm if sm else stick_mesh, sm == null], "pebble": [pm if pm else pebble_mesh, false]}
	# eigener Zufall: Stöcke/Steine liegen beim Mitspieler am selben Platz wie beim Host
	_pick_rng.seed = world_seed + 7
	for i in 300:
		_spawn_pickup("stick", sm if sm else stick_mesh, sm == null, 4.0, 130.0)
	for i in 230:
		_spawn_pickup("pebble", pm if pm else pebble_mesh, false, 4.0, 130.0)
	# im Wald liegen mehr Stöcke: unter zufälligen Bäumen
	var trees := get_tree().get_nodes_in_group("harvest_wood")
	if not trees.is_empty():
		for i in 260:
			var t: Node3D = trees[_pick_rng.randi() % trees.size()]
			var a := _pick_rng.randf() * TAU
			var r := _pick_rng.randf_range(1.0, 2.6)
			var sx: float = t.position.x + cos(a) * r
			var sz: float = t.position.z + sin(a) * r
			if water_level(sx, sz) > -INF:
				continue
			_spawn_pickup("stick", sm if sm else stick_mesh, sm == null, 0, 0, Vector3(sx, ground_y(sx, sz), sz))


# ---------------------------------------------------------------- Nachwachsen
## Stöcke, Kieselsteine und Felsbrocken kommen langsam wieder – nur abseits von Gebäuden und
## außer Sichtweite des Spielers. Der Host entscheidet und schickt den Platz an die Mitspieler.
var _pick_meshes := {}
var _pick_goal := {}      # Gegenstand -> Anzahl am Anfang (so viele höchstens wieder)
var _rock_goal := 0
var _regen_t := 0.0
const REGEN_EVERY := 15.0
const REGEN_BUILD_GAP := 8.0   # so weit weg von Gebäuden und Äckern


func _regen_tick(delta: float) -> void:
	if Net.is_client() or player == null:
		return
	_regen_t += delta
	if _regen_t < REGEN_EVERY:
		return
	_regen_t = 0.0
	var have := {}
	for p in get_tree().get_nodes_in_group("pickups"):
		have[p.item_id] = have.get(p.item_id, 0) + 1
	if _pick_goal.is_empty():   # erste Runde: so viele wie beim Weltbau (samt Höhlenkieseln)
		_pick_goal = have.duplicate()
		return
	for id in ["stick", "pebble"]:
		if have.get(id, 0) < _pick_goal.get(id, 0):
			for i in 2:   # bis zu 2 je Runde
				var at := _regen_spot(1)
				if at != Vector3.INF:
					spawn_regen_pickup(id, at)
					net_send("pickspawn", [id, at])
	var rocks := 0
	for r in get_tree().get_nodes_in_group("field_rocks"):
		if r.hp > 0:
			rocks += 1
	if rocks + 2 <= _rock_goal:
		var at := _regen_spot(2)
		if at != Vector3.INF:
			var n := randi_range(2, 4)
			spawn_regen_rock(floori(at.x), floori(at.z), n)
			net_send("rockspawn", [floori(at.x), floori(at.z), n])


## Freier Platz für Nachwuchs: Gras, kein Wasser, weit genug von Gebäuden, Lager, Äckern und Spielern.
func _regen_spot(size: int) -> Vector3:
	var builds := get_tree().get_nodes_in_group("structures")
	for tries in 20:
		var a := randf() * TAU
		var r := sqrt(randf_range(20.0 * 20.0, 130.0 * 130.0))
		var x := cos(a) * r
		var z := sin(a) * r
		var cx := floori(x)
		var cz := floori(z)
		if not is_grass(cx, cz) or _near_water(cx, cz, 2) or _near_site(x, z) or _near_ruin(cx, cz, 9):
			continue
		var ok := true
		for pl in players():
			if Vector2(pl.global_position.x, pl.global_position.z).distance_to(Vector2(x, z)) < 25.0:
				ok = false
		for s in builds:
			if ok and is_instance_valid(s) and Vector2(s.global_position.x, s.global_position.z).distance_to(Vector2(x, z)) < REGEN_BUILD_GAP:
				ok = false
		for f in farmland:
			if ok and Vector2(f.x + 0.5, f.y + 0.5).distance_to(Vector2(x, z)) < REGEN_BUILD_GAP:
				ok = false
		if ok and size > 1:
			for dx in range(-1, 1):
				for dz in range(-1, 1):
					if structures.has(Vector3i(cx + dx, h_at(cx + dx, cz + dz), cz + dz)) or not is_grass(cx + dx, cz + dz):
						ok = false
			if ok and not _ground_free(cx, cz, 1.6):
				ok = false
		if ok:
			return Vector3(x, ground_y(x, z), z)
	return Vector3.INF


func spawn_regen_pickup(id: String, at: Vector3) -> void:
	var m: Array = _pick_meshes.get(id, [])
	if m.is_empty():
		return
	_spawn_pickup(id, m[0], m[1], 0, 0, at)


func spawn_regen_rock(x: int, z: int, n: int) -> void:
	var mat := _block_material()
	var base := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]
	for i in clampi(n, 1, 4):
		var c: Vector2i = base[i]
		var gh := h_at(x + c.x, z + c.y)
		var low := _rock_cube(mat, x + c.x, gh, z + c.y)
		low.add_to_group("field_rocks")


## Kieselsteine liegen in den Höhlen: entlang des Gangs und in der Halle.
func _cave_pebbles() -> void:
	var pm := _glb_mesh("res://assets/models/pebble.glb")
	if pm == null:
		return
	for m in mines:
		for i in 22:
			var q: Vector2i = m.path[_pick_rng.randi_range(mini(3, m.path.size() - 1), m.path.size() - 1)]
			var p := _cell_point(m, q) + Vector3(_pick_rng.randf_range(-0.35, 0.35), 0, _pick_rng.randf_range(-0.35, 0.35))
			_spawn_pickup("pebble", pm, false, 0, 0, p)


## Erstes Mesh eines Modells (mit Material) für viele gleiche Kopien.
func _glb_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var sc: Node = load(path).instantiate()
	var found := sc.find_children("*", "MeshInstance3D", true, false)
	var m: Mesh = found[0].mesh if not found.is_empty() else null
	sc.free()
	return m


var _pick_rng := RandomNumberGenerator.new()


func _spawn_pickup(id: String, mesh: Mesh, lying: bool, rmin: float, rmax: float, at := Vector3.INF) -> void:
	var a := _pick_rng.randf() * TAU
	var r := sqrt(_pick_rng.randf_range(rmin * rmin, rmax * rmax))
	var px := cos(a) * r if at == Vector3.INF else at.x
	var pz := sin(a) * r if at == Vector3.INF else at.z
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
	body.position = Vector3(px, (ground_y(px, pz) if at == Vector3.INF else at.y) + (0.06 if mesh is PrimitiveMesh else 0.0), pz)
	body.rotation.y = _pick_rng.randf() * TAU
	add_child(body)


# ---------------------------------------------------------------- Lager
func _make_camp() -> void:
	var camp := Node3D.new()
	camp.name = "Camp"
	camp.position = Vector3(0, CAMP_H, 0)
	add_child(camp)

	var fire: Node3D = preload("res://scripts/pyre.gd").new()   # Feuer im Korb des Turms (beacon_look.gd)
	fire.name = "Campfire"
	fire.set_meta("far_view", true)
	camp.add_child(fire)
	pyre = fire
	nights.world = self
	raid.w = self
	hood.w = self
	add_child(hood)
	story.world = self
	add_child(story)
	nights.name = "Nights"
	road.world = self
	road.name = "Road"
	add_child(road)
	wildlife.world = self
	wildlife.name = "Wildlife"
	add_child(wildlife)
	herds.world = self
	herds.name = "Herds"
	add_child(herds)
	bigcave.world = self
	bigcave.name = "BigCave"
	add_child(bigcave)
	room.world = self
	room.name = "HouseRoom"
	add_child(room)
	film.world = self
	film.name = "PitchFilm"
	add_child(film)
	add_child(nights)
	dusk.world = self
	dusk.name = "Dusk"
	add_child(dusk)
	season_deco = SeasonDeco.new()
	season_deco.world = self
	add_child(season_deco)
	var lianas: Node3D = preload("res://scripts/lianas.gd").new()
	lianas.world = self
	add_child(lianas)
	pyre.power = -1.0   # beim ersten Bild gleich auf den richtigen Stand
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
	fire_light.light_color = TOTEM_GLOW
	fire_light.light_energy = 2.5
	fire_light.omni_range = 16
	fire_light.omni_attenuation = 0.6   # das Feuer brennt hoch oben und soll trotzdem den Dorfplatz erreichen
	fire_light.position.y = 1.7
	fire_light.shadow_enabled = Game.gfx_quality() > 0
	fire_light.shadow_blur = 2.0
	fire_light.shadow_caster_mask = 1   # ohne Holzstoß und Totem (Ebene 10, siehe unten): das Licht sitzt mitten darin
	fire_light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE   # Doppelparaboloid verbiegt große Bodenflächen: alles läge im Schatten
	camp.add_child(fire_light)
	(func():
		for m: GeometryInstance3D in camp.find_children("*", "GeometryInstance3D", true, false):
			m.layers = 1 << 9).call_deferred()
	# camp.add_child(_far_glow())   # ausgeblendet: Feuer wirkte aus der Ferne viel zu groß; es bleibt einfach wie es ist

	fire_body.queue_free()   # das Totem steht darüber und hat die Hitbox
	var totem := StaticBody3D.new()
	totem.name = "Totem"
	totem.set_script(preload("res://scripts/totem.gd"))
	totem.world = self
	camp.add_child(totem)
	var bk := preload("res://scripts/book_prop.gd").new()
	bk.position = Vector3(1.75, 0, 1.85)
	camp.add_child(bk)
	totem.died.connect(_on_inhabitant_died)   # fällt es, ist das Spiel verloren
	if not OLD_FIGURES:
		return
	# Modelle schauen nach +Z und werden zum Feuer gedreht
	var old_man = _make_npc(camp, "Old Man", "res://assets/models/elder.glb", 1.0, Vector3(0, 0, -2.2), Vector3(0.9, 1.4, 0.9), 1.6)   # sitzt auf einem Baumstumpf
	old_man.quests = OLD_MAN_QUESTS
	old_man.done_text = "I have taught you everything I know. Search ruins and caves, more forgotten knowledge lies there."
	old_man.summon_merchant.connect(func(_n): _spawn_merchant())
	var boy = _make_npc(camp, "Boy", "res://assets/models/camp_boy.glb", 1.0, Vector3(2.2, 0, -1.0), Vector3(0.8, 1.0, 0.8), 1.3)   # sitzt im Schneidersitz
	boy.quests = BOY_QUESTS
	old_man.summon_scholar.connect(func(_n): spawn_scholar())
	boy.done_text = "I have no more tasks right now. Look after us!"


## Rand der Schutzzone: kleine Feldsteine und Holzpflöcke im Gras.
## Innerhalb darf nichts gebaut werden (außer auf den festen Plätzen für Lager und Werkstätten).
func _make_safe_zone_marker() -> void:
	var b := _stone_border(Vector3.ZERO, float(SAFE_ZONE), 1.0)
	b.name = "SafeZone"
	b.visible = Game.settings.border > 0.5


## Quadratischer Rand aus Steinen (unregelmäßig, mit Lücken) und Pflöcken an den Ecken und alle paar Meter.
func _stone_border(c: Vector3, r: float, big: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(c.x), roundi(c.z))) + 31
	var stones: Array[Transform3D] = []
	var pegs: Array[Transform3D] = []
	var at := func(s: int, d: float, off: float) -> Vector3:
		var o := Vector2(d, r + off).rotated(s * PI / 2) + Vector2(c.x, c.z)
		return Vector3(o.x, ground_y(o.x, o.y), o.y)
	for s in 4:
		var d := -r + 0.3
		while d < r - 0.2:
			var k := rng.randf_range(0.55, 1.25) * big
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))) * Basis.from_scale(Vector3(k * 1.1, k * 0.75, k))
			stones.append(Transform3D(b, at.call(s, d, rng.randf_range(-0.07, 0.07)) - Vector3.UP * 0.035 * k))
			d += (0.24 * k + rng.randf_range(0.1, 0.42)) if rng.randf() < 0.85 else rng.randf_range(0.6, 0.9)
		var n := maxi(1, roundi(r * 2.0 / 2.5))
		for i in n:
			var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12)))
			pegs.append(Transform3D(tilt.scaled(Vector3(big, rng.randf_range(0.8, 1.15) * (2.5 if big > 1.0 else 1.0), big)), at.call(s, -r + i * r * 2.0 / n, 0.0)))
	var smat := StandardMaterial3D.new()   # Feldstein, oben bemoost (Small.boulder)
	smat.albedo_texture = preload("res://assets/ground/rock_c.webp")
	smat.normal_enabled = true
	smat.normal_texture = preload("res://assets/ground/rock_n.webp")
	smat.uv1_triplanar = true
	smat.uv1_scale = Vector3.ONE * 0.45
	smat.vertex_color_use_as_albedo = true
	smat.albedo_color = Color(1.25, 1.25, 1.25)
	smat.roughness = 0.95
	smat.metallic_specular = 0.25
	var lots := [[], [], []]
	for i in stones.size():
		lots[i % 3].append(stones[i].scaled_local(Vector3.ONE * 0.125))
	var pm := Small.post(0.52, 0.042, 4.0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_texture = load("res://assets/textures/bark_oak.png")
	pmat.albedo_color = Color(1.2, 1.14, 1.05)   # verwittert grau statt rotbraun
	pmat.uv1_triplanar = true
	pmat.uv1_scale = Vector3.ONE * 3.0
	for part in [[Small.boulder(1), smat, lots[0], 0.0], [Small.boulder(2), smat, lots[1], 0.0], [Small.boulder(3), smat, lots[2], 0.0], [pm, pmat, pegs, -0.13]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = part[2].size()
		for i in part[2].size():
			mm.set_instance_transform(i, part[2][i].translated_local(Vector3.UP * part[3]))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = part[1]
		mi.visibility_range_end = 80.0
		root.add_child(mi)
	return root


## Der seltsame Händler taucht am Lager auf (nach dem letzten Auftrag des alten Mannes).
## Ein Höhlenwächter ist gefallen: Sind alle tot, bleibt die Höhle leer.
func mine_guard_down(i: int) -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and e.get_meta("mine", -1) == i:
			return
	mines[i].cleared = true
	net_send("mine_clear", [i])


## Wächter einer Ruine / eines Feindlagers: Sind alle tot, gilt der Ort als erledigt (grau auf der Karte) und bleibt leer.
func _site_guard(e: Node, list: String, i: int) -> void:
	e.set_meta("site", [list, i])
	e.killed.connect(func(_e): _site_guard_down.call_deferred(list, i))


func _site_guard_down(list: String, i: int) -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and not e.is_queued_for_deletion() and e.get_meta("site", []) == [list, i]:
			return
	if not get(list)[i].get("cleared", false):
		get(list)[i].cleared = true
		net_send("site_clear", [list, i])


## Erledigt? Alle Wächter tot oder die Truhe schon geplündert (Wahrzeichen: geplündert).
func place_done(o: Dictionary) -> bool:
	return o.get("cleared", false) or o.get("looted", false) or Game.opened_chests.has(o.get("chest", "-"))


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
		Game.announce("A resource trader moves into the castle")


## Ziel erreicht: der Orkkönig ist besiegt. Siegesbild mit Statistik, danach geht es weiter.
var royal_done := false
func _royal_won() -> void:
	if royal_done:
		return
	royal_done = true
	Game.unlock_achievement("royal")
	if citadel and not citadel_done:   # das Ziel ist jetzt die Endburg
		Game.announce("The Orc King is defeated!\nBut in the Citadel the war totems still call his warriors.")
		Sfx.ui("victory", 0.0)
		return
	Game.announce("The Orc King is defeated!\nThe land is free – you are the new rulers!")
	_victory("The last page of the keeper's log is still blank. The fire is waiting for your decision.")


func _victory(note: String) -> void:
	Sfx.ui("victory", 0.0)
	if player and player.hud:
		player.hud.show_end("Victory! The land is free", end_stats(), func(): player.hud.close_end(), "Keep playing")
		if story.ending == "":
			player.hud.end_note(note, Color(0.6, 1.0, 0.65))
		player.hud.add_end_row(Net.my_name if Net.active else "You", Game.stats)
	Net.share_stats()


func _win_castle(ci: int, pos: Vector3) -> void:
	for cw in castles_won:
		if cw.i == ci and has_node("Rohstoffhaendler%d" % ci):
			return
	if not castles_won.any(func(cw): return cw.i == ci):
		castles_won.append({"i": ci, "pos": pos})
	var c: Vector2 = Vector2(caves[ci].center)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and Vector2(e.global_position.x, e.global_position.z).distance_to(c) < maxf(26.0, castle_style(caves[ci]).r + 12.0):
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


## Marktplatz: Quadrat um den Marktpfahl, den der Spieler setzt. Häuser und Brunnen darin lassen das Dorf wachsen,
## und nur darin dürfen die Stände der Händler stehen.
const MARKET := "market_post"
const STALLS := {"worker_stall": "Haendler", "resource_stall": "Markthaendler", "arms_stall": "Waffenhaendler"}   # Bauwerk -> Knotenname seines Händlers
const MARKET_R := 16.0     # halbe Seitenlänge
const STALL_WAIT := 24.0   # Spielstunden, bis der Händler kommt
var _market_t := 0.0
var _market_at := Vector3.INF   # wo der Rand gezeichnet ist


## Fortlaufende Spielstunden (day_count springt um 6 Uhr weiter, nicht um Mitternacht).
func clock() -> float:
	return (day_count - 1) * 24.0 + fposmod(hour - 6.0, 24.0)


func stall(id: String) -> Node:
	for s in get_tree().get_nodes_in_group("stalls"):
		if s.id == id and s.hp > 0 and not s.is_queued_for_deletion():
			return s
	return null


func market_center() -> Vector3:
	var s := stall(MARKET)
	return s.global_position if s else Vector3.INF


func in_market(p: Vector3) -> bool:
	var c := market_center()
	return c != Vector3.INF and maxf(absf(p.x - c.x), absf(p.z - c.z)) <= MARKET_R


## Warum der Stand hier nicht stehen darf ("" = darf).
func stall_block(id: String, cell: Vector3i) -> String:
	if stall(id):
		return "There is already a market square – tear down its post to move it." if id == MARKET else "This trader already has a stall."
	if id != MARKET:
		if market_center() == Vector3.INF:
			return "First set up a market square."
		if not in_market(structure_center(id, cell)):
			return "Traders only settle inside the market square."
	return ""


func stall_wait(s: Node) -> float:
	return maxf(0.0, float(s.get_meta("built", 0.0)) + STALL_WAIT - clock())


func stall_trader(s: Node) -> Node:
	return get_node_or_null(STALLS[s.id]) if not s.has_meta("rival") else null


## Jede Sekunde, bei jedem Spieler selbst (Baustunde und Uhr sind überall gleich): Händler kommen und gehen, Rand zeichnen.
func _market_tick(quiet := false) -> void:
	for id in STALLS:
		var s := stall(id)
		var m := get_node_or_null(STALLS[id])
		if s == null:
			if m:   # Stand zerstört oder abgerissen
				m.name = "Weg"
				m.queue_free()
				Game.announce("%s has left – the stall is gone." % Game.BLUEPRINTS[id].name.get_slice("'s", 0))
		elif m == null and stall_wait(s) > 0.0:   # kurz nach dem Bauen meldet er sich per Brief
			var n: int = s.get_meta("told", 0) + 1
			s.set_meta("told", n)
			if n == 5:
				_trader_letter(id, "I am on my way", "Greetings!\n\nI have heard of the stall you built for me. My cart is already loaded and I am setting out right away.\n\nKeep a place by the fire for me!")
		elif m == null:
			_trader_arrives(s, quiet or clock() - float(s.get_meta("built", 0.0)) > STALL_WAIT + 0.3)   # beim Laden still
	var post := stall(MARKET)
	var c: Vector3 = post.global_position if post and not post.get_meta("noline", false) else Vector3.INF
	if c != _market_at:
		_market_at = c
		_draw_market(c)
	_market_floor(post.global_position if post else Vector3.INF)


func _trader_letter(id: String, title: String, text: String) -> void:
	var from: Array = {"worker_stall": ["The worker trader", Color(0.2, 0.3, 0.55)], "arms_stall": ["The arms dealer", Color(0.5, 0.16, 0.12)], "resource_stall": ["The resource trader", Color(0.2, 0.42, 0.22)]}[id]
	Game.letter(title, text, from[0], from[1])


func _trader_arrives(s: Node, quiet: bool) -> void:
	var m := StaticBody3D.new()
	m.name = STALLS[s.id]
	m.set_script({"worker_stall": MerchantScript, "resource_stall": TraderScript, "arms_stall": preload("res://scripts/arms_trader.gd")}[s.id])
	if s.id != "worker_stall":
		m.stall = true
	m.position = s.position
	m.rotation.y = s.rotation.y
	add_child(m)
	if quiet:
		return
	preload("res://scripts/fx.gd").burst(self, m.position + Vector3.UP, Color(0.8, 0.65, 0.4), 40, 3.0, 0.08)
	if s.id == "worker_stall":
		_trader_letter(s.id, "I have moved in", "Greetings!\n\nYour stall on the market square suits me well. From today on I sell strong farmhands and diligent maids – for good gold.\n\nEvery worker needs a bed, so build enough huts. Come and see me!")
	elif s.id == "arms_stall":
		_trader_letter(s.id, "Steel for your village", "Hail!\n\nA village this size is worth robbing, so it needs steel. I have hung up my blades in your stall: swords, armor, bows and arrows. Every morning I lay out different goods, and one piece is always cheap.\n\nI also buy what you no longer wear.")
	else:
		_trader_letter(s.id, "Fresh trade at your market", "Good day!\n\nI have unpacked my crates in the stall you built. Bring me wood, stone, ore and whatever else you can spare – I pay in gold.\n\nYour market is growing. Word gets around!")


const MarketLook := preload("res://scripts/market_look.gd")
var _floor_key := []   # Mitte, Dorfstufe und Baustand, für die der Boden gerade liegt


## Boden und Schmuck wachsen mit der Dorfstufe (market_look.gd).
func _market_floor(c: Vector3) -> void:
	if _floor_key == [c, camp_level, build_rev]:
		return
	if _floor_key.is_empty() or _floor_key[0] != c or _floor_key[1] != camp_level:
		_paths_dirty = true   # festgetretene Erde darunter neu malen
	_floor_key = [c, camp_level, build_rev]
	var old := get_node_or_null("MarketFloor")
	if old:
		old.name = "Weg"
		old.queue_free()
	if c != Vector3.INF:
		var f := MarketLook.new()
		add_child(f)
		f.build(self, c, camp_level)


## Rand des Marktplatzes: Steine und Pflöcke wie an der Schutzzone, am Marktschild schaltbar.
func _draw_market(c: Vector3) -> void:
	var old := get_node_or_null("Market")
	if old:
		old.name = "Weg"
		old.queue_free()
	if c != Vector3.INF:
		_stone_border(c, MARKET_R, 1.5).name = "Market"   # hohe Pflöcke: ragen aus den Halmen


var _preview: Node3D
var _preview_at := Vector3.INF


## Rand des Marktplatzes schon beim Aussuchen des Platzes zeigen (INF = weg damit).
func preview_market(c: Vector3) -> void:
	if c == _preview_at:
		return
	_preview_at = c
	if _preview:
		_preview.queue_free()
		_preview = null
	if c != Vector3.INF:
		_preview = _market_ring(c, 0.95)   # über den Grashalmen


func _market_ring(c: Vector3, up: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 0.03 if up < 0.9 else 0.14, 0.05)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.92, 0.75, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat
	mm.mesh = bm
	var n := int(MARKET_R * 2.0)
	mm.instance_count = n * 4
	for i in n * 4:
		var o := Vector2(i % n + 0.5 - MARKET_R, MARKET_R).rotated(i / n * PI / 2)
		var t := Vector3.RIGHT.rotated(Vector3.UP, -(i / n) * PI / 2)
		var x := c.x + o.x
		var z := c.z + o.y
		t.y = ground_y(x + t.x * 0.5, z + t.z * 0.5) - ground_y(x - t.x * 0.5, z - t.z * 0.5)   # am Hang mitkippen
		t = t.normalized()
		var side := t.cross(Vector3.UP).normalized()
		mm.set_instance_transform(i, Transform3D(Basis(t, side.cross(t), side), Vector3(x, ground_y(x, z) + up, z)))
	var ring := MultiMeshInstance3D.new()
	ring.multimesh = mm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	return root


## Freier Bauplatz für id, möglichst nah an einer Stelle (keine Bäume, Steine, Bauten). Vector3i.MAX = keiner.
func find_spot(id: String, near: Vector2, r_max := 30) -> Vector3i:
	var offs := []
	for x in range(-r_max, r_max + 1):
		for z in range(-r_max, r_max + 1):
			offs.append(Vector2i(x, z))
	offs.sort_custom(func(p, q): return p.length_squared() < q.length_squared())
	var size: int = BIG.get(id, 1)
	var wild := get_tree().get_nodes_in_group("harvest_wood") + get_tree().get_nodes_in_group("harvest_stone")
	for o: Vector2i in offs:
		var cell := Vector3i(floori(near.x) + o.x, 0, floori(near.y) + o.y)
		cell.y = anchor_height(id, cell)
		if not can_place(id, cell, Vector3(0, -99, 0)):
			continue
		var m := structure_center(id, cell)
		if wild.all(func(w): return Vector2(w.global_position.x - m.x, w.global_position.z - m.z).length() > size * 0.5 + 0.9):
			return cell
	return Vector3i.MAX


## Alles freischalten, Tests und alte Spielstände: Stand gratis aufstellen, der Händler ist schon da.
func _spawn_merchant(quiet := false) -> void:
	if has_node("Haendler"):
		return
	for bp in ["market_post", "worker_stall", "hut", "well", "storage", "personal_chest", "food_storage", "fishing_rod", "cooked_fish", "cooked_meat", "copper_bar", "iron_bar"]:
		Game.unlock_blueprint(bp)
	var s := stall("worker_stall")
	if s == null:
		var mid := Vector2(-15, 4)
		var huts := get_tree().get_nodes_in_group("huts")
		if not huts.is_empty():   # mitten zwischen die Häuser, die schon stehen
			mid = Vector2.ZERO
			for h in huts:
				mid += Vector2(h.global_position.x, h.global_position.z) / huts.size()
		if market_center() == Vector3.INF:
			var post := find_spot(MARKET, mid)
			if post == Vector3i.MAX:
				return
			place_structure(MARKET, post, 0)
		var cell := find_spot("worker_stall", mid)
		if cell == Vector3i.MAX:
			return   # kein Platz: der Spieler baut ihn selbst
		var c := structure_center("worker_stall", cell)
		place_structure("worker_stall", cell, posmod(roundi(atan2(-c.x, -c.z) / (PI / 2)), 4))   # Theke zum Totem
		s = structures[cell]
	s.set_meta("built", clock() - STALL_WAIT)
	net_send("meta", [s.cells[0], "built", s.get_meta("built")])
	_market_tick(quiet)


## Alte Spielstände: der Händler vom Lagerfeuer bekommt einen Marktstand, der Brunnen zieht vom festen Platz zu ihm um.
func _old_market(merchant: bool, well: bool) -> void:
	var ws := stall("worker_stall")
	if ws and market_center() == Vector3.INF:   # eine Fassung lang war der Stand selbst die Mitte: Pfahl daneben
		var post := find_spot(MARKET, Vector2(ws.global_position.x, ws.global_position.z))
		if post != Vector3i.MAX:
			place_structure(MARKET, post, 0)
	if merchant and ws == null:
		_spawn_merchant(true)
	if not well:
		return
	var c := market_center()
	var cell := find_spot("well", Vector2(c.x + 3, c.z + 3) if c != Vector3.INF else Vector2(9, 1))
	if cell != Vector3i.MAX:
		place_structure("well", cell, 0)


func spawn_worker(wname: String, wstats: Dictionary, quiet := false) -> Node:
	var w := CharacterBody3D.new()
	w.set_script(WorkerScript)
	w.puppet = _puppet_spawn
	w.worker_name = wname
	w.stats = wstats.duplicate()
	for k in ["accuracy", "speed", "wood", "stone", "farm", "cook", "fish", "fight", "craft"]:
		if not w.stats.has(k):
			w.stats[k] = randi_range(2, 5)
	w.idle_spot = free_idle_spot()
	w.position = w.idle_spot + Vector3.UP * 0.3
	add_child(w)
	if not _puppet_spawn:   # Abbilder bekommen die Nummer vom Host
		net_register(w)
	if not quiet:
		Game.announce_all("%s now waits at the campfire for work (G)" % wname)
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
			huts += Game.HOUSE_BEDS.get(h.id, 1)
	return huts - crew().size()


## Eigene Arbeiter, ohne die geliehenen Soldaten des Königs (tax.gd).
func crew() -> Array:
	return get_tree().get_nodes_in_group("workers").filter(func(x): return x.guest() == 0)


## Wohnhaus ausbauen: Hütte -> Wohnhaus -> Stadthaus (Bewohner ziehen mit um).
const HOUSE_NEXT := {"hut": "house", "house": "big_house"}


## Kosten des Ausbaus: der Unterschied zum größeren Haus.
func house_upgrade_cost(s: Node) -> Dictionary:
	var to: String = HOUSE_NEXT.get(s.id, "")
	if to == "":
		return {}
	var have: Dictionary = Game.BLUEPRINTS[s.id].cost
	var out := {}
	for k in Game.BLUEPRINTS[to].cost:
		var n: int = Game.BLUEPRINTS[to].cost[k] - have.get(k, 0)
		if n > 0:
			out[k] = n
	return out


## Warum der Ausbau hier nicht passt ("" = Platz ist da). Auf dem großen Grundstück passt er immer.
func upgrade_blocker(s: Node) -> String:
	if not s.has_meta("small") or not HOUSE_NEXT.has(s.id) or s.cells.is_empty() or _yard_cell(s) != Vector3i.MAX:
		return ""
	small_plot = true
	var why := _plot_blocker(s, s.cells[0])
	small_plot = false
	return why


## Kleines Haus aus einem alten Stand: Platz für ein großes Grundstück rundherum (MAX = keiner).
func _yard_cell(s: Node) -> Vector3i:
	var n: int = BIG[s.id] - HouseYard.SMALL_SIDE[s.id]
	for x in n + 1:
		for z in n + 1:
			var c: Vector3i = s.cells[0] - Vector3i(x, 0, z)
			if (in_market(structure_center(s.id, c)) or not in_market(s.global_position)) and _plot_blocker(s, c) == "":
				return c
	return Vector3i.MAX


## Prüft Bauwerke, Gelände, Beete, Bäume und Steine auf der neuen Grundfläche.
func _plot_blocker(s: Node, cell: Vector3i) -> String:
	var to: String = HOUSE_NEXT[s.id]
	var nm: String = Game.BLUEPRINTS[to].name.get_slice(" (", 0)
	var n := side(to)
	var head := "No room to upgrade: the %s needs %d×%d tiles" % [nm, n, n]
	var area := {}
	var mine := {}
	for c in s.cells:
		mine[Vector2i(c.x, c.z)] = true
	for c in _cells_for(to, cell):
		if in_safe_zone(c):
			return head + " – it would reach into the camp."
		var o = structures.get(c)
		if o != null and o != s:
			return head + " – %s is in the way." % Game.BLUEPRINTS[o.id].name.get_slice(" (", 0)
		if c.y < h_at(c.x, c.z):
			return head + " – the ground is too high there."
		if farmland.has(Vector2i(c.x, c.z)) and not mine.has(Vector2i(c.x, c.z)):
			return head + " – there is a bed there."
		area[Vector2i(c.x, c.z)] = true
	for g in ["harvest_wood", "harvest_stone"]:   # einmal alle Bäume/Steine durchgehen
		for t in get_tree().get_nodes_in_group(g):
			if t.hp > 0 and area.has(Vector2i(floori(t.global_position.x), floori(t.global_position.z))):
				return head + (" – a tree is in the way." if g == "harvest_wood" else " – a stone is in the way.")
	if flattens(to) and not footprint_ok(to, cell):
		return head + " – the ground is too uneven."
	return ""


func upgrade_house(s: Node) -> String:
	var to: String = HOUSE_NEXT.get(s.id, "")
	if to == "":
		return "The town house is already the biggest house."
	if to not in Game.blueprints:
		return "You don't know the blueprint for the %s yet." % Game.BLUEPRINTS[to].name.get_slice(" (", 0)
	var cost := house_upgrade_cost(s)
	if not Game.has_items(cost):
		return "Missing for the upgrade: " + Game.cost_text(cost)
	var cell: Vector3i = s.cells[0]
	var block := upgrade_blocker(s)
	if block != "":
		return block
	var rot := posmod(roundi(s.rotation.y / (PI / 2)), 4)
	var old := cell
	if s.has_meta("small"):
		var wide := _yard_cell(s)
		if wide != Vector3i.MAX:
			cell = wide
		else:
			rot += 4
	var residents: Array = s.hut_residents()
	Game.remove_items(cost)
	# altes Haus still entfernen (ohne dass Bewohner ausziehen), neues an seine Stelle
	net_send("remove", [old])
	_on_structure_destroyed(s)
	s.remove_from_group("huts")
	s.queue_free()
	place_structure(to, cell, rot)
	var ns = structures.get(cell)
	if ns and s.has_meta("furn"):   # die Möbel ziehen mit um
		ns.set_meta("furn", s.get_meta("furn"))
		net_send("meta", [cell, "furn", s.get_meta("furn")])
	for w in residents:
		if is_instance_valid(w):
			w.home = ns
	if ns:
		ns.hut_refresh()
		upgrade_fx(ns.global_position, 3.0)
	return ""


## Hütte abgerissen und jetzt fehlt eine: der zuletzt gekaufte Arbeiter packt und geht (nur der Host entscheidet).
func _hut_demolished(hut: Node) -> void:
	if Net.is_client() or free_huts(hut) >= 0:
		return
	var last: Node = null
	for w in get_tree().get_nodes_in_group("workers"):
		if w.bought > 0 and (last == null or w.bought > last.bought):
			last = w
	if last:
		last.leave_camp("%s has no hut anymore and leaves the camp!\nTheir belongings lie at the campfire." % last.worker_name)


## Freier Warteplatz im Halbkreis vor dem Lagerfeuer (jeder Arbeiter hat seinen eigenen).
## Steht dort der Sklavenhändler (am Feuer)? Den Platz überspringen.
func _idle_blocked(p: Vector3) -> bool:
	var m := get_node_or_null("Haendler") as Node3D
	return m != null and Vector2(p.x - m.position.x, p.z - m.position.z).length() < 1.2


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
			var free := not _idle_blocked(p)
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


const SCHOLAR_HIDDEN := true   # Gelehrter entfernt (Wunsch); false = sitzt wieder am Feuer


## Der Gelehrte zieht ans Lagerfeuer (nach dem Auftrag des alten Mannes nach der zweiten Welle).
func spawn_scholar(quiet := false) -> void:
	var camp := get_node_or_null("Camp")
	if camp == null or camp.has_node("Scholar"):
		return
	if SCHOLAR_HIDDEN:   # kein Gelehrter mehr am Lagerfeuer; geforscht wird im Buch (K)
		if not quiet:
			Game.announce("Talk to the scholar to start research.")
		return
	var scholar = _make_npc(camp, "Scholar", "res://assets/models/old_man.glb", 1.15, Vector3(-2.2, 0, -1.0), Vector3(0.9, 1.4, 0.9), 1.75, ScholarScript)
	_scholar_look(scholar)
	net_send("scholar", [])
	if quiet:
		return
	preload("res://scripts/fx.gd").burst(self, scholar.global_position + Vector3.UP, Color(0.5, 0.6, 1.0), 40, 3.0, 0.08)
	Game.announce("A scholar has come to the campfire!
Talk to the scholar to start research.")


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
	Game.research_left = Game.RESEARCH[id].time / Game.research_mult()   # Gelehrter: x1.2 schneller
	Game.research_paid.erase(id)
	if not quiet:
		net_send("rstart", [id, Game.research_left])   # gemeinsam: läuft bei allen mit (Zeit des Starters, also mit seinem Gelehrten-Bonus)


func _research_tick(delta: float) -> void:
	if Game.research_active == "":
		return
	var sch := get_node_or_null("Camp/Scholar")
	if sch and not sch.is_alive():
		return   # verwundet: Forschung ruht
	# Forschungstisch gibt es nicht mehr: geforscht wird über das Buch des Wissens (K)
	Game.research_left -= delta
	if Game.research_left <= 0.0:
		finish_research(Game.research_active)


## Fertig erforscht: gilt für alle Spieler. quiet: kam schon übers Netz.
func finish_research(id: String, quiet := false) -> void:
	if not Game.RESEARCH.has(id):   # alter Spielstand mit einer Forschung, die es nicht mehr gibt
		Game.research_active = ""
		return
	if Game.research.has(id):
		return
	Game.research[id] = true
	if not quiet:
		net_send("rdone", [id])
	if Game.research_active == id:
		Game.research_active = ""
		Game.research_left = 0.0
	var r: Dictionary = Game.RESEARCH[id]
	for bp in r.get("blueprint", []):
		Game.unlock_blueprint(bp, false)   # die anderen schalten ihn über "rdone" selbst frei
	if id == "scouting":
		_reveal_map()
	if id == "hardened_wood":   # auch die schon gebauten eigenen Holzbauten (Bauten rechnet der Host)
		if Net.is_client():
			net_send("hwood", [Net.my_name])
		else:
			harden_wood_of(Net.my_name if Net.active else "")
			for who in Net.names.values():   # geteilt: auch die Bauten der Mitspieler
				harden_wood_of(who)
	if Net.is_client():
		net_send("rlist", [multiplayer.get_unique_id(), Game.research.keys()])   # für gemeinsame Arbeiter beim Host
	Game.tree_changed.emit()
	Game.announce("Researched: %s\n%s" % [r.name, r.desc])
	Sfx.ui("levelup", -2.0)


## Holzbauten eines Erbauers um 15 % fester machen (einmal, Bit merkt es sich).
func harden_wood_of(who: String) -> void:
	var seen := {}
	for s in structures.values():
		if not is_instance_valid(s) or seen.has(s) or not wooden(s.id):
			continue
		seen[s] = true
		var by: String = s.get_meta("by", "")
		var mine := by == who or (by == "" and who == (Net.my_name if Net.active else ""))
		if mine and not int(s.get_meta("rp", 0)) & Game.PERK_BITS.hardened_wood:
			s.set_meta("rp", int(s.get_meta("rp", 0)) | Game.PERK_BITS.hardened_wood)
			s.max_hp *= 1.15
			s.hp *= 1.15


func _reveal_map() -> void:
	for c in caves + camps:
		c.found = true


## Schein über dem Lagerfeuer, der von weit her leuchtet (nicht im Nebel, erst ab 20 m eingeblendet).
func _far_glow() -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(5.0, 5.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = TorchFlame.soft_dot()
	m.albedo_color = Color(1.0, 0.55, 0.2, 0.85)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.disable_fog = true
	q.material = m
	var mi := MeshInstance3D.new()
	mi.name = "FarGlow"
	mi.mesh = q
	mi.position.y = 1.6
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = 20.0
	mi.visibility_range_begin_margin = 10.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.set_meta("far_view", true)
	return mi


## Lagerfeuer lebendiger: weiche, leuchtende Flammen, aufstiebende Funken und eine Rauchsäule.
func _campfire_fx(camp: Node3D, with_flame := true) -> void:
	var flame: Node3D = TorchFlame.new()
	flame.set_meta("far_view", true)   # Flammen, Funken, Rauch nicht in der Ferne ausblenden
	flame.size = 2.4
	flame.with_light = false
	flame.tongues = true
	flame.position.y = 0.12
	if with_flame:
		camp.add_child(flame)
	else:
		flame.free()
	var soft: Texture2D = TorchFlame.soft_dot()
	# Funken: steigen hoch und tanzen im Wind
	var sp := CPUParticles3D.new()
	sp.name = "CampSparks"
	sp.set_meta("far_view", true)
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
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	sk.set_meta("far_view", true)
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
	km.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	km.vertex_color_use_as_albedo = true
	km.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	km.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	km.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # Helligkeit folgt dem Tageslicht (_update_daylight)
	kq.material = km
	sk.mesh = kq
	Fx.smoky(sk)
	# schon fertig aufgestiegen starten: noch nicht geborene Teilchen malte die Grafik sonst in den ersten
	# Sekunden als schwarze Scheibe an die Startstelle über dem Feuer
	sk.preprocess = sk.lifetime
	camp.add_child(sk)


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
func _cells_for(id: String, cell: Vector3i, rot := 0) -> Array[Vector3i]:
	var cells: Array[Vector3i] = [cell]
	if id == "drawbridge":   # wie das Steintor, dazu die Brücke: vier Felder nach vorn, eine Lage tiefer
		cells = _cells_for("stone_gate", cell, rot)
		var ahead: Vector3i = [Vector3i(0, 0, 1), Vector3i(1, 0, 0), Vector3i(0, 0, -1), Vector3i(-1, 0, 0)][posmod(rot, 4)]
		for i in 4:
			cells.append(cell + ahead * (i + 1) + Vector3i.DOWN)
	elif id == "stone_gate":   # Mitte zuerst, dann links/rechts (rot gerade: entlang x, ungerade: entlang z); 3 Felder hoch
		var side := Vector3i(0, 0, 1) if posmod(rot, 2) == 1 else Vector3i(1, 0, 0)
		cells = [cell, cell - side, cell + side]
		for y in [1, 2]:
			for c in [cell, cell - side, cell + side]:
				cells.append(c + Vector3i.UP * y)
	elif id in ["palisade", "stone_wall", "gate"]:
		cells.append(cell + Vector3i.UP)
	elif id in ["crossbow_tower", "archer_tower", "watchtower"]:
		cells.append(cell + Vector3i.UP)
		cells.append(cell + Vector3i.UP * 2)
	elif id == "rampart":
		cells.append(cell + Vector3i.UP)
	elif id == "hoarding":
		cells.append(cell + Vector3i.UP)
	elif id == "round_tower":   # 3x3; oben zählen die Ecken nicht mehr zur runden Plattform
		for y in high.TOWER_H:
			for dx in 3:
				for dz in 3:
					if (dx or y or dz) and (y < high.TOWER_H - 1 or dx == 1 or dz == 1):
						cells.append(cell + Vector3i(dx, y, dz))
	elif id in Game.HOUSE_BEDS:   # Grundstück mit Garten 4x4 Felder, 3 hoch
		cells.clear()
		var n := side(id)
		for y in 3:
			for dx in n:
				for dz in n:
					cells.append(cell + Vector3i(dx, y, dz))
	elif id in RECT:
		cells.clear()
		for y in 2:
			for dx in RECT[id].x:
				for dz in RECT[id].y:
					cells.append(cell + Vector3i(dx, y, dz))
	elif id in ["pit_trap", "net_trap"]:   # nur eine Lage, man läuft darüber
		cells.clear()
		for dx in 2:
			for dz in 2:
				cells.append(cell + Vector3i(dx, 0, dz))
	elif id in WORKS or id == "log_trap":
		cells.clear()
		for y in 2:
			for dx in BIG[id]:
				for dz in BIG[id]:
					cells.append(cell + Vector3i(dx, y, dz))
	elif id in ["storage", "ammo_depot", "food_storage"] or id == "campfire" and not small_plot:
		cells.append(cell + Vector3i(1, 0, 0))
		cells.append(cell + Vector3i(0, 0, 1))
		cells.append(cell + Vector3i(1, 0, 1))
	elif id == "ladder":
		for k in range(1, ladder_info(cell).h):
			cells.append(cell + Vector3i.UP * k)
	return cells


# ---------------------------------------------------------------- Planieren (wie Age of Empires IV)
## Raster: 1x1-Kacheln (die Blockhöhen). Gebäude mit mehr als einer Bodenkachel bekommen einen
## ebenen Bauplatz: Der Fußabdruck wird auf die Ankerhöhe (gerundeter Mittelwert) gesetzt, ein Ring
## von FLAT_FALLOFF Kacheln wird zur Böschung angeglichen (Kachel 1 höchstens 1 Block Abweichung,
## Kachel 2 höchstens 2 …). Die Geländeglättung macht daraus einen weichen Hang ohne Risse.
## Beim Abriss geht das Gelände zurück in die Ausgangsform (FLAT_REVERT).
const FLAT_FALLOFF := 2
const FLAT_REVERT := true
## Erlaubter Höhenunterschied im Fußabdruck je Kantenlänge: sehr große Gebäude nur auf fast ebenem Grund.
const FLAT_MAX_DIFF := {2: 2, 3: 1, 4: 2}
var flat_claims := {}   # Vector2i -> Anzahl Gebäude, die diese Kachel planiert haben


## Bodenkacheln eines Bauwerks (nur die unterste Lage).
func footprint(id: String, cell: Vector3i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in _cells_for(id, cell):
		if c.y == cell.y:
			out.append(Vector2i(c.x, c.z))
	return out


func flattens(id: String) -> bool:
	return id in BIG and id != "pit_trap" or id in RECT or id in ["storage", "ammo_depot", "food_storage"]


## Bauhöhe für ein planierendes Gebäude: gerundeter Mittelwert des Fußabdrucks.
func anchor_height(id: String, cell: Vector3i) -> int:
	var fp := footprint(id, cell)
	var sum := 0
	for c in fp:
		sum += h_at(c.x, c.y)
	return roundi(float(sum) / fp.size())


## Passt der Fußabdruck? Höhenunterschied begrenzt, keine Höhle/kein Gewölbe/kein Wasser.
func footprint_ok(id: String, cell: Vector3i) -> bool:
	var fp := footprint(id, cell)
	var n := roundi(sqrt(fp.size()))
	var lo := 9999
	var hi := -9999
	for c in fp:
		var h := h_at(c.x, c.y)
		lo = mini(lo, h)
		hi = maxi(hi, h)
		if _hard_cell(c.x, c.y) or water_level(c.x + 0.5, c.y + 0.5) > -INF:
			return false
	if hi - lo > FLAT_MAX_DIFF.get(n, 1):
		return false
	return absi(cell.y - lo) <= 2 and absi(cell.y - hi) <= 2


func _flatten(s: Node, id: String, cell: Vector3i) -> void:
	var fp := footprint(id, cell)
	var mod := {}   # Vector2i -> Höhe vorher
	var lo := Vector2i(999999, 999999)
	var hi := Vector2i(-999999, -999999)
	for c in fp:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		var h := h_at(c.x, c.y)
		if h != cell.y:
			mod[c] = h
			_set_h(c, cell.y)
		_remove_grass(c)
	# Böschung: Ring um das Rechteck, je Abstand d höchstens d Blöcke Unterschied zur Ankerhöhe
	for z in range(lo.y - FLAT_FALLOFF, hi.y + FLAT_FALLOFF + 1):
		for x in range(lo.x - FLAT_FALLOFF, hi.x + FLAT_FALLOFF + 1):
			var d := maxi(maxi(lo.x - x, x - hi.x), maxi(lo.y - z, z - hi.y))
			if d <= 0:
				continue
			var c := Vector2i(x, z)
			var h := h_at(x, z)
			if _hard_cell(x, z) or _pinned_cell(x, z, h) or water_level(x + 0.5, z + 0.5) > -INF:
				continue
			var nh := clampi(h, cell.y - d, cell.y + d)
			if nh != h:
				mod[c] = h
				_set_h(c, nh)
				_remove_grass(c)
	for c in mod:
		flat_claims[c] = flat_claims.get(c, 0) + 1
		refresh_terrain_at(c.x, c.y)
	s.set_meta("flat", mod)
	s.set_meta("pad", [lo, hi])
	_pad_splat(lo, hi, true)


## Abriss: planierte Kacheln zurück in die Ausgangsform, sofern kein anderes Gebäude sie braucht.
func _unflatten(s: Node) -> void:
	var mod: Dictionary = s.get_meta("flat", {})
	for c in mod:
		flat_claims[c] = flat_claims.get(c, 1) - 1
		if flat_claims[c] <= 0:
			flat_claims.erase(c)
			if FLAT_REVERT and not dig_log.has(c):
				_set_h(c, mod[c])
		refresh_terrain_at(c.x, c.y)
	s.remove_meta("flat")
	if s.has_meta("pad"):
		var pd: Array = s.get_meta("pad")
		_pad_splat(pd[0], pd[1], false)
		s.remove_meta("pad")


## Steinsockel unter planierten Gebäuden: reicht etwas über den Boden und tief in die Böschung.
const SHOW_FOUNDATION := false   # Sockelplatten ausgeblendet (auf Wunsch)


func _add_foundation(s: Node3D, id: String, cell: Vector3i) -> void:
	var fp := footprint(id, cell)
	var n := sqrt(float(fp.size()))
	var mi := MeshInstance3D.new()
	mi.name = "Foundation"
	var bm := BoxMesh.new()
	bm.size = Vector3(n + 0.16, 1.0, n + 0.16)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.34, 0.32, 0.3)
	mat.roughness = 0.9
	mi.material_override = mat
	# Lage relativ zum Gebäude: Mitte des Fußabdrucks, Oberkante 0,12 über dem Boden
	s.add_child(mi)
	mi.global_position = Vector3(cell) + Vector3(n / 2.0, 0.12 - 0.5, n / 2.0)
	mi.visible = SHOW_FOUNDATION


# ---------------------------------------------------------------- Leitern
const CLIMBABLE := ["stone_gate", "rampart", "stone_wall", "palisade", "stone_block", "wood_block", "dirt_block", "crossbow_tower", "archer_tower", "gate", "beam"]


## Leiter an dieser Zelle: Richtung zur Mauer daneben (dir) und Höhe der Mauer (h).
## dir = ZERO heißt: keine Mauer daneben.
func ladder_info(cell: Vector3i) -> Dictionary:
	var best := {"dir": Vector3i.ZERO, "h": 2, "wall": null}
	for d in PAL_DIRS:
		# höchste Mauerzelle dieser Säule (Boden darunter darf etwas höher/tiefer liegen)
		var top := -1000
		var wall: Node = null
		for k in range(-2, 10):
			var n = structures.get(cell + d + Vector3i.UP * k)
			if n != null and is_instance_valid(n) and n.id in CLIMBABLE:
				top = k + 1
				wall = n
		if top > 0 and (best.dir == Vector3i.ZERO or top > best.h):
			best = {"dir": d, "h": maxi(top, 2), "wall": wall}
	return best


## Wie eine Leiter an dieser Mauer steht: [Richtung geradewegs zur Mauerfläche, so weit von der Feldmitte zurück].
## Schräge Mauern stehen nur 0,707 m (statt 1 m) neben der Mitte des Nachbarfelds und um 45° gedreht.
func lean_at(wall: Node, dir: Vector3i) -> Array:
	var odd := -1
	if wall != null and wall.has_meta("diag"):
		odd = int(wall.get_meta("diag")) % 2
	elif wall != null and int(wall.get_meta("axis", 0)) >= 2:
		odd = int(wall.get_meta("axis")) - 2
	if odd < 0:
		return [Vector3(dir), 0.0]
	var n := Vector3(1 if odd == 1 else -1, 0, 1).normalized()
	return [n if n.dot(Vector3(dir)) > 0.0 else -n, 0.293]


## Leiter an die Mauer lehnen und so hoch wie sie machen.
func _lean_ladder(s: Node3D, cell: Vector3i) -> void:
	var li := ladder_info(cell)
	for ch in s.get_children():
		if ch is Node3D and not ch is CollisionShape3D:
			s.remove_child(ch)
			ch.queue_free()
	_ladder_parts(s, li.h, Game.BLUEPRINTS.ladder.color)
	var ln := lean_at(li.wall, li.dir)
	s.rotation.y = atan2(-ln[0].x, -ln[0].z)
	s.position.x = cell.x + 0.5 - ln[0].x * ln[1]
	s.position.z = cell.z + 0.5 - ln[0].z * ln[1]
	for ch in s.get_children():
		if ch is CollisionShape3D:
			ch.shape.size = Vector3(0.9, li.h, 0.25)
			ch.position = Vector3(0, li.h / 2.0, -0.38)
	var wn := _wall_near(cell + li.dir)
	if wn != null:   # bis zur wirklichen Krone (am Hang nicht genau im Raster)
		fit_ladder(s, stack_top(wn).position.y + WALL_TOP - s.position.y)
	s.set_meta("lh", li.h)


## Mauer neben einer Leiter höher oder niedriger geworden: die Leiter wächst (oder schrumpft) mit.
func _refresh_ladders(cell: Vector3i) -> void:
	for d in PAL_DIRS:
		for k in range(-STACK_MAX * 2 - 1, 3):
			var n := _struct_at(cell + d + Vector3i.UP * k)
			if n == null or n.id != "ladder" or n.cells[0] != cell + d + Vector3i.UP * k:
				continue
			var li := ladder_info(n.cells[0])
			if li.dir == Vector3i.ZERO or li.h == n.get_meta("lh", -1) and li.dir == n.get_meta("dir", Vector3i.ZERO):
				continue
			_lean_ladder(n, n.cells[0])
			n.set_meta("dir", li.dir)
			merge_parts(n)
			n._shade()


## Zielt man mit der Leiter auf eine Mauer, rutscht sie bis auf den Boden davor.
func snap_ladder(cell: Vector3i) -> Vector3i:
	var c := cell
	while c.y > h_at(c.x, c.z) and not structures.has(c + Vector3i.DOWN):
		c.y -= 1
	return c


## Steht der Punkt an einer Leiter? Gibt die Leiter zurück (oder null).
## Auch die Leiter am Wachturm zählt: sie steht im Feld vor seiner Leiterseite (+Z des Turms).
func ladder_at(p: Vector3) -> Node:
	if p.y < -30.0:   # Kletterlianen in der tiefen Höhle
		return bigcave.Ledge.climb_at(bigcave, p)
	var c := Vector3i(floori(p.x), floori(p.y + 0.2), floori(p.z))
	for k in [0, -1]:
		var n = structures.get(c + Vector3i.UP * k)
		if n != null and is_instance_valid(n) and n.id == "ladder":
			# nur vor der Mauerfläche: an schrägen Mauern reicht die Krone bis in die Ecke des Leiterfelds
			if (n.global_transform.affine_inverse() * p).z > -0.5:
				return n
	for dx in range(-1, 2):   # Rundturm: auch schräg gesetzt, darum nach seiner eigenen Richtung
		for dz in range(-1, 2):
			for k in [0, high.TOWER_H - 2]:   # unten im Turm und oben, wenn man schon auf Plattformhöhe ist
				var t = structures.get(c + Vector3i(dx, -k, dz))
				if t == null or not is_instance_valid(t) or t.id != "round_tower":
					continue
				var q: Vector3 = t.global_transform.affine_inverse() * p
				if absf(q.x) < 0.55 and q.z > 1.5 and q.z < 2.5 and q.y < high.TOWER_H + 0.3:
					return t
	for d in PAL_DIRS:   # Richtung vom Turm zum Punkt
		for k in 5:
			var t = structures.get(c - d + Vector3i.DOWN * k)
			if t == null or not is_instance_valid(t):
				continue
			if t.id == "watchtower" and Vector3(d).dot(t.global_basis.z) > 0.7 and p.y < t.global_position.y + TOWER_DECK + 0.3:
				return t
			# Bogen-/Armbrustturm: Leiter vorn bis zur Plattform (2,28 m)
			if t.id in ["archer_tower", "crossbow_tower"] and Vector3(d).dot(t.global_basis.z) > 0.7 and p.y < t.global_position.y + 2.28 + 0.3:
				return t
			break
	return null


const TOWER_DECK := 3.0   # Höhe der Wachturm-Plattform über dem Boden


## Liegt die Zelle in der Schutzzone am Lager (Bewohner, Händler, neue Arbeiter)?
func in_safe_zone(cell: Vector3i) -> bool:
	return cell.x >= -SAFE_ZONE and cell.x < SAFE_ZONE and cell.z >= -SAFE_ZONE and cell.z < SAFE_ZONE


const WALLS := ["palisade", "stone_wall", "rampart", "gate", "stone_gate", "drawbridge"]


## Brücke: schnappt quer über den nächsten Bach. Leeres Ergebnis = hier kein Bach.
## Gibt Mitte (auf Uferhöhe), Drehung und Länge zurück – gleich bei allen Spielern (nur aus der Zelle).
## Beide Enden müssen auf trockenem Boden liegen (nicht im See an der Mündung); wet = auch nasse Enden, für alte Spielstände.
func bridge_span(cell: Vector3i, wet := false) -> Dictionary:
	var sc := Vector2i(-99999, 0)
	for rr in 3:   # nächste Bachzelle (bis 2 Felder weit)
		for dz in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if sc.x == -99999 and stream_cells.has(Vector2i(cell.x + dx, cell.z + dz)):
					sc = Vector2i(cell.x + dx, cell.z + dz)
	if sc.x == -99999:
		return {}
	var best := {}
	for ax in [Vector2i(1, 0), Vector2i(0, 1)]:
		var a := 0
		var b := 0
		while a < 8 and stream_cells.has(sc - ax * (a + 1)):
			a += 1
		while b < 8 and stream_cells.has(sc + ax * (b + 1)):
			b += 1
		var w := a + b + 1   # Bachbreite quer zu dieser Achse
		if not wet:
			var c: Vector2 = Vector2(sc) + Vector2(0.5, 0.5)
			var dry := true
			for e in [c - Vector2(ax) * (a + 1.5), c + Vector2(ax) * (b + 1.5)]:
				if water_level(e.x, e.y) > ground_y(e.x, e.y) + 0.05:
					dry = false
			if not dry:
				continue
		if best.is_empty() or w < best.w:
			best = {"w": w, "ax": ax, "a": a, "b": b}
	if best.is_empty() or best.w > 7:
		return {}   # kein trockenes Ufer oder zu breit
	var ax: Vector2i = best.ax
	var mid: Vector2 = Vector2(sc) + Vector2(0.5, 0.5) + Vector2(ax) * (best.b - best.a) * 0.5
	var length: float = best.w + 3.0   # je 1,5 m Auflage auf beiden Ufern
	var e1: Vector2 = mid - Vector2(ax) * (length * 0.5 - 0.5)
	var e2: Vector2 = mid + Vector2(ax) * (length * 0.5 - 0.5)
	# Jedes Ende liegt auf seinem Ufer: Mitte gemittelt, dazu die Neigung (e2 liegt bei Drehung 0 auf +X, sonst auf -X)
	var y1 := ground_y(e1.x, e1.y)
	var y2 := ground_y(e2.x, e2.y)
	var tilt := atan2(y2 - y1, length - 1.0) * (1.0 if ax.x != 0 else -1.0)
	return {"pos": Vector3(mid.x, (y1 + y2) * 0.5 - 0.1, mid.y), "rot": 0.0 if ax.x != 0 else PI / 2, "tilt": tilt, "len": length}


var _bridge_mesh: Mesh


func _bridge_model() -> Mesh:
	if _bridge_mesh == null:
		_bridge_mesh = _glb_mesh("res://assets/models/Brücke_lp.glb")   # fehlt sie, gibt es ein Brett als Ersatz
	return _bridge_mesh


## Brückenmodell auf Länge len (Modell liegt entlang X), Fuß auf y = 0. Mit Kollision, wenn body gegeben.
func bridge_visual(len: float, body: StaticBody3D = null) -> Node3D:
	var root := Node3D.new()
	var m := _bridge_model()
	if m == null:   # Ersatz: Brett
		root.add_child(_part_box(Vector3(len, 0.2, 1.8), Color(0.5, 0.36, 0.2), Vector3(0, 0.3, 0)))
		if body:
			var bc := CollisionShape3D.new()
			var bb := BoxShape3D.new()
			bb.size = Vector3(len, 0.3, 1.8)
			bc.shape = bb
			bc.position.y = 0.25
			body.add_child(bc)
		return root
	var ab := m.get_aabb()
	var k := len / maxf(ab.size.x, 0.01)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.scale = Vector3.ONE * k
	mi.position = Vector3(-ab.get_center().x, -ab.position.y, -ab.get_center().z) * k
	root.add_child(mi)
	if body:   # begehbar: Dreiecke des Modells, schon skaliert
		var f := m.get_faces()
		for i in f.size():
			f[i] = f[i] * k + mi.position
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(f)
		var bc := CollisionShape3D.new()
		bc.shape = sh
		body.add_child(bc)
	return root


## Hängt ein Brückenende über dem Boden, tragen es zwei Pfosten bis hinunter.
func _bridge_posts(s: Node3D, span: Dictionary) -> void:
	var b := Basis(Vector3.UP, span.rot) * Basis(Vector3.BACK, span.tilt)
	var half: float = span.len * 0.5 - 0.35
	var wid: float = 0.6 * span.len / 1.9 * 0.42
	for ex in [-half, half]:
		for ez in [-wid, wid]:
			var w: Vector3 = span.pos + b * Vector3(ex, 0, ez)
			var drop: float = w.y + 0.35 - ground_y(w.x, w.z)
			if drop > 0.25:
				var post := _part_box(Vector3(0.16, drop + 0.3, 0.16), Color(0.36, 0.25, 0.15), Vector3(ex, 0.35 - (drop + 0.3) * 0.5, ez))
				post.name = "Post"
				s.add_child(post)


## Gesperrte Kachel: Schutzzone am Lager oder im Gewölbe (Türen und Gänge bleiben frei).
## Früherer fester Platz (alte Spielstände, Tests).
func plot_cell(id: String) -> Vector3i:
	var c: Vector2i = OLD_PLOTS[id].cell
	return Vector3i(c.x, h_at(c.x, c.y), c.y)


## Innerhalb des Steinkranzes ums Signalfeuer wird nichts gebaut (was in alten Ständen dort steht, bleibt stehen).
func _no_build(c: Vector3i, _id := "") -> bool:
	if in_safe_zone(c) or rivals != null and rivals.holds(c):
		return true
	var dgc := dungeon_cell(c.x, c.z)
	return not dgc.is_empty() and dgc.t != "wall" and c.y < dgc.d.h


func mill_at(cell: Vector3i, rot: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rot * PI / 2), Vector3(cell) + Vector3(3, 0, 3))


## Bauwerke, auf denen man weiterbauen kann und an denen Balken aufliegen.
const CARRY := ["wood_block", "stone_block", "dirt_block", "stone_wall", "rampart", "palisade", "gate", "beam", "bracket", "round_tower"]
## Bauten für oben (Geländer, Treppe, Hängebrücke, Hurde, Wandfackel, Rundturm)
var high = preload("res://scripts/high_build.gd").new(self)


## Liegt unter dieser Zelle Boden oder ein tragendes Bauwerk?
func carried(c: Vector3i) -> bool:
	return c.y <= h_at(c.x, c.z) or beam_anchor(c + Vector3i.DOWN) and not bare_beam(c + Vector3i.DOWN)


## Balken oder Dreieckträger ohne Boden darauf: nicht begehbar, nichts lässt sich darauf bauen.
func bare_beam(c: Vector3i) -> bool:
	var n = structures.get(c)
	return n != null and is_instance_valid(n) and n.id in ["beam", "bracket"] and not structures.has(c + high.DECK)


## Boden auf einem Balken: für alles Weitere zählt der Balken darunter.
func deck_host(n: Node) -> Node:
	if n != null and n.is_in_group("structures") and n.id == "platform" and not n.cells.is_empty():
		var b := _struct_at(n.cells[0] - high.DECK)
		return b if b != null else n
	return n


# ---------------------------------------------------------------- Balken
## Zwei parallele Balken zwischen zwei gleich hohen Auflagern (Block, Mauer, Boden, anderer Balken),
## in jede Richtung, auch schräg. Sie belegen die Zellen dazwischen; die Oberkante ist bündig mit den
## Auflagern, darauf stehen Blöcke wie auf einer Mauer.
const BEAM_MAX := 10   # so viele Felder liegen Anfang und Ende höchstens auseinander
const BEAM_PER := 2    # so viele Balken aus dem Sägewerk kostet jeder Meter
const BEAM_LAYER := 16   # eigene Ebene: blanke Balken trifft nur der Blick, niemand steht darauf


## Kann ein Balken in dieser Zelle aufliegen (gewachsener Boden oder tragendes Bauwerk)?
func beam_anchor(c: Vector3i) -> bool:
	if c.y < h_at(c.x, c.z):
		return true
	var n = structures.get(c)
	return n != null and is_instance_valid(n) and n.id in CARRY


## Um so viel liegt die Oberkante dieser Zelle über dem Raster (Mauerkrone 0,3 m, auch was darauf steht).
func top_lift(c: Vector3i) -> float:
	var n = structures.get(c)
	if n == null or not is_instance_valid(n):
		return 0.0
	if n.id in FOLLOW and structures.get(c + Vector3i.UP) != n:
		return n.position.y + WALL_TOP - (c.y + 1.0)   # am Hang steht die Mauer etwas höher oder tiefer als das Raster
	return n.get_meta("lift", 0.0)


func beam_cost(fields: int) -> Dictionary:
	return {"beam": maxi(1, fields) * BEAM_PER}


## Zellen zwischen Anfang und Ende (ohne die beiden selbst).
func _beam_path(a: Vector3i, b: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var n := maxi(absi(b.x - a.x), absi(b.z - a.z))
	for i in range(1, n):
		out.append(Vector3i(a.x + roundi((b.x - a.x) * i / float(n)), a.y, a.z + roundi((b.z - a.z) * i / float(n))))
	return out


## Balken von a nach b prüfen: {"why": "" oder Grund, "cell": erste freie Zelle, "rot": Lage als Zahl, "n": Felder}.
## "rot" packt Anfang und Ende (relativ zu cell) und die Mauerkrone zusammen: so laufen Balken über dasselbe
## Netz-Ereignis und denselben Spielstand wie alle anderen Bauwerke.
func beam_plan(a: Vector3i, b: Vector3i, player_pos: Vector3, post := false) -> Dictionary:
	var out := {"why": "", "cell": a, "rot": 0, "n": 0}
	if not beam_anchor(a) or not (post or beam_anchor(b)) or a.y != b.y:
		out.why = "A beam needs a support at the same height on both ends"
		return out
	if not post and absf(top_lift(a) - top_lift(b)) > 0.35:
		out.why = "One end is %d cm higher than the other" % roundi(absf(top_lift(a) - top_lift(b)) * 100.0)
		return out
	if maxi(absi(b.x - a.x), absi(b.z - a.z)) > BEAM_MAX:
		out.why = "Too long for a beam (max. %d fields)" % (BEAM_MAX - 1)
		return out
	var pc := Vector3i(floori(player_pos.x), floori(player_pos.y + 0.1), floori(player_pos.z))
	for c in _beam_path(a, b):
		if beam_anchor(c):
			continue   # liegt unterwegs auf
		if structures.has(c) or c == pc or c == pc + Vector3i.UP:
			out.why = "Something is in the way"
			return out
		if _no_build(c):
			out.why = "You can't build there"
			return out
		if c.y == h_at(c.x, c.z) and (farmland.has(Vector2i(c.x, c.z)) or till_marks.has(Vector2i(c.x, c.z))):
			out.why = "There is a bed in the way"
			return out
		if out.n == 0:
			out.cell = c
		out.n += 1
	if out.n == 0:
		out.why = "Start and end are too close together"
		return out
	var f: Vector3i = out.cell
	out.rot = (a.x - f.x + 16) | (a.z - f.z + 16) << 5 | (b.x - f.x + 16) << 10 | (b.z - f.z + 16) << 15 | clampi(roundi((maxf(top_lift(a), top_lift(b)) + 2.0) * 40.0), 2, 255) << 20
	return out


## Balken ins Leere: liegt der Anfang auf einer Stein-/Wehrmauer und zeigt das Ende auf kein Auflager, wächst dort
## eine Säule aus derselben Mauer bis genau unter das Balkenende. Passt die Höhe nicht (ungerade), gräbt sie das
## Gelände eine Stufe ab ("dig"). {} wenn es keine Säule gibt, sonst {"id", "cells" (unterste zuerst), "dig", "why"}.
func beam_post(a: Vector3i, b: Vector3i, player_pos: Vector3) -> Dictionary:
	var s = structures.get(a)
	if s == null or not is_instance_valid(s) or not s.id in FOLLOW or beam_anchor(b) or a.y != b.y:
		return {}
	var g := h_at(b.x, b.z)
	var top := a.y - 1   # die oberste Mauer belegt top und top + 1 (= Höhe des Balkenendes)
	if top < g - 1:
		return {}
	var dig := posmod(top - g, 2) == 1
	var bottom := g - 1 if dig else g
	var out := {"id": s.id, "cells": [], "dig": dig, "why": ""}
	var n := (top - bottom) / 2 + 1
	if n > STACK_MAX:
		out.why = "Too high for a wall under the beam end"
		return out
	var pc := Vector3i(floori(player_pos.x), floori(player_pos.y + 0.1), floori(player_pos.z))
	for k in n:
		var c := Vector3i(b.x, bottom + 2 * k, b.z)
		out.cells.append(c)
		for cc in [c, c + Vector3i.UP]:
			if (structures.has(cc) and cc.y >= g) or (cc.y >= g and _no_build(cc)) or cc == pc or cc == pc + Vector3i.UP:
				out.why = "Something is in the way of the wall"
	if farmland.has(Vector2i(b.x, b.z)) or till_marks.has(Vector2i(b.x, b.z)):
		out.why = "There is a bed in the way"
	elif water_level(b.x + 0.5, b.z + 0.5) > -INF:
		out.why = "No wall in the water"
	elif dig and (g <= 1 or terrain_locked(b.x, b.z) != ""):
		out.why = "The ground under the beam end can't be dug"
	return out


## Kosten der Mauersäule am Balkenende.
func post_cost(post: Dictionary) -> Dictionary:
	var out := {}
	for k in Game.BLUEPRINTS[post.id].cost:
		out[k] = Game.BLUEPRINTS[post.id].cost[k] * post.cells.size()
	return out


## Was zwischen zwei Auflagern gespannt wird (Balken, Hängebrücke): gleicher Ablauf beim Verlegen.
const SPANNERS := ["beam", "rope_bridge"]


func span_plan(id: String, a: Vector3i, b: Vector3i, p: Vector3) -> Dictionary:
	return beam_plan(a, b, p) if id == "beam" else high.rope_plan(a, b, p)


func span_cost(id: String, n: int) -> Dictionary:
	return beam_cost(n) if id == "beam" else high.rope_cost(n)


## Lage eines Balkens aus Zelle und rot: {"a", "b", "pos" (Mitte der Oberkante), "yaw", "len", "lift"}.
func beam_info(cell: Vector3i, rot: int) -> Dictionary:
	var a := cell + Vector3i((rot & 31) - 16, 0, (rot >> 5 & 31) - 16)
	var b := cell + Vector3i((rot >> 10 & 31) - 16, 0, (rot >> 15 & 31) - 16)
	var lq := rot >> 20 & 255   # Höhe über dem Raster in 1/40 m (0/1: ältere Stände)
	var lift := lq / 40.0 - 2.0 if lq > 1 else (WALL_TOP - 2.0) * lq
	var d := Vector3(b - a)
	return {"a": a, "b": b, "lift": lift, "pos": (Vector3(a) + Vector3(b)) * 0.5 + Vector3(0.5, 1.0 + lift, 0.5),
		"yaw": atan2(-d.z, d.x), "len": maxf(1.0, d.length() - 0.3)}


## Zwei Balken entlang x, Oberkante auf y = 0, links und rechts etwas vom Rand eingerückt.
func beam_visual(length: float, yaw := 0.0) -> Node3D:
	var off := 0.3 - 0.06 * absf(sin(yaw * 2.0))   # schräg liegen Nachbarreihen enger
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-off, off]:   # Oberkante knapp unter der Blockkante: flimmert nicht
		high._bar(st, Vector3(-length / 2.0, -0.136, s), Vector3(length / 2.0, -0.136, s), 0.2, 0.248, high.WOOD)
	return high.wood_part(Node3D.new(), st, "Beams")


## loose: auch ohne Halt erlauben (der Bau stürzt dann gleich ein, siehe support_lost).
func can_place(id: String, cell: Vector3i, player_pos: Vector3, loose := false, rot := 0) -> bool:
	if id == "bridge":
		return not bridge_span(cell).is_empty() and not structures.has(cell)
	if (id in STALLS or id == MARKET) and stall_block(id, cell) != "":
		return false
	if id == "bracket" and bracket_dirs(cell).is_empty():
		return false   # Dreieckträger: nur an Mauerwerk, das selbst bis zum Boden reicht
	if id == "wall_step" and step_dirs(cell).is_empty():
		return false   # Mauerstufe: nur auf eine Mauer, neben der eine etwas höhere steht
	if id == "beam":
		return beam_anchor(cell)   # die ganze Strecke prüft beam_plan
	var pc := Vector3i(floori(player_pos.x), floori(player_pos.y + 0.1), floori(player_pos.z))
	var flat := flattens(id)
	if id == "pit_trap":
		return pit_why(cell) == "" and (pc.x < cell.x or pc.x > cell.x + 1 or pc.z < cell.z or pc.z > cell.z + 1)
	if id == "watermill" and Works.current(self, mill_at(cell, rot)).is_empty():
		return false   # das Rad braucht fließendes Wasser
	if flat and not footprint_ok(id, cell):
		return false   # große Gebäude nur auf (fast) ebenem Grund
	for c in _cells_for(id, cell, rot):   # jede Kachel der Grundfläche, nicht nur die unter dem Fadenkreuz
		if id == "drawbridge" and c.y < cell.y:   # die Brücke selbst liegt über dem Graben oder auf dem Boden
			if structures.has(c) or structures.has(c + Vector3i.UP) or h_at(c.x, c.z) > cell.y or farmland.has(Vector2i(c.x, c.z)) or _no_build(c, id):
				return false
			continue
		if _no_build(c, id):
			return false
		if not loose and not flat and id != "bracket" and c.y == cell.y and not carried(c):
			return false   # nichts schwebt: Boden, Mauer, Block oder Balken darunter
		if structures.has(c) or (c.y < h_at(c.x, c.z) and not (flat and c.y == cell.y)):
			return false
		if c == pc or c == pc + Vector3i.UP:
			return false
		if farmland.has(Vector2i(c.x, c.z)) or till_marks.has(Vector2i(c.x, c.z)):
			return false   # nichts auf Beete bauen (Palisaden, Mauern, Blöcke ...)
	if id in WALLS:   # Stein- und Wehrmauern stapeln bis STACK_MAX, Palisaden und Tore stehen auf keiner Mauer
		var under = structures.get(cell + Vector3i.DOWN)
		if under != null and is_instance_valid(under) and under.id in WALLS:
			if not id in FOLLOW or not under.id in FOLLOW or stack_h(under) >= STACK_MAX:
				return false
	if id in ["path", "fence"] and cell.y != h_at(cell.x, cell.z):
		return false   # Weg und Zaun nur direkt auf den Boden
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


## Fallgrube: cell = die Lage gleich unter dem Rand. Das Loch gräbt der Spieler selbst (2 x 2 Felder, mindestens 2 tief). "" = passt.
func pit_why(cell: Vector3i) -> String:
	for c in _cells_for("pit_trap", cell):
		if h_at(c.x, c.z) >= cell.y:
			return "Dig the pit first: 2 x 2 tiles, at least 2 deep"
		if structures.has(c) or structures.has(c + Vector3i.UP) or _no_build(c, "pit_trap") or farmland.has(Vector2i(c.x, c.z)):
			return "Something is in the way"
	for i in 2:   # genau 2 x 2: alle acht Felder daneben liegen auf Randhöhe
		for q in [Vector2i(i, -1), Vector2i(i, 2), Vector2i(-1, i), Vector2i(2, i)]:
			if h_at(cell.x + q.x, cell.z + q.y) != cell.y + 1:
				return "The hole must be exactly 2 x 2 tiles with an even rim"
	return ""


## Die Grube rund um diese Stelle: das 2x2-Loch, das der Blick meint, samt Randhöhe.
func pit_spot(p: Vector3) -> Vector3i:
	var out := Vector3i.ZERO
	var best := -1.0
	for ox in range(-2, 2):
		for oz in range(-2, 2):
			var c := Vector3i(floori(p.x) + ox, 0, floori(p.z) + oz)
			var seen := {}
			for dx in range(-1, 3):
				for dz in range(-1, 3):
					if dx < 0 or dx > 1 or dz < 0 or dz > 1:
						var h := h_at(c.x + dx, c.z + dz)
						seen[h] = seen.get(h, 0) + 1
			for h in seen:
				if seen[h] > seen.get(c.y + 1, 0) or seen[h] == seen.get(c.y + 1, 0) and h > c.y + 1:
					c.y = h - 1
			var deep := 0
			for q in _cells_for("pit_trap", c):
				deep += 1 if h_at(q.x, q.z) < c.y else 0
			var score := deep * 10.0 - Vector2(c.x + 1 - p.x, c.z + 1 - p.z).length()
			if out == Vector3i.ZERO or score > best:
				best = score
				out = c
	return out


# ---------------------------------------------------------------- Lager und Werkstätten
## Bis Dez 2026 standen sie auf festen Plätzen ums Totem; ältere Spielstände (ohne "free_plots") stellen sie beim Laden dort auf.
## cell = Ecke mit den kleinsten Koordinaten, rot = Drehung (×90°). Jetzt sind sie frei und mehrfach baubar.
const OLD_PLOTS := {
	"ammo_depot": {"cell": Vector2i(-4, -5), "rot": 0},
	"food_storage": {"cell": Vector2i(-1, -5), "rot": 0},
	"storage": {"cell": Vector2i(2, -5), "rot": 0},
	"personal_chest": {"cell": Vector2i(4, -5), "rot": 0},   # rechts neben dem Werkstofflager
	"workbench": {"cell": Vector2i(4, -2), "rot": 3},
	"oven": {"cell": Vector2i(4, 0), "rot": 3},
	"forge": {"cell": Vector2i(4, 2), "rot": 3},
	"anvil": {"cell": Vector2i(4, 4), "rot": 3},
	"research_table": {"cell": Vector2i(-5, -2), "rot": 1},   # wieder da: Werkstättenbaum
	# "magic_table": {"cell": Vector2i(-6, -4), "rot": 1},   # entfernt: Grafik jetzt im Opferaltar   # links vom Feuer, über dem Altar
	"altar": {"cell": Vector2i(-5, 0), "rot": 1},   # links vom Feuer
}
## Frei baubare Bauwerke, die mehr als ein Feld groß sind (Kantenlänge).
const BIG := {"storage": 2, "food_storage": 2, "ammo_depot": 2, "round_tower": 3, "worker_stall": 3, "resource_stall": 3, "arms_stall": 3, "well": 2, "hut": 4, "house": 4, "big_house": 4, "windmill": 6, "watermill": 6, "smokehouse": 3, "beehives": 3, "pit_trap": 2, "net_trap": 2, "log_trap": 3, "campfire": 2}
## Arbeiten von selbst (works.gd)
const WORKS := ["windmill", "watermill", "smokehouse", "beehives"]
const TRAPS := ["pit_trap", "net_trap", "log_trap"]   # traps.gd
const Traps := preload("res://scripts/traps.gd")
const Works := preload("res://scripts/works.gd")
const Drawbridge := preload("res://scripts/drawbridge.gd")
## Rechteckige Produktionsgebäude: Felder in x und z (2 hoch). Drehen nur um 180°, die Fläche bleibt gleich.
const RECT := {"farmhouse": Vector2i(5, 4), "sawmill": Vector2i(6, 5), "stonemason": Vector2i(4, 4), "arrow_workshop": Vector2i(5, 4), "charcoal_kiln": Vector2i(4, 4), "foundry": Vector2i(5, 4), "stable": Vector2i(5, 5)}
const PROD_H := {"farmhouse": 3.8, "sawmill": 4.4, "stonemason": 4.0, "arrow_workshop": 3.6, "charcoal_kiln": 2.6, "foundry": 4.6, "stable": 3.9}   # höchstens so hoch (Steinmetz 4x4x4)


## Holzbau? (mehr Holz als Stein in den Baukosten)
func wooden(id: String) -> bool:
	var c: Dictionary = Game.BLUEPRINTS.get(id, {}).get("cost", {})
	return not Game.BLUEPRINTS.get(id, {}).has("item") and c.get("wood", 0) > c.get("stone", 0)


const HouseYard := preload("res://scripts/house_yard.gd")
## Gerade geht es um ein Wohnhaus auf kleinem Grundstück (alter Spielstand, fremdes Lager; Drehung + 4).
var small_plot := false


## Kantenlänge eines Bauwerks in Feldern.
func side(id: String) -> int:
	if small_plot and id == "campfire":
		return 1
	return HouseYard.SMALL_SIDE[id] if small_plot and id in Game.HOUSE_BEDS else BIG.get(id, 1)


## Mitte eines Bauwerks auf dieser Zelle (2x2-Bauwerke liegen auf der Kreuzung ihrer vier Zellen).
func structure_center(id: String, cell: Vector3i) -> Vector3:
	if id in RECT:
		return Vector3(cell) + Vector3(RECT[id].x / 2.0, 0, RECT[id].y / 2.0)
	var size := side(id)
	return Vector3(cell) + Vector3(size / 2.0, 1.0 if id == "pit_trap" else 0.0, size / 2.0)   # die Decke der Fallgrube liegt am Rand auf


static var _trimesh := {}   # Netz -> Hitbox (dasselbe Modell nicht zweimal rechnen)


## Kastenhitbox cs durch Netz-Hitboxen aus den Modellteilen von s ersetzen (bleibt, wenn kein Modell da ist).
func _mesh_hitbox(s: Node3D, cs: CollisionShape3D) -> void:
	var shapes := []
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi is GPUParticles3D or not mi.visible:
			continue
		var t := Transform3D.IDENTITY   # Lage relativ zu s (s ist noch nicht im Baum)
		var n: Node = mi
		while n != s and n is Node3D:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		if not _trimesh.has(mi.mesh):
			_trimesh[mi.mesh] = mi.mesh.create_trimesh_shape()
		shapes.append([_trimesh[mi.mesh], t])
	if shapes.is_empty():
		return
	cs.disabled = true
	for sh in shapes:
		var c := CollisionShape3D.new()
		c.shape = sh[0]
		c.transform = sh[1]
		s.add_child(c)


## Steht ein Bauwerk dieser Art (z. B. der Magietisch)?
func has_structure(sid: String) -> bool:
	for s in get_tree().get_nodes_in_group("structures"):
		if s.get("id") == sid and not s.is_queued_for_deletion():
			return true
	return false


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


const FOOD_STORE_SCALE := 1.5   # Lebensmittellager anderthalbmal so groß wie das Modell
const STORE_SLOTS := {"brazier": 1, "torch": 1, "campfire": 2, "storage": 18, "ammo_depot": 18, "ammo_box": 4, "food_storage": 12, "pitch_bucket": 2,
	"windmill": 6, "watermill": 6, "smokehouse": 6, "beehives": 4, "sawmill": 8, "stonemason": 8, "arrow_workshop": 8, "charcoal_kiln": 6, "foundry": 8}
const STORAGE_LEVELS := [18, 36, 63]   # Plätze je Ausbaustufe des Werkstofflagers
const STORAGE_UPGRADE := [{"wood": 16, "stone": 6}, {"wood": 24, "stone": 12, "iron": 4}]
## Ausbaustufen je Lager: Plätze und Kosten für die nächste Stufe (Werkstofflager und Lebensmittellager).
const LEVELS := {"storage": STORAGE_LEVELS, "food_storage": [12, 20, 30]}
const UPGRADES := {"storage": STORAGE_UPGRADE, "food_storage": [{"wood": 16, "nail": 2}, {"wood": 24, "stone": 10, "nail": 4}]}
const AMMO_ITEMS := ["arrow", "feather_arrow", "stone_ball"]
## Ins Munitionslager dürfen auch Werkzeuge: Arbeiter holen sich dort Ersatz.
static func depot_items() -> Array:
	return AMMO_ITEMS + Game.GEAR.tool


## Werkstoff- oder Lebensmittellager eine Stufe ausbauen. Gibt "" oder einen Grund zurück.
## Ausbau: Staubwolke und aufsteigender Rauch rund ums Gebäude, Holzsplitter, Hammergeräusch.
## Bauen: dieselbe Staub- und Rauchwolke wie beim Ausbau, passend zur Größe des Bauwerks.
func build_fx(id: String, cell: Vector3i) -> void:
	var size := 1.0
	if id in RECT:
		size = float(maxi(RECT[id].x, RECT[id].y))
	elif id in BIG:
		size = float(BIG[id])
	var c := structure_center(id, cell)
	c.y = float(cell.y)
	upgrade_fx(c, size, false)


func upgrade_fx(pos: Vector3, size: float, sound := true) -> void:
	var fx := preload("res://scripts/fx.gd")
	for i in 6:
		var a := i * TAU / 6.0
		var p := pos + Vector3(cos(a), 0.3, sin(a)) * size * 0.6
		fx.burst(self, p, Color(0.62, 0.55, 0.45), 10, 1.6, 0.12)
	fx.burst(self, pos + Vector3.UP * 1.2, Color(0.55, 0.38, 0.2), 24, 3.5, 0.06)
	# aufsteigender Rauch rund ums Gebäude (bewährte Staubwolke aus fx.gd)
	for i in int(clampf(size * 3.0, 3.0, 12.0)):
		var a2 := randf() * TAU
		var r := randf_range(0.2, 0.6) * size
		fx._dust(self, pos + Vector3(cos(a2) * r, randf_range(0.3, 1.2), sin(a2) * r), Color(0.72, 0.7, 0.66, 0.6), 6, 0.9)
	if sound:
		Sfx.play("place", pos, 0.0)


func upgrade_storage(s: Node) -> String:
	var lv: Array = LEVELS.get(s.id, [])
	if s.level >= lv.size():
		return "The camp is already fully upgraded."
	var cost: Dictionary = UPGRADES[s.id][s.level - 1]
	if not Game.has_items(cost):
		return "Missing for the upgrade: " + Game.cost_text(cost)
	Game.remove_items(cost)
	s.level += 1
	s.inv.resize(lv[s.level - 1])
	refresh_store(s)
	net_store(s)
	upgrade_fx(s.global_position, 2.0)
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
			# Lagertruhe je Ausbaustufe (Modelle Stufe1–3_Lagertruhe)
			var lm := Node3D.new()
			_model_parts(lm, "res://assets/models/storage%d.glb" % clampi(s.level, 1, 3))
			parts.append(lm)
			# Stapel: je voller, desto mehr und höher
			var spots := [Vector2(-0.55, -0.55), Vector2(0, -0.55), Vector2(0.55, -0.55), Vector2(-0.55, 0), Vector2(0, 0), Vector2(0.55, 0), Vector2(-0.55, 0.55), Vector2(0, 0.55), Vector2(0.55, 0.55)]
			var piles := ceili(f * spots.size()) if f > 0.0 else 0
			var layers := 1 + int(f > 0.4) + int(f > 0.75) + (1 if s.level >= 2 and f > 0.9 else 0)
			for i in piles:
				var kind: String = kinds[i % kinds.size()] if not kinds.is_empty() else "wood"
				if kind in STACKED:
					for k in layers:
						parts.append_array(_pile(kind, Vector3(spots[i].x, 0.15 + k * STACKED[kind], spots[i].y)))
				else:   # Loses wird kein Turm, sondern ein größerer Haufen
					parts.append_array(_pile(kind, Vector3(spots[i].x, 0.15, spots[i].y), 1.0 + (layers - 1) * 0.22))
		"ammo_depot":
			# wie das Werkstofflager (Truhe Stufe 1), mit eigenem Schliff: Munitionskiste, Kugelpyramiden
			var lm := Node3D.new()
			_model_parts(lm, "res://assets/models/storage1.glb")
			parts.append(lm)
			var left := mini(s.inv.count("stone_ball"), 40)   # so viele Kugeln, wie wirklich da sind, als Pyramide
			for lay in 4:
				for i in mini(left, (5 - lay) * (4 - lay)):
					var row := i / (5 - lay)
					parts.append(_ball(Vector3((i % (5 - lay) - (4 - lay) / 2.0) * 0.23, 0.265 + lay * 0.163, -0.35 + (row - (3 - lay) / 2.0) * 0.23), 0.115))
				left -= mini(left, (5 - lay) * (4 - lay))
			var rest := kinds.filter(func(q): return q != "stone_ball")   # davor Pfeile und Werkzeug
			var many := 0
			for q in rest:
				many += s.inv.count(q)
			for i in mini(maxi(rest.size(), ceili(many / 60.0)), 3):
				parts.append_array(_pile(rest[i % rest.size()], Vector3(-0.55 + i * 0.55, 0.15, 0.55), 1.2))
			parts.append_array(_depot_details())
		"food_storage" when ResourceLoader.exists("res://assets/models/food_storage1.glb"):
			# Lebensmittellager je Ausbaustufe (Modelle Stufe_1–3_Lebensmittellager, 2 x 2): Bretterboden,
			# Regalgestell, überdachter Stand. Säcke und Körbe stehen vorn auf dem Boden, je voller, desto mehr.
			var fm := Node3D.new()
			_model_parts(fm, "res://assets/models/food_storage%d.glb" % clampi(s.level, 1, 3))
			fm.scale = Vector3.ONE * FOOD_STORE_SCALE
			parts.append(fm)
			var spots := [Vector2(-0.5, 0.55), Vector2(0.0, 0.6), Vector2(0.5, 0.55), Vector2(-0.6, 0.0), Vector2(0.6, 0.0), Vector2(-0.25, 0.1), Vector2(0.25, 0.1), Vector2(0.0, -0.4)]
			var fy := (0.16 if s.level == 1 else 0.12) * FOOD_STORE_SCALE
			var n := ceili(f * spots.size()) if f > 0.0 else 0
			for i in n:
				var kind: String = kinds[i % kinds.size()]
				parts.append_array(_pile(kind, Vector3(spots[i].x * FOOD_STORE_SCALE, fy, spots[i].y * FOOD_STORE_SCALE), 0.75 * FOOD_STORE_SCALE))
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
				parts.append_array(_pile(kind, Vector3(-0.15 + (i % 2) * 0.3, 0.12, -0.1 + (i / 2) * 0.2), 0.6))
	for p in parts:
		p.set_meta("dyn", true)
		s.add_child(p)
	if s.has_method("_shade"):
		s._shade()


## Eigener Schliff des Munitionslagers aus vorhandenen Teilen: Munitionskiste, Pfeilbündel und Kugelpyramide.
func _depot_details() -> Array:
	var out: Array = []
	var bx := Node3D.new()
	if ResourceLoader.exists("res://assets/models/ammo_box.glb"):
		_model_parts(bx, "res://assets/models/ammo_box.glb")
	bx.position = Vector3(0.62, 0.0, 1.22)
	bx.rotation.y = 0.25
	bx.scale = Vector3.ONE * 0.8
	out.append(bx)
	# Kugelpyramiden aus deinem Kanonenkugel-Modell: rechts an der Seite und vorn links (3 + 2 + 1)
	for base in [Vector3(1.2, 0.0, -0.5), Vector3(-0.95, 0.0, 1.1)]:
		for row in 3:
			for i in 3 - row:
				out.append(_ball(base + Vector3(0, 0.1 + row * 0.16, (i + row * 0.5) * 0.2), 0.1))
	return out


## Eine Kanonenkugel (Modell, sonst graue Kugel) mit Halbmesser r.
func _ball(at: Vector3, r: float) -> Node3D:
	if ResourceLoader.exists("res://assets/models/cannonball.glb"):
		var m: Node3D = load("res://assets/models/cannonball.glb").instantiate()
		m.scale = Vector3.ONE * r * 2.0 / 1.9
		m.position = at
		return m
	var b := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	b.mesh = sm
	b.position = at
	_part_mat(b, Color(0.45, 0.45, 0.47))
	return b


## Ein Häufchen Ware: Holzscheite, Steine, Pfeilbündel, Kugeln, Säcke oder Kisten.
## Was sich aufeinanderlegen lässt, und wie hoch eine Lage ist
const STACKED := {"wood": 0.36, "plank": 0.2, "stone_brick": 0.25, "iron_bar": 0.186, "copper_bar": 0.186, "silver_bar": 0.186, "hide": 0.22}
static var _pile_cache := {}


## Stapel einer Ware: je Sorte einmal gebaut und verschmolzen, dann nur noch kopiert (volle Lager haben 30 davon).
func _pile(kind: String, p: Vector3, sc := 1.0) -> Array:
	if kind == "stone_ball":
		return [Vector3(-0.085, 0.085, -0.05), Vector3(0.085, 0.085, -0.05), Vector3(0, 0.085, 0.097), Vector3(0, 0.224, 0)].map(func(q): return _ball(p + q * sc, 0.085 * sc))
	if not _pile_cache.has(kind):
		var tmp := Node3D.new()
		for q in _pile_parts(kind):
			tmp.add_child(q)
		merge_parts(tmp)
		var list := []
		for q in tmp.get_children():
			list.append([q.mesh, q.material_override, q.transform])
		tmp.free()
		_pile_cache[kind] = list
	var out: Array = []
	var turn := Basis(Vector3.UP, sin(p.dot(Vector3(12.9, 7.1, 5.7)) * 9.0) * 0.35).scaled(Vector3.ONE * sc)   # kein Stapel genau wie der andere
	for e in _pile_cache[kind]:
		var mi := MeshInstance3D.new()
		mi.mesh = e[0]
		mi.material_override = e[1].duplicate()   # Schaden am Lager dunkelt mit ab
		mi.set_meta("base", e[1].albedo_color)
		mi.transform = Transform3D(turn, p) * e[2]
		mi.visibility_range_end = 60.0
		out.append(mi)
	return out


func _lump(mesh: Mesh, size: Vector3, col: Color, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.set_meta("base", Parts.dress(mi, col, "?" if mesh == high.rock_mesh() else "soft"))
	mi.basis = Basis.from_euler(rot).scaled_local(size)
	return mi


func _pile_parts(kind: String) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var ball := SphereMesh.new()
	ball.radial_segments = 14
	ball.rings = 8
	var heap := func(col: Color, n: int, s: float):   # Haufen aus Brocken: unten breit, oben schmal
		for i in n:
			var lay := 0 if i < n * 0.6 else (1 if i < n * 0.9 else 2)
			var a := i * 2.4
			var r: float = [0.17, 0.09, 0.0][lay] * (0.55 + 0.45 * rng.randf())
			var c := col.darkened(rng.randf() * 0.25)
			out.append(_lump(high.rock_mesh(), Vector3(1, rng.randf_range(0.75, 1), 1) * s * rng.randf_range(0.85, 1.15), c, Vector3(cos(a) * r, 0.06 + lay * 0.085, sin(a) * r), Vector3(rng.randf() * TAU, a, 0)))
	match kind:
		"wood", "stick", "sapling":
			var thick := 0.07 if kind == "wood" else 0.03
			for i in 6:
				var row := 0 if i < 3 else (1 if i < 5 else 2)
				var k: int = i - [0, 3, 5][row]
				var at := Vector3(-0.15 + k * 0.15 + row * 0.075, 0.07 + row * 0.125, rng.randf_range(-0.02, 0.02)) * Vector3(thick / 0.07, thick / 0.07, 1)
				var lg := _part_cyl(thick * 0.92, thick, 0.46, Color(0.36, 0.25, 0.14).darkened(rng.randf() * 0.2), at)
				lg.rotation.x = PI / 2
				out.append(lg)
				if kind == "wood":   # helle Schnittflächen
					var cut := _part_cyl(thick * 0.78, thick * 0.78, 0.468, Color(0.74, 0.55, 0.33), at)
					cut.rotation.x = PI / 2
					out.append(cut)
		"stone":
			heap.call(Color(0.6, 0.59, 0.57), 9, 0.19)
		"pebble":
			heap.call(Color(0.62, 0.61, 0.58), 14, 0.11)
		"iron", "iron_ore", "copper_ore", "silver_ore":
			heap.call(Color(0.52, 0.5, 0.48), 6, 0.2)
			heap.call({"copper_ore": Color(0.72, 0.4, 0.2), "silver_ore": Color(0.78, 0.8, 0.84)}.get(kind, Color(0.55, 0.33, 0.24)), 9, 0.13)
		"coal", "charcoal":
			heap.call(Color(0.09, 0.085, 0.08), 13, 0.14)
		"crystal":
			for i in 5:
				var cr := _lump(high.rock_mesh(), Vector3(0.09, 0.34 - i * 0.03, 0.09), Color(0.45, 0.78, 1.0), Vector3(cos(i * 2.4) * 0.09, 0.12, sin(i * 2.4) * 0.09), Vector3(sin(i * 2.0) * 0.5, i, cos(i * 2.0) * 0.5))
				out.append(cr)
		"dirt":
			out.append(_lump(ball, Vector3(0.46, 0.36, 0.46), Color(0.3, 0.21, 0.13), Vector3(0, 0.0, 0)))
			heap.call(Color(0.36, 0.26, 0.17), 9, 0.1)
		"arrow":
			for i in 7:
				var at := Vector3(-0.06 + (i % 4) * 0.04, 0.22, (i / 4) * 0.045)
				var tilt := (i % 4 - 1.5) * 0.06
				var a := _part_cyl(0.009, 0.009, 0.44, Color(0.55, 0.4, 0.23), at)
				a.rotation.z = tilt
				out.append(a)
				for q in [0.0, PI / 2]:   # Befiederung
					var fl := _part_box(Vector3(0.045, 0.09, 0.004), Color(0.85, 0.83, 0.78), at + Vector3(-tilt * 0.17, 0.165, 0))
					fl.rotation = Vector3(0, q, tilt)
					out.append(fl)
			out.append(_part_box(Vector3(0.2, 0.05, 0.1), Color(0.33, 0.2, 0.1), Vector3(0, 0.15, 0.02)))
		"fish", "cooked_fish":
			var fc := Color(0.45, 0.53, 0.62) if kind == "fish" else Color(0.55, 0.3, 0.12)
			for i in 4:
				var a := (i - 1.5) * 0.35
				var at := Vector3(0, 0.05 + (i % 2) * 0.07, (i - 1.5) * 0.09)
				out.append(_lump(ball, Vector3(0.36, 0.1, 0.12), fc.lightened(0.08 * (i % 2)), at, Vector3(0, a, 0)))
				out.append(_lump(ball, Vector3(0.3, 0.06, 0.1), Color(0.8, 0.8, 0.76) if kind == "fish" else fc.lightened(0.15), at + Vector3(0, -0.026, 0), Vector3(0, a, 0)))
				var tail := PrismMesh.new()
				tail.size = Vector3(0.13, 0.12, 0.015)
				out.append(_lump(tail, Vector3.ONE, fc.darkened(0.25), at + Basis(Vector3.UP, a) * Vector3(-0.2, 0, 0), Vector3(-PI / 2, a - PI / 2, 0)))
		"plank":
			for i in 8:
				out.append(_part_box(Vector3(0.5, 0.045, 0.13), Color(0.68, 0.5, 0.3).darkened(rng.randf() * 0.18), Vector3(rng.randf_range(-0.02, 0.02), 0.025 + (i / 2) * 0.05, -0.07 + (i % 2) * 0.14)))
		"stone_brick":
			for i in 5:
				out.append(_part_box(Vector3(0.21, 0.12, 0.13), Color(0.55, 0.53, 0.5).darkened(rng.randf() * 0.15), Vector3(-0.11 + (i % 2) * 0.22 if i < 4 else 0.0, 0.06 + (i / 4) * 0.125, -0.07 + (i / 2 % 2) * 0.14)))
		"iron_bar", "copper_bar", "silver_bar", "gold_bar":
			var bc: Color = {"copper_bar": Color(0.62, 0.34, 0.2), "silver_bar": Color(0.72, 0.74, 0.77), "gold_bar": Color(0.85, 0.64, 0.2)}.get(kind, Color(0.34, 0.34, 0.36))
			for i in 6:
				var lay := 0 if i < 3 else (1 if i < 5 else 2)
				var bar := _part_box(Vector3(0.09, 0.06, 0.24), bc, Vector3((i - [1.0, 3.5, 5.0][lay]) * 0.105, 0.03 + lay * 0.062, 0))
				out.append(bar)
		"wool":
			for i in 7:
				out.append(_lump(ball, Vector3(0.2, 0.17, 0.2), Color(0.66, 0.63, 0.57), Vector3(cos(i * 2.4) * 0.11 * float(i < 5), 0.08 + 0.12 * float(i >= 5), sin(i * 2.4) * 0.11 * float(i < 5))))
		"hide":
			for i in 4:
				out.append(_lump(ball, Vector3(0.42, 0.07, 0.34), Color(0.42, 0.28, 0.17).darkened(0.12 * (i % 2)), Vector3(rng.randf_range(-0.02, 0.02), 0.035 + i * 0.055, 0), Vector3(0, i * 0.4, 0)))
		"egg":
			for i in 7:
				out.append(_lump(ball, Vector3(0.08, 0.1, 0.08), Color(0.7, 0.62, 0.5), Vector3(cos(i * 2.4) * 0.085 * float(i < 6), 0.05 + 0.06 * float(i == 6), sin(i * 2.4) * 0.085 * float(i < 6))))
		"bread":
			for i in 3:
				out.append(_lump(ball, Vector3(0.34, 0.15, 0.17), Color(0.5, 0.29, 0.12), Vector3(0, 0.07 + float(i == 2) * 0.1, (-0.09 + i * 0.18) * float(i < 2)), Vector3(0, i * 0.3, 0)))
		"potato", "carrot", "baked_potato", "wheat", "seed_wheat", "seed_potato", "seed_carrot", "flour":
			# offener oder zugebundener Sack
			var cloth := Color(0.6, 0.5, 0.35)
			out.append(_lump(ball, Vector3(0.34, 0.3, 0.3), cloth, Vector3(0, 0.12, 0)))
			out.append(_lump(ball, Vector3(0.3, 0.3, 0.27), cloth.lightened(0.04), Vector3(0, 0.19, 0)))
			if kind in ["potato", "carrot", "baked_potato"]:
				var veg: Color = {"carrot": Color(0.85, 0.4, 0.1)}.get(kind, Color(0.58, 0.42, 0.24))
				for i in 8:
					out.append(_lump(ball, Vector3(0.1, 0.085, 0.08) if kind != "carrot" else Vector3(0.055, 0.17, 0.055), veg.darkened(rng.randf() * 0.2), Vector3(cos(i * 2.4) * 0.075, 0.31 + 0.02 * (i % 3), sin(i * 2.4) * 0.07), Vector3(rng.randf_range(-0.6, 0.6), i, rng.randf_range(-0.6, 0.6))))
			else:
				out.append(_part_cyl(0.09, 0.045, 0.09, cloth.lightened(0.08), Vector3(0, 0.375, 0)))
				out.append(_part_cyl(0.056, 0.056, 0.022, Color(0.3, 0.2, 0.1), Vector3(0, 0.335, 0)))
		_:   # Kiste mit Leisten
			out.append(_part_box(Vector3(0.3, 0.26, 0.3), Color(0.55, 0.4, 0.23), Vector3(0, 0.135, 0)))
			for x in [-0.14, 0.14]:
				for z in [-0.14, 0.14]:
					out.append(_part_box(Vector3(0.045, 0.28, 0.045), Color(0.38, 0.26, 0.14), Vector3(x, 0.14, z)))
			for y in [0.03, 0.25]:
				out.append(_part_box(Vector3(0.31, 0.04, 0.315), Color(0.42, 0.29, 0.16), Vector3(0, y, 0)))
	return out


func make_visual(id: String, ghost := false) -> Node3D:
	var root := Node3D.new()
	var col: Color = Game.BLUEPRINTS[id].color
	match id:
		"platform", "railing", "hoarding", "stairs", "rope_bridge", "round_tower", "stone_pile":
			root.free()
			root = high.rope_start() if ghost and id == "rope_bridge" else high.sample(id)
		"beam":
			root.free()
			root = beam_visual(1.0 if ghost else 2.2)
		"bracket":
			root.free()
			root = bracket_visual()
		"wall_step":
			root.free()
			root = step_visual(0.5, 1.0)
		"path":
			root.add_child(_cobble_tile(0 if ghost else randi() % 4))
		"bridge":   # Vorschau; die gebaute Brücke bekommt ihre Länge in place_structure
			root.add_child(bridge_visual(5.0))
		"fence":   # Platzhalter (Vorschau): Pfosten mit zwei Querlatten
			for p in _fence_parts(Vector2i.ZERO, [Vector2i(1, 0), Vector2i(-1, 0)]):
				root.add_child(p)
		"wood_block", "dirt_block":
			root.add_child(block_cube(id, false))
		"stone_block":
			root.add_child(block_cube(id, false))
		"palisade":
			if not ghost:
				_model_parts(root, "res://assets/models/palisade.glb")
				return root
			for i in 3:
				var x := -0.33 + i * 0.33
				root.add_child(_part_cyl(0.16, 0.16, 1.75, col, Vector3(x, 0.875, 0)))
				root.add_child(_part_cyl(0.0, 0.16, 0.3, col.lightened(0.15), Vector3(x, 1.9, 0)))
			root.add_child(_part_box(Vector3(1.0, 0.12, 0.12), col.darkened(0.3), Vector3(0, 1.2, 0.17)))
			root.add_child(_part_box(Vector3(1.0, 0.12, 0.12), col.darkened(0.3), Vector3(0, 0.5, 0.17)))
		"stone_wall":
			# Steinmauer: 1 x 1 Feld, 2,3 m hoch (passt zur Leiter), oben flach; Steine aus dem Modell stone_wall.glb
			root.add_child(WallMesh.instance())
			root.add_child(WallMesh.cap_instance())
		"stone_gate":
			_stone_gate_parts(root, col)
		"drawbridge":
			_model_parts(root, "res://assets/models/drawbridge.glb")
			root.add_child(Drawbridge.make())
		"windmill", "watermill", "smokehouse", "beehives":
			_model_parts(root, "res://assets/models/%s.glb" % id)
			if id == "windmill":
				root.add_child(Works.make_sails())
			elif id == "watermill":
				root.add_child(Works.make_wheel())
		"gate" when ResourceLoader.exists("res://assets/models/gate_door.glb"):
			# Holztor (Modell Tür.glb): Rahmen fest, Türblatt "Door" schwingt für Freunde auf (Angel links)
			_model_parts(root, "res://assets/models/gate_door.glb")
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
		"personal_chest":   # dieselbe Truhe wie in den Ruinen
			_fit_model(root, CHEST_MODEL, Vector3(0.98, 0.75, 0.7))
		"storage":
			# Lagertruhe (Modell je Ausbaustufe setzt refresh_store); Vorschau: Stufe 1
			if ghost:
				_model_parts(root, "res://assets/models/storage1.glb")
		"ammo_depot":
			# wie das Werkstofflager (Truhe und Details setzt refresh_store); Vorschau: Truhe mit Details
			if ghost:
				_model_parts(root, "res://assets/models/storage1.glb")
				for d in _depot_details():
					root.add_child(d)
		"well":
			_fit_model(root, "res://assets/models/well_model.glb", Vector3(3.0, 4.0, 3.0))   # Feldsteine und Schindeldach (Meshy)
		"market_post":   # Pfahl mit Querbalken, zwei Tüchern und Marktschild auf einem Steinsockel
			root.add_child(_part_cyl(0.36, 0.44, 0.22, Color(0.46, 0.45, 0.43), Vector3(0, 0.11, 0)))
			root.add_child(_part_cyl(0.26, 0.31, 0.16, Color(0.52, 0.51, 0.48), Vector3(0, 0.3, 0)))
			var pst := SurfaceTool.new()
			pst.begin(Mesh.PRIMITIVE_TRIANGLES)
			high._bar(pst, Vector3(0, 0.2, 0), Vector3(0, 3.7, 0), 0.17, 0.17, high.WOOD)
			high._bar(pst, Vector3(-0.85, 3.25, 0), Vector3(0.85, 3.25, 0), 0.11, 0.12, high.WOOD)
			for x in [-1.0, 1.0]:
				high._bar(pst, Vector3(0.07 * x, 2.72, 0), Vector3(0.5 * x, 3.2, 0), 0.07, 0.08, high.WOOD)
			high._bar(pst, Vector3(-0.42, 1.95, 0.12), Vector3(0.42, 1.95, 0.12), 0.05, 0.34, high.WOOD * 1.25)
			high.wood_part(root, pst, "Post")
			for x in [-1.0, 1.0]:   # hängende Tücher
				var cloth := _flag(Vector2(0.95, 0.42), Color(0.45, 0.06, 0.05) if x < 0.0 else Color(0.1, 0.17, 0.4), Vector3(0.62 * x, 3.2, 0))
				cloth.basis = Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, PI / 2)
				cloth.material_override.set_shader_parameter("sway", 0.12)
				root.add_child(cloth)
			for i in 3:   # drei Münzen auf dem Schild
				var coin := _part_cyl(0.075, 0.075, 0.03, Color(0.9, 0.68, 0.2), Vector3((i - 1) * 0.22, 1.95, 0.155))
				coin.rotation.x = PI / 2
				root.add_child(coin)
			root.add_child(_part_cyl(0.0, 0.14, 0.22, Color(0.9, 0.68, 0.2), Vector3(0, 3.81, 0)))
		"worker_stall", "resource_stall", "arms_stall":
			_model_parts(root, "res://assets/models/market_stall.glb")
			if not ghost:
				preload("res://scripts/stall_goods.gd").dress(root, id)
			if id != "worker_stall":
				# eigenes Schild mit Warenbildern über dem Schriftzug „Arbeiter zu verkaufen“ des Modells
				root.add_child(_part_box(Vector3(1.75, 0.46, 0.05), Color(0.3, 0.19, 0.1), Vector3(0, 2.4, 0.63)))
				var goods := ["wood", "stone", "wheat"] if id == "resource_stall" else ["iron_sword", "copper_armor", "bow"]
				for i in 3:
					var pic := MeshInstance3D.new()
					var quad := QuadMesh.new()
					quad.size = Vector2(0.4, 0.4)
					pic.mesh = quad
					var pm := StandardMaterial3D.new()
					pm.albedo_texture = load("res://assets/icons/%s.png" % goods[i])
					pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					pic.material_override = pm
					pic.position = Vector3((i - 1) * 0.52, 2.4, 0.665)
					root.add_child(pic)
		"water_barrel":
			root.add_child(_part_cyl(0.3, 0.3, 0.85, col, Vector3(0, 0.425, 0)))
			for y in [0.15, 0.7]:
				root.add_child(_part_cyl(0.31, 0.31, 0.05, Color(0.3, 0.3, 0.32), Vector3(0, y, 0)))
			var surf := _part_cyl(0.27, 0.27, 0.02, Color(0.2, 0.45, 0.75), Vector3(0, 0.84, 0))
			surf.name = "Water"
			root.add_child(surf)
		"forge" when ResourceLoader.exists("res://assets/models/forge.glb"):
			# Esse aus Feldsteinen mit Kamin; der Blasebalg ragt rechts über das Feld hinaus
			var fm := Node3D.new()
			fm.position = Vector3(0.27, 0, 0)
			_model_parts(fm, "res://assets/models/forge.glb")
			root.add_child(fm)
			if not ghost:
				var coals := Node3D.new()   # Häufchen aus dunkler und glühender Kohle
				coals.name = "Coals"
				root.add_child(coals)
				var dark := StandardMaterial3D.new()
				dark.albedo_color = Color(0.05, 0.045, 0.04)
				dark.roughness = 1.0
				var ember := StandardMaterial3D.new()
				ember.albedo_color = Color(0.35, 0.07, 0.02)
				ember.emission_enabled = true
				ember.emission = Color(1.0, 0.22, 0.03)
				ember.emission_energy_multiplier = 1.6
				for i in 34:
					var r := sqrt(fmod(i * 0.618, 1.0))
					var a := i * 2.4
					var s := 0.05 + 0.035 * fmod(i * 0.37, 1.0)
					var lump := _mesh_box(Vector3(s, s * 0.8, s * 1.2), ember if i % 3 else dark, Vector3(cos(a) * r * 0.25, 0.85 + (1.0 - r) * 0.06, 0.05 + sin(a) * r * 0.17))
					lump.rotation = Vector3(i * 1.3, i * 2.1, i * 0.7)
					coals.add_child(lump)
				var glow := OmniLight3D.new()
				glow.light_color = Color(1, 0.5, 0.2)
				glow.light_energy = 1.1
				glow.omni_range = 3.5
				glow.position = Vector3(0, 1.0, 0.3)
				root.add_child(glow)
		"forge":
			# Schmiede: gemauerte Esse (Steinmauer-Modell) mit Glut, Kamin hinten, vorn ein Amboss
			var hearth := Node3D.new()
			hearth.scale = Vector3(1.0, 0.45, 1.0)
			_model_parts(hearth, "res://assets/models/stone_wall.glb")
			root.add_child(hearth)
			var chimney := Node3D.new()
			chimney.scale = Vector3(0.42, 0.9, 0.42)
			chimney.position = Vector3(0, 0.9, -0.29)
			_model_parts(chimney, "res://assets/models/stone_wall.glb")
			root.add_child(chimney)
			if not ghost:
				var coals := _mesh_box(Vector3(0.6, 0.06, 0.45), _glow_mat(Color(1, 0.4, 0.08)), Vector3(0, 0.93, 0.12))
				coals.name = "Coals"
				root.add_child(coals)
				var glow := OmniLight3D.new()
				glow.light_color = Color(1, 0.5, 0.2)
				glow.light_energy = 0.9
				glow.omni_range = 3.5
				glow.position = Vector3(0, 1.3, 0.3)
				root.add_child(glow)
			# Amboss steht jetzt als eigene Werkstatt daneben (id "anvil"), hier ausgeblendet:
			# var iron := Color(0.2, 0.2, 0.22)
			# root.add_child(_part_box(Vector3(0.22, 0.3, 0.22), Color(0.36, 0.25, 0.13), Vector3(0.28, 0.15, 0.78)))   # Holzklotz
			# root.add_child(_part_box(Vector3(0.18, 0.12, 0.16), iron, Vector3(0.28, 0.36, 0.78)))
			# root.add_child(_part_box(Vector3(0.42, 0.1, 0.2), iron.lightened(0.1), Vector3(0.28, 0.47, 0.78)))   # Amboss-Bahn
			# root.add_child(_part_box(Vector3(0.14, 0.06, 0.1), iron.lightened(0.1), Vector3(0.53, 0.47, 0.78)))   # Horn
		"anvil" when ResourceLoader.exists(ANVIL_MODEL):
			_fit_model(root, ANVIL_MODEL, Vector3(1.0, 0.95, 1.0))
		"anvil":   # Ersatz: Holzklotz mit Amboss
			var iron := Color(0.2, 0.2, 0.22)
			root.add_child(_part_box(Vector3(0.5, 0.5, 0.5), Color(0.36, 0.25, 0.13), Vector3(0, 0.25, 0)))
			root.add_child(_part_box(Vector3(0.7, 0.2, 0.3), iron, Vector3(0, 0.6, 0)))
		"watchtower":
			# Holzturm (Modell) mit Leiter vorn (+Z), Plattform auf 3 m; Glocke an einem Galgen in der hinteren Ecke
			_model_parts(root, "res://assets/models/watchtower.glb")
			root.add_child(_part_box(Vector3(0.08, 1.6, 0.08), col.darkened(0.3), Vector3(-0.45, 3.8, -0.5)))
			root.add_child(_part_box(Vector3(0.45, 0.07, 0.07), col.darkened(0.3), Vector3(-0.27, 4.6, -0.5)))
			var bell := MeshInstance3D.new()   # Bronzeglocke mit Krone, Wulst und Klöppel; hängt am Ursprung
			bell.mesh = Small.lathe([[0.0, -0.355], [0.022, -0.35], [0.026, -0.33], [0.016, -0.31], [0.012, -0.27], [0.13, -0.27], [0.165, -0.32], [0.172, -0.308], [0.166, -0.29], [0.146, -0.26], [0.142, -0.25], [0.147, -0.242], [0.138, -0.23], [0.112, -0.17], [0.1, -0.11], [0.092, -0.08], [0.06, -0.058], [0.022, -0.05], [0.026, -0.02], [0.0, 0.0]], 20)
			var bronze := StandardMaterial3D.new()
			bronze.albedo_color = Color(0.42, 0.29, 0.13)
			bronze.metallic = 0.75
			bronze.roughness = 0.42
			bell.material_override = bronze
			bell.position = Vector3(-0.1, 4.58, -0.5)
			bell.name = "Bell"
			root.add_child(bell)
		"food_storage" when ResourceLoader.exists("res://assets/models/food_storage1.glb"):
			# Lebensmittellager (Modell je Ausbaustufe setzt refresh_store); Vorschau: Stufe 1
			if ghost:
				var gm := Node3D.new()
				_model_parts(gm, "res://assets/models/food_storage1.glb")
				gm.scale = Vector3.ONE * FOOD_STORE_SCALE
				root.add_child(gm)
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
			# gemauerter Ofen (Modell), Feueröffnung vorn (+Z); "Glow" leuchtet, wenn der Koch arbeitet
			_model_parts(root, "res://assets/models/oven.glb")
			var glow := _part_box(Vector3(0.3, 0.08, 0.03), Color(0.9, 0.4, 0.1), Vector3(0, 0.27, 0.42))
			glow.name = "Glow"
			root.add_child(glow)
		"pitch_bucket":
			# Holzbottich mit Eisenreifen und Henkel; das Pech darin steigt mit dem Füllstand
			root.add_child(_part_mesh(Small.tub(0.23, 0.27, 0.5), Color(0.38, 0.25, 0.13), Vector3.ZERO))
			for y in [0.1, 0.4]:
				root.add_child(_part_mesh(Small.ring(0.238 + y * 0.08, 0.022), Color(0.25, 0.25, 0.27), Vector3(0, y, 0), Vector3(1, 2.2, 1)))
			for x in [-0.27, 0.27]:
				root.add_child(_part_box(Vector3(0.03, 0.14, 0.05), Color(0.38, 0.25, 0.13), Vector3(x, 0.54, 0)))
			root.add_child(_part_mesh(Small.arc(Vector3(-0.27, 0.57, 0), Vector3(0.27, 0.57, 0), 0.17, 0.014), Color(0.4, 0.3, 0.17), Vector3.ZERO))   # Seilhenkel
		"ammo_box" when ResourceLoader.exists("res://assets/models/ammo_box.glb"):
			# offene Kiste (Modell Kleine_Munitionskiste.glb, 0,75 m lang)
			_model_parts(root, "res://assets/models/ammo_box.glb")
		"ammo_box":
			# offene Kiste
			root.add_child(_part_box(Vector3(0.7, 0.06, 0.6), col.darkened(0.2), Vector3(0, 0.03, 0)))
			for sz in [-0.28, 0.28]:
				root.add_child(_part_box(Vector3(0.7, 0.42, 0.05), col, Vector3(0, 0.24, sz)))
			for sx in [-0.33, 0.33]:
				root.add_child(_part_box(Vector3(0.05, 0.42, 0.6), col.darkened(0.1), Vector3(sx, 0.24, 0)))
		"pit_trap", "net_trap":
			Traps.visual(root, id, _part_box, _part_cyl)
		"crystal_lamp":
			bigcave.lamp(root, _part_box)
		"log_trap":
			_model_parts(root, Traps.RACK)
		"spikes" when ResourceLoader.exists("res://assets/models/spike_stake.glb"):   # Spieß zwischen Steinen (tools/make_farm_spike.py), bricht in Stufen: spikes.gd
			_model_parts(root, "res://assets/models/spike_stake.glb")
			root.find_child("Fallen", true, false).visible = false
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
		"stable":
			_fit_model(root, "res://assets/models/stable.glb", Vector3(RECT.stable.x, PROD_H.stable, RECT.stable.y))
		"farmhouse" when ResourceLoader.exists(FARM_MODEL):   # eigenes Modell, sobald es da ist
			_fit_model(root, FARM_MODEL, Vector3(RECT.farmhouse.x, PROD_H.farmhouse, RECT.farmhouse.y))
		"farmhouse":   # Platzhalter bis zum eigenen Modell: rote Scheune mit Satteldach, Pferch, Heu und Trog
			_farm_parts(root)
		"sawmill" when ResourceLoader.exists(PROD_MODELS.sawmill):
			_fit_model(root, PROD_MODELS.sawmill, Vector3(RECT.sawmill.x, PROD_H.sawmill, RECT.sawmill.y))
		"arrow_workshop" when ResourceLoader.exists(_arrow_shop_model()):
			_fit_model(root, _arrow_shop_model(), Vector3(RECT.arrow_workshop.x, PROD_H.arrow_workshop, RECT.arrow_workshop.y))
		"arrow_workshop":   # Ersatz: Sägewerk-Form, falls das Modell fehlt
			_sawmill_parts(root, col)
		"stonemason" when ResourceLoader.exists(PROD_MODELS.stonemason):
			_fit_model(root, PROD_MODELS.stonemason, Vector3(RECT.stonemason.x, PROD_H.stonemason, RECT.stonemason.y))
		"sawmill":   # Ersatz, falls das Modell fehlt
			_sawmill_parts(root, col)
		"charcoal_kiln" when ResourceLoader.exists(PROD_MODELS.charcoal_kiln):
			_fit_model(root, PROD_MODELS.charcoal_kiln, Vector3(RECT.charcoal_kiln.x, PROD_H.charcoal_kiln, RECT.charcoal_kiln.y), Vector2(1.87, 1.87))
			if not ghost:   # Rauch steigt aus dem Rauchloch oben am Meiler (höchster Punkt des Modells)
				_kiln_smoke(root, (root.get_child(-1) as Node3D).transform * KILN_TOP)
		"foundry" when ResourceLoader.exists(PROD_MODELS.foundry):
			_fit_model(root, PROD_MODELS.foundry, Vector3(RECT.foundry.x, PROD_H.foundry, RECT.foundry.y), Vector2(1.88, 1.88))
		"charcoal_kiln":   # Ersatz, falls das Modell fehlt
			_kiln_parts(root, col)
		"foundry":
			_foundry_parts(root, col)
		"stonemason":   # Ersatzform (für 3x3 gebaut) auf die Grundfläche strecken
			var hold := Node3D.new()
			hold.scale = Vector3.ONE * (RECT.stonemason.x / 3.0)
			root.add_child(hold)
			_stonemason_parts(hold, col)
		"workbench":
			_model_parts(root, "res://assets/models/workbench.glb")
			if not ghost:
				preload("res://scripts/stall_goods.gd").plan(root)
		"magic_table":
			_magic_table_parts(root, ghost)
		"altar":
			_magic_table_parts(root, ghost)   # Opferaltar mit der Grafik des (entfernten) Magietischs: Kristall mit Leuchten
		"altar_old":
			# Opferaltar: gestufter Steinsockel, Opferplatte mit Rinne, schwebender violetter Kristall
			var dark := col.darkened(0.25)
			root.add_child(_part_box(Vector3(0.96, 0.2, 0.96), dark, Vector3(0, 0.1, 0)))
			root.add_child(_part_box(Vector3(0.74, 0.55, 0.74), col, Vector3(0, 0.47, 0)))
			root.add_child(_part_box(Vector3(0.92, 0.12, 0.92), col.lightened(0.1), Vector3(0, 0.8, 0)))
			root.add_child(_part_box(Vector3(0.6, 0.03, 0.6), Color(0.3, 0.08, 0.1), Vector3(0, 0.875, 0)))
			for k in 4:   # Kerzen an den Ecken
				var cp := Vector3(0.38 * (1 if k % 2 == 0 else -1), 0.0, 0.38 * (1 if k < 2 else -1))
				root.add_child(_part_cyl(0.035, 0.035, 0.14, Color(0.93, 0.9, 0.8), cp + Vector3(0, 0.93, 0)))
				if not ghost:
					root.add_child(_mesh_box(Vector3(0.025, 0.045, 0.025), _glow_mat(Color(1, 0.72, 0.3)), cp + Vector3(0, 1.03, 0)))
			var gem := _mesh_box(Vector3(0.16, 0.26, 0.16), _glow_mat(Color(0.65, 0.3, 1.0)), Vector3(0, 1.25, 0))
			gem.rotation = Vector3(0.6, 0.8, 0.0)
			gem.name = "AltarGem"
			root.add_child(gem)
			if not ghost:
				var al := OmniLight3D.new()
				al.light_color = Color(0.7, 0.4, 1.0)
				al.omni_range = 4.0
				al.light_energy = 1.2
				al.position = Vector3(0, 1.25, 0)
				root.add_child(al)
		"research_table":
			# Werkbank als Pult: aufgeschlagenes Buch, Schriftrollen, Kerze und Globus
			_model_parts(root, "res://assets/models/workbench.glb")
			var top := 0.91
			var book := Small.book(0.37, 0.265)
			book.position = Vector3(-0.12, top + 0.012, 0.05)
			root.add_child(book)
			root.add_child(_part_box(Vector3(0.4, 0.022, 0.285), Color(0.36, 0.09, 0.07), Vector3(-0.12, top, 0.05)))
			for i in 3:   # Schriftrollen
				var roll := _part_mesh(Small.lathe([[0.004, 0.0], [0.024, 0.002], [0.027, 0.13], [0.025, 0.27], [0.012, 0.272], [0.01, 0.26]], 12, 0.0, 0.05, i), Color(0.66, 0.56, 0.38), Vector3(0.36, top + [0.026, 0.026, 0.07][i], -0.14 + [0.0, 0.056, 0.028][i]), Vector3.ONE, "soft")
				roll.rotation = Vector3(0, [0.1, -0.06, 0.2][i], PI / 2)
				root.add_child(roll)
			root.add_child(_part_cyl(0.03, 0.03, 0.12, Color(0.95, 0.93, 0.85), Vector3(0.3, top + 0.06, 0.15)))
			if not ghost:
				var fl := _mesh_box(Vector3(0.03, 0.05, 0.03), _glow_mat(Color(1, 0.75, 0.3)), Vector3(0.3, top + 0.15, 0.15))
				root.add_child(fl)
			root.add_child(_part_cyl(0.02, 0.07, 0.07, Color(0.36, 0.22, 0.12), Vector3(0.05, top + 0.035, -0.18)))
			var ball := SphereMesh.new()
			ball.radius = 0.1
			ball.height = 0.2
			ball.radial_segments = 20
			ball.rings = 10
			var globe := MeshInstance3D.new()
			globe.mesh = ball
			globe.material_override = _globe_mat()
			globe.position = Vector3(0.05, top + 0.18, -0.18)
			globe.rotation.z = -0.4
			root.add_child(globe)
			var ring := MeshInstance3D.new()
			var rm := TorusMesh.new()
			rm.inner_radius = 0.108
			rm.outer_radius = 0.12
			rm.rings = 24
			rm.ring_segments = 5
			ring.mesh = rm
			_part_mat(ring, Color(0.78, 0.58, 0.22))
			ring.position = globe.position
			ring.rotation = Vector3(PI / 2, 0, -0.4)
			root.add_child(ring)
		"ballista":
			# Armbrust (Modell der Armbruststation) auf ihrem Fuß, steht auf dem Boden
			_crossbow_parts(root, Vector3.ZERO)
		"archer_tower":
			# dein Wachturm-Modell, niedriger (Plattform auf 2,28 m): Schütze steht knapp über den Palisaden
			_low_tower(root)
			var ahead := Node3D.new()
			ahead.name = "Head"
			ahead.position = Vector3(0, 3.6, 0)
			root.add_child(ahead)
		"rampart":
			# dicke Wehrmauer: gleicher Mauerblock wie die Steinmauer, Zinnen setzt _rebuild_rampart
			root.add_child(WallMesh.instance())
			root.add_child(WallMesh.cap_instance())
			if ghost:
				_rampart_merlons(root, [Vector3i(0, 0, -1), Vector3i(0, 0, 1)], col)
		"ladder":
			_ladder_parts(root, 3, col)
		"crossbow_tower":
			# dein Wachturm-Modell, niedriger (Plattform auf 2,28 m), oben die Armbrust
			_low_tower(root)
			_crossbow_parts(root, Vector3(0, 2.28, -0.1))   # Armbrust (Modell) auf der Plattform
		"catapult", "cannon":
			# Modell mit beweglichen Teilen: Kanone kippt das Rohr ("Head"), Katapult dreht "Head" und schwingt "Head/Arm"
			_model_parts(root, "res://assets/models/%s.glb" % id)
		"wall_crossbow":
			# Armbrust (Modell) auf ihrem Fuß, steht oben auf der Mauer
			_crossbow_parts(root, Vector3.ZERO)
		"pitch_nose":
			# Holzgestell mit Eisenkessel, Ausguss nach vorn (+z), darunter glimmende Kohlen
			var log_c := Color(0.36, 0.24, 0.13)
			for x in [-0.35, 0.35]:
				for z in [-0.35, 0.35]:
					root.add_child(_part_mesh(Small.post(0.78, 0.055, x * 7.0 + z * 3.0), log_c, Vector3(x, 0, z)))
			for x in [-0.35, 0.35]:   # Balken, an denen der Kessel hängt
				var hold := _part_mesh(Small.rail(0.84, 0.075, x * 4.0), log_c.lightened(0.05), Vector3(x, 0.62, 0))
				hold.rotation.y = PI / 2
				root.add_child(hold)
			for i in 6:
				root.add_child(_part_box(Vector3(0.13, 0.05, 0.86), log_c.darkened(0.06 * (i % 3)), Vector3(-0.355 + i * 0.142, 0.11, 0)))
			root.add_child(_part_mesh(Small.lathe([[0.02, 0.0], [0.16, 0.03], [0.26, 0.12], [0.31, 0.25], [0.3, 0.36], [0.27, 0.42], [0.31, 0.45], [0.31, 0.47], [0.27, 0.47], [0.25, 0.4]], 18), Color(0.2, 0.2, 0.22), Vector3(0, 0.33, 0)))
			root.add_child(_part_cyl(0.262, 0.262, 0.02, Color(0.03, 0.025, 0.02), Vector3(0, 0.765, 0)))
			for x in [-0.32, 0.32]:   # Zapfen des Kessels
				root.add_child(_part_mesh(Small.ring(0.045, 0.02), Color(0.2, 0.2, 0.22), Vector3(x, 0.69, 0)))
			for q in [[Vector3(0.13, 0.02, 0.5), Vector3(0, 0.655, 0.45)], [Vector3(0.02, 0.07, 0.5), Vector3(-0.07, 0.685, 0.45)], [Vector3(0.02, 0.07, 0.5), Vector3(0.07, 0.685, 0.45)]]:   # Rinne
				var spout := _part_box(q[0], Color(0.2, 0.2, 0.22), q[1])
				spout.rotation.x = 0.35
				root.add_child(spout)
			for i in 9:   # glimmende Kohlen
				var lump := _part_box(Vector3(0.1, 0.07, 0.09), Color(0.1, 0.05, 0.04), Vector3(sin(i * 2.4) * 0.045 * sqrt(i) * 1.1, 0.19, cos(i * 2.4) * 0.045 * sqrt(i) * 1.1))
				lump.rotation = Vector3(i * 0.7, i * 1.3, i * 0.4)
				var hot: StandardMaterial3D = lump.material_override
				hot.emission_enabled = true
				hot.emission = Color(1.0, 0.24, 0.04)
				hot.emission_energy_multiplier = 0.12 + 0.2 * (i % 3)
				root.add_child(lump)
		"brazier":
			_brazier_parts(root, ghost)
		"torch":
			# Holzstab, Eisenring, Kopf aus umwickeltem Pechtuch, darauf eine echte Flamme
			root.add_child(_part_mesh(Small.lathe([[0.03, 0.0], [0.052, 0.06], [0.044, 0.3], [0.05, 0.55], [0.04, 0.8], [0.046, 1.12]], 9, 0.006, 0.09, 2.0), Color(0.33, 0.22, 0.12), Vector3.ZERO))
			root.add_child(_part_mesh(Small.lathe([[0.045, 0.0], [0.078, 0.02], [0.07, 0.05], [0.088, 0.075], [0.077, 0.105], [0.094, 0.13], [0.082, 0.16], [0.092, 0.19], [0.05, 0.215]], 11, 0.0, 0.08, 1.0), Color(0.21, 0.15, 0.1), Vector3(-0.004, 1.07, 0.011), Vector3.ONE, "soft"))
			for y in [1.1, 1.22]:   # Drahtringe um das Pechtuch
				root.add_child(_part_mesh(Small.ring(0.086, 0.014), Color(0.24, 0.23, 0.22), Vector3(-0.004, y, 0.011)))
			var fl := Node3D.new()
			fl.set_script(TorchFlame)
			fl.name = "Flame"
			fl.with_light = false
			fl.position = Vector3(0, 1.3, 0)
			root.add_child(fl)
		"campfire":
			var pit := Node3D.new()   # 2x2 Felder; alte Lagerfeuer bleiben klein (small_plot)
			var fk := 1.0 if small_plot else 1.95
			_model_parts(pit, "res://assets/models/campfire_player.glb")
			if not small_plot:   # Steinring 1,8 m breit
				var wide := 0.0
				for mi in pit.find_children("*", "MeshInstance3D", true, false):
					wide = maxf(wide, (mi.transform * mi.get_aabb()).size.x)
				fk = 1.8 / maxf(wide, 0.1)
			pit.scale = Vector3.ONE * fk
			root.add_child(pit)
			var fl := Node3D.new()
			fl.set_script(TorchFlame)
			fl.name = "Flame"
			fl.with_light = false
			fl.tongues = true
			fl.size = 1.25 if small_plot else 2.3
			fl.position = Vector3(0, 0.22 if small_plot else 0.42, 0)
			root.add_child(fl)
		"hut", "house", "big_house":   # Tür vorn (+Z)
			var hs := Node3D.new()
			hs.transform = HouseYard.xf(id, small_plot)
			root.add_child(hs)
			_model_parts(hs, "res://assets/models/%s.glb" % id)
			if not ghost and not small_plot:
				HouseYard.add_to(root, id)
	if ghost:
		ghost_mats(root)
	return root


## Durchscheinendes Vorschaumaterial für alle Teile (Farbe setzt tint_ghost).
var _ghost_white: ImageTexture


func ghost_mats(root: Node3D) -> void:
	if _ghost_white == null:
		var im := Image.create(4, 4, false, Image.FORMAT_RGB8)
		im.fill(Color.WHITE)
		_ghost_white = ImageTexture.create_from_image(im)
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()
		var src: Material = c.get_active_material(0) if c.mesh and c.mesh.get_surface_count() > 0 else null
		m.albedo_texture = _ghost_white   # immer mit Bild: so gibt es nur einen Shader, der einmal übersetzt wird
		if src is BaseMaterial3D and src.albedo_texture and not src.uv1_triplanar and c.mesh.get_surface_count() == 1:   # Balken, Dach und Tür bleiben erkennbar
			m.albedo_texture = src.albedo_texture
			m.uv1_scale = src.uv1_scale
		elif src is ShaderMaterial and src.get_shader_parameter("stone") is Texture2D:   # Stein- und Wehrmauer (wall_mesh.gd)
			m.albedo_texture = src.get_shader_parameter("stone")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.5
		m.roughness = 1.0
		m.emission_enabled = true   # auch nachts zu sehen
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS   # nur die Außenseite, keine Wände hinter Wänden
		c.material_override = m
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Teile eines Modells (GLB) direkt unter root hängen; eigene Materialkopien, damit Schaden sie abdunkeln kann.
const WallMesh := preload("res://scripts/wall_mesh.gd")
const WALL_TOP := 2.3   # Steinmauer/Wehrmauer: Krone auf Leiterhöhe (2 Felder + 0,3 m)


## Mauermodell (2 m) auf WALL_TOP strecken.
## Steinmauer-Modell: der gemauerte Teil ist nur 0,93 x 0,97 breit (die Abdeckplatte oben 1 x 1) – nebeneinander
## blieb ein Spalt. Unterhalb der Platte auf volle Feldbreite weiten (einmal je Netz, gemerkt).
var _flush_cache := {}


func _flush_wall_mesh(src: Mesh) -> Mesh:
	if _flush_cache.has(src):
		return _flush_cache[src]
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr: Array = src.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			if v[i].y < 1.6:   # Platte (1,6 .. 2,0) ist schon 1 breit
				v[i] = Vector3(v[i].x * 0.505 / 0.464, v[i].y, v[i].z * 0.505 / 0.483)
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, src.surface_get_material(s))
	_flush_cache[src] = out
	return out


## Mauerstück als einzelnes Modell (Rundturm und Mauerstufe schneiden es sich zurecht).
func wall_model() -> Node3D:
	var root := Node3D.new()
	_model_parts(root, "res://assets/models/stone_wall.glb")
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		mi.mesh = _flush_wall_mesh(mi.mesh)
	_stretch_wall(root)
	return root


func _stretch_wall(root: Node3D) -> void:
	for c in root.get_children():
		if c is Node3D:
			c.position.y *= WALL_TOP / 2.0
			c.scale.y *= WALL_TOP / 2.0


const CIRCLE_MODEL := "res://assets/models/Steinkreis_lod.glb"
# Steinmetz.glb ist jetzt die Figur des Steinmetz-Arbeiters: die Werkstatt braucht ein eigenes Modell
# (bis dahin die eingebaute Ersatzform)
## Pfeilmanufaktur: vereinfachte Fassung (_lod) bevorzugen, das Original hat 450 000 Dreiecke.
func _arrow_shop_model() -> String:
	const LOD := "res://assets/models/Pfeilmanufaktur_lod.glb"
	return LOD if ResourceLoader.exists(LOD) else "res://assets/models/Pfeilmanufaktur.glb"


const FARM_MODEL := "res://assets/models/Bauernhof_lod.glb"   # vereinfacht (Original 400 000 Dreiecke, tools/make_farm_spike.py)
const PROD_MODELS := {"sawmill": "res://assets/models/Sägewerk_lod.glb", "stonemason": "res://assets/models/Steinmetzhaus_lod.glb",   # vereinfacht (Original 320 000 Dreiecke)
	"charcoal_kiln": "res://assets/models/Köhlerei_lod.glb", "foundry": "res://assets/models/Gieserei_lod.glb"}   # ohne Bodenplatte (tools/cut_ground_plates.py)
const ANVIL_MODEL := "res://assets/models/Amboss_lod.glb"
const KILN_TOP := Vector3(-0.159, 0.41, -0.102)   # Rauchloch im Köhlerei-Modell (Modellkoordinaten)


## Köhlerei: Rauchsäule über dem Meiler. Sie qualmt nur, solange ein Köhler dort steht und arbeitet
## (geprüft an Beruf, Nähe und Stillstand, darum auch bei Mitspielern ohne eigene Nachricht).
func _kiln_smoke(root: Node3D, at: Vector3) -> void:
	var smoke := CPUParticles3D.new()
	smoke.name = "KilnSmoke"
	smoke.amount = 18
	smoke.lifetime = 5.0
	smoke.position = at
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	smoke.gravity = Vector3(0.12, 0.3, 0)
	smoke.initial_velocity_min = 0.35
	smoke.initial_velocity_max = 0.6
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.0
	var sm := QuadMesh.new()
	sm.size = Vector2(0.9, 0.9)
	var smat := StandardMaterial3D.new()   # weiche runde Flocken wie beim Lagerfeuer
	smat.albedo_texture = TorchFlame.soft_dot()
	smat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.vertex_color_use_as_albedo = true
	sm.material = smat
	smoke.mesh = sm
	Fx.smoky(smoke)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	grad.colors = PackedColorArray([Color(0.38, 0.36, 0.35, 0.0), Color(0.36, 0.35, 0.34, 0.4), Color(0.62, 0.62, 0.64, 0.0)])
	smoke.color_ramp = grad
	# läuft immer und schon fertig aufgestiegen (sonst schwarze Scheibe am Rauchloch, wie beim Lagerfeuer);
	# an und aus nur über die Deckkraft, weich überblendet
	smoke.preprocess = smoke.lifetime
	smat.albedo_color.a = 0.0
	smoke.visible = false
	smoke.set_meta("on", false)
	root.add_child(smoke)
	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(func():
		var here := smoke.global_position
		var on: bool = smoke.get_tree().get_nodes_in_group("workers").any(func(w):
			return w.job == "coal" and w.hp > 0 and Vector2(w.global_position.x - here.x, w.global_position.z - here.z).length() < 4.0 \
				and (w._p_speed < 0.4 if w.puppet else w.velocity.length() < 0.2))
		if on == smoke.get_meta("on"):
			return
		smoke.set_meta("on", on)
		smoke.visible = true
		var tw := smoke.create_tween()
		tw.tween_property(smat, "albedo_color:a", 1.0 if on else 0.0, 2.5)
		if not on:
			tw.tween_callback(func(): smoke.visible = smoke.get_meta("on")))
	smoke.add_child(tick)


## Modell auf eine Grundfläche einpassen: Breite/Tiefe füllen (Seitenverhältnis bleibt, höchstens 'size.y' hoch),
## mittig auf den Boden gestellt.
func _fit_model(root: Node3D, path: String, size: Vector3, keep := Vector2.ZERO) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	_model_parts(holder, path)
	var bb := AABB()
	var first := true
	for mi in holder.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var n: Node = mi
		while n != holder:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var b: AABB = t * mi.get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	if first:
		return
	var k := minf(minf(size.x / bb.size.x, size.z / bb.size.z), size.y / bb.size.y)
	var c := bb.get_center()
	if keep != Vector2.ZERO:   # Maße vor dem Wegschneiden der Bodenplatte: gleiche Größe, Mitte im Ursprung
		k = minf(minf(size.x / keep.x, size.z / keep.y), size.y / bb.size.y)
		c = Vector3.ZERO
	holder.scale = Vector3.ONE * k
	holder.position = Vector3(-c.x * k, -bb.position.y * k, -c.z * k)


## Verwittert ein Modell mit eigener Textur: Moos auf allem, was nach oben zeigt, und in den Fugen. holes: ab dieser Höhe fehlen Bretter.
static func mossy(root: Node3D, moss: float, tint := Color.WHITE, holes := 1000.0) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var src = mi.get_active_material(0)
		if not src is BaseMaterial3D or src.albedo_texture == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/mossy.gdshader")
		m.set_shader_parameter("tex", src.albedo_texture)
		m.set_shader_parameter("nor", src.normal_texture)
		m.set_shader_parameter("rm", src.roughness_texture)
		m.set_shader_parameter("moss_c", preload("res://assets/ground/moss_c.webp"))
		m.set_shader_parameter("moss_n", preload("res://assets/ground/moss_n.webp"))
		m.set_shader_parameter("moss", moss)
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("holes", holes)
		mi.material_override = m


func _model_parts(root: Node3D, path: String) -> void:
	var scene: Node3D = load(path).instantiate()
	var hd := scene.find_child("Head", true, false)
	var top: Node = hd.get_parent() if hd else scene   # Modelle ohne bewegliche Teile: alles übernehmen
	for n in scene.find_children("*", "", true, false):
		n.owner = null
	var moved := top.get_children()
	for c in moved:
		top.remove_child(c)
		root.add_child(c)
	scene.free()
	var meshes: Array = []
	for c in moved:   # nur die eben übernommenen Teile (Kästen daneben behalten ihre Farbe)
		if c is MeshInstance3D:
			meshes.append(c)
		meshes.append_array(c.find_children("*", "MeshInstance3D", true, false))
	for mi in meshes:
		var m = mi.mesh.surface_get_material(0)
		mi.material_override = m.duplicate() if m else StandardMaterial3D.new()
		mi.set_meta("base", Color.WHITE)


## Magietisch (assets/models/Magietisch.glb, ein Netz): Kristall wird herausgelöst und schwebt, leuchtet und
## sprüht Funken; die Kerzen an den Ecken brennen. Die Aufteilung wird einmal berechnet.
static var _mt := {}
const MT_SCALE := 0.74   # Modell ist 1,3 breit -> knapp ein Feld


func _magic_table_split() -> void:
	var src: Node3D = load("res://assets/models/Magietisch.glb").instantiate()
	var mi: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
	var am := mi.mesh as ArrayMesh
	var arr := am.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
	var body := PackedInt32Array()
	var crys := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var a := vs[idx[t]]
		var b := vs[idx[t + 1]]
		var c := vs[idx[t + 2]]
		if minf(a.y, minf(b.y, c.y)) > 0.48 and maxf(absf(a.x), maxf(absf(b.x), absf(c.x))) < 0.16 and maxf(absf(a.z), maxf(absf(b.z), absf(c.z))) < 0.16:
			crys.append_array([idx[t], idx[t + 1], idx[t + 2]])
		else:
			body.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var flames := {}   # Kerzendocht je Ecke: höchster Punkt außen
	for v in vs:
		if v.y > 0.3 and v.y < 0.5 and maxf(absf(v.x), absf(v.z)) > 0.35:
			var q := Vector2i(signi(int(signf(v.x))), signi(int(signf(v.z))))
			if not flames.has(q) or v.y > flames[q].y:
				flames[q] = v
	var mat := am.surface_get_material(0)
	for part in [["body", body], ["crystal", crys]]:
		var a2 := arr.duplicate()
		a2[Mesh.ARRAY_INDEX] = part[1]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
		m.surface_set_material(0, mat)
		_mt[part[0]] = m
	_mt.flames = flames.values()
	_mt.mat = mat
	src.free()


func _magic_table_parts(root: Node3D, ghost: bool) -> void:
	if _mt.is_empty():
		_magic_table_split()
	var lift := 0.951 * MT_SCALE   # Modellmitte liegt in halber Höhe
	var body := MeshInstance3D.new()
	body.mesh = _mt.body
	body.scale = Vector3.ONE * MT_SCALE
	body.position.y = lift
	body.material_override = _mt.mat.duplicate() if _mt.mat else StandardMaterial3D.new()
	body.set_meta("base", Color.WHITE)
	root.add_child(body)
	var cen := Vector3(0, 0.72, 0)   # Kristallmitte im Modell
	var holder := Node3D.new()   # schwebt und dreht sich (scripts/magic_crystal.gd)
	holder.position = Vector3(0, lift, 0) + cen * MT_SCALE
	root.add_child(holder)
	var crys := MeshInstance3D.new()
	crys.mesh = _mt.crystal
	crys.scale = Vector3.ONE * MT_SCALE
	crys.position = -cen * MT_SCALE
	var cm: StandardMaterial3D = (_mt.mat.duplicate() if _mt.mat is StandardMaterial3D else StandardMaterial3D.new())
	cm.emission_enabled = true
	cm.emission = Color(0.75, 0.45, 1.0)
	cm.emission_energy_multiplier = 1.2
	crys.material_override = cm
	crys.set_meta("base", Color.WHITE)
	holder.add_child(crys)
	if ghost:
		return
	holder.set_script(preload("res://scripts/magic_crystal.gd"))
	holder.set("mat", cm)
	# Schein um den Kristall (weiche violette Scheibe, immer zur Kamera)
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = gr
	var halo := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.1, 1.1)
	halo.mesh = qm
	var hm := StandardMaterial3D.new()
	hm.albedo_texture = gt
	hm.albedo_color = Color(0.7, 0.45, 1.0, 0.55)
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.no_depth_test = false
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(halo)
	holder.set("halo", hm)
	var light := OmniLight3D.new()
	light.light_color = Color(0.72, 0.45, 1.0)
	light.light_energy = 1.3
	light.omni_range = 4.0
	holder.add_child(light)
	holder.set("light", light)
	# Funken: kleine helle Punkte, die langsam um den Kristall aufsteigen
	root.add_child(_mt_particles(holder.position, 26, 2.6, Color(0.95, 0.85, 1.0), 0.025, 0.32, 0.0))
	# Schleier: violette Schwaden, die um den Kristall kreisen und nach oben ziehen
	root.add_child(_mt_particles(holder.position + Vector3(0, -0.25, 0), 34, 2.2, Color(0.7, 0.4, 1.0, 0.5), 0.07, 0.22, 2.5))
	for f in _mt.flames:   # Kerzenflammen
		var fp: Vector3 = f * MT_SCALE + Vector3(0, lift + 0.04, 0)
		var fl := _mesh_box(Vector3(0.022, 0.05, 0.022), _glow_mat(Color(1, 0.75, 0.35)), fp)
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fl)


func _mt_particles(at: Vector3, n: int, life: float, col: Color, size: float, radius: float, swirl: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = n
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING if swirl > 0.0 else CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius
	p.emission_ring_inner_radius = radius * 0.6
	p.emission_ring_height = 0.05
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.18
	p.gravity = Vector3(0, 0.12, 0)
	p.tangential_accel_min = swirl
	p.tangential_accel_max = swirl * 1.3
	p.radial_accel_min = -swirl * 0.25
	p.radial_accel_max = -swirl * 0.15
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(col, 0.0))
	ramp.add_point(0.25, col)
	ramp.set_color(ramp.get_point_count() - 1, Color(col, 0.0))
	p.color_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color.WHITE)
	gr.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = gr
	m.albedo_texture = gt
	qm.material = m
	p.mesh = qm
	return p


## Armbrust aus assets/models/crossbow.glb: Fuß starr, "Head" dreht und kippt beim Zielen;
## dazu der Bolzen ("Bolt") in der Führung oben auf dem Schaft.
func _crossbow_parts(root: Node3D, at: Vector3) -> void:
	var before := root.get_children()
	_model_parts(root, "res://assets/models/crossbow.glb")
	for c in root.get_children():
		if c not in before:
			c.position += at
	var bolt := _part_box(Vector3(0.04, 0.04, 0.6), Color(0.55, 0.55, 0.58), Vector3(0, 0.14, -0.2))
	bolt.name = "Bolt"
	root.get_node("Head").add_child(bolt)


## strain: Auslastung 0..1 – je näher an der Grenze, desto hellgrüner.
func tint_ghost(ghost: Node3D, ok: bool, loose := false, strain := 0.0) -> void:
	var c := Color(0.5, 1.0, 0.55, 0.8).lerp(Color(1.0, 1.0, 0.6, 0.85), clampf(strain, 0.0, 1.0)) if ok else Color(1, 0.3, 0.22, 0.7)
	if loose:
		c = Color(1, 0.66, 0.2, 0.75)   # lässt sich setzen, hat aber keinen Halt: stürzt gleich ein
	for m in ghost.find_children("*", "MeshInstance3D", true, false):
		if m.name != "DoorArrow":   # Türpfeil bleibt gelb
			m.material_override.albedo_color = Color(c, c.a * (1.8 if m.material_override.uv1_triplanar else 1.0))   # im Mauerbild steckt in der Deckkraft die Höhe
			m.material_override.emission = Color(c.r, c.g, c.b) * (0.34 if m.material_override.albedo_texture != _ghost_white else 0.12)


## Sägewerk 4 x 3 Felder, 2 m hoch: offener Schuppen mit Bretterboden und Pultdach, Sägetisch mit
## Kreissägeblatt und Stamm, Bretterstapel und Holzstämme am Rand.
## Köhlerei (4x4): rauchender Kohlenmeiler aus Erde, daneben ein Holzstapel und ein Pultdach für den Köhler.
func _kiln_parts(root: Node3D, col: Color) -> void:
	var earth := Color(0.3, 0.24, 0.18)
	root.add_child(_part_box(Vector3(3.8, 0.08, 3.8), col.darkened(0.2), Vector3(0, 0.04, 0)))
	for i in 5:   # Meiler: gestapelte, nach oben schmaler werdende Erdringe
		var r := 1.25 - i * 0.24
		var c := _part_cyl(r - 0.12, r, 0.36, earth.darkened(0.06 * (i % 2)), Vector3(-0.4, 0.26 + i * 0.34, -0.3))
		c.mesh.radial_segments = 10
		root.add_child(c)
	root.add_child(_part_cyl(0.12, 0.16, 0.3, Color(0.12, 0.1, 0.09), Vector3(-0.4, 1.95, -0.3)))   # Rauchloch
	var wood := Color(0.45, 0.3, 0.15)
	for row in 3:   # Holzstapel
		for j in 4 - row:
			var lg := _part_cyl(0.13, 0.13, 1.3, wood.lightened(0.05 * ((row + j) % 2)), Vector3(1.35, 0.15 + row * 0.24, -1.2 + j * 0.27 + row * 0.13))
			lg.rotation.z = PI / 2
			lg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(lg)
	for p in [Vector3(0.75, 0, 0.9), Vector3(1.75, 0, 0.9), Vector3(0.75, 0, 1.7), Vector3(1.75, 0, 1.7)]:   # Pultdach
		root.add_child(_part_box(Vector3(0.12, 2.0 if p.z < 1.0 else 1.5, 0.12), wood.darkened(0.2), p + Vector3(0, 1.0 if p.z < 1.0 else 0.75, 0)))
	var roof := _part_box(Vector3(1.3, 0.08, 1.1), Color(0.5, 0.42, 0.28), Vector3(1.25, 1.78, 1.3))
	roof.rotation.x = -0.45
	root.add_child(roof)


## Gießerei (5x4): gemauerter Schmelzofen mit hohem Schlot und Glut, offener Gussplatz mit Formen.
func _foundry_parts(root: Node3D, col: Color) -> void:
	var brick := Color(0.55, 0.36, 0.28)
	var stone := col
	root.add_child(_part_box(Vector3(4.8, 0.12, 3.8), stone.darkened(0.25), Vector3(0, 0.06, 0)))
	root.add_child(_part_box(Vector3(1.8, 1.8, 1.8), brick, Vector3(-1.3, 1.0, -0.8)))   # Ofen
	root.add_child(_part_box(Vector3(0.9, 0.7, 0.12), Color(1.0, 0.45, 0.1), Vector3(-1.3, 0.55, 0.12)))   # Glut im Ofenloch
	root.add_child(_part_cyl(0.42, 0.55, 2.6, brick.darkened(0.15), Vector3(-1.3, 3.2, -0.8)))   # Schlot
	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.5, 0.2)
	glow.light_energy = 1.2
	glow.omni_range = 4.0
	glow.position = Vector3(-1.3, 0.7, 0.6)
	root.add_child(glow)
	for p in [Vector3(0.3, 0, -1.6), Vector3(2.2, 0, -1.6), Vector3(0.3, 0, 1.6), Vector3(2.2, 0, 1.6)]:   # Dach über dem Gussplatz
		root.add_child(_part_box(Vector3(0.18, 2.6, 0.18), Color(0.42, 0.29, 0.16), p + Vector3(0, 1.3, 0)))
	root.add_child(_part_box(Vector3(2.4, 0.12, 3.6), Color(0.38, 0.36, 0.36), Vector3(1.25, 2.66, 0)))
	for i in 3:   # Gussformen mit Barren
		root.add_child(_part_box(Vector3(0.6, 0.16, 0.35), Color(0.25, 0.24, 0.24), Vector3(1.25, 0.2, -0.9 + i * 0.9)))
		root.add_child(_part_box(Vector3(0.45, 0.06, 0.22), [Color(0.6, 0.6, 0.65), Color(0.78, 0.48, 0.25), Color(0.85, 0.85, 0.9)][i], Vector3(1.25, 0.3, -0.9 + i * 0.9)))
	root.add_child(_part_box(Vector3(0.7, 0.5, 0.7), Color(0.3, 0.3, 0.32), Vector3(0.2, 0.37, 1.2)))   # Amboss-Block


func _sawmill_parts(root: Node3D, col: Color) -> void:
	var dark := col.darkened(0.3)
	var bark := Color(0.42, 0.29, 0.16)
	var cut := Color(0.84, 0.68, 0.45)
	root.add_child(_part_box(Vector3(3.9, 0.1, 2.9), col.darkened(0.15), Vector3(0, 0.05, 0)))
	for i in 7:   # Bretterfugen
		root.add_child(_part_box(Vector3(0.03, 0.11, 2.9), dark, Vector3(-1.65 + i * 0.55, 0.055, 0)))
	for px in [-1.85, 1.85]:
		root.add_child(_part_box(Vector3(0.16, 2.0, 0.16), dark, Vector3(px, 1.0, -1.35)))
		root.add_child(_part_box(Vector3(0.16, 1.7, 0.16), dark, Vector3(px, 0.85, 1.35)))
	var roof := _part_box(Vector3(4.15, 0.08, 3.25), col.darkened(0.05), Vector3(0, 1.9, 0))
	roof.rotation.x = 0.1   # Pultdach: hinten höher
	root.add_child(roof)
	for i in 6:
		var rb := _part_box(Vector3(0.05, 0.1, 3.25), dark, Vector3(-1.75 + i * 0.7, 1.95, 0))
		rb.rotation.x = 0.1
		root.add_child(rb)
	# Sägetisch
	root.add_child(_part_box(Vector3(2.6, 0.1, 0.75), col.lightened(0.05), Vector3(-0.2, 0.8, 0.1)))
	for lx in [-1.35, 0.95]:
		for lz in [-0.2, 0.4]:
			root.add_child(_part_box(Vector3(0.1, 0.75, 0.1), dark, Vector3(lx, 0.42, lz)))
	var blade := _part_cyl(0.36, 0.36, 0.03, Color(0.72, 0.74, 0.78), Vector3(0.35, 0.92, 0.1))
	blade.rotation.x = PI / 2
	root.add_child(blade)
	root.add_child(_part_cyl(0.07, 0.07, 0.1, Color(0.25, 0.25, 0.27), Vector3(0.35, 0.92, 0.1)))
	var lg := _part_cyl(0.18, 0.18, 1.2, bark, Vector3(-0.75, 1.03, 0.1))
	lg.rotation.z = PI / 2
	root.add_child(lg)
	var end := _part_cyl(0.17, 0.17, 0.02, cut, Vector3(-0.14, 1.03, 0.1))
	end.rotation.z = PI / 2
	root.add_child(end)
	# Bretterstapel vorn rechts
	for i in 6:
		root.add_child(_part_box(Vector3(1.3, 0.05, 0.28), cut.darkened(0.06 * (i % 2)), Vector3(1.15, 0.13 + i * 0.055, 0.95 - (i % 2) * 0.02)))
		root.add_child(_part_box(Vector3(1.3, 0.05, 0.28), cut.darkened(0.04 * ((i + 1) % 2)), Vector3(1.15, 0.13 + i * 0.055, 0.62)))
	# Stämme hinten
	for i in 3:
		var t := _part_cyl(0.17, 0.17, 1.6, bark, Vector3(-0.9 + (i % 2) * 0.17, 0.27 + (i / 2) * 0.29, -1.05 + (i % 2) * 0.34 - (i / 2) * 0.17))
		t.rotation.z = PI / 2
		root.add_child(t)
	root.add_child(_part_box(Vector3(0.05, 0.3, 0.05), Color(0.6, 0.6, 0.62), Vector3(1.3, 1.15, -1.3)))   # Säge an der Wand
	root.add_child(_part_box(Vector3(0.7, 0.12, 0.02), Color(0.72, 0.74, 0.78), Vector3(1.3, 1.0, -1.3)))


## Steinmetz 3 x 3 Felder, 2 m hoch: Steinplattenboden, Pultdach auf vier Pfosten, großer Arbeitsstein mit
## halb behauenem Block, Hammer und Meißel, Haufen roher Steine und ein sauberer Stapel Steinblöcke.
func _stonemason_parts(root: Node3D, col: Color) -> void:
	var wood := Color(0.42, 0.29, 0.15)
	var stone := Color(0.66, 0.63, 0.58)   # warmes Grau (unter dem Dach sonst bläulich)
	for ix in 3:
		for iz in 3:
			root.add_child(_part_box(Vector3(0.95, 0.1, 0.95), stone.darkened(0.08 + 0.05 * ((ix + iz) % 2)), Vector3(-1.0 + ix, 0.05, -1.0 + iz)))
	for px in [-1.35, 1.35]:
		root.add_child(_part_box(Vector3(0.15, 2.0, 0.15), wood, Vector3(px, 1.0, -1.35)))
		root.add_child(_part_box(Vector3(0.15, 1.7, 0.15), wood, Vector3(px, 0.85, 1.35)))
	var roof := _part_box(Vector3(3.1, 0.08, 3.2), wood.lightened(0.08), Vector3(0, 1.9, 0))
	roof.rotation.x = 0.1
	root.add_child(roof)
	# Arbeitsstein mit Werkstück
	root.add_child(_part_box(Vector3(0.95, 0.75, 0.75), stone.darkened(0.15), Vector3(0, 0.47, 0.1)))
	root.add_child(_part_box(Vector3(0.45, 0.3, 0.4), stone.lightened(0.12), Vector3(0.05, 1.0, 0.1)))
	root.add_child(_part_box(Vector3(0.22, 0.14, 0.4), stone.lightened(0.05), Vector3(-0.28, 0.92, 0.1)))   # abgeschlagene Kante
	var ch := _part_box(Vector3(0.03, 0.03, 0.26), Color(0.7, 0.72, 0.75), Vector3(0.38, 0.88, 0.32))   # Meißel
	ch.rotation.y = 0.5
	root.add_child(ch)
	var mh := _part_box(Vector3(0.04, 0.04, 0.32), wood.lightened(0.2), Vector3(-0.3, 0.87, 0.42))   # Hammer
	mh.rotation.y = -0.4
	root.add_child(mh)
	root.add_child(_part_box(Vector3(0.18, 0.1, 0.1), Color(0.35, 0.35, 0.37), Vector3(-0.37, 0.88, 0.56)))
	# rohe Steine hinten links
	for i in 5:
		var r := _part_box(Vector3(0.38, 0.28, 0.34) * (1.0 - i * 0.08), stone.darkened(0.2 + 0.04 * i), Vector3(-0.9 + (i % 3) * 0.35, 0.24 + (i / 3) * 0.24, -0.95 + (i % 2) * 0.2))
		r.rotation.y = i * 0.7
		root.add_child(r)
	# gestapelte Steinblöcke vorn rechts
	for y in 3:
		for i in 3 - y:
			root.add_child(_part_box(Vector3(0.36, 0.22, 0.26), stone.lightened(0.15 - 0.03 * i), Vector3(0.75 + i * 0.38 + y * 0.19, 0.22 + y * 0.23, 0.95)))
	for i in 2:
		root.add_child(_part_box(Vector3(0.36, 0.22, 0.26), stone.lightened(0.1), Vector3(0.95 + i * 0.38, 0.22, 0.65)))


## Provisorischer Bauernhof (5 x 4 Felder): Scheune links, Pferch rechts, vorne Heuballen und Wassertrog.
func _farm_parts(root: Node3D) -> void:
	var red := Color(0.55, 0.19, 0.12)
	var wood := Color(0.42, 0.28, 0.16)
	var roof := Color(0.32, 0.22, 0.15)
	var white := Color(0.9, 0.87, 0.8)
	var bx := -0.55   # Mitte der Scheune (x)
	root.add_child(_part_box(Vector3(3.5, 0.3, 2.9), Color(0.5, 0.5, 0.48), Vector3(bx, 0.15, -0.35)))   # Steinsockel
	root.add_child(_part_box(Vector3(3.4, 1.9, 2.8), red, Vector3(bx, 1.25, -0.35)))   # Wände
	var gable := MeshInstance3D.new()   # Giebel: Dreieck unter dem Dach
	var pm := PrismMesh.new()
	pm.size = Vector3(2.8, 1.05, 3.4)
	gable.mesh = pm
	gable.rotation.y = PI / 2
	gable.position = Vector3(bx, 2.72, -0.35)
	_part_mat(gable, red)
	root.add_child(gable)
	for s in [-1, 1]:   # Dachflächen, First entlang x
		var rp := _part_box(Vector3(3.8, 0.12, 1.95), roof, Vector3(bx, 2.75, -0.35 + s * 0.78))
		rp.rotation.x = s * 0.64
		root.add_child(rp)
	root.add_child(_part_box(Vector3(3.9, 0.14, 0.18), roof.darkened(0.2), Vector3(bx, 3.3, -0.35)))   # First
	root.add_child(_part_box(Vector3(1.3, 1.55, 0.06), wood, Vector3(bx, 1.07, 1.07)))   # Scheunentor
	for d in [-1, 1]:   # weißes Kreuz im Tor
		var cr := _part_box(Vector3(0.08, 1.9, 0.02), white, Vector3(bx, 1.07, 1.11))
		cr.rotation.z = d * 0.68
		root.add_child(cr)
	for e in [[Vector3(1.46, 0.08, 0.03), Vector3(bx, 1.86, 1.1)], [Vector3(0.08, 1.6, 0.03), Vector3(bx - 0.69, 1.07, 1.1)], [Vector3(0.08, 1.6, 0.03), Vector3(bx + 0.69, 1.07, 1.1)]]:
		root.add_child(_part_box(e[0], white, e[1]))   # Torrahmen
	root.add_child(_part_box(Vector3(0.55, 0.45, 0.05), Color(0.12, 0.09, 0.06), Vector3(bx, 2.55, 1.08)))   # Heuluke
	root.add_child(_part_box(Vector3(0.5, 0.12, 0.3), Color(0.85, 0.72, 0.35), Vector3(bx, 2.36, 1.15)))      # Heu schaut heraus
	# Pferch rechts: Pfosten und zwei Latten
	var px0 := 1.45
	var px1 := 2.4
	for p in [Vector2(px0, -1.8), Vector2(px1, -1.8), Vector2(px1, 0.0), Vector2(px1, 1.8), Vector2(px0, 1.8)]:
		root.add_child(_part_box(Vector3(0.1, 0.9, 0.1), wood, Vector3(p.x, 0.45, p.y)))
	for h in [0.35, 0.72]:
		root.add_child(_part_box(Vector3(px1 - px0, 0.06, 0.05), wood.lightened(0.1), Vector3((px0 + px1) * 0.5, h, -1.8)))
		root.add_child(_part_box(Vector3(px1 - px0, 0.06, 0.05), wood.lightened(0.1), Vector3((px0 + px1) * 0.5, h, 1.8)))
		root.add_child(_part_box(Vector3(0.05, 0.06, 3.6), wood.lightened(0.1), Vector3(px1, h, 0.0)))
	# vorne: Heuballen und Wassertrog
	for k in 2:
		var hb := _part_cyl(0.28, 0.28, 0.6, Color(0.85, 0.72, 0.35), Vector3(-2.1 + k * 0.5, 0.28, 1.55))
		hb.rotation.z = PI / 2
		root.add_child(hb)
	root.add_child(_part_box(Vector3(0.9, 0.35, 0.4), wood, Vector3(1.0, 0.18, 1.55)))
	root.add_child(_part_box(Vector3(0.8, 0.04, 0.3), Color(0.25, 0.4, 0.55), Vector3(1.0, 0.34, 1.55)))   # Wasser


## Feuerschale wie auf alten Burgmauern: drei gespreizte Eisenbeine, Korb aus Bügeln und Reifen, darin eine Schale mit Pech.
## "Pitch" steigt mit dem Füllstand, "Flame" brennt, solange Pech drin ist (structure.gd _update_brazier).
func _brazier_parts(root: Node3D, ghost: bool) -> void:
	var iron := Color(0.13, 0.125, 0.13)
	var bar := func(a: Vector3, b: Vector3, r: float) -> void:
		var m := _part_cyl(r, r, a.distance_to(b), iron, (a + b) / 2.0)
		m.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
		root.add_child(m)
	var ring := func(y: float, r: float, w: float) -> void:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r - w
		tm.outer_radius = r + w
		tm.rings = 20
		tm.ring_segments = 6
		mi.mesh = tm
		mi.position.y = y
		_part_mat(mi, iron)
		root.add_child(mi)
	for i in 3:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0 + 0.4)
		bar.call(d * 0.3, d * 0.12 + Vector3.UP * 0.45, 0.02)
		bar.call(d * 0.12 + Vector3.UP * 0.45, d * 0.2 + Vector3.UP * 0.7, 0.02)
		root.add_child(_part_box(Vector3(0.09, 0.02, 0.09), iron, d * 0.31 + Vector3.UP * 0.01))
	ring.call(0.45, 0.125, 0.014)
	var bowl := _part_cyl(0.24, 0.13, 0.16, iron.lightened(0.04), Vector3(0, 0.74, 0))
	(bowl.mesh as CylinderMesh).radial_segments = 18
	(bowl.mesh as CylinderMesh).cap_top = false
	root.add_child(bowl)
	var inner := bowl.duplicate() as MeshInstance3D   # Innenseite der Schale
	inner.mesh = bowl.mesh.duplicate()
	(inner.mesh as CylinderMesh).flip_faces = true
	root.add_child(inner)
	for i in 9:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 9.0)
		bar.call(d * 0.24 + Vector3.UP * 0.8, d * 0.3 + Vector3.UP * 1.0, 0.012)
		bar.call(d * 0.3 + Vector3.UP * 1.0, d * 0.315 + Vector3.UP * 1.08, 0.01)
	ring.call(0.82, 0.245, 0.016)
	ring.call(1.0, 0.3, 0.018)
	var pitch := _part_cyl(0.235, 0.2, 0.05, Color(0.035, 0.028, 0.022), Vector3(0, 0.72, 0))
	(pitch.mesh as CylinderMesh).radial_segments = 18
	pitch.name = "Pitch"
	root.add_child(pitch)
	if ghost:
		pitch.visible = false
		return
	var fl := Node3D.new()
	fl.set_script(TorchFlame)
	fl.name = "Flame"
	fl.tongues = true
	fl.size = 1.5
	fl.light_range = 9.0
	fl.light_energy = 1.8
	fl.position = Vector3(0, 0.84, 0)
	root.add_child(fl)


## Großes Steintor: 3 Felder breit, 3 hoch. Zwei Pfeiler und ein Sturz aus Mauerwerk, darüber Zinnen;
## zwei Holzflügel (Door, Door2) schwingen für Freunde nach außen auf (structure.gd _update_door).
const SG_W := 3.0
const SG_OPEN := 2.3   # lichte Weite
const SG_H := 2.6      # lichte Höhe
const SG_TOP := 3.3    # Krone (eine Lage höher als die Mauern)


func _stone_gate_parts(root: Node3D, col: Color) -> void:
	var post := (SG_W - SG_OPEN) / 2.0
	for part in [[-(SG_W - post) / 2.0, 0.0, post, SG_TOP], [(SG_W - post) / 2.0, 0.0, post, SG_TOP], [0.0, SG_H, SG_OPEN, SG_TOP - SG_H]]:
		var n := Node3D.new()
		n.add_child(WallMesh.instance())
		n.add_child(WallMesh.cap_instance())
		n.position = Vector3(part[0], part[1], 0)
		n.scale = Vector3(part[2], part[3] / WALL_TOP, 1.0)
		root.add_child(n)
	for x in [-1.0, 0.0, 1.0]:
		var m := WallMesh.merlon_instance()
		m.position = Vector3(x, SG_TOP, 0)
		root.add_child(m)
	var wood := Color(0.5, 0.34, 0.17)
	var iron := Color(0.22, 0.22, 0.24)
	var half := SG_OPEN / 2.0
	for k in 2:
		var door := Node3D.new()
		door.name = "Door" if k == 0 else "Door2"
		var sx := 1.0 if k == 0 else -1.0   # Flügel reicht von der Angel zur Mitte
		door.position = Vector3(-sx * half, 0, 0)
		for i in 5:   # Bohlen: verschieden dick, unten ausgefranst
			var cut := 0.04 * fposmod(i * 0.37 + k * 0.5, 1.0)
			door.add_child(_part_box(Vector3(half / 5.0 - 0.012, SG_H - 0.06 - cut, 0.1 + 0.03 * fposmod(i * 0.61, 1.0)),
				wood.darkened(0.2 * fposmod(i * 0.43 + k * 0.27, 1.0)), Vector3(sx * (i + 0.5) * half / 5.0, (SG_H - 0.06 + cut) / 2.0, 0)))
		for y in [0.4, 1.3, 2.2]:   # geschmiedete Bänder: an der Angel breit, zur Mitte eine Spitze; Nägel auf jeder Bohle
			door.add_child(_part_box(Vector3(half * 0.55, 0.13, 0.165), iron, Vector3(sx * half * 0.275, y, 0)))
			door.add_child(_part_box(Vector3(half * 0.3, 0.08, 0.16), iron, Vector3(sx * half * 0.7, y, 0)))
			var tip := _part_box(Vector3(0.11, 0.11, 0.155), iron, Vector3(sx * half * 0.86, y, 0))
			tip.rotation.z = PI / 4.0
			door.add_child(tip)
			door.add_child(_part_cyl(0.075, 0.075, 0.2, iron.lightened(0.05), Vector3(sx * 0.03, y, 0)))   # Angel
			for i in 4:
				var nail := _part_cyl(0.028, 0.028, 0.2, iron.lightened(0.12), Vector3(sx * (i + 0.5) * half / 5.0, y, 0))
				nail.rotation.x = PI / 2.0
				door.add_child(nail)
		for z in [-0.1, 0.1]:   # Zugring mit Platte auf beiden Seiten
			var plate := _part_cyl(0.075, 0.075, 0.03, iron, Vector3(sx * (half - 0.14), 1.62, z * 0.75))
			plate.rotation.x = PI / 2.0
			door.add_child(plate)
			var rm := _part_mesh(Small.ring(0.078, 0.013), iron.lightened(0.1), Vector3(sx * (half - 0.14), 1.54, z * 1.05))
			rm.rotation.x = PI / 2.0
			door.add_child(rm)
		root.add_child(door)


## Hitbox für Pfeiler und Sturz: hält auch Spieler und Arbeiter auf, die Durchfahrt nicht.
func _stone_gate_frame() -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = "Frame"
	var post := (SG_W - SG_OPEN) / 2.0
	for part in [[-(SG_W - post) / 2.0, SG_TOP / 2.0, post, SG_TOP], [(SG_W - post) / 2.0, SG_TOP / 2.0, post, SG_TOP], [0.0, (SG_TOP + SG_H) / 2.0, SG_OPEN, SG_TOP - SG_H]]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(part[2], part[3], 0.9)
		cs.shape = box
		cs.position = Vector3(part[0], part[1], 0)
		b.add_child(cs)
	return b


const Parts := preload("res://scripts/parts.gd")
const Small := preload("res://scripts/small_look.gd")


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
	cm.radial_segments = 8 if maxf(top, bottom) < 0.05 else 12
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	_part_mat(mi, col)
	return mi


## Bauteil mit eigener Form (small_look.gd); kind erzwingt die Oberfläche ("soft" = Stoff).
func _part_mesh(mesh: Mesh, col: Color, pos: Vector3, size := Vector3.ONE, kind := "?") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.scale = size
	mi.set_meta("base", Parts.dress(mi, col, kind))
	return mi


func _part_mat(mi: MeshInstance3D, col: Color) -> void:
	mi.set_meta("base", Parts.dress(mi, col))


## rot: Drehung in 90°-Schritten (R-Taste), -1 = automatisch quer zum Spieler.
## perks: Forschungs-Bits des Erbauers (Game.PERK_BITS, -1 = eigene), by: sein Name (für spätere Forschung).
func place_structure(id: String, cell: Vector3i, rot := -1, perks := -1, by := "") -> void:
	if id in Game.HOUSE_BEDS and rot < 0 and player:   # Tür zeigt zum Bauenden
		var dh: Vector3 = player.global_position - structure_center(id, cell)
		rot = posmod(roundi(atan2(dh.x, dh.z) / (PI / 2)), 4)
	small_plot = (id in Game.HOUSE_BEDS or id == "campfire") and rot >= 4   # alte Lagerfeuer bleiben ein Feld groß
	if perks < 0:
		perks = Game.my_perks()
		by = Net.my_name if Net.active else ""
	net_send("place", [id, cell, rot, perks, by])
	if id in Game.HOUSE_BEDS or id in WALLS:
		_paths_dirty = true   # Hauswege neu legen (um Mauern herum, durch Tore)
	var bp: Dictionary = Game.BLUEPRINTS[id]
	var s = StaticBody3D.new()
	s.set_script(BallistaScript if id in BallistaScript.WEAPONS else StructureScript)
	s.id = id
	var foreign: bool = rivals != null and rivals.building   # ein fremdes Lager baut (rival.gd)
	if foreign:
		s.set_meta("rival_at", rivals.origin)
	s.set_meta("rp", perks)   # Forschung des Erbauers: Mauerwerk, Gehärtetes Holz, Spitze Bolzen
	s.set_meta("by", by)
	var hp_mult := 1.2 if perks & Game.PERK_BITS.masonry and bp.cost.get("stone", 0) > bp.cost.get("wood", 0) else 1.0
	if perks & Game.PERK_BITS.hardened_wood and wooden(id):
		hp_mult = 1.15
	if foreign and id in Game.HOUSE_BEDS:   # Überfälle bleiben so schwer wie bisher
		hp_mult = HouseYard.OLD_HP[id] / bp.hp
	s.hp = bp.hp * hp_mult
	s.max_hp = bp.hp * hp_mult
	s.position = structure_center(id, cell)
	if small_plot and id == "campfire":
		s.set_meta("small", true)
	var beam := beam_info(cell, rot) if id == "beam" else {}
	var lift: float = beam.lift if id == "beam" else top_lift(cell + Vector3i.DOWN)
	if lift != 0.0:
		s.set_meta("lift", lift)   # Mauerkrone liegt 0,3 m über dem Raster, alles darauf auch
	s.position.y += lift
	if id in FOLLOW and cell.y == h_at(cell.x, cell.z):
		s.position.y += wall_off(cell)
	var step := step_info(cell, rot) if id == "wall_step" else {}
	if id == "wall_step":
		s.set_meta("step", rot)
	if id == "bracket":
		lift = bracket_lift(cell, rot)
		s.set_meta("lift", lift)
		s.set_meta("bracket", rot)
		s.position.y = cell.y + 1.0 + lift
	if id == "beam":
		s.position = beam.pos
		s.set_meta("beam", rot)
	var hb: Dictionary = high.info(id, cell, rot) if high.handles(id, rot) else {}
	if not hb.is_empty():
		s.position = hb.pos
		s.set_meta("hb", rot)
	if id == "spikes" and cell.y == h_at(cell.x, cell.z):
		s.position.y = ground_y(cell.x + 0.5, cell.z + 0.5) - 0.05   # auf dem glatten Hang
	if id in ["path", "fence"]:
		s.position.y = ground_y(cell.x + 0.5, cell.z + 0.5) - 0.02   # auf dem glatten Hang
	var vis: Node3D
	match id:
		"beam": vis = beam_visual(beam.len, beam.yaw)
		"wall_step": vis = step_visual(step.h, step.len)
		_: vis = make_visual(id) if hb.is_empty() else high.visual(id, hb, rot)
	for c in vis.get_children():
		vis.remove_child(c)
		s.add_child(c)
	vis.free()
	if id == "bridge":   # quer über den Bach, Modell und Kollision passend lang
		var span := bridge_span(cell)
		if span.is_empty():
			span = bridge_span(cell, true)
		if not span.is_empty():
			s.position = span.pos
			s.set_meta("bridge_rot", span.rot)
			s.set_meta("bridge_tilt", span.tilt)
			s.add_child(bridge_visual(span.len, s))
			_bridge_posts(s, span)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	match id:
		"bridge":
			box.size = Vector3(0.3, 0.3, 0.3)
			cs.disabled = true   # Kollision kommt vom Modell
		"beam":
			box.size = Vector3(beam.len, 0.25, 0.9)
			s.collision_layer = BEAM_LAYER   # begehbar erst mit Boden (platform) darauf
		"bracket":
			box.size = Vector3(1.0, 0.25, 0.9)
			s.collision_layer = BEAM_LAYER
		"palisade":
			box.size = Vector3(1, 2, 0.5)
		"stone_wall":
			box.size = Vector3(1, WALL_TOP, 1)
		"personal_chest":
			box.size = Vector3(0.98, 0.72, 0.7)
		"storage":
			box.size = Vector3(1, 1.4, 1)
		"gate":
			box.size = Vector3(1, 2.1, 0.4)
			s.collision_layer = 8   # nur Gegner prallen ab, Spieler und Arbeiter gehen durch
		"stone_gate":
			box.size = Vector3(SG_W, SG_TOP, 0.9)
			s.collision_layer = 8   # Durchgang: nur Gegner prallen ab
			s.add_child(_stone_gate_frame())   # Pfeiler und Sturz halten jeden auf
		"drawbridge":
			box.size = Vector3(3, 3.4, 1)
		"windmill", "watermill", "smokehouse", "beehives":
			box.size = Vector3(BIG[id] - 1.0, 2.4, BIG[id] - 1.0)
		"ballista", "catapult", "cannon":
			box.size = Vector3(1.0, 1.1, 1.0)
		"crossbow_tower", "archer_tower":
			box.size = Vector3(1.0, 2.28, 1.0)
		"rampart":
			box.size = Vector3(1, WALL_TOP, 1)
		"storage":
			box.size = Vector3(2, 0.3, 2)
		"ammo_depot":
			box.size = Vector3(2, 0.3, 2)   # wie das Werkstofflager
		"ammo_box":
			box.size = Vector3(0.75, 0.4, 0.56)
		"pitch_bucket":
			box.size = Vector3(0.6, 0.55, 0.6)
		"food_storage":
			box.size = Vector3(2, 0.3, 2)
		"well":
			box.size = Vector3(2, 1.9, 2)
		"market_post":
			box.size = Vector3(0.6, 3.6, 0.6)
		"worker_stall", "resource_stall", "arms_stall":
			box.size = Vector3(2.4, 1.9, 1.65)
		"water_barrel":
			box.size = Vector3(0.7, 0.9, 0.7)
		"watchtower":
			box.size = Vector3(1, 3.0, 1)
		"oven":
			box.size = Vector3(1, 1.3, 1)
		"forge":
			box.size = Vector3(1, 0.95, 1)
		"anvil":
			box.size = Vector3(1, 0.9, 1)
		"research_table":
			box.size = Vector3(1, 0.9, 1)
		"altar":
			box.size = Vector3(1, 1.0, 1)
		"magic_table":
			box.size = Vector3(0.95, 1.0, 0.95)
		"hut", "house", "big_house":
			var bn := side(id) - 0.08
			box.size = Vector3(bn, 3.2, bn) if small_plot else HouseYard.BOX[id]
			if small_plot:
				s.set_meta("small", true)
			else:   # Haus steht hinten auf dem Grundstück, der Garten bleibt begehbar
				cs.position = HouseYard.PLACE[id]
		"farmhouse", "sawmill", "stonemason", "arrow_workshop", "charcoal_kiln", "foundry", "stable":
			box.size = Vector3(RECT[id].x - 0.1, PROD_H[id] - 0.4, RECT[id].y - 0.1)
		"ladder":
			box.size = Vector3(0.9, 1.0, 0.25)
			s.collision_layer = 2   # man geht hindurch; klettern übernimmt der Spieler selbst
		"pitch_nose":
			box.size = Vector3(0.9, 0.8, 0.9)
		"wall_crossbow":
			box.size = Vector3(0.35, 0.7, 0.35)
			s.collision_layer = 2   # Schütze steht direkt dahinter
		"campfire":
			box.size = Vector3(0.8, 0.45, 0.8) if small_plot else Vector3(1.6, 0.7, 1.6)
		"brazier":
			box.size = Vector3(0.6, 1.1, 0.6)
			s.collision_layer = 2   # steht auf schmalen Wehrgängen nicht im Weg
		"pit_trap":
			box.size = Vector3(2.1, 0.1, 2.1)
			cs.position.y = -0.04
		"net_trap":
			box.size = Vector3(1.8, 0.14, 1.8)
		"log_trap":
			box.size = Vector3(2.5, 1.7, 1.1)
		"spikes", "torch":
			box.size = Vector3(0.9, 0.8, 0.9)
			s.collision_layer = 2   # nicht im Weg, aber abreißbar
		"path":
			box.size = Vector3(0.98, 0.12, 0.98)
			s.collision_layer = 2   # man läuft darüber, abreißbar
		"fence":
			box.size = Vector3(1.0, 2.2, 1.0)   # so hoch, dass kein Schaf drüberspringt
			s.collision_layer = FENCE_LAYER   # nur Tiere stoßen dagegen, Menschen steigen drüber
		_:
			box.size = Vector3.ONE
	cs.shape = box
	cs.position.y = box.size.y / 2 if not id in SPAN else -0.135
	if id == "wall_step":   # Keil: unten bündig mit der eigenen Krone, oben mit der höheren Mauer
		var wedge := ConvexPolygonShape3D.new()
		var sl: float = step.len / 2.0
		wedge.points = PackedVector3Array([Vector3(-sl, 0, -0.5), Vector3(-sl, 0, 0.5), Vector3(sl, 0, -0.5), Vector3(sl, 0, 0.5), Vector3(sl, step.h, -0.5), Vector3(sl, step.h, 0.5)])
		cs.shape = wedge
		cs.position.y = 0.0
	if not hb.is_empty():
		cs.shape = hb.shapes[0][0]
		cs.transform = hb.shapes[0][1]
		for e in hb.shapes.slice(1):
			var more := CollisionShape3D.new()
			more.shape = e[0]
			more.transform = e[1]
			s.add_child(more)
		s.collision_layer = hb.get("layer", 1)
	if id == "stone_pile":
		box.size = Vector3(0.92, 0.5, 0.92)
		cs.position.y = 0.25
		s.set_meta("stones", high.STONES_MAX)
	s.add_child(cs)
	if id in FOLLOW and cell.y == h_at(cell.x, cell.z):   # Fuß bis unter den tiefsten Geländepunkt verlängern
		var drop := maxf(0.0, s.position.y - ground_min(cell.x, cell.z)) + 0.04
		s.set_meta("drop", drop)
		_wall_skirt(s, drop)
		box.size.y += drop
		cs.position.y -= drop / 2.0
	if id == "drawbridge":   # Hitbox nur vom Rahmen, die Brücke hat ihre eigene
		var dr := s.get_node("Draw")
		s.remove_child(dr)
		_mesh_hitbox(s, cs)
		dr.solid()
		s.add_child(dr)
	elif id in WORKS:
		var sl := s.get_node_or_null("Sails")   # Flügel halten niemanden auf
		if sl:
			s.remove_child(sl)
		var wh := s.get_node_or_null("Wheel")
		if wh:
			s.remove_child(wh)
		_mesh_hitbox(s, cs)
		if wh:
			s.add_child(wh)
		if sl:
			s.add_child(sl)
	if id in RECT:   # Werkstätten: Hitbox genau nach dem Modell statt eines Kastens über die ganze Grundfläche
		_mesh_hitbox(s, cs)
	if id == "watchtower":   # Brüstung oben: links, rechts, hinten zu; vorn (Leiterseite, +Z) offen
		for wall in [[Vector3(0.08, 1.0, 1.3), Vector3(-0.6, 3.5, 0)], [Vector3(0.08, 1.0, 1.3), Vector3(0.6, 3.5, 0)], [Vector3(1.3, 1.0, 0.08), Vector3(0, 3.5, -0.62)]]:
			var wcs := CollisionShape3D.new()
			var wb := BoxShape3D.new()
			wb.size = wall[0]
			wcs.shape = wb
			wcs.position = wall[1]
			s.add_child(wcs)
	if rot >= 4 and id in ["stone_wall", "rampart"]:
		# schräge Mauer (wie schräge Palisaden): Stück um 45° gedreht und auf die Diagonale gestreckt
		s.set_meta("diag", rot)
		s.rotation.y = -PI / 4 if rot % 2 == 0 else PI / 4
		for ch in s.get_children():
			if ch is CollisionShape3D and ch.shape is BoxShape3D:
				ch.shape = ch.shape.duplicate()
				ch.shape.size.x *= 1.414
			elif ch is Node3D:
				ch.position.x *= 1.414
				ch.scale.x *= 1.414
	elif id == "beam":
		s.rotation.y = beam.yaw
	elif id == "wall_step":
		s.rotation.y = step.yaw
	elif id == "bracket":
		s.rotation.y = _dir_yaw(PAL_DIRS[posmod(rot, 4)])
	elif not hb.is_empty():
		s.rotation.y = hb.yaw
	elif rot >= 0:
		s.rotation.y = (rot % 2) * PI if id in RECT else rot * PI / 2   # Rechteck: nur 0° oder 180°
	if s.has_meta("bridge_rot"):
		s.rotation.y = s.get_meta("bridge_rot")
		s.rotation.z = s.get_meta("bridge_tilt")
	elif id in ["palisade", "gate"] and rot < 0:
		# ohne Vorgabe: Palisade/Tor quer zur Blickrichtung des Spielers stellen
		# (mit Vorgabe nie: sonst dreht jeder Spieler die Stücke anders, je nachdem wo er steht)
		var d: Vector3 = player.global_position - s.position
		if absf(d.x) > absf(d.z):
			s.rotation.y = PI / 2
	if id == "palisade":
		# Palisaden werden in Weltrichtung aus "Armen" gebaut (gerade, Ecke, T)
		# Achse 0/1 gerade (x/z), 2/3 schräg (+x+z / +x-z); Drehung 4–7 = schräg
		s.set_meta("axis", 2 + rot % 2 if rot >= 4 else (1 if is_equal_approx(absf(sin(s.rotation.y)), 1.0) else 0))
		s.set_meta("inner", -1 if (rot >= 6 or (rot >= 2 and rot < 4)) else 1)   # Drehung 2/3: Querlatten (Innenseite) auf der anderen Seite
		s.rotation.y = 0
	if id in TRAPS:
		var tr := Node3D.new()
		tr.name = "Trap"
		tr.set_script(Traps)
		s.add_child(tr)
		if id == "net_trap":
			s.collision_layer = 2   # niemand stolpert darüber, aber man kann sie anschauen
	if id == "spikes":
		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 4
		var acs := CollisionShape3D.new()
		var abox := BoxShape3D.new()
		abox.size = Vector3(1.1, 1.0, 1.1)
		acs.shape = abox
		acs.position.y = 0.5
		var up := clampf(water_level(cell.x + 0.5, cell.z + 0.5) - s.position.y - 0.5, 0.0, 1.6) if id == "spikes" else 0.0
		if up > 0.0:   # im Burggraben: Spieß auf einem Pfahl, die Spitze ragt aus dem Wasser
			for n in s.get_children():
				if n is Node3D and not n is CollisionShape3D:
					n.position.y += up
			var pole := _part_cyl(0.07, 0.09, up + 0.5, Color(0.33, 0.24, 0.15), Vector3(0, (up + 0.1) / 2.0, 0.1))
			s.add_child(pole)
			abox.size.y += up
			acs.position.y = abox.size.y / 2.0
		area.add_child(acs)
		s.add_child(area)
		s.spike_area = area
	if id in ["well", "water_barrel"]:
		s.add_to_group("water_sources")
		if id == "water_barrel":
			s.set_meta("water", 4)
	if id == MARKET:
		s.add_to_group("stalls")
	if id in STALLS:
		s.add_to_group("stalls")
		s.set_meta("built", clock())
	if id == "watchtower":
		s.add_to_group("watchtowers")
	if id == "dirt_block":
		s.add_to_group("dirt_blocks")
	if id in Game.HOUSE_BEDS:
		s.add_to_group("huts")
		var zz := Label3D.new()
		zz.name = "Zzz"
		zz.text = "Zzz"
		zz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		zz.font_size = 56
		zz.pixel_size = 0.004
		zz.outline_size = 10
		zz.add_to_group("name_tags")
		zz.set_meta("wide", 1.4)
		zz.modulate = Color(0.75, 0.85, 1.0)
		zz.visible = false
		s.add_child(zz)
		# Lagerleben: Rauch aus dem Schornstein und Licht im Fenster, wenn jemand zu Hause ist
		var smoke := CPUParticles3D.new()
		smoke.name = "Smoke"
		smoke.amount = 26
		smoke.lifetime = 6.5
		var hx := HouseYard.xf(id, small_plot)
		smoke.position = hx * HouseYard.SMOKE[id]
		zz.position = hx * Vector3(0, HouseYard.SMOKE[id].y + 0.9, 0)
		smoke.direction = Vector3.UP
		smoke.spread = 12.0
		smoke.gravity = Vector3(0.12, 0.05, 0)
		smoke.initial_velocity_min = 0.45
		smoke.initial_velocity_max = 0.65
		var fat := Curve.new()   # quillt auf, je höher er steigt
		fat.max_value = 4.0
		fat.add_point(Vector2(0, 0.7))
		fat.add_point(Vector2(1, 4.0))
		smoke.scale_amount_curve = fat
		var sm := QuadMesh.new()
		sm.size = Vector2(0.42, 0.42)
		var smat := StandardMaterial3D.new()
		smat.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
		smat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smat.vertex_color_use_as_albedo = true
		sm.material = smat
		smoke.mesh = sm
		Fx.smoky(smoke)
		var grad := Gradient.new()
		grad.set_color(0, Color(0.6, 0.6, 0.6, 0.0))
		grad.add_point(0.08, Color(0.6, 0.6, 0.6, 0.34))
		grad.set_color(grad.get_point_count() - 1, Color(0.75, 0.75, 0.75, 0.0))
		smoke.color_ramp = grad
		smoke.emitting = false
		s.add_child(smoke)
		var win := Node3D.new()   # warmes Licht hinter beiden Fensterscheiben und auf dem Boden davor
		win.name = "WinLight"
		win.visible = false
		s.add_child(win)
		for wi in HouseYard.WINDOWS[id]:
			var pane := QuadMesh.new()
			pane.size = wi[2] * Vector2(hx.basis.x.x, hx.basis.y.y)
			pane.material = _window_mat()
			var pm := MeshInstance3D.new()
			pm.mesh = pane
			pm.position = hx * wi[0]
			pm.rotation.y = wi[1]
			pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			win.add_child(pm)
			if not wi[3]:
				continue
			var wl := OmniLight3D.new()
			wl.light_color = Color(1, 0.62, 0.28)
			wl.omni_range = 3.6
			wl.position = pm.position + pm.basis.z * 0.5
			wl.distance_fade_enabled = true
			wl.distance_fade_begin = 45.0
			wl.distance_fade_length = 15.0
			win.add_child(wl)
	if id == "pitch_nose":
		s.set_meta("pitch", 0)   # leer, der Spieler füllt sie
	if id == "farmhouse":
		s.add_to_group("farmhouses")   # Bauer und Jäger brauchen einen Bauernhof
		var stock := Node3D.new()      # Hühner und Schafe
		stock.name = "Stock"
		stock.set_script(preload("res://scripts/livestock.gd"))
		s.add_child(stock)
	elif id == "stable":
		pass
	elif id in WORKS:
		s.add_to_group("prod_sites")   # Bäcker, Räucherer und Imker werden wie Handwerker zugewiesen
		var wk := Node3D.new()
		wk.name = "Works"
		wk.set_script(Works)
		s.add_child(wk)
	elif id in RECT:
		s.add_to_group("prod_sites")
	if id == "oven":
		s.add_to_group("ovens")
		var fire := OmniLight3D.new()
		fire.name = "OvenFire"
		fire.light_color = Color(1, 0.55, 0.2)
		fire.light_energy = 0.0
		fire.omni_range = 4
		fire.position = Vector3(0, 0.45, 0.6)
		s.add_child(fire)
	if id in ["torch", "campfire"]:
		var light := OmniLight3D.new()
		light.light_color = Color(1, 0.65, 0.3)
		light.light_energy = 1.4
		light.omni_range = 7 if id == "torch" else 9 if small_plot else 13
		light.position = Vector3(0, 0.7 if small_plot else 1.2, 0) if id == "campfire" else Vector3(0, 1.4, 0) if hb.is_empty() else Vector3(-0.62, 0.95, 0)
		s.add_child(light)
		var fl := s.find_child("Flame", true, false)
		if fl:
			fl.light = light   # die Flamme lässt das Licht flackern
	if id in STORE_SLOTS:
		s.inv = Inv.new(STORE_SLOTS[id])
		s.add_to_group({"storage": "storages", "ammo_depot": "ammo_depots", "ammo_box": "ammo_boxes", "food_storage": "food_storages", "pitch_bucket": "pitch_buckets", "torch": "fires", "campfire": "fires", "brazier": "braziers"}.get(id, "work_stores"))
		if id == "food_storage":
			s.inv.allowed = Game.FOOD_ITEMS + ["seed_wheat", "seed_potato", "seed_carrot"]   # Saatgut holt der Bauer hier
		elif id in ["pitch_bucket", "brazier"]:
			s.inv.allowed = ["pitch"]
		elif id in s.FIRES:
			s.inv.allowed = ["wood", "coal"]
			s.set_meta("burn", 0.0)   # neu gebaut: aus und leer
		elif id in WORKS or id in preload("res://scripts/worker.gd").RECIPES:
			s.inv.allowed = Works.fits(id)
		elif id == "ammo_depot":
			s.inv.allowed = depot_items()
		elif id != "storage":
			s.inv.allowed = AMMO_ITEMS
		s.inv.changed.connect(refresh_store.bind(s))
		s.inv.changed.connect(_store_dirty.bind(s))   # Mehrspieler: jede Änderung (auch von Arbeitern) an alle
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
	if id == "path":   # liegt am Hang schräg auf dem Boden statt als Treppe
		var pv: Vector3 = s.position
		var dx: float = (ground_y(pv.x + 0.5, pv.z) - ground_y(pv.x - 0.5, pv.z))
		var dz: float = (ground_y(pv.x, pv.z + 0.5) - ground_y(pv.x, pv.z - 0.5))
		for ch in s.find_children("*", "MeshInstance3D", true, false):
			ch.transform = Transform3D(Basis(Vector3(1, clampf(dx, -1.2, 1.2), 0), Vector3.UP, Vector3(0, clampf(dz, -1.2, 1.2), 1)), Vector3(0, ground_y(pv.x, pv.z) - pv.y + 0.01, 0)) * ch.transform
	s.cells = _cells_for(id, cell, rot)
	if hb.has("cells"):
		s.cells.assign(hb.cells.filter(func(c): return c == cell or not structures.has(c)))
	if id == "beam":   # alle freien Zellen der Strecke; cell ist immer die erste
		for c in _beam_path(beam.a, beam.b):
			if c != cell and not beam_anchor(c) and not structures.has(c):
				s.cells.append(c)
	if id == "ladder":
		_lean_ladder(s, cell)
		s.add_to_group("ladders")
	for c in s.cells:
		structures[c] = s
		if id != "fence" and absi(c.y - h_at(c.x, c.z)) <= 1 and c.y == cell.y:   # steht am Boden: kein Gras durchs Bauwerk
			_grass_clear(Vector2i(c.x, c.z))
	if flattens(id) and not foreign:
		_flatten(s, id, cell)
	_terrain_cells_changed(s.cells)
	s.destroyed.connect(_on_structure_destroyed)
	if id in SPAN:
		s.add_to_group("span")
	add_child(s)
	if flattens(id) and not foreign:
		_add_foundation(s, id, cell)
	if id in STORE_SLOTS:
		refresh_store(s)
	if id == "ladder":
		s.set_meta("dir", ladder_info(cell).dir)
	if id == "palisade":
		_refresh_palisades(cell)
	elif id == "fence":
		_refresh_fences(cell)
	else:
		merge_parts(s)
	_refresh_ramparts(cell)
	if id == "stairs":
		_stairs_on_wall(s)
	elif id == "rope_bridge":
		high.rope_towers(s)
		var ri: Dictionary = high.rope_info(s.cells[0], s.get_meta("hb"))
		if ri.a.y < h_at(ri.a.x, ri.a.z) and ri.b.y < h_at(ri.b.x, ri.b.z):
			s.set_meta("low", true)   # liegt an beiden Enden auf dem Boden: Weg für alle
	elif id == "round_tower":
		high.tower_update(s)
	if id in FOLLOW:
		_refresh_wall_arms(cell)
		_refresh_wall_faces(cell)
	if id in CLIMBABLE:
		for c in s.cells:
			_refresh_ladders(c)
	build_rev += 1
	nav_rev += 1
	nav_cache.clear()
	enemy_nav.clear()
	small_plot = false


## Feste Einzelteile eines Bauwerks (namenlose Kästen/Zylinder) zu einem Mesh verschmelzen:
## ein Zeichenaufruf statt vieler. Benannte Teile (Tür, Kopf, Glocke, Flamme …) bleiben einzeln.
func merge_parts(s: Node3D) -> void:
	var parts := []
	_collect_parts(s, Transform3D.IDENTITY, parts)
	if parts.size() < 2:
		return
	var by := {}   # Holz, Stein, Eisen ... je ein Mesh
	for p in parts:
		var kd: String = p[0].get_meta("kind", "")
		if not by.has(kd):
			by[kd] = []
		by[kd].append(p)
	var k := clampf(s.hp / s.max_hp, 0.35, 1.0) if "hp" in s and s.max_hp > 0 else 1.0
	for kd: String in by:
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		for p in by[kd]:
			var xf: Transform3D = p[1]
			var g := Parts.geo(p[0].mesh, fposmod(xf.origin.dot(Vector3(3.1, 7.7, 5.3)), 1.0))
			var col: Color = p[0].get_meta("base")
			if kd != "":
				col = Color(col.r / Parts.LIFT, col.g / Parts.LIFT, col.b / Parts.LIFT)
			var nb := xf.basis.inverse().transposed()
			for v in g[0]:
				verts.append(xf * v)
				cols.append(col)
			for n in g[1]:
				norms.append((nb * n).normalized())
			uvs.append_array(g[2])
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = verts
		a[Mesh.ARRAY_NORMAL] = norms
		a[Mesh.ARRAY_TEX_UV] = uvs
		a[Mesh.ARRAY_COLOR] = cols
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = Parts.merged_mat(kd, k)
		mi.set_meta("base", Color.WHITE if kd == "" else Color(Parts.LIFT, Parts.LIFT, Parts.LIFT))
		mi.set_meta("merged", true)
		s.add_child(mi)
	for p in parts:
		p[0].get_parent().remove_child(p[0])
		p[0].queue_free()


func _collect_parts(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		if not str(c.name).begins_with("@") or c.get_script() != null:
			continue   # benannte Teile werden noch gebraucht (Tür, Geschützkopf …)
		if c is MeshInstance3D:
			var mi: MeshInstance3D = c
			var m = mi.material_override
			if mi.has_meta("base") and not mi.has_meta("merged") and mi.visible and mi.get_child_count() == 0 					and mi.mesh != null and mi.mesh.get_surface_count() == 1 and m is StandardMaterial3D 					and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled 					and (m.albedo_texture == null or mi.has_meta("kind")) and not m.vertex_color_use_as_albedo 					and (xf * mi.transform).basis.determinant() > 0.0:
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


## Seite, auf der eine Palisade ihre Querlatten hat.
func _pal_inner(n: Node) -> Vector3:
	var axis: int = n.get_meta("axis", 0)
	var ax: Vector3i = _pal_axis(axis)[0]
	var perp := Vector3(-ax.z, 0, ax.x).normalized() if axis >= 2 else Vector3(absi(ax.z), 0, absi(ax.x))
	return perp * float(n.get_meta("inner", 1))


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
			# freies Ende wird zur Ecke: eigener Arm zeigt zum Lager (bei allen Spielern gleich)
			var to_player: float = (Vector3.ZERO - s.global_position).dot(Vector3(ax))
			arms = [ax if to_player >= 0 else -ax]
		arms += side
	for ch in s.get_children():
		if ch is MeshInstance3D or ch is CollisionShape3D or ch.has_meta("pal"):
			s.remove_child(ch)
			ch.queue_free()
	# Modell (assets/models/palisade.glb): gerade Reihe ein ganzes Stück, sonst je Arm ein halbes
	var perp := Vector3(-ax.z, 0, ax.x).normalized() if axis >= 2 else Vector3(absi(ax.z), 0, absi(ax.x))
	var inner := perp * float(s.get_meta("inner", 1))
	if side.is_empty() and axis < 2:
		_pal_piece(s, "palisade", Vector3(ax), inner)
	else:
		for d in arms:   # jeder Arm hat die Latten auf derselben Seite wie die Reihe, die dort weiterläuft
			_pal_piece(s, "palisade_half", Vector3(d), _pal_inner(structures[c + d]) if _pal_along(c + d, d) else inner)
	_pal_hitbox(s, arms)
	if c.y == h_at(c.x, c.z):
		# am Hang: Pfähle folgen der Steigung (Scherung), statt in 1-m-Stufen zu springen
		var sl := pal_slope(c, axis)
		s.position.y = sl[0] - 0.08
		for ch in s.get_children():
			if ch.has_meta("pal"):
				ch.transform = Transform3D(sl[1], Vector3.ZERO) * ch.transform


## Palisade auf glattem Gelände: Enden der Reihe liegen auf dem Boden an den Zellkanten, dazwischen gerade.
## Gibt [Höhe der Mitte, Scherung] zurück; Nachbarn teilen die Kantenhöhe, die Reihe läuft lückenlos.
func pal_slope(c: Vector3i, axis: int) -> Array:
	var a: Vector2
	var b: Vector2
	match axis:
		0:
			a = Vector2(c.x, c.z + 0.5); b = Vector2(c.x + 1, c.z + 0.5)
		1:
			a = Vector2(c.x + 0.5, c.z); b = Vector2(c.x + 0.5, c.z + 1)
		2:
			a = Vector2(c.x, c.z); b = Vector2(c.x + 1, c.z + 1)
		_:
			a = Vector2(c.x, c.z + 1); b = Vector2(c.x + 1, c.z)
	var ya := ground_y(a.x, a.y)
	var yb := ground_y(b.x, b.y)
	var dv := b - a
	var g := dv * clampf(yb - ya, -1.5, 1.5) / dv.length_squared()
	return [(ya + yb) * 0.5, Basis(Vector3(1, g.x, 0), Vector3.UP, Vector3(0, g.y, 1))]


## Wachturm-Modell auf Plattformhöhe 2,28 m gestaucht (Bogen- und Armbrustturm). Leiter vorn (+Z).
func _low_tower(root: Node3D) -> void:
	var t := Node3D.new()
	t.scale = Vector3(1.0, 2.28 / TOWER_DECK, 1.0)
	_model_parts(t, "res://assets/models/watchtower.glb")
	root.add_child(t)


## Ein Palisadenstück aus dem Modell, längs dv ausgerichtet (schräg: gestreckt bis in die Zellecke).
## Latten (Modellseite +Z) zeigen zur Innenseite. Schräg: nicht gestreckt, sondern bis in die Zellecke verschoben.
var _mirrored := {}   # Netz -> in z gespiegeltes Netz


## Teile in z spiegeln. Als echtes Netz statt mit negativer Skalierung: sonst stimmt das Licht nicht (dunkle Pfähle).
func _mirror_z(root: Node3D) -> void:
	var m := Basis.from_scale(Vector3(1, 1, -1))
	for mi in root.get_children():
		if not mi is MeshInstance3D or mi.mesh == null:
			continue
		mi.transform = Transform3D(m * mi.transform.basis * m, m * mi.transform.origin)
		if not _mirrored.has(mi.mesh):
			var out := ArrayMesh.new()
			for i in mi.mesh.get_surface_count():
				var a: Array = mi.mesh.surface_get_arrays(i)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				for k in v.size():
					v[k].z = -v[k].z
				a[Mesh.ARRAY_VERTEX] = v
				if a[Mesh.ARRAY_NORMAL] != null:
					var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
					for k in n.size():
						n[k].z = -n[k].z
					a[Mesh.ARRAY_NORMAL] = n
				if a[Mesh.ARRAY_TANGENT] != null:
					var tg: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
					for k in range(0, tg.size(), 4):
						tg[k + 2] = -tg[k + 2]
						tg[k + 3] = -tg[k + 3]
					a[Mesh.ARRAY_TANGENT] = tg
				var idx = a[Mesh.ARRAY_INDEX]
				if idx == null or idx.is_empty():
					idx = PackedInt32Array(range(v.size()))
				for k in range(0, idx.size() - 2, 3):   # Umlaufsinn mitdrehen
					var h: int = idx[k + 1]
					idx[k + 1] = idx[k + 2]
					idx[k + 2] = h
				a[Mesh.ARRAY_INDEX] = idx
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
				out.surface_set_material(i, mi.mesh.surface_get_material(i))
			_mirrored[mi.mesh] = out
		mi.mesh = _mirrored[mi.mesh]


func _pal_piece(s: Node3D, file: String, dv: Vector3, inner: Vector3) -> void:
	var holder := Node3D.new()
	holder.set_meta("pal", true)
	_model_parts(holder, "res://assets/models/%s.glb" % file)
	var dn := dv.normalized()
	holder.rotation.y = atan2(-dn.z, dn.x)
	var rail_side := Vector3(sin(holder.rotation.y), 0, cos(holder.rotation.y))
	if rail_side.dot(inner) < -0.01:
		_mirror_z(holder)
	if dv.length() > 1.2:
		holder.position = dn * 0.207
	s.add_child(holder)


func _pal_hitbox(s: Node3D, arms: Array) -> void:
	_pal_hitbox_only(s, arms)


func _pal_old_posts(s: Node3D, c: Vector3i, axis: int, ax: Vector3i, arms: Array, side: Array) -> void:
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


func _pal_hitbox_only(s: Node3D, arms: Array) -> void:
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
	if s.id in Game.HOUSE_BEDS:
		_hut_demolished(s)
	if not s.cells.is_empty():
		net_send("remove", [s.cells[0]])
	_on_structure_destroyed(s)
	s.queue_free()


func _on_structure_destroyed(s: Node) -> void:
	raid.broken(s)
	if Net.active and not Net.is_client() and not net_quiet and not s.cells.is_empty():
		net_send("shp", [[[s.cells[0], 0.0]]])   # von Gegnern zerstört: bei allen weg
	for c in s.cells:
		if structures.get(c) == s:
			structures.erase(c)
	build_rev += 1
	if s.has_meta("flat"):
		_unflatten(s)
	_terrain_cells_changed(s.cells)
	if s.id in Game.HOUSE_BEDS or s.id in WALLS:
		_paths_dirty = true
	if s.id == "palisade":
		_refresh_palisades(s.cells[0])
	if s.id == "fence":
		_refresh_fences(s.cells[0], s)
	if s.id == "stairs":
		_stairs_on_wall(s)
	elif s.id == "rope_bridge":
		high.rope_towers(s, true)
	if s.id in ["rampart", "ladder", "stone_wall"]:
		_refresh_ramparts(s.cells[0])
		_refresh_wall_arms(s.cells[0])
		_refresh_wall_faces(s.cells[0])
	if s.id in CLIMBABLE:
		for c in s.cells:
			_refresh_ladders(c)
	nav_rev += 1
	nav_cache.clear()
	enemy_nav.clear()
	support_lost(s.cells)


# ---------------------------------------------------------------- Einsturz
## Was auf einem entfernten Bauwerk stand oder als Balken darauf auflag, stürzt ein, Schicht für Schicht.
## Nur der Host (oder der Einzelspieler) entscheidet, alle sehen dieselben Bauten fallen. Geprüft wird nur,
## was am entfernten Teil hing: alte Spielstände mit schwebenden Bauten bleiben stehen.
const Collapse := preload("res://scripts/collapse.gd")
const FALL_DELAY := 0.16   # Pause je Schicht; so lange darf ein Ausbau (weg und neu gesetzt) auch dauern
var _lost: Array[Vector3i] = []
var _heavy: Array = []   # hier kam gerade etwas dazu, das vielleicht zu schwer ist


## In diesen Zellen trägt nichts mehr: gleich prüfen, was daran hing.
func support_lost(cells: Array, heavy := []) -> void:
	if Net.is_client() or not is_inside_tree():
		return
	_heavy.append_array(heavy)
	if _lost.is_empty():
		get_tree().create_timer(FALL_DELAY, false).timeout.connect(_check_support)
	_lost.append_array(cells)


func _check_support() -> void:
	var gone := {}
	for c in _lost:
		gone[c] = true
	_lost.clear()
	var ask := {}
	for c: Vector3i in gone:
		var deck := _struct_at(c + high.DECK)
		if deck != null:
			ask[deck] = true
		if c.y >= high.DECK.y / 2:   # Boden weg: was darauf stand
			var on := _struct_at(c - high.DECK + Vector3i.UP)
			if on != null:
				ask[on] = true
			continue
		for d in [Vector3i.UP] + PAL_DIRS:
			var n = structures.get(c + d)
			if n != null and is_instance_valid(n) and (d == Vector3i.UP or n.id in ["ladder", "bracket", "stairs"] or n.has_meta("hb")):
				ask[n] = true
	for n in get_tree().get_nodes_in_group("span"):
		if n.id == "rope_bridge":
			var ri: Dictionary = high.rope_info(n.cells[0], n.get_meta("hb"))
			if gone.has(ri.a) or gone.has(ri.b):
				ask[n] = true
		if n.has_meta("beam"):
			var bi := beam_info(n.cells[0], n.get_meta("beam"))
			if gone.has(bi.a) or gone.has(bi.b):
				ask[n] = true
	var fall := ask.keys().filter(func(n): return not n.is_queued_for_deletion() and not _stands(n))
	var pressed := _heavy.map(func(c): return _struct_at(c)).filter(func(n): return n != null)
	_heavy.clear()
	if not pressed.is_empty():
		var ctx := _load_ctx()
		for n in _load_path(pressed):
			if _strain(n, ctx) > 1.0 and not n in fall:
				fall.append(n)
	_fall(fall)


## Diese Bauwerke stürzen bei allen Spielern ein.
func _fall(fall: Array) -> void:
	if fall.is_empty():
		return
	net_send("fall", [fall.map(func(n): return n.cells[0])])
	for n in fall:
		var items: Dictionary = n.get_demolish_refund()   # wie beim Abreißen bleibt die Hälfte übrig
		drop_items(n.global_position + Vector3.UP * 0.4, items)
		n.spill()
		_collapse(n)


## Hat dieses Bauwerk noch Halt? Balken brauchen beide Auflager, alles andere mindestens die halbe Grundfläche.
func _stands(n: Node) -> bool:
	if n.has_meta("flat") or n.id in ["bridge", "pit_trap"] or n.cells.is_empty():
		return true
	if n.id == "drawbridge":
		return carried(n.cells[0])
	if n.has_meta("hb"):
		return high.stands(n)
	if n.has_meta("beam"):
		var bi := beam_info(n.cells[0], n.get_meta("beam"))
		return beam_anchor(bi.a) and beam_anchor(bi.b)
	if n.has_meta("bracket"):
		var w: Vector3i = n.cells[0] + PAL_DIRS[posmod(n.get_meta("bracket"), 4)]
		return w.y < h_at(w.x, w.z) or _grounded(structures.get(w))
	if n.id == "ladder" and ladder_info(n.cells[0]).dir == Vector3i.ZERO:
		return false   # die Mauer, an der sie lehnte, ist weg
	var low := 1 << 20
	for c in n.cells:
		low = mini(low, c.y)
	var all := 0
	var held := 0
	for c in n.cells:
		if c.y == low:
			all += 1
			held += 1 if carried(c) else 0
	return held > 0 and held * 2 >= all


func _collapse(s: Node) -> void:
	Collapse.crumble(self, s)
	s.hp = 0.0   # zählt als zerstört (raid.broken), Abreißen und Ausbauen nicht
	var q := net_quiet
	net_quiet = true   # "fall" hat es schon allen gesagt
	_on_structure_destroyed(s)
	net_quiet = q
	s.queue_free()


# ---------------------------------------------------------------- Tierzaun
var build_rev := 0        # zählt bei jedem Bauen und Abreißen hoch: die Bauernhöfe messen dann ihre Weide neu
var pasture := {}         # Vector2i -> Bauernhof: eingezäunte Weide, hier legt der Bauer keine Felder an
const FENCE_LAYER := 64   # eigene Kollisionsebene: nur Tiere stoßen gegen Zäune


func fence_at(x: int, z: int) -> bool:
	var n = structures.get(Vector3i(x, h_at(x, z), z))
	return n != null and is_instance_valid(n) and n.id == "fence"


## Liegt der Punkt auf einem Pflasterweg?
func on_path(p: Vector3) -> bool:
	var x := floori(p.x)
	var z := floori(p.z)
	var n = structures.get(Vector3i(x, h_at(x, z), z))
	return n != null and is_instance_valid(n) and n.id == "path"


## Teile eines Zaunfelds: Pfosten in der Mitte, Latten zu jedem Nachbarzaun (Platzhalter-Grafik).
## rise: Richtung -> so viel höher (tiefer) steht der Pfosten des Nachbarn, die Latten laufen schräg dorthin.
func _fence_parts(_cell: Vector2i, arms: Array, rise := {}) -> Array:
	var col: Color = Game.BLUEPRINTS.fence.color
	var out := [_part_mesh(Small.post(1.14, 0.068, _cell.x * 1.7 + _cell.y * 2.9), col.darkened(0.15), Vector3(0, -0.04, 0))]
	if arms.is_empty():
		arms = [Vector2i(1, 0), Vector2i(-1, 0)]
	for a in arms:
		for h in [0.4, 0.82]:
			var up: float = rise.get(a, 0.0) / 2.0   # bis zur Mitte zwischen den Pfosten
			var rail := _part_mesh(Small.rail(Vector2(0.5, up).length() + 0.03, 0.085, absf(_cell.x + a.x * 0.5) * 3.1 + absf(_cell.y + a.y * 0.5) * 5.3 + h), col.lightened(0.04), Vector3(a.x * 0.25, h + up / 2.0, a.y * 0.25))
			rail.rotation = Vector3(0, atan2(-float(a.y), float(a.x)), atan2(up, 0.5))
			out.append(rail)
	return out


## Zaun an cell und seine Nachbarn neu zeichnen (Latten verbinden sich mit Nachbarzäunen).
func _refresh_fences(cell: Vector3i, gone: Node = null) -> void:
	var c2 := Vector2i(cell.x, cell.z)
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = c2 + d
		var n = structures.get(Vector3i(q.x, h_at(q.x, q.y), q.y))
		if n == null or not is_instance_valid(n) or n.id != "fence" or n == gone:
			continue
		for ch in n.get_children():
			if ch is MeshInstance3D:
				n.remove_child(ch)
				ch.queue_free()
		var arms := []
		var rise := {}
		for a in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m = structures.get(Vector3i(q.x + a.x, h_at(q.x + a.x, q.y + a.y), q.y + a.y))
			if m != null and is_instance_valid(m) and m != gone and not m.id in ["path", "torch", "brazier"]:
				arms.append(a)   # auch an Mauern und Häuser schließt der Zaun an
				if m.id == "fence":
					rise[a] = m.position.y - n.position.y
		var rot: float = n.rotation.y
		for p in _fence_parts(q, arms, rise):
			if rot != 0.0:   # Latten in Weltrichtung, unabhängig von der Drehung beim Bauen
				p.position = p.position.rotated(Vector3.UP, -rot)
				p.rotation.y -= rot
			n.add_child(p)
		merge_parts(n)


# ---------------------------------------------------------------- Wehrmauer
func _is_rampart(cell: Vector3i) -> bool:
	var n = structures.get(cell)
	return n != null and is_instance_valid(n) and n.id == "rampart" and n.cells[0] == cell


const STACK_MAX := 4   # so viele Mauern stehen höchstens übereinander (die Wegsuche sieht 8 Felder hoch)


## Wie viele Mauern diese hier samt ihren unteren Stockwerken hoch steht.
func stack_h(n: Node) -> int:
	var k := 1
	var m := _struct_at(n.cells[0] + Vector3i.DOWN)
	while m != null and m.id in FOLLOW and k < 20:
		k += 1
		m = _struct_at(m.cells[0] + Vector3i.DOWN)
	return k


## Oberste Mauer auf dieser (oder sie selbst).
func stack_top(n: Node) -> Node:
	for i in 20:
		var m := _struct_at(n.cells[0] + Vector3i.UP * 2)
		if m == null or not m.id in FOLLOW:
			break
		n = m
	return n


## Wehrmauer in der Nachbarsäule, deren Fuß höchstens 1 Block höher/tiefer liegt (oder null).
func _rampart_near(c: Vector3i) -> Node:
	for k in [0, -1, 1]:
		if _is_rampart(c + Vector3i.UP * k):
			return structures[c + Vector3i.UP * k]
	return null


## Steinmauer oder Wehrmauer in der Nachbarsäule (Fuß höchstens 1 Block versetzt), sonst null.
func _wall_near(c: Vector3i) -> Node:
	for k in [0, -1, 1]:
		var n = structures.get(c + Vector3i.UP * k)
		if n != null and is_instance_valid(n) and n.id in ["rampart", "stone_wall"] and n.cells[0] == c + Vector3i.UP * k:
			return n
	return null


func _ladder_below(c: Vector3i) -> bool:
	for k in range(-STACK_MAX * 2, 3):   # auch die lange Leiter an gestapelten Mauern
		var n = structures.get(c + Vector3i.UP * k)
		if n != null and is_instance_valid(n) and n.id == "ladder":
			return true
	return false


## Wie hoch die Mauermitte über (oder unter) ihrer Rasterhöhe liegt: sie folgt dem glatten Boden.
func wall_off(c: Vector3i) -> float:
	return ground_y(c.x + 0.5, c.z + 0.5) - c.y


## Mauerfuß um drop nach unten verlängern, die Krone bleibt.
func _wall_skirt(root: Node3D, drop: float) -> void:
	var k := (WALL_TOP + drop) / WALL_TOP
	for ch in root.get_children():
		if ch.has_meta("wall"):
			ch.set_instance_shader_parameter("foot", drop)
		elif ch is Node3D and not ch is CollisionShape3D and not ch.has_meta("merlon") and not ch.has_meta("cap"):
			ch.position.y = ch.position.y * k - drop
			ch.scale.y *= k


func _dir_yaw(d: Vector3i) -> float:
	return atan2(-float(d.z), float(d.x))


## Richtungen, in denen eine Mauer anders weiterläuft als sie selbst (gerade trifft schräg, schräg trifft schräg):
## dort klafft sonst ein Keil, ein halbes Stück von der Mitte bis zum Anschluss füllt ihn.
func _wall_arms(s: Node) -> Array:
	var out := []
	var c: Vector3i = s.cells[0]
	var own: int = s.get_meta("diag", -1)
	for d in PAL_DIAG:
		var n := _wall_near(c + d)
		if n == null or not n.has_meta("diag"):
			continue
		var along: int = 0 if d.x == d.z else 1   # Achse des Nachbarn muss auf diese Mauer zeigen
		if int(n.get_meta("diag")) % 2 == along and (own < 0 or own % 2 != along):
			out.append(d)
	if own >= 0:
		for d in PAL_DIRS:
			var n := _wall_near(c + d)
			if n != null and not n.has_meta("diag"):
				out.append(d)
	return out


func _refresh_wall_arms(cell: Vector3i) -> void:
	for d in [Vector3i.ZERO] + PAL_DIRS + PAL_DIAG:
		var n := _wall_near(cell + d)
		if n:
			_rebuild_wall_arms(n)


## Mauern rings um diese Zelle an ihre Nachbarn anpassen: alle Stockwerke, auch die unter und über ihr.
func _refresh_wall_faces(cell: Vector3i) -> void:
	for x in range(-1, 2):
		for z in range(-1, 2):
			for y in range(-4, 5):
				var c := cell + Vector3i(x, y, z)
				var n = structures.get(c)
				if n != null and is_instance_valid(n) and n.id in FOLLOW and n.cells[0] == c:
					_wall_face(n)


func _has_cap(n: Node) -> bool:
	var up := _struct_at(n.cells[0] + Vector3i.UP * 2)
	return up == null or not up.id in FOLLOW


func _wall_face(s: Node) -> void:
	var c: Vector3i = s.cells[0]
	var diag: bool = s.has_meta("diag")
	var mask := 0
	for i in 4:
		if diag:
			if i < 2:
				var w: Vector3 = (Vector3(PAL_DIRS[i]) * 1.4142).rotated(Vector3.UP, s.rotation.y)
				var n := _wall_near(c + Vector3i(roundi(w.x), 0, roundi(w.z)))
				if n != null and n.get_meta("diag", -1) % 2 == int(s.get_meta("diag")) % 2:
					mask |= 1 << i
		else:
			var n := _wall_near(c + PAL_DIRS[i])
			if n != null and not n.has_meta("diag"):
				mask |= 1 << i
	if not diag:
		for k in 4:   # Innenecken
			if _wall_near(c + Vector3i(1 if k & 1 else -1, 0, 1 if k & 2 else -1)) != null:
				mask |= 32 << k
	var cap := _has_cap(s)
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("cap"):
			mi.visible = cap   # zwischen zwei Stockwerken keine Platte
		if not mi.has_meta("wall"):
			continue
		var own: bool = mi.get_parent() == s
		mi.mesh = WallMesh.mesh(mask if own else 3 | WallMesh.INNER, cap)
		if own and not diag:
			mi.rotation.y = -s.rotation.y   # Seiten in Weltrichtung, unabhängig von der Drehung beim Bauen
		mi.set_instance_shader_parameter("world_map", 1.0)


func _rebuild_wall_arms(s: Node) -> void:
	for ch in s.get_children():
		if ch.has_meta("arm"):
			s.remove_child(ch)
			ch.queue_free()
	var arms := _wall_arms(s)
	var drop: float = s.get_meta("drop", 0.0)
	var back := Basis(Vector3.UP, -s.rotation.y)
	for i in arms.size():
		var d: Vector3i = arms[i]
		var length := 0.707 if d.x != 0 and d.z != 0 else 0.5
		var holder := make_visual("stone_wall")
		_wall_skirt(holder, drop)
		var at := Vector3(d) * 0.25 + Vector3(0, -0.006 * (i + 1), 0)   # knapp tiefer: die Kronen flimmern nicht ineinander
		var turn := Basis(Vector3.UP, _dir_yaw(d))
		holder.transform = Transform3D(back * turn * Basis.from_scale(Vector3(length, 1, 1)), back * at)
		holder.set_meta("arm", true)
		s.add_child(holder)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(length, WALL_TOP + drop, 1)
		cs.shape = box
		cs.transform = Transform3D(back * turn, back * (at + Vector3(0, (WALL_TOP - drop) / 2.0, 0)))
		cs.set_meta("arm", true)
		s.add_child(cs)
	if not arms.is_empty() and s.is_inside_tree():
		s._shade()


# ---------------------------------------------------------------- Mauerstufe
const STEP_MIN := 0.04
const STEP_MAX := 1.35


## Mögliche Steigungen auf dieser Mauer: [[Richtung (Nummer in PAL_DIRS + PAL_DIAG), Höhe], ...]
func step_dirs(cell: Vector3i) -> Array:
	var own = structures.get(cell + Vector3i.DOWN)
	if own == null or not is_instance_valid(own) or not own.id in FOLLOW or structures.has(cell):
		return []
	var out := []
	var dirs := PAL_DIRS + PAL_DIAG
	for i in dirs.size():
		if i >= 4 and (not own.has_meta("diag") or int(own.get_meta("diag")) % 2 != (0 if dirs[i].x == dirs[i].z else 1)):
			continue   # schräg nur auf schrägen Mauern
		var n := _wall_near(own.cells[0] + dirs[i])
		if n == null:
			continue
		var h: float = n.position.y - own.position.y
		if h > STEP_MIN and h <= STEP_MAX:
			out.append([i, h])
	return out


## Richtung und Höhe in einer Zahl: so läuft die Stufe über dasselbe Netz-Ereignis und denselben Spielstand.
func step_rot(e: Array) -> int:
	return int(e[0]) | maxi(1, roundi(float(e[1]) * 100.0)) << 4


## Lage einer Mauerstufe: {"h": Höhe bis zur höheren Krone, "yaw", "len"}
func step_info(cell: Vector3i, rot: int) -> Dictionary:
	if rot < 16:
		var all := step_dirs(cell)
		rot = step_rot(all[0]) if not all.is_empty() else 50 << 4
	var i := rot & 15
	return {"h": (rot >> 4) / 100.0, "yaw": _dir_yaw((PAL_DIRS + PAL_DIAG)[i]), "len": 1.0 if i < 4 else 1.414}


## Auf welche Mauer die Stufe einrastet, wenn man auf diese Zelle (oder die Mauer daneben) zielt.
func snap_step(cell: Vector3i) -> Vector3i:
	for k in [0, 1, 2, -1]:
		if not step_dirs(cell + Vector3i.UP * k).is_empty():
			return cell + Vector3i.UP * k
	return cell


## Keil aus dem Mauermodell selbst (gleicher Stein): die Krone wird schräg gestellt, alles darunter abgeschnitten.
func step_visual(h: float, length: float) -> Node3D:
	var root := wall_model()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var tr := Transform3D.IDENTITY
		var up: Node = mi
		while up != root:
			tr = up.transform * tr
			up = up.get_parent()
		var out := ArrayMesh.new()
		for i in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(i)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			for k in v.size():
				var q: Vector3 = tr * v[k]
				var nn := (tr.basis * n[k]).normalized()
				var rise := h * clampf(q.x + 0.5, 0.0, 1.0)
				v[k] = Vector3(q.x * length, maxf(-0.02, q.y - WALL_TOP + rise), q.z)
				n[k] = Vector3(nn.x - nn.y * h / length, nn.y, nn.z).normalized()
			a[Mesh.ARRAY_VERTEX] = v
			a[Mesh.ARRAY_NORMAL] = n
			a[Mesh.ARRAY_TANGENT] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			out.surface_set_material(i, mi.mesh.surface_get_material(i))
		mi.mesh = out
		mi.transform = Transform3D.IDENTITY
	for c in root.get_children():
		if c is Node3D and not c is MeshInstance3D:
			c.transform = Transform3D.IDENTITY
	return root


func _block_part(root: Node3D, st: SurfaceTool, part_name: String) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = st.commit()
	mi.material_override = _block_material().duplicate()
	mi.set_meta("base", Color.WHITE)
	root.add_child(mi)
	return root


# ---------------------------------------------------------------- Dreieckträger
## Ragt ein Feld aus dem Mauerwerk heraus und trägt ohne Verbindung zum Boden.
const BRACKET_ON := ["stone_wall", "rampart", "stone_block", "wood_block"]


## Steht dieses Bauwerk über eigenes Mauerwerk auf dem Boden (also nicht auf Balken oder Trägern)?
func _grounded(n) -> bool:
	for i in 40:
		if n == null or not is_instance_valid(n) or n.cells.is_empty() or not n.id in CARRY or n.id in SPAN:
			return false
		var c: Vector3i = n.cells[0] + Vector3i.DOWN
		if c.y < h_at(c.x, c.z):
			return true
		n = structures.get(c)
	return false


## Richtungen (Nummer in PAL_DIRS), in denen Mauerwerk zum Anhängen steht.
func bracket_dirs(cell: Vector3i) -> Array:
	var out := []
	if structures.has(cell) or cell.y < h_at(cell.x, cell.z):
		return out
	for i in 4:
		var w := cell + PAL_DIRS[i]
		var n = structures.get(w)
		if w.y < h_at(w.x, w.z) or (n != null and is_instance_valid(n) and n.id in BRACKET_ON and not n.has_meta("diag") and _grounded(n)):
			out.append(i)
	return out


## Oberkante des Trägers über dem Raster: bündig mit dem Mauerstück, an dem er hängt.
func bracket_lift(cell: Vector3i, rot: int) -> float:
	var w := cell + PAL_DIRS[posmod(rot, 4)]
	var n = structures.get(w)
	if n == null or not is_instance_valid(n):
		return 0.0
	return n.position.y - n.cells[0].y if n.id in FOLLOW and structures.get(w + Vector3i.UP) == n else top_lift(w)


## Zwei Holzdreiecke nebeneinander (Mauer auf +x), Oberkante auf y = 0.
func bracket_visual() -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [-0.3, 0.3]:
		high._bar(st, Vector3(-0.49, -0.112, z), Vector3(0.49, -0.112, z), 0.2, 0.2, high.WOOD)
		high._bar(st, Vector3(0.4, -0.98, z), Vector3(0.4, -0.21, z), 0.17, 0.17, high.WOOD * 0.92)
		high._bar(st, Vector3(0.36, -0.9, z), Vector3(-0.36, -0.2, z), 0.15, 0.15, high.WOOD * 0.86)
	for x in [-0.38, 0.34]:   # Querhölzer halten die beiden Dreiecke zusammen
		high._bar(st, Vector3(x, -0.11, -0.3), Vector3(x, -0.11, 0.3), 0.14, 0.12, high.WOOD * 0.85)
	return high.wood_part(Node3D.new(), st, "Bracket")


# ---------------------------------------------------------------- Last
## Gewichte in kN, grob wie in echt.
const WEIGHT := {"wood_block": 4.0, "stone_block": 12.0, "dirt_block": 10.0, "stone_wall": 24.0, "rampart": 28.0, "palisade": 7.0, "gate": 6.0, "stone_gate": 60.0, "drawbridge": 30.0,
	"beam": 0.4, "platform": 0.2, "rope_bridge": 0.2, "railing": 0.3, "hoarding": 3.5, "stairs": 2.0, "stone_pile": 4.0, "bracket": 0.5, "wall_step": 6.0, "ladder": 0.5, "torch": 0.2, "ballista": 5.0, "wall_crossbow": 5.0, "catapult": 9.0, "cannon": 12.0,
	"crossbow_tower": 14.0, "archer_tower": 12.0, "watchtower": 15.0, "ammo_box": 3.0, "pitch_nose": 4.0, "pitch_bucket": 1.5, "brazier": 0.6}
const PERSON := 0.8          # ein Mensch (80 kg): spürbar nur, wenn es schon knapp ist
const BEAM_M := 40.0         # Biegemoment, das ein Balkenpaar aushält (kNm)
const BRACKET_M := 14.0      # dasselbe am Dreieckträger (Kragarm)
## Was eine Säule tragen kann, bevor das unterste Teil zerdrückt wird
const PRESS := {"wood_block": 110.0, "dirt_block": 60.0, "stone_block": 300.0, "stone_wall": 320.0, "rampart": 420.0, "palisade": 45.0, "gate": 45.0, "stone_gate": 900.0, "drawbridge": 300.0}


func weight_of(id: String, fields := 1) -> float:
	return float(WEIGHT.get(id, 6.0)) * (fields if id in ["beam", "rope_bridge"] else 1)


func _struct_at(c: Vector3i) -> Node:
	var n = structures.get(c)
	return n if n != null and is_instance_valid(n) and not n.is_queued_for_deletion() else null


## Worauf ein Bauwerk steht (Balken: beide Auflager, Dreieckträger: die Mauer).
func _rests_on(n: Node) -> Array:
	var out := []
	var at := []
	if n.has_meta("beam"):
		var bi := beam_info(n.cells[0], n.get_meta("beam"))
		at = [bi.a, bi.b]
	elif n.id == "rope_bridge":
		var ri: Dictionary = high.rope_info(n.cells[0], n.get_meta("hb"))
		at = [ri.a, ri.b]
	elif n.has_meta("hb") and n.id in ["torch", "stairs"]:
		return []   # hängt an der Wand bzw. steht mit eigenen Stützen auf dem Boden
	elif n.has_meta("bracket"):
		at = [n.cells[0] + PAL_DIRS[posmod(n.get_meta("bracket"), 4)]]
	else:
		var low := 1 << 20
		for c in n.cells:
			low = mini(low, c.y)
		for c in n.cells:
			if c.y == low:
				at.append(c + Vector3i.DOWN)
	for c in at:
		var m := _struct_at(c)
		if m != null and m != n and not m in out:
			out.append(m)
	return out


## Momentaufnahme für eine Lastrechnung: wer hängt seitlich woran, wo stehen Leute, was käme dazu.
func _load_ctx(extra := {}) -> Dictionary:
	var hang := {}   # Bauwerk -> Balken/Träger, die daran aufliegen
	for n in get_tree().get_nodes_in_group("span"):
		if n.is_queued_for_deletion():
			continue
		for m in _rests_on(n):
			if not hang.has(m):
				hang[m] = []
			hang[m].append(n)
	var add: Dictionary = extra.duplicate()
	for p in _people():
		var m := _under_foot(p)
		if m != null:
			add[m] = float(add.get(m, 0.0)) + PERSON
	return {"hang": hang, "add": add, "memo": {}}


func _people() -> Array:
	var out: Array = get_tree().get_nodes_in_group("workers").duplicate()
	if player and is_instance_valid(player):
		out.append(player)
	out.append_array(Net.remotes.values())
	return out.filter(func(p): return is_instance_valid(p) and p is Node3D and p.is_inside_tree())


func _under_foot(p: Node3D) -> Node:
	for y in [0.15, 0.6]:
		var n := _struct_at(Vector3i((p.global_position - Vector3(0, y, 0)).floor()))
		if n != null:
			return n
	return null


## Gesamtes Gewicht, das durch dieses Bauwerk geht (es selbst und alles darüber).
func _load_of(n: Node, ctx: Dictionary) -> float:
	if ctx.memo.has(n):
		return ctx.memo[n]
	ctx.memo[n] = 0.0   # gegen Kreise
	var t: float = weight_of(n.id, n.cells.size()) + float(ctx.add.get(n, 0.0))
	var seen := []
	for c in n.cells:
		var m := _struct_at(c + Vector3i.UP)
		if m == null or m == n or m in seen or m.id in SPAN:
			continue
		seen.append(m)
		t += _load_of(m, ctx) / maxf(1.0, _rests_on(m).size())
	for b in ctx.hang.get(n, []):
		t += _load_of(b, ctx) * (0.5 if b.id in ["beam", "rope_bridge"] else 1.0)
	ctx.memo[n] = t
	return t


## Auslastung eines Bauwerks (1 = Grenze). Balken: M = q·l²/8, Dreieckträger: M = q·l²/2 – die Beanspruchung
## wächst also mit dem Quadrat der Entfernung zwischen den festen Auflagern.
func _strain(n: Node, ctx: Dictionary) -> float:
	var g := _load_of(n, ctx)
	if n.has_meta("beam"):
		var bi := beam_info(n.cells[0], n.get_meta("beam"))
		var l := maxf(1.0, Vector3(bi.b - bi.a).length() - 1.0)
		return (g / l) * l * l / 8.0 / BEAM_M
	if n.id == "rope_bridge":
		return g / 14.0   # gut ein Dutzend Leute
	if n.has_meta("bracket"):
		return g / 2.0 / BRACKET_M   # l = 1 Feld
	return g / float(PRESS.get(n.id, 1.0e9))


## Alles, was unter diesen Bauwerken Last abbekommt (sie selbst eingeschlossen).
func _load_path(roots: Array) -> Array:
	var out := []
	var todo := roots.duplicate()
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n in out:
			continue
		out.append(n)
		todo.append_array(_rests_on(n))
	return out


## Höchste Auslastung, wenn dieses Bauwerk hier dazukäme (Balken: rot = Lage aus beam_plan).
func load_at(id: String, cell: Vector3i, rot := 0) -> float:
	if flattens(id) or id in ["stairs", "bridge", "pit_trap"]:
		return 0.0
	var at := []
	var fields := 1
	if id == "beam":
		var bi := beam_info(cell, rot)
		at = [bi.a, bi.b]
		fields = maxi(1, roundi(Vector3(bi.b - bi.a).length()) - 1)
	elif id == "rope_bridge":
		var ri: Dictionary = high.rope_info(cell, rot)
		at = [ri.a, ri.b]
		fields = ri.cells.size()
	elif id == "bracket":
		at = [cell + PAL_DIRS[posmod(rot, 4)]]
	else:
		for c in _cells_for(id, cell, rot):
			if c.y == cell.y:
				at.append(c + Vector3i.DOWN)
	var roots := []
	for c in at:
		var n := _struct_at(c)
		if n != null and not n in roots:
			roots.append(n)
	if roots.is_empty():
		return 0.0
	var extra := {}
	for n in roots:
		extra[n] = weight_of(id, fields) / roots.size()
	var ctx := _load_ctx(extra)
	var worst := 0.0
	for n in _load_path(roots):
		worst = maxf(worst, _strain(n, ctx))
	return worst


## Leute gehen über Balken und Träger: wird es zu viel, bricht es unter ihnen weg (nur Host / allein).
var _walk_t := 0.0


func _walk_load(delta: float) -> void:
	_walk_t -= delta
	if _walk_t > 0.0 or Net.is_client():
		return
	_walk_t = 0.4
	if get_tree().get_first_node_in_group("span") == null:
		return
	var under := []
	for p in _people():
		var n := _under_foot(p)
		if n != null and not n in under:
			under.append(n)
	if under.is_empty():
		return
	var hit := _load_path(under).filter(func(n): return n.id in SPAN)
	if hit.is_empty():
		return
	var ctx := _load_ctx()
	_fall(hit.filter(func(n): return _strain(n, ctx) > 1.0))


## Brüstung der Wehrmauern unter einer Treppe weg- oder wieder hinbauen.
func _stairs_on_wall(s: Node) -> void:
	for c: Vector3i in s.cells:
		if _is_rampart(c - Vector3i.UP * 2):
			_rebuild_rampart(structures[c - Vector3i.UP * 2])


func _refresh_ramparts(cell: Vector3i) -> void:
	var done := []
	for d in [Vector3i.ZERO] + PAL_DIRS + PAL_DIAG:
		for k in range(-STACK_MAX, STACK_MAX):   # alle Stockwerke: unter einer Mauer fallen die Zinnen weg
			var r := _rampart_near(cell + d + Vector3i.UP * k * 2)
			if r and not r in done:
				done.append(r)
				_rebuild_rampart(r)


## Zinnen nur an den Außenkanten: wo keine Wehrmauer anschließt. Mehrere Reihen
## nebeneinander ergeben einen breiten Wehrgang; zwischen den Zinnen ist Platz für Kanonen.
func _rebuild_rampart(s: Node) -> void:
	for ch in s.get_children():
		if ch.has_meta("merlon"):
			s.remove_child(ch)
			ch.queue_free()
	var open := []
	if s.has_meta("diag"):   # schräges Stück: Zinnen nur an den beiden Längsseiten, nicht vor einem Anschluss
		open = [Vector3i(0, 0, -1), Vector3i(0, 0, 1)].filter(func(o):
			var w := Vector3(o).rotated(Vector3.UP, s.rotation.y)
			return not _wall_arms(s).any(func(a): return w.dot(Vector3(a)) > 0.3) \
				and not PAL_DIRS.any(func(d): return w.dot(Vector3(d)) > 0.3 and _ladder_below(s.cells[0] + d)))   # an einer Leiter offen
	else:
		for d in PAL_DIRS:
			if _wall_arms(s).any(func(a): return (d.x != 0 and a.x == d.x) or (d.z != 0 and a.z == d.z)):
				continue   # hier geht es schräg weiter
			if _wall_near(s.cells[0] + d) == null and not _ladder_below(s.cells[0] + d):
				open.append(d)   # an einer Leiter oder anschließenden Mauer bleibt die Brüstung offen
	# Einreihige Mauer: Zinnen nur nach außen (vom Lager weg), sonst bleiben dazwischen nur 60 cm zum Laufen
	var mid: Vector3 = Vector3(s.cells[0]) + Vector3(0.5, 0, 0.5)
	open = open.filter(func(o):
		if not -o in open:
			return true
		var w := Vector3(o).rotated(Vector3.UP, s.rotation.y) if s.has_meta("diag") else Vector3(o)
		if s.has_meta("rival_at"):
			mid = Vector3(s.cells[0]) - s.get_meta("rival_at")   # nach außen vom fremden Lager
		var k := w.x * mid.x + w.z * mid.z
		return k > 0.01 or absf(k) <= 0.01 and (o.x + o.z) > 0)
	var above := _struct_at(s.cells[0] + Vector3i.UP * 2)
	if stack_top(s) != s or above != null and above.id == "stairs":
		open = []   # darauf steht die nächste Mauer oder eine Treppe (die hat ihr eigenes Geländer)
	_rampart_merlons(s, open, Game.BLUEPRINTS.rampart.color, 1.414 if s.has_meta("diag") else 1.0)
	s._shade()


func _rampart_merlons(root: Node3D, open: Array, col: Color, stretch := 1.0) -> void:
	for d in open:
		var dv := Vector3(d)
		var along := Vector3(absf(dv.z), 0, absf(dv.x)) * stretch
		var edge := dv * 0.4
		# niedrige Brüstung über die ganze Kante, darauf in der Mitte eine Zinne
		var parts := [[along * 1.0 + Vector3(0, 0.35, 0) + Vector3(absf(dv.x), 0, absf(dv.z)) * 0.2, edge + Vector3(0, WALL_TOP + 0.17, 0)]]
		parts.append([along * WallMesh.MERLON_W + Vector3(0, WallMesh.MERLON_H, 0) + Vector3(absf(dv.x), 0, absf(dv.z)) * 0.2, edge + Vector3(0, WALL_TOP + WallMesh.MERLON_H / 2.0, 0)])
		var zm := Node3D.new()   # Zinnenkranz (Modell der Steinmauer mit Zinnen) auf dieser Kante
		zm.add_child(WallMesh.merlon_instance())
		zm.rotation.y = atan2(dv.x, dv.z)
		zm.position.y = WALL_TOP
		zm.scale = Vector3(stretch, 1.0, 1.0)
		zm.set_meta("merlon", true)
		root.add_child(zm)
		for pt in parts:
			if root is StaticBody3D:
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = pt[0]
				cs.shape = box
				cs.position = pt[1]
				cs.set_meta("merlon", true)
				root.add_child(cs)


## Bau-Leiter: Stücke der Wachturmleiter (wie die Ork-Leitern), eigenes Material je Teil zum Einfärben (Vorschau, Schaden).
## Leiterteile unter root so strecken, dass sie genau bis zur Höhe top reichen.
func fit_ladder(root: Node3D, top: float) -> void:
	var parts := root.get_children().filter(func(ch): return ch is Node3D and not ch is CollisionShape3D)
	var high_y := 0.0
	for ch in parts:
		for mi in [ch] + ch.find_children("*", "MeshInstance3D", true, false):
			if mi is MeshInstance3D:
				var t: Transform3D = mi.transform
				var up: Node = mi.get_parent()
				while mi != ch and up != root:
					t = up.transform * t
					up = up.get_parent()
				high_y = maxf(high_y, (t * mi.mesh.get_aabb()).end.y)
	if high_y <= 0.1 or top <= 0.3:
		return
	for ch in parts:
		ch.position.y *= top / high_y
		ch.scale.y *= top / high_y


func _ladder_parts(root: Node3D, h: int, _col: Color) -> void:
	SiegeLadderScript.make_ladder(root, h + 0.3)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m = mi.mesh.surface_get_material(0)
		mi.material_override = m.duplicate() if m else StandardMaterial3D.new()
		mi.set_meta("base", Color.WHITE)


# ---------------------------------------------------------------- Gegner & Wellen
func _spawn_enemy(kind: String, pos: Vector3) -> Node:
	var e = CharacterBody3D.new()
	e.set_script(EnemyScript)
	e.setup(kind, player)
	e.position = pos
	if not _puppet_spawn:   # Stufe nach Entfernung vom Lager: weiter draußen stärkere Gegner
		e.set_level(mini(5, 1 + int(Vector2(pos.x, pos.z).length() / 80.0)) + (1 if randf() < 0.35 else 0))
	add_child(e)
	far_cull(e, 200.0 if kind in ["siege_tower", "siege_catapult"] else 140.0 if kind in ["chief", "dark_knight", "troll", "king"] else 110.0)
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
	return Vector3(x, ground_y(x, z) + 0.5, z)


func _process(delta: float) -> void:
	t += delta
	_prints_fade(delta)
	_imp_tick(delta)
	_wake_foes(delta)
	_caravan_tick(delta)
	_ruts_tick(delta)
	_circle_wake(delta)
	_group_xp_tick(delta)
	_terrain_live = true
	_grid_tick()
	_wear_tick(delta)
	_net_sync(delta)
	if _paths_dirty:   # Hauswege gleich nach dem Bauen/Abreißen neu legen, nicht erst beim Lagertakt
		_paths_wait -= delta
		if _paths_wait <= 0.0:
			_paths_wait = 0.3
			rebuild_house_paths()
	_regen_tick(delta)
	_walk_load(delta)
	# alle paar Minuten still speichern (nur Host / allein, nicht in Tests)
	_market_t -= delta
	if _market_t <= 0.0 and not Game.load_pending:
		_market_t = 1.0
		_market_tick()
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
	if fire_light:
		_totem_fire_tick(delta)
		fire_light.light_energy = (11.0 + sin(t * 7.1) * 0.5 + sin(t * 3.3) * 0.3) * pyre.level() * (0.4 if story.ending == "burn" else 1.0)
	_advance_time(delta)
	_update_weather(delta)
	_snow_caps(delta)
	_name_tags(delta)
	if int(t * 2.0) != int((t - delta) * 2.0):   # Musik passend zur Lage (halbe Sekunde reicht)
		if not Net.is_client():
			_update_wave_left()
		var fighting := (wave_alive > 0 and (is_night or wave_near)) or (Net.is_client() and _wave_on_remote)   # Mitspieler: Welle zählt nur der Host
		if Net.hosting and fighting != _wave_on_sent:
			_wave_on_sent = fighting
			net_send("wavemus", [fighting])
		if Net.hosting and Game.wave_text != _wtext_sent:   # Wellen-Ansage ("Heute Nacht: ...") auch beim Mitspieler
			_wtext_sent = Game.wave_text
			net_send("wtext", [Game.wave_text])
		Sfx.set_mood("boss" if _boss_fight() else ("battle" if fighting else _music_mood()))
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
	cloud_mat = StandardMaterial3D.new()   # hält nur die Farbe (Tag/Nacht/Wetter), gezeichnet wird mit cloud.gdshader
	cloud_shader = ShaderMaterial.new()
	cloud_shader.shader = preload("res://shaders/cloud.gdshader")
	cloud_shader.render_priority = -5   # vor Sternen/Mond (-8 … -10), aber hinter Namensschildern (Label3D: 0, Umriss -1)
	var cn := NoiseTexture3D.new()   # frisst den Umriss der Bausche an (shaders/cloud.gdshader)
	cn.noise = FastNoiseLite.new()
	cn.noise.frequency = 0.07
	cn.noise.fractal_octaves = 4
	cn.seamless = true
	cn.width = 64
	cn.height = 64
	cn.depth = 64
	cloud_shader.set_shader_parameter("puff", cn)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for i in 110:
		# Wolke wächst Zelle für Zelle zu einem zusammenhängenden Haufen, jede Zelle wird zu weichen Bauschen
		var cells := {Vector2i.ZERO: true}
		var want := rng.randi_range(4, 16)
		while cells.size() < want:
			var keys := cells.keys()
			var k: Vector2i = keys[rng.randi() % keys.size()]
			cells[k + dirs[rng.randi() % 4]] = true
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var s := CLOUD_CELL
		var puffs := []
		for k: Vector2i in cells:
			var inner := 0
			for d in dirs:
				if cells.has(k + d):
					inner += 1
			for j in 3:
				var r := s * rng.randf_range(0.9, 1.5)
				var y := rng.randf_range(0.0, 1.2 + inner * 0.5)   # mitten im Haufen höher getürmt
				puffs.append([Vector3((k.x + rng.randf()) * s, y + r * 0.4, (k.y + rng.randf()) * s), r])
		puffs.sort_custom(func(a, b): return a[0].y < b[0].y)
		for pf in puffs:
			var c: Vector3 = pf[0]
			var r: float = pf[1]
			var shade := clampf(0.78 + c.y * 0.06, 0.78, 1.0)   # unten grauer, oben weiß
			var col := Color(shade, shade, shade * 1.02 + 0.02)
			var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			for t in [0, 1, 2, 0, 2, 3]:
				var o: Vector2 = corners[t]
				st.set_color(col)
				st.set_uv(o * 0.5 + Vector2(0.5, 0.5))
				st.set_uv2(o * r)
				st.add_vertex(c)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = cloud_shader
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-150, -20, -150), Vector3(300, 60, 300))   # im Sturm mehr als doppelt so groß
		mi.position = Vector3(rng.randf_range(-CLOUD_LIMIT, CLOUD_LIMIT), CLOUD_H + rng.randi_range(0, 2) * 2.0, rng.randf_range(-CLOUD_LIMIT, CLOUD_LIMIT))
		add_child(mi)
		clouds.append(mi)
	# Geschlossene Decke: jede Form noch zweimal, anders gedreht. Eigener Zufall, damit gleiche Karten gleich bleiben.
	var own := RandomNumberGenerator.new()
	own.seed = 5
	for i in clouds.size() * 2:
		var mi: MeshInstance3D = clouds[i % 110].duplicate()
		mi.rotation.y = own.randf() * TAU
		mi.position = Vector3(own.randf_range(-CLOUD_LIMIT, CLOUD_LIMIT), CLOUD_H + own.randf_range(2.0, 9.0), own.randf_range(-CLOUD_LIMIT, CLOUD_LIMIT))
		add_child(mi)
		clouds.append(mi)


## Bausch: runder, weicher Fleck mit wolkigem Rand (Rauschen), einmal erzeugt.
func _cloud_puff_tex() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.09
	n.fractal_octaves = 4
	var S := 96
	var img := Image.create(S, S, true, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var d := Vector2(x + 0.5 - S / 2.0, y + 0.5 - S / 2.0).length() / (S / 2.0)
			var nz := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - d) * 1.6 + (nz - 0.5) * 0.9, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(nz, nz, nz, a * 0.85))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _update_waves(delta: float) -> void:
	if Net.is_client():
		return   # Mitspieler: Ansage kommt vom Host ("wtext")
	_tick_troops(delta)
	if game_over or not Game.has_axe or story.ending == "burn":
		Game.set_wave_text("")
		return
	if Game.waves_done < 1:   # vor der ersten Welle bleibt es ruhig (keine Streuner)
		Game.set_wave_text("")
		return
	if not is_night:   # tagsüber ist Ruhe (außer bei Wellen)
		_dawn_retreat(delta)
		Game.set_wave_text("")
		return
	if Game.rule("roam") <= 0.0 or nights.tonight() == "calm":   # Spielregel oder stille Nacht: keine Streuner
		Game.set_wave_text("")
		return
	trickle_timer -= delta * 1.5 * Game.rule("roam") * get_node("Camp/Totem").lure()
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
				# Wölfe: in der ersten Nacht einzeln, danach zu zweit, ab Welle 4 im Rudel zu dritt
				for j in ((1 if wave <= 1 else (2 if wave < 4 else 3)) if kind == "wolf" else 1):
					var e = _spawn_enemy(kind, _edge_pos(a + rng.randf_range(-0.2, 0.2)))
					e.set_level(wave_level())   # Streuner: Stufe nach Nacht, nicht nach Entfernung
					e.killed.connect(func(_e): trickle_alive -= 1)
					trickle_alive += 1
					trickle_foes.append(e)
	Game.set_wave_text("")


## Bei Tag: übrig gebliebene Streuner verziehen sich (außer Sicht der Spieler), statt tagsüber anzugreifen.
func _dawn_retreat(delta: float) -> void:
	_dawn_t -= delta
	if _dawn_t > 0.0 or trickle_foes.is_empty():
		return
	_dawn_t = 3.0
	for e in trickle_foes.duplicate():
		if not is_instance_valid(e) or e.hp <= 0:
			trickle_foes.erase(e)
			continue
		var near := false
		for pl in players():
			if pl.global_position.distance_to(e.global_position) < 30.0:
				near = true
		if not near:
			trickle_foes.erase(e)
			trickle_alive -= 1
			e.queue_free()


## Gegner der Welle n: die Zusammensetzung wächst mit jeder Welle.
## Die ersten fünf Wellen sind fest geplant (steigen spürbar an), die fünfte ist der
## Häuptling mit großem Heer. Danach wächst die Welle nach Formel weiter.
const WAVE_PLAN := [
	{"orc": 4, "rat": 2},
	{"orc": 4, "rat": 2, "wolf": 2, "skeleton": 1, "orc_archer": 1, "ladder": 1},   # zweite Nacht: deutlich leichter
	# ab der dritten Nacht einfacher (vorher 25 / 31 / 45 Gegner, jetzt 15 / 20 / 27)
	{"orc": 5, "skeleton": 2, "spider": 1, "orc_archer": 2, "wolf": 3, "ram": 1, "ladder": 1},
	{"orc": 6, "dwarf": 1, "skeleton": 2, "spider": 2, "orc_archer": 2, "cultist": 1, "wolf": 3, "wraith": 1, "ram": 1, "ladder": 1},
	{"orc": 7, "dwarf": 2, "skeleton": 3, "spider": 2, "orc_archer": 2, "cultist": 2, "wolf": 3, "wraith": 1, "troll": 1, "ram": 1, "ladder": 2, "chief": 1},
]
## Verstärkung, die bei Häuptlingswellen nachrückt (aus einer anderen Richtung).
const REINFORCE := {"wolf": 3, "orc_archer": 2, "troll": 1, "orc": 1}
const REINFORCE_DELAY := 50.0


## Schwerer als normal: 40 % mehr Fußvolk in jeder Welle (Häuptling, Rammböcke und Leiterträger nicht).
func _wave_kinds(n: int) -> Array:
	var kinds := _wave_kinds_base(n)
	var foot := kinds.filter(func(k): return k not in LEADERS)
	# Spielregel Gegneranzahl: das Fußvolk wächst oder schrumpft (Häuptling, Rammböcke, Leiterträger bleiben)
	var grow := 1.0 if n <= 1 else (0.8 if n == 2 else (1.0 if n <= 5 else 0.55))   # ab Welle 6 nur gut die Hälfte der Formel: wächst gleichmäßig weiter, ohne Sprung nach Welle 5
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
	for i in int((n - 1) / 4.0):
		kinds.append("witch")
	for i in int((n - 2) / 2.0):
		kinds.append("troll")
	for i in int((n - 1) / 3.0):
		kinds.append("ram")
	if n >= CATAPULT_NIGHT:   # Katapulte: schlagen Stapel von unten kaputt
		for i in mini(3, 1 + int((n - CATAPULT_NIGHT) / 6.0)):
			kinds.append("siege_catapult")
	if TOWERS and n >= TOWER_NIGHT:   # Belagerungstürme: Antwort auf hohe Mauern
		for i in mini(3, 1 + int((n - TOWER_NIGHT) / 7.0)):
			kinds.append("siege_tower")
	for i in 1 + int(n / 4.0):   # Leiterträger
		kinds.append("ladder")
	if boss_wave(n) and n % 10 == 0:   # alle 10 Wellen führt der Schwarze Ritter an
		kinds.append("dark_knight")
	elif boss_wave(n):   # sonst alle 5 Wellen ein Ork-Häuptling
		kinds.append("chief")
	else:   # später hat jede Welle einen Schwerpunkt: ein paar mehr von einer Art
		for i in 2 + int(n / 4.0):
			kinds.append(_wave_focus(n))
	return kinds


## Wellengegner sind zäher als normal: Welle 1 normal, Welle 2 +10 %, dann +15 %, danach je Welle nur noch +5 %
## (Anzahl, Leben und Stufe steigen zusammen – jedes einzeln flach, damit es nicht ausufert).
func wave_hp_mult(n: int) -> float:
	if n <= 1:
		return 1.0
	if n == 2:
		return 1.1
	return 1.15 + 0.05 * maxi(0, n - 3)


## Trupps der Nacht nach Stärke (1 = schwach, 2 = mittel, 3 = stark): Jede Nacht würfelt aus den Stärkegruppen.
## kinds: Gegnerarten des Trupps (öfter genannt = häufiger)
const TROOPS := {
	"rats": {"name": "Rat Swarm", "tier": 1, "kinds": ["rat"]},
	"wolves": {"name": "Wolf Pack", "tier": 1, "kinds": ["wolf", "wolf", "rat"]},
	"bones": {"name": "Bone Wights", "tier": 1, "kinds": ["skeleton_small", "skeleton_small", "skeleton"]},
	"orcs": {"name": "Orc Band", "tier": 2, "kinds": ["orc", "orc", "orc_archer"]},
	"spiders": {"name": "Spider Brood", "tier": 2, "kinds": ["spider"]},
	"undead": {"name": "Undead Host", "tier": 2, "kinds": ["skeleton", "skeleton", "cultist"]},
	"cult": {"name": "Dark Cult", "tier": 2, "kinds": ["cultist", "cultist", "witch"]},
	"mountain": {"name": "Mountain Clan", "tier": 3, "kinds": ["dwarf", "dwarf", "troll"]},
	"ghosts": {"name": "Ghost Host", "tier": 3, "kinds": ["wraith", "wraith", "witch"]},
	"warband": {"name": "Orc Warband", "tier": 3, "kinds": ["orc", "orc", "orc_archer", "troll"]},
	"frost": {"name": "Ice Wolf Pack", "tier": 2, "kinds": ["ice_wolf"]},   # nur wenn der Schnee übers Lager hinausreicht
	"desert": {"name": "Scorpion Brood", "tier": 2, "kinds": ["scorpion"]},   # nur wenn die Wüste übers Lager hinausreicht
}
## Kampfkraft je Gegner (Ork = 0,8): davon hängt ab, wie viele in einen Trupp passen.
const KIND_POWER := {"rat": 0.35, "wolf": 0.6, "skeleton_small": 0.4, "skeleton": 1.0, "orc": 0.8, "orc_archer": 0.8, "spider": 1.0,
	"cultist": 0.8, "witch": 1.2, "wraith": 1.4, "dwarf": 1.5, "troll": 3.0, "ice_wolf": 0.8, "scorpion": 1.1}
## Reiter der Wellen (scripts/mount.gd): [wer im Sattel sitzt, Fellfarbe]. Sie kommen ab RIDERS_FROM, höchstens einer und je vier Nächte einer mehr.
const RIDERS := {"orc_rider": ["orc", 3], "bone_rider": ["skeleton", 2]}
const RIDER_TROOPS := {"orcs": "orc_rider", "warband": "orc_rider", "undead": "bone_rider"}
const RIDERS_FROM := 4
const TOWERS := false   # Belagerungstürme ausgeschaltet (Wunsch), der Code bleibt
const LEADERS := ["chief", "dark_knight", "ram", "ladder", "siege_tower", "siege_catapult"]   # zählen nicht zum Fußvolk


## Stufe eines Wellengegners: alle zwei Wellen eine höher, manche eine Stufe drüber.
## Stufe der Nacht-Gegner (Wellen und Streuner): erste Nacht nur Stufe 1, dann +1 je Nacht.
## Der Tag wechselt erst um 6 Uhr, also ist Nacht N die Nacht von Tag N.
func wave_level(_n := 0) -> int:
	var lv := 1 + int(maxi(0, day_count - 1) * 0.6) if day_count <= 3 else 2 + int((day_count - 3) * 0.4)   # ab Nacht 3 langsamer: etwa +1 alle 2,5 Nächte
	return lv + (1 if lv >= 4 and randf() < 0.2 else 0)


## Schwerpunkt-Gegner ab Welle 6 (reihum, damit die Wellen verschieden sind).
const WAVE_FOCUS := ["skeleton", "wolf", "spider", "wraith", "dwarf", "troll", "cultist", "orc_archer", "witch"]


func _wave_focus(n: int) -> String:
	return WAVE_FOCUS[(n - 6) % WAVE_FOCUS.size()]


## Wellen heißen nach ihrem Anführer, sonst nach dem stärksten Trupp.
const FIRST_BOSS_NIGHT := 10   # vorher führt kein Boss die Nachtwelle an


## Führt ein Boss diese Nacht an? Jede fünfte Nacht, aber erst ab Nacht 10.
func boss_wave(n: int) -> bool:
	return n % 5 == 0 and n >= FIRST_BOSS_NIGHT


func wave_name(n: int) -> String:
	if boss_wave(n) and n % 10 == 0:
		return "Knight Wave"
	if boss_wave(n):
		return "Chieftain Wave"
	var best := ""
	for id in wave_themes(n):
		if best == "" or TROOPS[id].tier > TROOPS[best].tier:
			best = id
	return TROOPS[best].name


## Trupps dieser Nacht in der Reihenfolge, in der sie kommen. Ausgewürfelt, aber je Welt und Nacht fest
## (die Ansage am Abend stimmt, auch nach dem Laden). Innerhalb einer Stärke kommt jeder Trupp dran, bevor sich einer wiederholt.
func wave_themes(n: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([world_seed, "wave", n])
	var tiers := []
	if n <= 1:
		tiers = [r.randi_range(1, 2)]
	elif n <= 4:
		tiers = [1, 2]
	elif n <= 9:
		tiers = [1, 2, 3]
	else:
		tiers = [1, 2, 3, r.randi_range(2, 3)]
	var out := []
	for t in tiers:
		var pool: Array = TROOPS.keys().filter(func(o): return TROOPS[o].tier == t and not o in ["frost", "desert"])
		var again: bool = out.any(func(o): return TROOPS[o].tier == t)   # zweiter Trupp derselben Stärke: eine andere Art
		var turn: int = n - 1 + (pool.size() / 2 if again else 0)
		var pr := RandomNumberGenerator.new()
		pr.seed = hash([world_seed, "pool", t, turn / pool.size()])
		for i in range(pool.size() - 1, 0, -1):
			var j := pr.randi_range(0, i)
			var x = pool[i]
			pool[i] = pool[j]
			pool[j] = x
		var id: String = pool[turn % pool.size()]
		if id in out:
			id = pool[(turn + 1) % pool.size()]
		out.append(id)
	for i in range(out.size() - 1, 0, -1):   # Reihenfolge mischen: mal kommt der starke Trupp zuerst, mal zuletzt
		var j := r.randi_range(0, i)
		var x = out[i]
		out[i] = out[j]
		out[j] = x
	var bt := camp_season_theme()
	if bt != "":   # Schnee/Wüste reicht übers Lager hinaus: ein Trupp kommt von dort
		out[0] = bt
	if boss_wave(n):   # Häuptling bzw. Schwarzer Ritter kommt mit seinem eigenen Trupp zuletzt
		var own := "undead" if n % 10 == 0 else "orcs"
		out.erase(own)
		if out.size() >= tiers.size():
			out.pop_back()
		out.append(own)
	return out


## "frost" / "desert", wenn Schnee bzw. Wüste ein Stück über das Lager hinaus vorgedrungen sind, sonst "".
const SEASON_WAVE_R := 22.0   # so weit rings um die Lagermitte muss alles bedeckt sein
func camp_season_theme() -> String:
	for kt in [[BIOME_SNOW, "frost"], [BIOME_DESERT, "desert"]]:
		var all := season_amount(0.0, 0.0, kt[0]) >= 0.5
		for i in 8:
			var a := TAU * i / 8.0
			if all and season_amount(cos(a) * SEASON_WAVE_R, sin(a) * SEASON_WAVE_R, kt[0]) < 0.5:
				all = false
		if all:
			return kt[1]
	return ""


## Gegner fremder Sippen durch leichte Gegner der Sippen dieser Welle ersetzen (Anzahl bleibt).
## Trupps der Nacht: [[Name des Trupps, Gegner]...]. Die Kampfkraft der Nacht wächst wie bisher und wird nach Stärke verteilt:
## schwache Trupps sind viele kleine Gegner, starke wenige zähe.
func _wave_troops(n: int) -> Array:
	var ids := wave_themes(n)
	var power: float = (6.0 + 3.2 * (n - 1) + 0.12 * (n - 1) * (n - 1)) * Game.rule("count") * 0.75 * {"mist": 0.9, "greed": 1.5}.get(pact, 1.0) * (1.3 if nights.tonight() == "blood" else 1.0) * story.wave_mult() * (1.25 if Game.rules.get("totem", "") == "gold" else 1.0) * get_node("Camp/Totem").lure()
	if n >= 3 and Game.rule("count") < 1.0:   # Leicht und Normal: ab der dritten Nacht deutlich sanfter
		power *= 0.75
	var share := {1: 0.8, 2: 1.0, 3: 1.2}
	var total := 0.0
	for id in ids:
		total += share[TROOPS[id].tier]
	var out := []
	for id in ids:
		var pool: Array = TROOPS[id].kinds
		var left: float = power * share[TROOPS[id].tier] / total
		var troop := []
		while left > 0.15 and troop.size() < 40:
			var k: String = pool.pick_random()
			if KIND_POWER[k] > left + 0.5:   # zu stark für den Rest: der Schwächste dieses Trupps
				for p in pool:
					if KIND_POWER[p] < KIND_POWER[k]:
						k = p
			troop.append(k)
			left -= KIND_POWER[k]
		out.append([TROOPS[id].name, troop])
	# Anführer zum letzten Trupp (das ist ihr eigener); Rammböcke, Leitern und Katapulte zu den Orks,
	# sonst zu denen, die mit Gerät umgehen – nie zu Ratten, Wölfen oder Spinnen, solange jemand anderes kommt
	var at := out.size() - 1
	for crew in ["bones", "ghosts", "cult", "undead", "mountain", "orcs", "warband"]:
		if crew in ids:
			at = ids.find(crew)
	for k in _wave_kinds(n):
		if k in ["chief", "dark_knight"] and not boss_wave(n):
			continue
		if k in LEADERS:
			out[out.size() - 1 if k in ["chief", "dark_knight"] else at][1].append(k)
	if n >= RIDERS_FROM:
		for i in ids.size():
			var riders := 1 + int(n / 4.0) if RIDER_TROOPS.has(ids[i]) else 0
			var foot: Array = out[i][1]
			var j := foot.size() - 1
			while riders > 0 and j > 0:   # zwei Fußkämpfer weniger, dafür ein Reiter: die Stärke der Nacht bleibt gleich
				if foot[j] == RIDERS[RIDER_TROOPS[ids[i]]][0]:
					var other := foot.find(foot[j])
					foot[j] = RIDER_TROOPS[ids[i]]
					riders -= 1
					if other < j and foot.size() > 4:
						foot.remove_at(other)
						j -= 1
				j -= 1
	var witches := 2 + int(n / 4.0)   # jede ruft Skelette: zwei Trupps voller Hexen wären eine Lawine
	for t in out:
		for i in t[1].size():
			if t[1][i] == "witch":
				witches -= 1
				if witches < 0:
					t[1][i] = "skeleton"
	return out


func _start_wave() -> void:
	if story.ending == "burn":   # niemand ruft sie mehr
		return
	wave += 1
	var boss := boss_wave(wave)
	var sides := raid.plan(wave)
	var a0: float = sides[0].a
	Game.wave_dir = Vector3.INF
	net_send("wdir", [Vector3.INF])
	if nights.tonight() == "calm":   # stille Nacht: niemand, oder ein einziger starker Gegner
		wave_title = nights.title()
		if rng.randf() < 0.5:
			nights.spawn_leader(a0, [])
		return
	# Etappen: die Welle kommt in Trupps nacheinander, jeder aus einer anderen Richtung
	var plan := _wave_troops(wave)
	var troops := plan.map(func(t): return t[1])
	var names := plan.map(func(t): return t[0])
	wave_title = " + ".join(names)
	var stages := troops.size()
	announce_all(" + ".join(names) if names.size() > 1 else names[0], "horn", -2.0)   # Mitternacht: z. B. "Ork-Welle" oder "Ork-Welle + Wilde Welle"
	if not boss:
		nights.maybe_leader(a0, troops.reduce(func(l, t): return l + t, []))
	for si in stages:
		var troop: Array = troops[si]
		var ga: float = sides[si].a
		if si == 0:
			_spawn_troop(troop, ga, sides[0].want)
			continue
		_send_later(STAGE_DELAY * si, names[si], troop, ga, sides[si].want)
	if boss:   # Häuptlingswelle: Verstärkung fällt später von der Seite ein
		var a1 := a0 + (PI * 0.6 if rng.randf() < 0.5 else -PI * 0.6)
		var late := []
		for k in REINFORCE:
			for i in REINFORCE[k]:
				late.append(k)
		_send_later(REINFORCE_DELAY, "Reinforcements", late, a1, "")


var late_troops: Array = []   # Trupps, die noch unterwegs sind: [Sekunden, Name, Gegner, Winkel, Ziel]; steht im Spielstand


func _send_later(secs: float, title: String, troop: Array, a: float, want: String) -> void:
	late_troops.append([secs, title, troop, a, want])
	wave_alive += troop.size()   # schon mitzählen, damit die Welle nicht vorher als besiegt gilt


func _tick_troops(delta: float) -> void:
	for t in late_troops.duplicate():
		t[0] -= delta
		var over := game_over or wave_paid >= wave   # Welle schon vorbei (6 Uhr): kein Nachzügler-Trupp
		if t[0] > 0.0 and not over:
			continue
		late_troops.erase(t)
		wave_alive -= t[2].size()
		if over:
			continue
		announce_all(t[1], "horn", -2.0)
		if t[1] == "Reinforcements":   # fallen ohne Sammeln direkt von der Seite ein
			for k in t[2]:
				_wave_spawn(k, _edge_pos(t[3] + rng.randf_range(-0.4, 0.4)))
		else:
			_spawn_troop(t[2], t[3], t[4])


const CATAPULT_NIGHT := 9
const TOWER_NIGHT := 12
const STATS_RAM := {"ram": true, "siege_tower": true, "siege_catapult": true}   # warten nicht am Sammelpunkt
const STAGE_DELAY := 45.0   # Sekunden zwischen den Trupps einer Welle


## Ein Trupp einer Welle: kommt am Rand an, sammelt sich kurz und greift dann an.
func _spawn_troop(troop: Array, ga: float, want := "") -> void:
	var until := Time.get_ticks_msec() / 1000.0 + 18.0
	var flank := ga + (1.0 if rng.randf() < 0.5 else -1.0)   # Reiter umgehen das Dorf und fallen ein, wenn die Verteidiger vorn gebunden sind
	for i in troop.size():
		var kind: String = troop[i]
		var e = _wave_spawn(kind, _edge_pos(ga + rng.randf_range(-0.35, 0.35)))
		if e:
			raid.send(e, want, i)
		if e and not STATS_RAM.has(kind):
			var rp := Vector3(cos(ga) * 52.0 + rng.randf_range(-5, 5), 0, sin(ga) * 52.0 + rng.randf_range(-5, 5))
			rp.y = ground_y(rp.x, rp.z) + 0.5
			e.rally = rp
			e.rally_until = until
			if e.mount:
				e.rally = Vector3(cos(flank) * 58.0 + rng.randf_range(-4, 4), 0, sin(flank) * 58.0 + rng.randf_range(-4, 4))
				e.rally_until = until + 10.0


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
	var on: Array = RIDERS.get(kind, [])
	var e = _spawn_enemy(kind if on.is_empty() else on[0], pos)
	if not on.is_empty():
		e.set_mount(on[1])
	e.set_level(wave_level(wave))
	e.add_to_group("wave_foes")   # bleibt auch nach 6 Uhr am Leben (wave_dawn)
	e.killed.connect(_on_wave_enemy_killed)
	wave_alive += 1
	return e


## Richtung des ersten Trupps der nächsten Welle.
func next_angle() -> float:
	return raid.plan(wave + 1)[0].a


const DIR_NAMES := ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]


## Wachturm: zwei Stunden vor Mitternacht läutet die Glocke und verrät die Richtung.
func _ring_bell() -> void:
	if Net.is_client() or nights.tonight() == "calm" or story.ending == "burn":
		return   # Ansage und Richtung kommen vom Host (announce, wdir)
	var towers := get_tree().get_nodes_in_group("watchtowers")
	if towers.is_empty():   # ohne Wachturm keine Glocke und keine Richtung, aber die Warnung kommt (sonst überrascht die erste Welle)
		announce_all("The %s comes at midnight!\nBuild a watchtower to learn from where." % wave_name(wave + 1), "horn", -8.0)
		return
	var a := next_angle()
	var p := Vector3(cos(a), 0, sin(a)) * 105.0
	Game.wave_dir = p
	net_send("wdir", [p])
	var deg := fposmod(rad_to_deg(atan2(p.x, -p.z)), 360.0)
	var dn: String = DIR_NAMES[int(round(deg / 45.0)) % 8]
	announce_all("The bell tolls!
The %s comes at midnight from the %s." % [wave_name(wave + 1), dn], "bell", -4.0)
	for t in towers:
		var b: Node3D = t.get_node_or_null("Bell")
		if b:
			var tw := t.create_tween().set_loops(6)
			tw.tween_property(b, "rotation:z", 0.5, 0.18)
			tw.tween_property(b, "rotation:z", -0.5, 0.36)
			tw.tween_property(b, "rotation:z", 0.0, 0.18)


## Große Meldung mit Klang bei allen Spielern (Wellen entscheidet der Host).
func announce_all(text: String, snd := "", vol := 0.0) -> void:
	Game.announce(text)
	if snd != "":
		Sfx.ui(snd, vol)
	net_send("announce", [text, snd, vol])


## Um 6 Uhr: die Nacht ist überstanden, es gibt den Wellenlohn. Übrige Gegner leben weiter (Punkte auf der Karte).
func wave_dawn() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("wave_foes"):
		if e.hp > 0 and not e.is_queued_for_deletion():
			n += 1
	_pay_wave()
	for e in get_tree().get_nodes_in_group("leaders"):   # bei Tageslicht verschwindet der Anführer
		if e.hp > 0:
			e.flee()
	if n > 0:
		Game.notify_all("%d enemies are still alive – see the pulsing dots on the map (M)" % n)
	return n


var wave_title := ""   # Trupps der laufenden Nacht, für die Siegmeldung
var wave_paid := 0   # bis zu welcher Welle die Belohnung schon ausgezahlt ist (nur einmal je Welle)


func _on_wave_enemy_killed(e: Node) -> void:
	wave_alive -= 1
	var tot = get_node("Camp/Totem")
	if tot.kind == "blood" and tot.is_alive():
		tot.hp = minf(tot.max_hp, tot.hp + 3.0)
	if wave_alive <= 0:
		if wave_paid < wave and not game_over and not e.has_meta("escaped") and player and e.global_position.distance_to(player.global_position) < 60.0:
			Game.slow_motion([[0.25, 1.0], [0.55, 0.35]])   # der letzte Gegner der Nacht fällt
		_pay_wave()


## Wellenbelohnung (einmal je Welle): wenn alle besiegt sind oder spätestens um 6 Uhr.
func _pay_wave() -> void:
	if wave_paid < wave and not game_over:
		wave_paid = wave
		var gold := roundi((30 + wave * 1.5) * Game.rule("gold") * (1.5 if pact == "greed" else 1.0) * {"blood": 1.5, "calm": 0.5}.get(nights.tonight(), 1.0) * (1.4 if Game.rules.get("totem", "") == "gold" else 1.0) * (1.4 if story.ending == "feed" else 1.0))   # Wellenlohn (Tage sind 1,5x so lang: Lohn 1,5x): ohne Abschüsse etwa 35–60 Gold je Nacht
		_set_totem_gold(totem_gold + gold, false)   # liegt am Totem, bis es jemand holt (gemeinsame Kasse)
		Game.waves_done = maxi(Game.waves_done, wave)
		if wave_title == "":   # mitten in der Nacht geladen
			wave_title = " + ".join(wave_themes(wave).map(func(id): return TROOPS[id].name))
		announce_all("Night %d repelled! %s\nGrateful travellers left %d gold at the beacon." % [wave, wave_title, gold], "victory", -3.0)
		story.night_paid()


## Wie stark das Signalfeuer gerade brennt: tagsüber gar nicht, von der Dämmerung an immer mehr, um Mitternacht lodert es
## am höchsten, danach sinkt es bis zum Morgen auf Glut. Es brennt die ganze Nacht, auch wenn das Gold schon geholt ist.
func totem_fire() -> float:
	if hour >= 12.0:
		return smoothstep(18.5, 20.0, hour) * lerpf(0.45, 1.0, smoothstep(19.0, 24.0, hour))
	return lerpf(1.0, 0.4, smoothstep(0.5, 6.0, hour)) * (1.0 - smoothstep(6.0, 7.0, hour))


func _totem_fire_tick(delta: float) -> void:
	if hour >= 12.0 and hour < 19.0:
		fire_out = false
	if pact != "" and hour >= 7.0 and hour < PACT_FROM:
		pact = ""
	var want := totem_fire()
	if pyre.power != want:
		pyre.set_power(want if pyre.power < 0.0 else move_toward(pyre.power, want, delta * 0.3))
	if get_node("Camp/Totem").vision_t <= 0.0:   # Segen: die Flammen bleiben die ganze Nacht grünlich
		var green: float = minf(0.65, pyre.power) if pact != "" and pact != "greed" else 0.0
		if absf(pyre.spirit - green) > 0.001:
			pyre.set_spirit(move_toward(pyre.spirit, green, delta * 0.5))


const PACT_FROM := 16.0   # ab dieser Stunde bis Mitternacht nimmt das Totem ein Opfer für die Nacht an


func pact_open() -> bool:
	return story.ending != "burn" and pact == "" and hour >= PACT_FROM and Game.intro_done() and not game_over


## Opfer für die Nacht: der Host entscheidet (nur eines je Nacht), bezahlen muss, wer gefragt hat (peer, 0 = der Host selbst).
func ask_pact(id: String, peer := 0) -> void:
	if Net.is_client():
		net_send("pactask", [id, multiplayer.get_unique_id()])
	elif pact == "" and hour >= PACT_FROM and id == get_node("Camp/Totem").offer():
		_set_pact(id, peer == 0)
		net_send("pact", [id, peer])


func _set_pact(id: String, mine: bool) -> void:
	pact = id
	story.given += 1
	var tot := get_node("Camp/Totem")
	if mine:
		Game.remove_items(tot.price(id))
	tot.bless(id)


func _set_totem_gold(n: int, out: bool) -> void:
	totem_gold = n
	fire_out = out
	net_send("totemgold", [n, out])


## Lohn abholen (E am Totem): nur der Host zahlt aus, sonst gäbe es ihn doppelt.
func take_totem_gold() -> void:
	if Net.is_client():
		net_send("totemtake", [])
	elif totem_gold > 0:
		var n := totem_gold
		_set_totem_gold(0, true)
		Game.add_money(n)
		Game.notify_all("+%d gold from the beacon" % n)


## Fällt auch nur ein Bewohner, ist das Spiel verloren.
func _on_inhabitant_died(npc: Node) -> void:
	if game_over or Net.is_client():   # Mitspieler: über Sieg und Niederlage entscheidet der Host
		return
	game_over = true
	var ws := end_stats()
	net_send("gameover", [npc.title(), ws])
	_show_end(npc.title(), ws)


## Werte für die Übersicht am Spielende (gemeinsam für alle Spieler).
func end_stats() -> Dictionary:
	return {"Days survived": day_count, "Waves repelled": Game.waves_done, "Enemies defeated": kill_count,
		"Castles conquered": castles_won.size(), "Workers": get_tree().get_nodes_in_group("workers").size(), "Gold": Game.money}


func _show_end(who: String, ws: Dictionary) -> void:
	game_over = true
	Game.announce("The %s has fallen!\nThe camp is lost..." % who)
	if player and player.hud:
		var fresh: Array = Game.Profile.bank(self, {"lost": 1})
		player.hud.show_end("The camp is lost", ws, _end_continue, "New world")
		player.hud.end_note("The tower fell and the fire went out. But somebody wrote your name into the keeper's log.", Color(1, 0.9, 0.8))
		player.hud.end_echoes(fresh)
		player.hud.add_end_row(Net.my_name if Net.active else "You", Game.stats)
		# Übersicht gleich zeigen; „Zuschauen“ blendet sie aus, Enter holt sie wieder
		player.game_ended = true
		player.start_spectating(-1.0, false)
	Net.share_stats()


func _end_continue() -> void:
	Game.reset()
	if Net.active:   # Mehrspieler: alle zurück ins Hauptmenü
		Net.leave()
		Net.leave_reason = "The camp is lost."
		get_tree().change_scene_to_file("res://menu.tscn")
		return
	Game.again = true   # gleich zur Auswahl: neue Freischaltungen warten dort
	get_tree().change_scene_to_file("res://menu.tscn")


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
## Maße je Art: hw = halbe Raumbreite, rl = Raumlänge, depth = Bodentiefe. Die Zwergenmine ist weitläufiger
## (breiter, länger, höher, mit Nischen in den Wänden).
const DG_DIM := {"temple": {"hw": 4, "rl": 9, "depth": 6}, "dwarf": {"hw": 7, "rl": 13, "depth": 8}}


func _dg_hw(d: Dictionary) -> int:
	return DG_DIM[d.kind].hw


func _dg_rl(d: Dictionary) -> int:
	return DG_DIM[d.kind].rl


func _dg_len(d: Dictionary) -> int:
	return DG_ROOMS * (_dg_rl(d) + 1) - 1


func _dg_depth(d: Dictionary) -> int:
	return DG_DIM[d.kind].depth


## Mine: Lavagraben im dritten Raum (Zellen um die Raummitte).
func _dg_lava(d: Dictionary, u: int, v: int) -> bool:
	var rl := _dg_rl(d)
	if d.kind != "dwarf" or v == 0 or u / (rl + 1) != 2:
		return false
	var c := (rl - 1) / 2
	return absi(u % (rl + 1) - c) <= 1
const DG_INFO := {
	"temple": {"name": "Cultist Temple", "floor": Tex.COBBLE, "keys": ["key_t1", "key_t2", "key_t3"], "flame": Color(0.7, 0.3, 1.0)},
	"dwarf": {"name": "Dwarven Mine", "floor": Tex.GRAVEL, "keys": ["key_d1", "key_d2", "key_d3"], "flame": Color(1.0, 0.6, 0.25)},
}
var dungeons: Array = []
var dungeon_doors: Array = []   # Reihenfolge gleich bei allen Spielern (Mehrspieler, Spielstand)


## Höhle mit sicherem Abstand zum Meer (die Küste beginnt etwa 40 Felder vor dem Rand).
const SEA_KEEP := 50
func _mine_inland(m: Dictionary) -> bool:
	if river and m.zone.keys().any(func(q): return river_out(q.x, q.y) < 14.0):   # nachträglich verlegte Höhlen (_lower_mines)
		return false
	return m.cells.keys().all(func(q): return maxi(absi(q.x), absi(q.y)) < HALF - SEA_KEEP)


## Plätze suchen (eigener Zufall: die übrige Welt bleibt bei gleichem Seed gleich).
func _plan_dungeons() -> void:
	var dr := RandomNumberGenerator.new()
	dr.seed = world_seed + 4111
	for kind in ["dwarf", "temple"]:
		var ring := Vector2(_sp(140.0), _sp(190.0)) if kind == "dwarf" else Vector2(_sp(125.0), _sp(185.0))
		var best := {}
		for t in 600:
			var a := dr.randf() * TAU
			if kind == "dwarf":   # Zwergenmine nur ganz unten auf der Karte (Süden, flaches Gelände); erst später überall
				a = PI / 2.0 + dr.randf_range(-0.45, 0.45) if t < 400 else a
			elif t >= 600:
				break
			var r := dr.randf_range(ring.x, ring.y)
			var p := Vector2(cos(a), sin(a)) * r
			if kind == "temple":   # Kultistentempel nur ganz unten auf der Karte (Süden), mit Abstand zum Meer
				p = Vector2(dr.randf_range(-HALF + 90.0, HALF - 90.0), dr.randf_range(HALF - 125.0, HALF - 95.0))
			# Eingang zeigt zum Lager, die Räume reichen nach außen
			var fwd := Vector2i(signi(roundi(p.x)), 0) if absf(p.x) >= absf(p.y) else Vector2i(0, signi(roundi(p.y)))
			var origin := Vector2i(roundi(p.x), roundi(p.y))
			var d := {"kind": kind, "origin": origin, "fwd": fwd, "side": Vector2i(-fwd.y, fwd.x), "name": DG_INFO[kind].name}
			var mid := Vector2(origin + fwd * (_dg_len(d) / 2 - 4))
			var far := Vector2(origin + fwd * _dg_len(d)) + Vector2(d.side) * 10.0
			if coast_d(far.x, far.y) > HALF - SEA_KEEP or coast_d(origin.x, origin.y) > HALF - SEA_KEEP:
				continue   # sicherer Abstand zum Meer
			if (mid.length() > HALF - 30 and kind != "temple") or Vector2(origin).length() < _sp(80.0):
				continue
			if _dg_clear(d, mid):
				best = d
				break
		if not best.is_empty():
			best.center = best.origin + best.fwd * (_dg_len(best) / 2 - 4)   # für Karte und Abstände
			dungeons.append(best)


func _dg_clear(d: Dictionary, mid: Vector2) -> bool:
	for o in ruins + caves + camps + lakes + dungeons:
		var extra: float = castle_style(o).r + 12.0 if o in caves else (CAMP_RING + 8.0 if o in camps else (o.get("r", 0.0) + 10.0 if o in lakes else 14.0))
		if Vector2(o.center).distance_to(mid) < 26.0 + (_dg_len(d) - DG_LEN) * 0.5 + extra:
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


func _dg_type(d: Dictionary, u: int, v: int) -> String:
	if u >= -DG_RAMP and u <= -1 and absi(v) <= 1:
		return "ramp"
	var hw := _dg_hw(d)
	var rl := _dg_rl(d)
	if u < 0 or u >= _dg_len(d) or absi(v) > hw + 1:
		return ""
	var lu := u % (rl + 1)
	if lu == rl:
		return "door" if absi(v) <= 1 else ""
	if absi(v) == hw + 1:
		# Mine: Nischen in den Felswänden (nicht an Fackeln, Balken und Lavagraben)
		if d.kind == "dwarf" and lu in [2, 3, 4, 8, 9, 10] and _hash01(u, v * 7, d.origin.x + d.origin.y * 3) < 0.55:
			return "room"
		return ""
	return "room"


## Zelle in einem Dungeon: {"d", "t" (room/door/ramp/wall), "u", "v"} oder {}.
func dungeon_cell(x: int, z: int) -> Dictionary:
	if _soft_cell(x, z):
		return {}
	for d in dungeons:
		var l := _dg_local(d, x, z)
		if l.x < -DG_RAMP - 1 or l.x > _dg_len(d) or absi(l.y) > _dg_hw(d) + 2:
			continue
		var t := _dg_type(d, l.x, l.y)
		return {"d": d, "t": t if t != "" else "wall", "u": l.x, "v": l.y}
	return {}


## Steht der Punkt unten in einem Gewölbe (unter der Decke)? Dann den Dungeon, sonst {}.
func in_dungeon(p: Vector3) -> Dictionary:
	var c := dungeon_cell(floori(p.x), floori(p.z))
	if not c.is_empty() and c.t in ["room", "door"] and p.y < c.d.h - 2.2:
		return c.d
	return {}


## Gelände: Räume und Treppe ausgehoben, drumherum eben auf Eingangshöhe.
## Höhe der Oberfläche für die Karte: über Höhlengängen und Dungeonräumen zählt das Gelände darüber,
## nicht der Gang darunter (sonst zeichnet die Karte die Gänge nach).
## Oberfläche der ganzen Welt für die Karte: über Höhlen- und Gewölbegängen das Gelände darüber.
func map_surface() -> PackedInt32Array:
	var s := heights.duplicate()
	for i in s.size():
		if _hard_cache.is_empty() or _hard_cache[i] != 1:
			s[i] = map_surface_h(i % SIZE - HALF, i / SIZE - HALF)
	return s


## Eine Zeile des Geländebilds (läuft auf mehreren Kernen: nur lesen).
func map_row(z: int, surf: PackedInt32Array, bloom: FastNoiseLite) -> PackedByteArray:
	var n := SIZE
	var half := HALF
	var wz := z - half
	var bn := _biome_n
	var veg: FastNoiseLite = veg_noise.duplicate()
	var out := PackedByteArray()
	out.resize(n * 3)
	# Oberfläche dieser Zeile und der beiden Nachbarzeilen: über Höhlen- und Dungeongängen zählt das Gelände darüber
	var h0 := PackedInt32Array()
	h0.resize(n + 2)
	var h1 := h0.duplicate()
	var h2 := h0.duplicate()
	for x in n:
		if z > 0:
			h0[x + 1] = surf[x + (z - 1) * n]
		h1[x + 1] = surf[x + z * n]
		if z < n - 1:
			h2[x + 1] = surf[x + (z + 1) * n]
	for x in n:
		var wx := x - half
		var h: int = h1[x + 1]   # Höhlengang unter der Erde: Wiese darüber, keine Spirale
		var c := Color(0.32, 0.5, 0.22).lightened(clampf((h - 4) * 0.022, -0.15, 0.4))
		if true:
			# Relief: Hänge zum Licht (Nordwest) heller, abgewandte dunkler; Höhenlinien alle 4 Stufen
			var slope: int = h0[x] - h2[x + 2]
			# sanfter als früher: kleine Stufen sahen auf der Karte wie steile Hänge aus
			c = c.lightened(clampf(slope * 0.03, 0.0, 0.2)) if slope > 0 else c.darkened(clampf(-slope * 0.03, 0.0, 0.2))
			if h / 4 != h1[x + 2] / 4 or h / 4 != h2[x + 1] / 4:
				c = c.darkened(0.06 if h < 12 else 0.12)   # Höhenlinien: im Flachland nur angedeutet
		c = c.lerp(Color(0.86, 0.78, 0.6), 0.12)   # leicht pergamentfarben
		# Biome: zart eingefärbt (Schnee hellblau-weiß, Wüste sandfarben), Grenze als feine dunkle Linie
		var bx := x / BIOME_RES
		var bz := z / BIOME_RES * bn
		var sn := _biome_snow[bx + bz]
		var sa := _biome_sand[bx + bz]
		if sn > 0.0:
			c = c.lerp(Color(0.86, 0.91, 0.97), sn * 0.65)
		if sa > 0.0:
			c = c.lerp(Color(0.84, 0.7, 0.44), sa * 0.65)
		var bm := 1 if sn > 0.5 else (2 if sa > 0.5 else 0)
		if bm == 0 and ((wx * 73856093) ^ (wz * 19349663)) & 15 < 3 and veg.get_noise_2d(wx, wz) < FOREST:
			var bl := smoothstep(0.3, 0.45, bloom.get_noise_2d(wx + 0.5, wz + 0.5))
			if bl > 0.4:   # Blumenwiese: zarte bunte Tupfer
				c = c.lerp(BLOSSOM_COLS[bloom_species(wx, wz, 0.0)], 0.45 * bl)
		if (x + z) % 3 != 0 and (x % BIOME_RES == BIOME_RES - 1 or z % BIOME_RES == BIOME_RES - 1):   # nur am Rand eines Kartenpixels kann die Art wechseln
			var r := mini((x + 1) / BIOME_RES, bn - 1) + bz
			var u := bx + mini((z + 1) / BIOME_RES, bn - 1) * bn
			if bm != (1 if _biome_snow[r] > 0.5 else (2 if _biome_sand[r] > 0.5 else 0)) or bm != (1 if _biome_snow[u] > 0.5 else (2 if _biome_sand[u] > 0.5 else 0)):
				c = c.darkened(0.45)
		if h < SEA_Y and coast_d(wx + 0.5, wz + 0.5) > HALF - SEA_BAND:   # Meer (runde Inselecken wie im Gelände): blau, nach außen tiefer
			c = Color(0.3, 0.5, 0.74).darkened(clampf((SEA_Y - h) * 0.05, 0.0, 0.3))
			if h >= 0:
				c = c.lightened(0.2)   # seichtes Wasser am Strand
		out[x * 3] = int(clampf(c.r * 255.0, 0.0, 255.0))
		out[x * 3 + 1] = int(clampf(c.g * 255.0, 0.0, 255.0))
		out[x * 3 + 2] = int(clampf(c.b * 255.0, 0.0, 255.0))
	return out


func map_surface_h(x: int, z: int) -> int:
	var m := mine_at(x, z)
	if not m.is_empty():
		return m.h0 + roundi(m.get("hill", {}).get(Vector2i(x, z), 0.0))
	for d in dungeons:
		var l := _dg_local(d, x, z)
		if l.x >= -DG_RAMP - 1 and l.x <= _dg_len(d) and absi(l.y) <= _dg_hw(d) + 2:
			return d.h
	return h_at(x, z)


func _dungeon_height(x: int, z: int, h: float) -> float:
	for d in dungeons:
		var l := _dg_local(d, x, z)
		var du := maxi(maxi(-DG_RAMP - 1 - l.x, l.x - _dg_len(d)), 0)
		var dv := maxi(absi(l.y) - _dg_hw(d) - 2, 0)
		var dist := Vector2(du, dv).length()
		if dist > 10.0:
			continue
		var t := _dg_type(d, l.x, l.y)
		if t == "room" or t == "door":
			if _dg_lava(d, l.x, l.y):
				return d.h - _dg_depth(d) - 1   # Lavagraben
			return d.h - _dg_depth(d)
		if t == "ramp":
			return d.h - roundi((l.x + DG_RAMP + 1) * _dg_depth(d) / float(DG_RAMP + 1))
		if dist <= 3.0:
			return d.h
		return lerpf(d.h, h, (dist - 3.0) / 7.0)
	return h


## Wandkachel im Dungeon: Tempel aus Ziegeln, Mine aus Fels.
func _dg_wall_tex(d: Dictionary) -> int:
	if d.kind == "temple":
		return Tex.CRACKED_BRICK
	return Tex.CAVE_STONE   # Erz und Moos als bunte Kacheln gibt es nicht mehr: davor steht die Schale aus dungeon_deco


func _wall_tex(dgc: Dictionary, x: int, y: int, z: int, h: int, mm: Dictionary) -> int:
	if not dgc.is_empty():
		return _dg_wall_tex(dgc.d)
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
	var top_st := SurfaceTool.new()   # Boden wie ringsum: in der Wüste Sand statt Gras
	top_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: float = d.h
	var low: float = d.h - 2
	var ceil_tex: int = Tex.CRACKED_BRICK if d.kind == "temple" else Tex.CAVE_STONE
	var hw := _dg_hw(d)
	for u in range(0, _dg_len(d)):
		for v in range(-hw - 1, hw + 2):
			var t := _dg_type(d, u, v)
			if t != "room" and t != "door":
				continue
			var a := _dg_pos(d, u - 0.5, v - 0.5, 0)
			var b := _dg_pos(d, u + 0.5, v - 0.5, 0)
			var c := _dg_pos(d, u + 0.5, v + 0.5, 0)
			var e := _dg_pos(d, u - 0.5, v + 0.5, 0)
			var w := _dg_pos(d, u, v, 0)
			_quad(top_st, Vector3(a.x, top, a.z), Vector3(b.x, top, b.z), Vector3(c.x, top, c.z), Vector3(e.x, top, e.z), Vector3.UP, _grey(floori(w.x), 0, floori(w.z), 0.0), Tex.GRASS_TOP)
			_quad(st, Vector3(a.x, low, a.z), Vector3(e.x, low, e.z), Vector3(c.x, low, c.z), Vector3(b.x, low, b.z), Vector3.DOWN, _grey(floori(w.x), 1, floori(w.z), 0.35), ceil_tex)
			if u == 0 and absi(v) <= 1:   # Sturz über dem Eingang (zur Treppe hin)
				_quad(st, Vector3(a.x, low, a.z), Vector3(a.x, top, a.z), Vector3(e.x, top, e.z), Vector3(e.x, low, e.z), Vector3(-d.fwd.x, 0, -d.fwd.y), _grey(floori(w.x), 2, floori(w.z), 0.1), ceil_tex)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _block_material()
	add_child(mi)
	var tmi := MeshInstance3D.new()
	tmi.mesh = top_st.commit()
	tmi.material_override = _terrain_material()
	mi.add_child(tmi)
	var body := StaticBody3D.new()
	for m in [mi, tmi]:
		var cs := CollisionShape3D.new()
		var shape: ConcavePolygonShape3D = m.mesh.create_trimesh_shape()
		shape.backface_collision = true
		cs.shape = shape
		body.add_child(cs)
	mi.add_child(body)


func _dg_floor(d: Dictionary) -> float:
	return d.h - _dg_depth(d)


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
		DungeonDeco.portal(self, d, u0)
	else:
		var wood := Color(0.38, 0.26, 0.14)
		var cave := ResourceLoader.exists("res://assets/models/cave_entrance.glb")
		if cave:   # Höhleneingang (Rückwand entfernt) über dem Treppenabgang
			var portal := Node3D.new()
			portal.name = "MinePortal"
			_model_parts(portal, "res://assets/models/cave_entrance.glb")
			portal.position = _dg_pos(d, u0 + 0.5, 0.0, top)
			portal.rotation.y = atan2(-d.fwd.x, -d.fwd.y)   # Vorderseite (+Z) zeigt hinaus
			portal.scale = Vector3.ONE * 1.5
			add_child(portal)
			# beidseitig sichtbar (Mauern sind hinten offen) und begehbare Kollision am Modell
			var body := StaticBody3D.new()
			portal.add_child(body)
			for mi in portal.find_children("*", "MeshInstance3D", true, false):
				for s in mi.mesh.get_surface_count():
					var mat = mi.get_active_material(s)
					if mat is BaseMaterial3D:
						mat = mat.duplicate()
						mat.cull_mode = BaseMaterial3D.CULL_DISABLED
						mi.set_surface_override_material(s, mat)
				var shape: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
				shape.backface_collision = true
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				cs.global_transform = mi.global_transform
		for sv in [-1.7, 1.7]:
			if not cave:
				_dg_part(d, Vector3(0.35, 3.4, 0.35), wood, u0, sv, top + 1.7)
		if not cave:
			_dg_part(d, Vector3(4.2, 0.45, 0.45), wood.darkened(0.15), u0, 0.0, top + 3.4, false)
		# Lore mit Erz neben dem Eingang (alte Klötze, nur ohne Höhleneingang-Modell)
		var cart_u := u0 - 1.5
		for k in (0 if cave else 1):
			_dg_part(d, Vector3(1.4, 0.7, 0.9), Color(0.3, 0.3, 0.32), cart_u, 3.2, top + 0.6)
			_dg_part(d, Vector3(1.2, 0.3, 0.7), Color(0.45, 0.35, 0.3), cart_u, 3.2, top + 1.0)
			for wu in [-0.45, 0.45]:
				for wv in [-0.5, 0.5]:
					_dg_part(d, Vector3(0.3, 0.3, 0.1), Color(0.15, 0.15, 0.15), cart_u + wu, 3.2 + wv, top + 0.2)
		for k in (0 if cave else 5):
			_dg_part(d, Vector3(0.5, 0.4, 0.5), Color(0.4, 0.38, 0.36).lerp(Color(0.6, 0.4, 0.25), float(k % 2)), u0 - 1.0 + k * 0.4, -3.3 + (k % 2) * 0.5, top + 0.2 + (k % 3) * 0.15)
		_torch_light(_dg_pos(d, u0, -1.7, top + 3.0), DG_INFO[d.kind].flame, 8.0)
		_torch_light(_dg_pos(d, u0, 1.7, top + 3.0), DG_INFO[d.kind].flame, 8.0)
	DungeonDeco.kerb(self, d)
	# Treppe hinab: Fackeln an den Wänden
	for sv in [-1.45, 1.45]:
		_torch_light(_dg_pos(d, -5.0, sv, d.h - _dg_depth(d) / 2 + 1.6), DG_INFO[d.kind].flame, 8.0)


## Ein Raum: Einrichtung, Fackeln, Gegner, Schlüssel bzw. Boss.
func _dg_room(d: Dictionary, r: int) -> void:
	var rl := _dg_rl(d)
	var hw := _dg_hw(d)
	var u0 := r * (rl + 1)            # erste Zelle des Raums
	var um := u0 + (rl - 1) / 2       # Mitte
	var f := _dg_floor(d)
	for tu in ([u0 + 1.0, um, u0 + rl - 2.0] if d.kind == "dwarf" else [u0 + 1.0, u0 + rl - 2.0]):
		_dg_torch(d, tu, -hw - 0.35, 2.3 if d.kind == "temple" else 3.0)
		_dg_torch(d, tu, hw + 0.35, 2.3 if d.kind == "temple" else 3.0)
	var keys: Array = DG_INFO[d.kind].keys
	if d.kind == "dwarf":
		_dg_mine_room(d, r, u0, um, f)
	# Wachen
	var crews := {
		"temple": [["cultist", "cultist", "skeleton", "skeleton"], ["skeleton", "skeleton", "skeleton", "wraith"], ["cultist", "cultist", "cultist", "wraith", "wraith"], []],
		"dwarf": [["dwarf", "dwarf", "dwarf", "rat"], ["dwarf", "dwarf", "dwarf", "troll"], ["dwarf", "dwarf", "dwarf", "dwarf", "rat"], []],
	}
	var crew: Array = crews[d.kind][r]
	var home := _dg_pos(d, um + (3.5 if d.kind == "dwarf" and r == 2 else 0.0), 0, f)
	for i in crew.size():
		var gu := u0 + 2.0 + (i % 3) * (rl - 4) / 2.0
		if d.kind == "dwarf" and r == 2:   # nicht im Lavagraben
			gu = u0 + [2.0, 10.5, 2.8][i % 3]
		var g = _guard_at(crew[i], _dg_pos(d, gu, (hw - 1.5) * (-1 + (i % 2) * 2), f + 0.3))
		g.home = home
		g.aggro_range = 9.0
		g.set_meta("dungeon", d.idx)
	# Schlüssel: Raum 1 und 3 trägt ein Anführer, Raum 2 liegt er in einer Truhe
	if r == 0 or r == 2:
		var lead_kind := "cultist" if d.kind == "temple" else "dwarf"
		var title := ("Gatekeeper" if r == 0 else "Ritual Master") if d.kind == "temple" else ("Foreman" if r == 0 else "Master Smith")
		var lead = _guard_at(lead_kind, home + _dg_pos(d, 2.0, 0, 0.3) - _dg_pos(d, 0, 0, 0))
		lead.home = home
		lead.aggro_range = 9.0
		lead.set_meta("dungeon", d.idx)
		lead.make_dungeon_boss(title, 3.0, 1.3, 1.15, false)
		lead.set_meta("drops", {keys[r]: 1, "gold": 6})
	elif r == 1:
		_make_chest(_dg_pos(d, u0 + rl - 1.4, hw - 0.6, f), {keys[1]: 1, "gold": 10}, "")
	else:   # letzter Raum: Boss und Schatz
		var boss_kind := "wraith" if d.kind == "temple" else "dwarf"
		var boss = _guard_at(boss_kind, _dg_pos(d, um + 1.0, 0, f + 0.3))
		boss.home = _dg_pos(d, um, 0, f)
		boss.aggro_range = 12.0
		boss.set_meta("dungeon", d.idx)
		if d.kind == "temple":
			boss.make_dungeon_boss("High Priest", 12.0, 2.0, 1.5)
			boss.set_meta("drops", {"ring_life": 1})
		else:
			boss.make_dungeon_boss("Dwarf King", 12.0, 2.0, 1.7)
			boss.set_meta("drops", {"ring_strength": 1})
		boss.set_meta("dungeon_boss", d.idx)
		var cp := _dg_pos(d, u0 + rl - 1.0, hw - 1.0, f)
		_make_chest(cp, _pool_loot("temple" if d.kind == "temple" else "dwarf", cp), "")


## Einrichtung der Räume: dungeon_deco.gd. Hier nur, was von Anfang an stehen muss (Erz zum Abbauen, Lava).
func _dg_mine_room(d: Dictionary, r: int, u0: int, um: float, f: float) -> void:
	var hw := _dg_hw(d)
	for k in 5:   # Erzadern zum Abbauen an den Wänden
		var side := -hw if k % 2 == 0 else hw
		var cell := _dg_pos(d, u0 + 1.5 + k * 2.5, side, f)
		_rock_cube(_block_material(), floori(cell.x), roundi(f), floori(cell.z), true, k % 2 == 1)
	if r == 2:   # Lavagraben quer durch den Raum, schmale Brücke in der Mitte
		var lava_mat := ShaderMaterial.new()
		lava_mat.shader = preload("res://shaders/cave_lava.gdshader")
		for sv in [-1, 1]:
			var lm := _mesh_box(Vector3(3.0, 0.1, hw) if d.fwd.x != 0 else Vector3(hw, 0.1, 3.0), lava_mat, _dg_pos(d, um, sv * (hw + 1) * 0.5, f - 0.55))
			lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(lm)
		var area := Area3D.new()
		area.set_script(preload("res://scripts/lava.gd"))
		area.collision_mask = 1 | 4   # auch Gegner, die hineingestoßen werden
		for sv in [-1, 1]:
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(2.9, 0.9, hw - 0.2) if d.fwd.x != 0 else Vector3(hw - 0.2, 0.9, 2.9)
			cs.shape = bx
			cs.position = _dg_pos(d, um, sv * (hw + 1) * 0.5, f - 0.5)   # endet unter der Kante: auf Brücke und Rand verbrennt niemand
			area.add_child(cs)
		add_child(area)
		var lt := OmniLight3D.new()
		lt.light_color = Color(1, 0.4, 0.1)
		lt.light_energy = 2.2
		lt.omni_range = 8.0
		lt.position = _dg_pos(d, um, 0, f + 1.0)
		add_child(lt)


## Verschlossene Tür zwischen Raum r und r+1: schweres Gitter (Tempel: dunkles Eisen mit Runen, Mine: Holz mit Eisenbändern).
func _dg_door(d: Dictionary, r: int) -> void:
	var u := r * (_dg_rl(d) + 1) + _dg_rl(d)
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
	DungeonDeco.gate(leaf, d.kind, r)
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
	Game.announce("%s is defeated! The treasure is yours." % dungeons[i].name)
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
		"workers5": crew().size() >= 5, "camp3": Game.camp_level >= 3,
		"castle": not castles_won.is_empty(),
		"doors": dungeon_doors.filter(func(o): return o.opened).size() >= 3,
		"nights20": Game.waves_done >= 20, "moons": ["blood", "fog", "thunder", "calm"].all(func(k): return st.get("sn_" + k, 0) > 0),
		"level20": Game.level >= 20, "rich5000": Game.money >= 5000, "castles3": castles_won.size() >= 3,
		"offer10": story.given >= 10, "refuse10": story.given == 0 and story.seen >= 10,
		"winter5": Game.rules.get("world", "") == "winter" and Game.waves_done >= 5, "moon5": Game.rules.get("world", "") == "moon" and Game.waves_done >= 5,
	}
	for dg in dungeons:
		if dg.get("cleared", false):
			done[dg.kind] = true
	for id in done:
		if done[id] and not id in Game.achievements:
			Game.unlock_achievement(id)
			return   # höchstens einer auf einmal (sonst stapeln sich die Meldungen)
