extends CharacterBody3D
## Gegner: Ork, Zwerg, Kultist (schießt lila Kugeln), Skelettkrieger
## (zerfällt in Einzelteile), Riesenratte, Höhlentroll (zäh, schlägt hart),
## Schattenwolf (schnell, im Rudel), Riesenspinne (Gift) und Schattengeist
## (raubt Ausdauer).
## Angreifer laufen zum nächsten Bewohner. Wächter wandern in ihrer Ruine
## umher; kommt der Spieler zu nahe oder greift sie an, verfolgen sie ihn
## auch weit weg von der Ruine. Bauwerke im Weg werden zerschlagen.

signal killed(enemy: Node)

const AnimUtil := preload("res://scripts/anim_util.gd")
const FxLib := preload("res://scripts/fx.gd")
const STATS := {
	"orc": {"hp": 60.0, "speed": 3.2, "damage": 8.0, "height": 2.3, "radius": 0.5, "scale": 1.15, "scene": "res://assets/models/orc_brawler.glb", "name": "Ork"},   # Meshy-Figur seit dem 24. Dezember, Bewegungen vom alten orc_rage.glb
	"dwarf": {"hp": 100.0, "speed": 2.4, "damage": 12.0, "height": 1.65, "radius": 0.45, "scale": 1.1, "scene": "res://assets/models/dwarf.glb", "name": "Dwarf"},
	"cultist": {"hp": 45.0, "speed": 2.6, "damage": 9.0, "height": 1.9, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/cultist.glb", "name": "Cultist", "ranged": true, "blood": Color(0.4, 0.02, 0.05)},
	"orc_archer": {"hp": 50.0, "speed": 3.0, "damage": 10.0, "height": 1.7, "radius": 0.45, "scale": 1.0, "scene": "res://assets/models/orc_archer.glb", "name": "Orc Archer", "ranged": true, "range": 18.0},
	"skeleton": {"hp": 75.0, "speed": 2.9, "damage": 11.0, "height": 1.85, "radius": 0.4, "scale": 1.05, "scene": "res://assets/models/skeleton.glb", "name": "Skeleton Warrior", "blood": Color(0.8, 0.77, 0.65)},
	"troll": {"hp": 260.0, "speed": 2.1, "damage": 24.0, "height": 2.8, "radius": 0.7, "scale": 1.0, "scene": "res://assets/models/troll.glb", "name": "Cave Troll", "reach": 2.3, "heavy": true, "blood": Color(0.25, 0.3, 0.15)},
	"wolf": {"hp": 35.0, "speed": 6.2, "damage": 7.0, "height": 1.1, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/wolf.glb", "name": "Shadow Wolf", "reach": 1.6},
	# Biom-Wellen: Eiswolf (Schnee) und Wüstenskorpion (Wüste) – Modelle von Wolf und Spinne, umgefärbt und größer.
	# base = verhält sich wie diese Art; tint = Färbung; shape = Maßstab je Achse (Skorpion flach und breit)
	"ice_wolf": {"hp": 48.0, "speed": 6.4, "damage": 9.0, "height": 1.3, "radius": 0.45, "scale": 1.2, "scene": "res://assets/models/wolf.glb", "name": "Ice Wolf", "reach": 1.8,
		"base": "wolf", "tint": Color(0.86, 0.9, 0.97), "skin": "res://assets/models/wolf_ice.jpg", "chill": true, "blood": Color(0.55, 0.75, 0.95)},
	"scorpion": {"hp": 75.0, "speed": 4.0, "damage": 10.0, "height": 1.1, "radius": 0.6, "scale": 1.35, "scene": "res://assets/models/spider.glb", "name": "Desert Scorpion", "reach": 2.1,
		"base": "spider", "tint": Color(1.9, 1.35, 0.7), "shape": Vector3(1.15, 0.7, 1.35), "blood": Color(0.55, 0.45, 0.15)},
	# Wild (scripts/wildlife.gd): kein Heer des Totems, sondern Rudel und Bären mit eigenem Leben
	"wild_wolf": {"hp": 34.0, "speed": 6.8, "damage": 6.0, "height": 1.1, "radius": 0.4, "scale": 0.92, "scene": "res://assets/models/wolf.glb", "name": "Wolf", "reach": 1.6, "base": "wolf", "tint": Color(1.5, 1.35, 1.15)},
	"golem": {"hp": 1500.0, "speed": 2.2, "damage": 34.0, "height": 3.4, "radius": 1.0, "scale": 1.45, "scene": "res://assets/models/golem.glb", "name": "Crystal Golem", "tint": Color(1.9, 1.8, 1.8), "reach": 3.2, "heavy": true, "boss": true, "blood": Color(0.5, 0.75, 0.9)},   # große Höhle (big_cave.gd)
	"bear": {"hp": 240.0, "speed": 5.6, "damage": 22.0, "height": 1.35, "radius": 0.6, "scale": 1.0, "scene": "res://assets/models/bear.glb", "name": "Bear", "reach": 2.0, "heavy": true},
	"spider": {"hp": 55.0, "speed": 4.2, "damage": 8.0, "height": 1.0, "radius": 0.5, "scale": 1.0, "scene": "res://assets/models/spider.glb", "name": "Giant Spider", "reach": 1.8, "blood": Color(0.35, 0.5, 0.1)},
	"wraith": {"hp": 70.0, "speed": 3.4, "damage": 10.0, "height": 2.2, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/wraith.glb", "name": "Wraith", "reach": 1.9, "blood": Color(0.5, 0.95, 0.85)},
	"king": {"hp": 6000.0, "speed": 2.0, "damage": 42.0, "height": 5.4, "radius": 1.2, "scale": 2.18, "scene": "res://assets/models/orc_chief.glb", "name": "Orc King", "reach": 3.6, "heavy": true, "boss": true, "fire": true, "blood": Color(0.35, 0.05, 0.03)},
	"chief": {"hp": 1500.0, "speed": 1.8, "damage": 32.0, "height": 4.2, "radius": 1.0, "scale": 1.68, "scene": "res://assets/models/orc_chief.glb", "name": "Orc Chieftain", "reach": 3.0, "heavy": true, "boss": true, "fire": true, "blood": Color(0.35, 0.05, 0.03)},
	"dark_knight": {"hp": 1100.0, "speed": 2.7, "damage": 28.0, "height": 2.6, "radius": 0.6, "scale": 1.05, "scene": "res://assets/models/dark_knight.glb", "name": "Black Knight", "reach": 2.6, "heavy": true, "boss": true, "blood": Color(0.3, 0.02, 0.02)},
	"ram": {"hp": 140.0, "speed": 2.4, "damage": 22.0, "height": 2.3, "radius": 0.5, "scale": 1.15, "scene": "res://assets/models/orc_brawler.glb", "name": "Battering Ram", "ram": true, "reach": 2.7},
	"ladder": {"hp": 70.0, "speed": 3.0, "damage": 8.0, "height": 2.3, "radius": 0.5, "scale": 1.15, "scene": "res://assets/models/orc_brawler.glb", "name": "Orc Ladder Carrier", "ladder": true},
	# Belagerungsgerät (scripts/siege_engine.gd): fährt und kämpft selbst, enemy.gd liefert Leben, Treffer und das Abbild beim Mitspieler
	"siege_tower": {"hp": 700.0, "speed": 1.9, "damage": 10.0, "height": 9.0, "radius": 1.35, "scale": 1.0, "name": "Siege Tower", "engine": true, "heavy": true, "blood": Color(0.45, 0.32, 0.18)},
	"siege_catapult": {"hp": 300.0, "speed": 2.2, "damage": 15.0, "height": 2.0, "radius": 0.95, "scale": 1.0, "name": "Orc Catapult", "engine": true, "heavy": true, "blood": Color(0.45, 0.32, 0.18)},
	"witch": {"hp": 80.0, "speed": 2.5, "damage": 9.0, "height": 1.9, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/witch.glb", "name": "Witch", "ranged": true, "range": 15.0, "blood": Color(0.3, 0.05, 0.35)},
	"skeleton_small": {"hp": 24.0, "speed": 3.6, "damage": 4.0, "height": 1.2, "radius": 0.3, "scale": 0.66, "scene": "res://assets/models/skeleton_small.glb", "name": "Bone Wight", "reach": 1.3, "blood": Color(0.8, 0.77, 0.65)},
	# Leute der fremden Lager (scripts/rival.gd): rot (r0) und blau (r1), dieselben Figuren wie die eigenen Arbeiter und Krieger
	"r0_king": {"hp": 450.0, "speed": 0.1, "damage": 0.0, "height": 1.4, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/king.glb", "name": "Crimson King", "base": "rival_king", "tint": Color(0.75, 0.07, 0.05), "rival": true, "still": true},
	"r0_worker": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_lumber.glb", "name": "Crimson Worker", "base": "rival_worker", "tint": Color(0.75, 0.07, 0.05), "rival": true, "hand": "axe"},
	"r0_miner": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_stone.glb", "name": "Crimson Miner", "base": "rival_worker", "tint": Color(0.75, 0.07, 0.05), "rival": true, "hand": "pickaxe"},
	"r0_scout": {"hp": 40.0, "speed": 4.6, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Crimson Scout", "base": "rival_scout", "tint": Color(0.75, 0.07, 0.05), "rival": true},
	"r0_warrior": {"hp": 95.0, "speed": 3.4, "damage": 10.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Crimson Warrior", "base": "rival_warrior", "tint": Color(0.75, 0.07, 0.05), "rival": true, "hand": "sword"},
	"r1_king": {"hp": 450.0, "speed": 0.1, "damage": 0.0, "height": 1.4, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/king.glb", "name": "Azure King", "base": "rival_king", "tint": Color(0.08, 0.2, 0.8), "rival": true, "still": true},
	"r1_worker": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_lumber.glb", "name": "Azure Worker", "base": "rival_worker", "tint": Color(0.08, 0.2, 0.8), "rival": true, "hand": "axe"},
	"r1_miner": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_stone.glb", "name": "Azure Miner", "base": "rival_worker", "tint": Color(0.08, 0.2, 0.8), "rival": true, "hand": "pickaxe"},
	"r1_scout": {"hp": 40.0, "speed": 4.6, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Azure Scout", "base": "rival_scout", "tint": Color(0.08, 0.2, 0.8), "rival": true},
	"r1_warrior": {"hp": 95.0, "speed": 3.4, "damage": 10.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Azure Warrior", "base": "rival_warrior", "tint": Color(0.08, 0.2, 0.8), "rival": true, "hand": "sword"},
	"r0_archer": {"hp": 70.0, "speed": 3.2, "damage": 8.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Crimson Archer", "base": "rival_warrior", "tint": Color(0.75, 0.07, 0.05), "rival": true, "ranged": true, "range": 22.0, "shooter": "bow"},
	"r0_xbow": {"hp": 85.0, "speed": 3.0, "damage": 15.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Crimson Crossbowman", "base": "rival_warrior", "tint": Color(0.75, 0.07, 0.05), "rival": true, "ranged": true, "range": 25.0, "shooter": "crossbow"},
	"r1_archer": {"hp": 70.0, "speed": 3.2, "damage": 8.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Azure Archer", "base": "rival_warrior", "tint": Color(0.08, 0.2, 0.8), "rival": true, "ranged": true, "range": 22.0, "shooter": "bow"},
	"r1_xbow": {"hp": 85.0, "speed": 3.0, "damage": 15.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Azure Crossbowman", "base": "rival_warrior", "tint": Color(0.08, 0.2, 0.8), "rival": true, "ranged": true, "range": 25.0, "shooter": "crossbow"},
	"r2_king": {"hp": 450.0, "speed": 0.1, "damage": 0.0, "height": 1.4, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/trader.glb", "name": "Amber Prince", "base": "rival_king", "tint": Color(0.85, 0.47, 0.06), "rival": true, "still": true},
	"r2_worker": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_lumber.glb", "name": "Amber Worker", "base": "rival_worker", "tint": Color(0.85, 0.47, 0.06), "rival": true, "hand": "axe"},
	"r2_miner": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_stone.glb", "name": "Amber Miner", "base": "rival_worker", "tint": Color(0.85, 0.47, 0.06), "rival": true, "hand": "pickaxe"},
	"r2_scout": {"hp": 40.0, "speed": 4.6, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Amber Scout", "base": "rival_scout", "tint": Color(0.85, 0.47, 0.06), "rival": true},
	"r2_warrior": {"hp": 95.0, "speed": 3.4, "damage": 10.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Amber Warrior", "base": "rival_warrior", "tint": Color(0.85, 0.47, 0.06), "rival": true, "hand": "sword"},
	"r2_archer": {"hp": 70.0, "speed": 3.2, "damage": 8.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Amber Archer", "base": "rival_warrior", "tint": Color(0.85, 0.47, 0.06), "rival": true, "ranged": true, "range": 22.0, "shooter": "bow"},
	"r2_xbow": {"hp": 85.0, "speed": 3.0, "damage": 15.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Amber Crossbowman", "base": "rival_warrior", "tint": Color(0.85, 0.47, 0.06), "rival": true, "ranged": true, "range": 25.0, "shooter": "crossbow"},
	"r3_king": {"hp": 450.0, "speed": 0.1, "damage": 0.0, "height": 1.4, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "White Jarl", "base": "rival_king", "tint": Color(0.74, 0.86, 0.95), "rival": true, "still": true},
	"r3_worker": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_lumber.glb", "name": "Frost Worker", "base": "rival_worker", "tint": Color(0.74, 0.86, 0.95), "rival": true, "hand": "axe"},
	"r3_miner": {"hp": 50.0, "speed": 3.0, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_stone.glb", "name": "Frost Miner", "base": "rival_worker", "tint": Color(0.74, 0.86, 0.95), "rival": true, "hand": "pickaxe"},
	"r3_scout": {"hp": 40.0, "speed": 4.6, "damage": 5.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Frost Scout", "base": "rival_scout", "tint": Color(0.74, 0.86, 0.95), "rival": true},
	"r3_warrior": {"hp": 95.0, "speed": 3.4, "damage": 10.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Frost Warrior", "base": "rival_warrior", "tint": Color(0.74, 0.86, 0.95), "rival": true, "hand": "sword"},
	"r3_archer": {"hp": 70.0, "speed": 3.2, "damage": 8.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "Frost Archer", "base": "rival_warrior", "tint": Color(0.74, 0.86, 0.95), "rival": true, "ranged": true, "range": 22.0, "shooter": "bow"},
	"r3_xbow": {"hp": 85.0, "speed": 3.0, "damage": 15.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_warrior.glb", "name": "Frost Crossbowman", "base": "rival_warrior", "tint": Color(0.74, 0.86, 0.95), "rival": true, "ranged": true, "range": 25.0, "shooter": "crossbow"},
	# Soldaten des Königs jenseits der Karte (scripts/tax.gd)
	"royal_man": {"hp": 110.0, "speed": 3.3, "damage": 11.0, "height": 1.86, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_knight.glb", "name": "King's Soldier", "base": "rival_warrior", "tint": Color(0.3, 0.08, 0.36), "rival": true, "hand": "sword"},
	"royal_archer": {"hp": 75.0, "speed": 3.2, "damage": 9.0, "height": 1.8, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/worker_hunter.glb", "name": "King's Archer", "base": "rival_warrior", "tint": Color(0.3, 0.08, 0.36), "rival": true, "ranged": true, "range": 22.0, "shooter": "bow"},
	"royal_captain": {"hp": 320.0, "speed": 3.1, "damage": 18.0, "height": 2.05, "radius": 0.45, "scale": 1.1, "scene": "res://assets/models/worker_knight.glb", "name": "King's Captain", "base": "rival_warrior", "tint": Color(0.3, 0.08, 0.36), "rival": true, "hand": "sword"},
	"rat": {"hp": 22.0, "speed": 5.2, "damage": 5.0, "height": 0.55, "radius": 0.25, "scale": 0.7, "scene": "res://assets/models/rat.glb", "name": "Giant Rat", "reach": 1.3},
}
const CAST_RANGE := 12.0       # Kultisten zaubern aus dieser Entfernung
const NO_DIG := ["wraith", "golem", "bear", "rival_king", "rival_worker", "rival_scout"]   # graben sich nicht durch Erdstufen
const SLOW := 0.8             # alle Gegner etwas gemächlicher als in STATS
const GIVE_UP := 60.0          # so weit weg verlieren ausgelöste Wächter den Spieler
const SKELETON_PARTS := [      # Knochen, in die ein Skelett zerfällt: [Knochen, Endknochen, Dicke]
	["head", "", 0.1], ["spine01", "neck01", 0.11], ["spine04", "spine02", 0.03], ["spine05", "", 0.08],
	["upperarm01.L", "lowerarm01.L", 0.025], ["upperarm01.R", "lowerarm01.R", 0.025],
	["lowerarm01.L", "wrist.L", 0.02], ["lowerarm01.R", "wrist.R", 0.02],
	["upperleg01.L", "lowerleg01.L", 0.03], ["upperleg01.R", "lowerleg01.R", 0.03],
	["lowerleg01.L", "foot.L", 0.025], ["lowerleg01.R", "foot.R", 0.025],
	# neues Skelett-Modell (Knochennamen wie bei Ork und Zwerg)
	["chest", "head", 0.11], ["hips", "chest", 0.05], ["upperarm.L", "forearm.L", 0.025], ["upperarm.R", "forearm.R", 0.025],
	["forearm.L", "hand.L", 0.02], ["forearm.R", "hand.R", 0.02], ["thigh.L", "shin.L", 0.03], ["thigh.R", "shin.R", 0.03],
	["shin.L", "foot.L", 0.025], ["shin.R", "foot.R", 0.025],
]

var kind := "orc"
var base_kind := "orc"   # Verhalten wie diese Art (Eiswolf -> wolf, Skorpion -> spider)
var level := 1          # Stufe: mehr Leben (+15 % je Stufe) und Schaden (+6 % je Stufe)
var lv_label: Label3D
var hp := 60.0
var speed := 3.0
var slowed := 0.0   # >0: steckt in einer Fallgrube fest (langsamer)
var damage := 8.0
var gravity := 25.0
var attack_cd := 0.0
var model: Node3D
var anim: AnimationPlayer
var label: Label3D
var player: Node3D
## Wächter: bleiben bei home, bis der Spieler näher als aggro_range kommt.
var guard := false
var wild = null   # Rudel oder Bärenhöhle (wildlife.gd), sonst null
var sentry := false   # Schütze auf Turm/Mauer: bleibt auf seinem Posten
var home := Vector3.ZERO
var aggro_range := 20.0
const WANDER_RADIUS := 6.5   # Ruine ist 9x9: Wächter bleiben drin oder knapp davor
var alerted := false         # Wächter wurde ausgelöst und jagt den Spieler
var wander_goal := Vector3.ZERO
var wander_wait := 0.0
var wander_time := 0.0
var blocker: Node = null   # Bauwerk, das im Weg steht
var provoked := 0.0        # Sekunden, die der Gegner nach einem Treffer den Spieler jagt
var knock := Vector3.ZERO  # Rückstoß, klingt ab
var stun := 0.0            # taumelt nach einem harten Treffer (unterbricht sein Ausholen)
var _stun_at := -9.0
var leader := {}           # Anführer mit Namen (nights.gd): {name, trait, rank}
var flee_t := 0.0          # > 0: er flieht und ist danach verschwunden
var boss_phase := 1          # Boss: 1 normal, 2 Wut + Stampfen (ab 2/3 Leben), 3 ruft Verstärkung (ab 1/3)
var slam_t := 5.0
var rage_checked := false   # Ork: Wut-Wurf bei halbem Leben schon gemacht
var enraged := false
## Schattengeist: macht sich ab und zu für kurze Zeit fast unsichtbar.
const CLOAK_TIME := 3.5
const CLOAK_ALPHA := 0.07
const CLOAK_WARN := 0.7    # so lange flimmert er vorher
var cloak_cd := 0.0
var cloak_t := 0.0
var cloak_alpha := 1.0
var cloak_mats: Array[BaseMaterial3D] = []
var cloak_meshes: Array[GeometryInstance3D] = []
## Rammbock: zwei Orks tragen einen Stamm. Zerbricht er an der Mauer, kämpfen sie mit Keulen weiter.
var anim2: AnimationPlayer   # zweiter Träger
var ram_log: Node3D
var ram_broken := false
var ram_left := 0             # lebende Orks nach dem Zerbrechen
## Wegsuche: um Mauern herum oder durch (wenn kürzer, auch mit Zerschlagen gerechnet)
var path_pts: Array = []
var path_walls: Array = []
var path_t := 0.0
var path_leg := false   # Weg endet am Burgtor, von dort geht es weiter
var path_found := true        # der letzte Weg führt wirklich bis zum Ziel
var _see := true              # freie Sicht zum Ziel (eigene Bauten der Spieler zählen als frei)
var _see_t := 0.0
var _prowl_to := Vector3.INF  # Ziel unerreichbar: Umherstreifen statt gegen die Wand zu laufen
var _prowl_t := 0.0
var path_target: Node3D = null
var _plan_at := Vector3.ZERO  # wo das Ziel stand, als der Weg geplant wurde
var _plan_age := 0.0
var _direct := false          # freie, ebene Strecke bis zum Ziel: ohne Weg direkt hinterher
var _direct_t := 0.0
var wall_goal: Node = null    # Bauwerk auf dem Weg, das zerschlagen wird
# Taktik: Wellen sammeln sich erst und greifen dann gemeinsam an; Verwundete ziehen sich kurz zurück
var mount: Node3D = null      # sein Pferd (scripts/mount.gd), null = zu Fuß
var rally := Vector3.INF
var rally_until := 0.0
var retreat_t := 0.0
var _retreated := false
var stuck_t := 0.0
var unstick := Vector3.ZERO   # kurzer Schritt zur Seite, wenn er festhängt
var unstick_t := 0.0
var strafe := 0.0      # Bogenschütze: seitlich gehen beim Schießen (+1 = nach links, -1 = nach rechts, 0 = nicht)
var strafe_t := 0.0
## Ork-Häuptling: Feuerbälle aus dem Stab
var fire_cd := 4.0
## Leiterträger: trägt die Leiter mit ausgestreckten Armen über dem Kopf, bis eine Mauer kommt.
const SiegeLadder := preload("res://scripts/siege_ladder.gd")
const CARRY_LEN := 4.0
var carried: Node3D = null
var engine: Node3D = null   # Belagerungsturm oder Katapult
var crown_until := 0.0      # vom Belagerungsturm auf die Mauer gestiegen: kämpft bis dahin oben auf der Krone
## Klettern an einer Ork-Leiter: 1 = hinauf, 2 = über die Mauer
var climb: Node = null
# Mehrspieler: beim Host denkt der Gegner, beim Mitspieler ist er ein Abbild (puppet)
var net_id := 0
var puppet := false
var provoker: Node3D = null   # wer ihn zuletzt getroffen hat (eigener Spieler oder Mitspieler)
var act_n := 0                # zählt Angriffe/Zauber, damit Abbilder sie mitspielen
var act_anim := ""
var _p_pos := Vector3.ZERO
var _p_rot := 0.0
var _p_seen := 0.0
var _p_speed := 0.0
var climb_phase := 0
var climb_t := 0.0


func setup(k: String, the_player: Node3D) -> void:
	floor_max_angle = deg_to_rad(56.0)   # glattes Gelände: Rampen bis ~55° begehbar
	kind = k
	base_kind = STATS[k].get("base", k)
	player = the_player
	var s: Dictionary = STATS[k]
	var rv: bool = s.get("rival", false)   # Leute der fremden Könige haben eigene Regler
	var bs := Game.rule("boss") if s.get("boss", false) else 1.0
	hp = s.hp * Game.rule("rv_hp" if rv else "hp") * bs   # Spielregeln: Gegnerleben und -schaden
	speed = s.speed * SLOW * randf_range(0.9, 1.1) * (1.0 if rv else Game.rule("speed"))
	damage = s.damage * Game.rule("rv_dmg" if rv else "dmg") * bs
	if base_kind == "wolf" and kind != "wild_wolf" and randf() < 0.4:   # Wolfsrudel kündigt sich an
		Sfx.get_tree().create_timer(randf_range(0.5, 4.0), false).timeout.connect(func(): if is_instance_valid(self) and hp > 0: Sfx.play("howl", global_position + Vector3.UP, 0.0, 0.1, 2.0))
	if s.get("ram", false):
		_make_ram(s)
	elif s.get("engine", false):
		engine = preload("res://scripts/siege_engine.gd").new()
		model = engine
		add_child(engine)
		engine.build(self, k, the_player.get_parent())
	else:
		model = _scene(s.scene).instantiate()
		model.scale = Vector3.ONE * s.scale * s.get("shape", Vector3.ONE)
		add_child(model)
		if s.has("tint"):
			if s.get("rival", false):
				preload("res://scripts/rival.gd").dress(model, s.tint, s.scene.ends_with("/king.glb"))
			else:
				_tint(model, s.tint, s.get("skin", ""))
		anim = null if s.get("still", false) else AnimUtil.setup(model, "archer" if k == "orc_archer" else ("melee_old" if k.begins_with("skeleton") else "melee"))   # sonst neu berechnete Bewegungen
	if kind == "dwarf":
		_give_axe(model)
	if kind == "orc":
		anim.set_meta("stride", 1.0)
		anim.set_meta("act_speed", {"attack": 2.0})   # 2.8 s Angriff -> 1.4 s, passt zur Angriffspause
	if ARMS.has(String(s.get("scene", "")).get_file().get_basename()):
		_arm(ARMS[String(s.scene).get_file().get_basename()])
	if kind == "orc" and not s.get("ladder", false):   # Leiterträger ziehen sie erst, wenn die Leiter steht
		_give_club(model)
	if kind == "king":
		_give_crown(s)
	if s.get("base", "") == "rival_king":
		_king_bow = AnimUtil.bow_model()
		AnimUtil.setup(model, "king")   # sitzt auf dem Baumstumpf (anim bleibt leer: er läuft nie)
		add_child(_scene("res://assets/models/stump.glb").instantiate())
		var hold := Node3D.new()
		hold.position = Vector3(0.3, 0.64, 0.36)   # Griff in der linken Faust (0,30 / 0,76 / 0,54)
		hold.add_child(_king_bow)
		add_child(hold)
	if s.has("hand"):
		preload("res://scripts/rival.gd").arm(model, s.hand)
	if s.has("shooter"):
		_make_shooter(s.shooter)
	if kind == "witch" and s.scene.ends_with("/cultist.glb"):
		_dress_witch(s)   # nur noch Notlösung: witch.glb ist das eigene Hexen-Modell
	if kind == "skeleton_small" and STATS[kind].scene.ends_with("/skeleton.glb"):
		_strip_shield()   # nur noch Notlösung: skeleton_small.glb hat keinen Schild mehr (in Blender abgetrennt)
	if s.get("ladder", false):
		_take_ladder()
	for gi in find_children("*", "GeometryInstance3D", true, false):   # weit weg nicht zeichnen (Nebel)
		if gi.visibility_range_end <= 0.0:
			gi.visibility_range_end = 130.0 if kind not in ["dark_knight", "king", "troll", "ram", "siege_tower", "siege_catapult"] else 170.0
			gi.visibility_range_end_margin = 5.0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	# Körper etwas schmaler als das Modell: normale Gegner passen sicher durch 1 Feld breite Lücken
	cap.radius = minf(s.radius, 0.42) if s.radius <= 0.5 else s.radius
	cap.height = s.height
	cs.shape = cap
	cs.position.y = s.height / 2
	add_child(cs)
	collision_layer = 4
	preload("res://scripts/hit_body.gd").add(self, null if s.get("ram", false) or s.get("engine", false) else model, s.get("scene", ""))
	collision_mask = 1 | 4 | 8   # 8 = Tore (nur für Gegner zu)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.pixel_size = 0.004
	label.outline_size = 8
	label.modulate = Color(1, 0.5, 0.4)
	label.position.y = s.height + 0.25
	label.visible = false   # keine Namensschilder über Gegnern
	add_child(label)
	_make_hp_bar(s.height + 0.3)
	_update_label()
	add_to_group("enemies")
	set_meta("max_hp", hp)
	if kind == "wraith":
		_prepare_cloak()
	elif model:
		FxLib.add_rim(model)
	if s.get("boss", false):
		add_to_group("bosses")
	path_t = randf() * 2.0
	if s.get("rival", false):   # beim Arbeiten schon von Weitem zu sehen
		SLEEP_DIST = 100.0

## Aufsitzen (gleich nach dem Setzen in die Welt).
func set_mount(coat: int) -> void:
	mount = preload("res://scripts/mount.gd").new()
	mount.setup(self, coat)
	add_child(mount)


func _damage_number(amount: float, pos: Vector3, text := "") -> void:
	var l := Label3D.new()
	l.text = text if text != "" else str(int(round(amount)))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64
	l.pixel_size = 0.004
	l.outline_size = 10
	l.modulate = Color(1, 0.25, 0.15) if text != "" else Color(1, 0.85, 0.3)
	get_tree().current_scene.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.3, 0)
	var tw := l.create_tween()
	tw.set_parallel()
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.2)
	tw.chain().tween_callback(l.queue_free)


## Eigene Materialkopien, damit nur dieser Geist durchsichtig wird.
func _prepare_cloak() -> void:
	cloak_cd = randf_range(3.0, 7.0)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		cloak_meshes.append(mi)
		for i in mi.mesh.get_surface_count():
			var m = mi.get_active_material(i)
			if m is BaseMaterial3D:
				m = m.duplicate()
				mi.set_surface_override_material(i, m)
				cloak_mats.append(m)


## Hat er ein Ziel in der Nähe, wird er alle 9-14 s für CLOAK_TIME fast unsichtbar.
func _update_cloak(delta: float, target: Node3D) -> void:
	cloak_cd -= delta
	if cloak_t > 0.0:
		cloak_t -= delta
	elif cloak_cd <= 0.0 and target and global_position.distance_to(target.global_position) < 22.0:
		cloak_t = CLOAK_TIME
		cloak_cd = randf_range(9.0, 14.0)
		Sfx.play("whisper", global_position + Vector3.UP, -2.0)
		preload("res://scripts/fx.gd").burst(get_parent(), global_position + Vector3.UP * 1.2, Color(0.5, 0.95, 0.85), 14, 2.0, 0.05)
	var want := CLOAK_ALPHA if cloak_t > 0.0 else 1.0
	# Vorwarnung: kurz vor dem Verschwinden und vor dem Auftauchen flimmert er
	var near := target != null and global_position.distance_to(target.global_position) < 22.0
	var flick := 0.0
	if cloak_t > 0.0 and cloak_t < CLOAK_WARN:
		flick = 0.3
	elif cloak_t <= 0.0 and cloak_cd < CLOAK_WARN and near:
		flick = -0.45
	if flick != 0.0:
		var wob := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 38.0)
		cloak_alpha = clampf(want + flick * wob, CLOAK_ALPHA, 1.0)
		_apply_cloak()
		return
	if is_equal_approx(cloak_alpha, want):
		return
	cloak_alpha = move_toward(cloak_alpha, want, delta * 3.0)
	_apply_cloak()


func _apply_cloak() -> void:
	var see_through := cloak_alpha < 0.999
	for m in cloak_mats:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if see_through else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.albedo_color.a = cloak_alpha
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if see_through else BaseMaterial3D.SPECULAR_SCHLICK_GGX   # kein Glanz, sonst schimmert er hell
	for mi in cloak_meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if cloak_alpha < 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Lebensleiste, Stufe und Name verblassen mit dem Geist
	if hp_bar:
		for c in hp_bar.get_children():
			if c is MeshInstance3D and c.material_override:
				c.material_override.albedo_color.a = cloak_alpha * (0.85 if c.material_override.render_priority == 10 else 1.0)
			elif c is Label3D:
				c.modulate.a = cloak_alpha
				c.outline_modulate.a = cloak_alpha
	if label:
		label.modulate.a = cloak_alpha
		label.outline_modulate.a = cloak_alpha


## Orkkönig: goldene Krone auf dem Kopf.
static var _scenes := {}


## Modell eines Gegners. Beim ersten Gegner laden alle übrigen im Hintergrund, sonst ruckelt es, wenn eine Art zum ersten Mal auftaucht.
static func _scene(path: String) -> PackedScene:
	if _scenes.is_empty():
		for k in STATS:
			var p: String = STATS[k].get("scene", "")
			if p != "" and p != path:
				ResourceLoader.load_threaded_request(p)
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else ResourceLoader.load_threaded_get(path)
	return _scenes[path]


func _give_crown(s: Dictionary) -> void:
	var crown := Node3D.new()
	crown.position.y = s.height - 0.15
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty() or sks[0].find_bone("head") < 0:
		add_child(crown)
	else:   # am Kopf, sonst schwebt sie beim Bücken in der Luft
		var ba := BoneAttachment3D.new()
		ba.bone_name = "head"
		sks[0].add_child(ba)
		var at := (sks[0] as Skeleton3D).get_bone_global_rest(sks[0].find_bone("head"))
		var n: Node3D = sks[0]
		while n != self:
			at = n.transform * at
			n = n.get_parent()
		crown.transform = at.affine_inverse() * Transform3D(Basis(), Vector3(at.origin.x, crown.position.y + 0.04, at.origin.z + 0.09))
		ba.add_child(crown)
	var mi := MeshInstance3D.new()
	mi.mesh = _crown_mesh()
	crown.add_child(mi)


## Krone auf den Kopf einer Figur im Bildnis (diplomacy_panel.gd).
static func crown_on(fig: Node3D, sk: Skeleton3D, big := 0.35) -> void:
	var ba := BoneAttachment3D.new()
	ba.bone_name = "head"
	sk.add_child(ba)
	var rest := sk.global_transform * sk.get_bone_global_rest(sk.find_bone("head"))
	var top := 0.0
	for mi in fig.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (mi.global_transform * mi.get_aabb()).end.y)
	var crown := MeshInstance3D.new()
	crown.mesh = _crown_mesh()
	ba.add_child(crown)
	crown.transform = rest.affine_inverse() * Transform3D(Basis().scaled(Vector3.ONE * big), Vector3(rest.origin.x, top - 0.2 * big, rest.origin.z + 0.02))


## Geschmiedete Krone: gewölbter Reif mit dickem Rand, sechs geschwungene Zacken mit Kugeln, Edelsteine und dunkles Futter.
static func _crown_mesh() -> ArrayMesh:
	const N := 72
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.86, 0.6, 0.2)
	gold.metallic = 0.85
	gold.roughness = 0.34
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	gold.emission_enabled = true
	gold.emission = Color(0.12, 0.075, 0.01)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Profil von unten nach oben: [Halbmesser, Höhe, Anteil der Zackenhöhe], außen hoch, innen wieder hinunter
	var prof := [[0.4, -0.12, 0.0], [0.445, -0.12, 0.0], [0.455, -0.09, 0.0], [0.445, -0.06, 0.0], [0.42, -0.05, 0.0], [0.415, 0.03, 0.0], [0.44, 0.04, 0.0], [0.44, 0.065, 0.0], [0.425, 0.075, 0.0],
		[0.435, 0.08, 0.5], [0.47, 0.08, 1.0], [0.455, 0.08, 1.0], [0.41, 0.08, 0.5], [0.395, 0.05, 0.0], [0.395, -0.12, 0.0]]
	for i in N:
		for k in prof.size() - 1:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var a: float = TAU * (i + q[0]) / N
				var r: Array = prof[k + q[1]]
				var u := absf(fposmod(a / TAU * 6.0, 1.0) - 0.5) * 2.0   # 1 = Zacke, 0 = Bogen dazwischen
				st.set_smooth_group(k)
				st.add_vertex(Vector3(cos(a) * r[0], r[1] + r[2] * (0.03 + 0.27 * pow(u, 2.6)), sin(a) * r[0]))
	st.generate_normals()
	for i in 6:
		var a := TAU * i / 6.0
		_ball(st, Vector3(cos(a) * 0.465, 0.4, sin(a) * 0.465), Vector3.ONE * 0.036, a)
	st.set_material(gold)
	var mesh := st.commit()
	for c in [Color(0.45, 0.015, 0.03), Color(0.02, 0.2, 0.09)]:   # Rubine unter den Zacken, Smaragde dazwischen
		var g := SurfaceTool.new()
		g.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 6:
			var a: float = TAU * (i + (0.0 if c.r > 0.3 else 0.5)) / 6.0
			_ball(g, Vector3(cos(a) * 0.43, -0.01, sin(a) * 0.43), Vector3(0.022, 0.034, 0.045 if c.r > 0.3 else 0.03), a)
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.08
		m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		m.emission_enabled = true
		m.emission = c * 0.35
		g.set_material(m)
		g.commit(mesh)
	return mesh


## Kugel oder Linse (Halbachsen e: nach außen, hoch, quer), um a gedreht.
static func _ball(st: SurfaceTool, at: Vector3, e: Vector3, a: float) -> void:
	var b := Basis(Vector3.UP, -a)
	for i in 8:
		for k in 5:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var t: float = TAU * (i + q[0]) / 8.0
				var v: float = PI * (k + q[1]) / 5.0 - PI / 2
				var n := Vector3(cos(v) * cos(t), sin(v), cos(v) * sin(t))
				st.set_normal(b * (n / e).normalized())
				st.add_vertex(at + b * (n * e))


## Hexe: spitzer Hut, grünlich-violettes Gewand.
func _dress_witch(s: Dictionary) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m = mi.mesh.surface_get_material(0)
		if m is BaseMaterial3D:
			var mm: BaseMaterial3D = m.duplicate()
			mm.albedo_color = Color(0.55, 0.85, 0.55)
			mi.material_override = mm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.06, 0.16)
	dark.roughness = 0.9
	var hat := Node3D.new()
	hat.position = Vector3(0, s.height - 0.3, 0.04)
	add_child(hat)
	var brim := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.36
	bc.bottom_radius = 0.38
	bc.height = 0.03
	bc.radial_segments = 12
	bc.material = dark
	brim.mesh = bc
	hat.add_child(brim)
	var cone := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.0
	cc.bottom_radius = 0.2
	cc.height = 0.55
	cc.radial_segments = 10
	cc.material = dark
	cone.mesh = cc
	cone.position = Vector3(0, 0.28, -0.03)
	cone.rotation.x = -0.25   # Spitze knickt nach hinten
	hat.add_child(cone)
	var band := MeshInstance3D.new()
	var bnd := CylinderMesh.new()
	bnd.top_radius = 0.185
	bnd.bottom_radius = 0.2
	bnd.height = 0.06
	bnd.radial_segments = 10
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.5, 0.2, 0.65)
	bm.emission_enabled = true
	bm.emission = Color(0.3, 0.05, 0.4)
	bnd.material = bm
	band.mesh = bnd
	band.position.y = 0.05
	hat.add_child(band)


## Knochenwicht: das Skelettmodell ohne Schild (Schild samt linkem Unterarm ausgeblendet,
## dafür ein schlichter Knochen als Unterarm).
static var _no_shield_mesh: Mesh = null


func _strip_shield() -> void:
	var mi: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	if _no_shield_mesh == null:
		# Schild = flache Scheibe am linken Unterarm: Ebene durch die Unterarm-Punkte suchen,
		# alles in dieser Ebene innerhalb des Scheibenrands fällt weg (der Arm dahinter bleibt)
		var src: Mesh = mi.mesh
		var a: Array = src.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var arm := []
		for i in mi.skin.get_bind_count():
			if mi.skin.get_bind_name(i) in ["forearm.L", "hand.L"]:
				arm.append(i)
		var per := bones.size() / maxi(1, v.size())
		var on_arm := PackedByteArray()
		on_arm.resize(v.size())
		var pts := []
		var cen := Vector3.ZERO
		for i in v.size():
			var fw := 0.0
			for j in per:
				if bones[i * per + j] in arm:
					fw += w[i * per + j]
			if fw > 0.3:
				on_arm[i] = 1
				pts.append(v[i])
				cen += v[i]
		cen /= maxf(1.0, pts.size())
		var n := Vector3.UP
		var best := INF
		for aa in range(0, 180, 6):
			for bb in range(0, 180, 6):
				var cn := Vector3(sin(deg_to_rad(aa)) * cos(deg_to_rad(bb)), cos(deg_to_rad(aa)), sin(deg_to_rad(aa)) * sin(deg_to_rad(bb)))
				var sum := 0.0
				for k in range(0, pts.size(), 4):
					sum += absf((pts[k] - cen).dot(cn))
				if sum < best:
					best = sum
					n = cn
		var drop := PackedByteArray()
		drop.resize(v.size())
		for i in v.size():
			if on_arm[i] == 1:
				var pd := (v[i] - cen).dot(n)
				drop[i] = 1 if pd > -0.07 and ((v[i] - cen) - n * pd).length() < 0.46 else 0
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if drop[idx[t]] == 0 and drop[idx[t + 1]] == 0 and drop[idx[t + 2]] == 0:
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		a[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		am.surface_set_material(0, src.surface_get_material(0))
		_no_shield_mesh = am
	mi.mesh = _no_shield_mesh


## Hexe (angriffslustig): ruft alle paar Sekunden kleine Skelette aus dem Boden, höchstens 6 zugleich.
var _summon_t := 3.0
var _minions: Array = []


func _witch_tick(delta: float) -> void:
	_summon_t -= delta
	if _summon_t > 0.0 or hp <= 0:
		return
	_summon_t = randf_range(8.0, 11.0)
	_minions = _minions.filter(func(m): return is_instance_valid(m) and m.hp > 0)
	var most := 6 if guard else 3   # nachts kommen mehrere Hexen: sonst stehen bald zwanzig am Feuer
	if _minions.size() >= most:
		return
	var world := get_parent()
	if world == null or not world.has_method("_spawn_enemy"):
		return
	AnimUtil.once(anim, "cast" if anim and anim.has_animation("cast") else "attack")
	act_n += 1
	act_anim = "cast" if anim and anim.has_animation("cast") else "attack"
	Sfx.play("magic", global_position + Vector3.UP * 1.5, -2.0, 0.1, 0.5)
	for i in mini(2, most - _minions.size()):
		var a := randf() * TAU
		var pos := global_position + Vector3(cos(a) * 2.0, 0.0, sin(a) * 2.0)
		if world.has_method("h_at"):
			pos.y = maxf(pos.y, float(world.h_at(floori(pos.x), floori(pos.z)))) + 0.3
		var e: Node = world._wave_spawn("skeleton_small", pos) if not guard and int(world.get("wave_alive")) > 0 else world._spawn_enemy("skeleton_small", pos)
		if e:
			e.alerted = true
			_keep_home(e, world)
			e.set_level(level)
			_minions.append(e)
			FxLib.burst(world, pos + Vector3.UP * 0.3, Color(0.45, 0.9, 0.4), 18, 2.5, 0.06)


## Burgherr einer Burg: größer, viel mehr Leben, Lebensbalken oben am Bildschirm.
func make_castle_boss() -> void:
	if not STATS[kind].get("boss", false):
		hp *= 3.0
		damage *= 1.5
		set_meta("max_hp", hp)
		if model:
			model.scale *= 1.35
	set_meta("boss_name", STATS[kind].name if kind == "king" else "Castle Lord: " + STATS[kind].name)
	add_to_group("bosses")
	_update_label()


## Dungeon-Boss oder Schlüsselträger: eigener Name, mehr Leben und Schaden, größer.
func make_dungeon_boss(title: String, hp_mult: float, dmg_mult: float, size_mult: float, boss := true) -> void:
	hp *= hp_mult
	damage *= dmg_mult
	set_meta("max_hp", hp)
	set_meta("title", title)
	if model:
		model.scale *= size_mult
	if boss:
		set_meta("boss_name", title)
		add_to_group("bosses")
	_update_label()


## Anführer mit Namen: zäher, größer, trägt sein Banner. Auch beim Abbild der Mitspieler (snap).
func make_leader(d: Dictionary) -> void:
	leader = d
	var tr: Dictionary = preload("res://scripts/nights.gd").TRAITS[d.trait]
	make_dungeon_boss("%s %s" % [d.name, tr.name], 3.0 + 0.8 * d.rank, 1.25 + 0.1 * d.rank, 1.2, false)
	set_meta("boss_name", get_meta("title"))
	add_to_group("leaders")
	if d.trait == "swift":
		speed *= 1.35
	var h: float = STATS[kind].height * 1.2
	var b := Node3D.new()
	b.name = "Banner"
	b.position = Vector3(0, h * 0.4, -STATS[kind].radius * 0.8)
	add_child(b)
	for q in [[0.024, 0.03, h * 1.05, h * 0.525, Color(0.3, 0.19, 0.1)], [0.0, 0.05, 0.16, h * 1.05 + 0.08, Color(0.62, 0.45, 0.16)]]:   # Stange mit Spitze
		var mi := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = q[0]
		cy.bottom_radius = q[1]
		cy.height = q[2]
		cy.radial_segments = 8
		cy.rings = 1
		mi.mesh = cy
		mi.position.y = q[3]
		Parts.dress(mi, q[4])
		mi.visibility_range_end = 130.0
		b.add_child(mi)
	var flag: MeshInstance3D = get_parent()._flag(Vector2(0.95, 0.62), tr.color, Vector3(0, h * 1.05 - 0.36, 0))   # weht nach hinten
	flag.rotation.y = PI
	flag.visibility_range_end = 130.0
	b.add_child(flag)


## Er flieht: weg vom Dorf, nach kurzer Zeit im Rauch verschwunden.
func flee() -> void:
	if flee_t > 0.0 or hp <= 0:
		return
	flee_t = 14.0
	speed *= 1.15
	get_parent().announce_all("%s flees!\nStop him!" % get_meta("boss_name"), "horn", -6.0)


func _escape() -> void:
	set_meta("escaped", true)
	set_physics_process(false)
	FxLib.burst(get_parent(), global_position + Vector3.UP, Color(0.35, 0.35, 0.38), 50, 3.0, 0.16)
	killed.emit(self)
	queue_free()


## Sein Hieb ist im richtigen Augenblick am Schild abgeprallt: taumelt, Bosse nur kurz.
func parried() -> void:
	if puppet:
		Net.send("parry", [net_id])
	else:
		stun = 0.5 if is_in_group("bosses") or not leader.is_empty() else 1.4
		attack_cd = maxf(attack_cd, stun + 0.4)
	_stun_at = -9.0
	var s := stun
	_stagger()
	stun = maxf(s, stun)


## Kurz aus dem Tritt: Oberkörper ruckt zurück. Schwere Gegner, Bosse und Anführer bleiben stehen.
func _stagger() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _stun_at < 1.5 or STATS[kind].get("heavy", false) or not leader.is_empty() or is_in_group("bosses") or engine != null or model == null:
		return
	_stun_at = now
	stun = 0.3
	if not has_meta("tilt0"):
		set_meta("tilt0", model.rotation.x)
	var tw := create_tween()
	tw.tween_property(model, "rotation:x", float(get_meta("tilt0")) - 0.3, 0.06)
	tw.tween_property(model, "rotation:x", float(get_meta("tilt0")), 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Lebensbalken über dem Kopf: nur sichtbar, wenn der Spieler nah dran ist.
const BAR_W := 0.8
const BAR_RANGE := 14.0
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
	m.no_depth_test = false   # von Blöcken verdeckt (nicht durch Wände sichtbar)
	m.render_priority = prio
	m.fixed_size = false
	return m


func _make_hp_bar(y: float) -> void:
	hp_bar = Node3D.new()
	hp_bar.name = "HpBar"
	hp_bar.position.y = y
	hp_bar.visible = false
	var bg := MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(BAR_W + 0.06, 0.12)
	bg.mesh = bq
	bg.material_override = _bar_mat(Color(0.05, 0.03, 0.02, 0.85), 10)
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hp_bar.add_child(bg)
	var fill := MeshInstance3D.new()
	_bar_mesh = QuadMesh.new()
	_bar_mesh.size = Vector2(BAR_W, 0.07)
	fill.mesh = _bar_mesh
	fill.material_override = _bar_mat(Color(0.85, 0.12, 0.1), 11)
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hp_bar.add_child(fill)
	add_child(hp_bar)
	lv_label = Label3D.new()
	lv_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lv_label.font_size = 36
	lv_label.pixel_size = 0.004
	lv_label.outline_size = 8
	lv_label.no_depth_test = false
	lv_label.render_priority = 12
	lv_label.modulate = Color(1, 0.85, 0.45)
	lv_label.position = Vector3(-BAR_W * 0.5 - 0.2, 0, 0)
	lv_label.text = "Lv 1"
	hp_bar.add_child(lv_label)


## Stufe setzen: Leben und Schaden wachsen mit (auch das schon verlorene Leben bleibt im Verhältnis).
func set_level(lv: int) -> void:
	lv = clampi(lv, 1, 30)
	var hk := (1.0 + 0.15 * (lv - 1)) / (1.0 + 0.15 * (level - 1))
	var dk := (1.0 + 0.06 * (lv - 1)) / (1.0 + 0.06 * (level - 1))
	level = lv
	hp *= hk
	damage *= dk
	set_meta("max_hp", float(get_meta("max_hp", hp)) * hk)
	if lv_label:
		lv_label.text = "Lv %d" % lv
	_update_label()


func _update_bar() -> void:
	if _bar_mesh == null:
		return
	var frac := clampf(hp / maxf(float(get_meta("max_hp", STATS[kind].hp)), 1.0), 0.0, 1.0)
	_bar_mesh.size.x = maxf(BAR_W * frac, 0.001)
	_bar_mesh.center_offset.x = -BAR_W * 0.5 * (1.0 - frac)   # füllt sich von links


## Alle paar Bilder: Balken zeigen, wenn der eigene Spieler nah ist (und der Gegner lebt).
func _bar_tick() -> void:
	_bar_t += 1
	if hp_bar == null:
		return
	var cam := get_viewport().get_camera_3d() if hp_bar.visible or _bar_t % 8 == 0 else null
	if hp_bar.visible and cam:   # auf dem Schirm immer etwa gleich groß, auch wenn er direkt vor einem steht
		hp_bar.scale = Vector3.ONE * clampf(cam.global_position.distance_to(hp_bar.global_position) / 5.5, 0.3, 1.6)
	if _bar_t % 8 != 0:
		return
	var p = player if player and is_instance_valid(player) else null
	var show: bool = p != null and hp > 0 and visible and global_position.distance_squared_to(p.global_position) < BAR_RANGE * BAR_RANGE
	if show and cam:   # nur bei Verletzten und bei dem, den man ansieht
		var to := (global_position + Vector3.UP * hp_bar.position.y * 0.5 - cam.global_position).normalized()
		var aimed := to.dot(-cam.global_basis.z) > 0.985
		show = aimed or hp < float(get_meta("max_hp", STATS[kind].hp)) * 0.995
		lv_label.visible = aimed
	if show != hp_bar.visible:
		hp_bar.visible = show
		if show:
			_update_bar()


func _update_label() -> void:
	_update_bar()
	var title := str(get_meta("title", ("Castle Lord " if has_meta("castle") else "") + STATS[kind].name))
	label.text = "%s%s ♥ %d" % [title, " (Rage!)" if enraged else "", maxi(0, ceili(hp))]
	if enraged:
		label.modulate = Color(1, 0.35, 0.25)


# ---------------------------------------------------------------- Bosse: Phasen
func _boss_title() -> String:
	return str(get_meta("boss_name", STATS[kind].name))


## Boss unter 2/3 Leben: Wut und Stampfen; unter 1/3: ruft Verstärkung.
func _check_boss_phase() -> void:
	if puppet or hp <= 0 or not is_in_group("bosses"):
		return
	var frac := hp / maxf(float(get_meta("max_hp", STATS[kind].hp)), 1.0)
	if boss_phase == 1 and frac < 0.66:
		boss_phase = 2
		if not enraged:
			enraged = true
			damage *= 1.25
			speed *= 1.2
			if anim:
				anim.speed_scale = 1.2
		slam_t = 2.0
		_boss_phase_fx()
	if boss_phase == 2 and frac < 0.33:
		boss_phase = 3
		_boss_phase_fx()
		_boss_summon()


## Was alle sehen und hören, wenn der Boss die Phase wechselt.
func _boss_phase_fx() -> void:
	Sfx.play("roar", global_position + Vector3.UP * 2.0, 4.0, 0.0, 0.5)
	FxLib.burst(self, global_position + Vector3.UP * 1.8, Color(1, 0.25, 0.05), 50, 6.0, 0.1)
	if boss_phase == 2:
		_damage_number(0, global_position + Vector3.UP * 3.0, "RAGE!")
		if get_node_or_null("BossGlow") == null:
			var glow := OmniLight3D.new()
			glow.name = "BossGlow"
			glow.light_color = Color(1, 0.15, 0.05)
			glow.light_energy = 2.2
			glow.omni_range = 4.0
			glow.position.y = 2.0
			add_child(glow)
	elif boss_phase == 3:
		_damage_number(0, global_position + Vector3.UP * 3.0, "REINFORCEMENTS!")
	_update_label()


## Phase 3: zwei bis drei Helfer tauchen neben dem Boss auf (nur beim Host / allein).
func _boss_summon() -> void:
	var world := get_parent()
	if world == null or not world.has_method("_spawn_enemy"):
		return
	var kinds: Array = ["orc", "orc_archer", "wolf"] if kind == "chief" else ["skeleton", "skeleton", "wraith"]
	for i in kinds.size():
		var a := TAU * i / kinds.size() + randf() * 0.5
		var pos := global_position + Vector3(cos(a), 0.5, sin(a)) * 3.5
		var e: Node = world._wave_spawn(kinds[i], pos) if not guard and int(world.get("wave_alive")) > 0 else world._spawn_enemy(kinds[i], pos)
		if e:
			e.alerted = true
			_keep_home(e, world)
			FxLib.burst(e, pos + Vector3.UP, Color(0.3, 0.05, 0.05), 20, 3.0, 0.08)


## Beschworene Helfer außerhalb einer Welle bleiben beim Beschwörer (wachen dort), statt
## nach dem Davonlaufen des Spielers quer durchs Land zum Fort zu ziehen.
func _keep_home(e: Node, world: Node) -> void:
	if not guard and int(world.get("wave_alive")) > 0:
		return
	e.guard = true
	e.home = home if guard else global_position


## Phase 2+: stampft alle paar Sekunden, wenn Spieler nah sind (Schaden + Wegstoßen).
func _boss_tick(delta: float) -> void:
	slam_t -= delta
	if slam_t > 0.0:
		return
	var world := get_parent()
	if world == null or not world.has_method("players"):
		return
	var near := false
	for p in world.players():
		if is_instance_valid(p) and p.global_position.distance_to(global_position) < 6.0:
			near = true
	if not near:
		slam_t = 1.0
		return
	slam_t = 7.0 if boss_phase == 2 else 5.0
	_slam()


func _slam() -> void:
	AnimUtil.once(anim, "attack")
	act_n += 1
	act_anim = "attack"
	_damage_number(0, global_position + Vector3.UP * 3.0, "STOMP!")
	await get_tree().create_timer(0.45, false).timeout
	if hp <= 0 or not is_inside_tree():
		return
	var world := get_parent()
	slam_fx(global_position)
	if world.has_method("net_send"):
		world.net_send("bslam", [global_position])
	for p in world.players():
		if is_instance_valid(p) and p.has_method("take_damage") and p.global_position.distance_to(global_position) < 6.0:
			p.take_damage(damage * 0.7, global_position)
			if "knock" in p:
				p.knock *= 2.0
			if "shake" in p:
				p.shake = maxf(p.shake, 0.8)


# ---------------------------------------------------------------- Sonderangriffe
## Art -> [Clip (motion.gd SPECIALS), kleinste und größte Entfernung zum Ziel]
const SPECIALS := {
	"chief": [["sp_leap", 5.0, 13.0], ["sp_quake", 0.0, 7.0]],
	"king": [["sp_rain", 4.0, 18.0], ["sp_quake", 0.0, 9.0], ["sp_leap", 6.0, 14.0]],
	"dark_knight": [["sp_dash", 4.0, 11.0], ["sp_whirl", 0.0, 5.0]],
	"troll": [["sp_boulder", 6.0, 18.0]],
	"golem": [["sp_boulder", 6.0, 20.0], ["sp_quake", 0.0, 9.0]],
}
var _busy := false          # führt gerade einen Sonderangriff aus
var special_t := 5.0
var _last_special := ""


## Ist einer fällig und passt die Entfernung? Dann ausführen. Gibt true zurück, wenn er losgeht.
func _special_tick(delta: float) -> bool:
	special_t -= delta
	if special_t > 0.0 or slowed > 0.0 or (guard and not alerted) or not is_on_floor():
		return false
	special_t = 0.5
	var w := get_parent()
	if not w.has_method("players") or anim == null:
		return false
	var p: Node3D = null
	for q in w.players():
		if is_instance_valid(q) and (p == null or q.global_position.distance_to(global_position) < p.global_position.distance_to(global_position)):
			p = q
	if p == null or absf(p.global_position.y - global_position.y) > 3.0:
		return false
	var d := p.global_position.distance_to(global_position)
	var can: Array = SPECIALS[kind].filter(func(s): return d >= s[1] and d <= s[2] and anim.has_animation(s[0]))
	if can.size() > 1:   # nicht zweimal dasselbe hintereinander
		can = can.filter(func(s): return s[0] != _last_special)
	if can.is_empty() or not _clear(global_position + Vector3.UP * 1.2, p.global_position + Vector3.UP * 1.2):
		return false
	var clip: String = can.pick_random()[0]
	if clip in ["sp_leap", "sp_rain"] and not _clear(global_position + Vector3.UP, global_position + Vector3.UP * 9.0):
		return false   # Decke darüber
	_last_special = clip
	special_t = 13.0 if kind == "troll" else [0.0, 9.0, 7.0, 5.5][boss_phase]
	_special(clip, p)
	return true


func _clear(a: Vector3, b: Vector3) -> bool:
	var no: Array[RID] = [get_rid()]
	for q in get_parent().players():
		no.append(q.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, no)).is_empty()


func _face(at: Vector3) -> void:
	var to := at - global_position
	if Vector2(to.x, to.z).length() > 0.1:
		rotation.y = atan2(to.x, to.z)


## Wartet und meldet, ob er danach noch weitermachen kann.
func _wait(secs: float) -> bool:
	await get_tree().create_timer(secs, false).timeout
	return hp > 0 and is_inside_tree()


func _special(clip: String, p: Node3D) -> void:
	_busy = true
	velocity = Vector3.ZERO
	_face(p.global_position)
	if anim:
		anim.speed_scale = 1.0
	AnimUtil.once(anim, clip)
	act_n += 1
	act_anim = clip
	Sfx.play("roar", global_position + Vector3.UP * 2.0, 0.0, 0.1, 0.5)
	match clip:
		"sp_leap": await _sp_leap(p)
		"sp_quake": await _sp_quake()
		"sp_rain": await _sp_rain()
		"sp_dash": await _sp_dash(p)
		"sp_whirl": await _sp_whirl(p)
		"sp_boulder": await _sp_boulder(p)
	if is_inside_tree():
		_busy = false
		attack_cd = maxf(attack_cd, 0.6)
		if anim and enraged:
			anim.speed_scale = 1.2


## Wirkung zeigen, auch bei den Mitspielern.
func _fx(what: String, at: Vector3, r: float, secs: float) -> void:
	special_fx(what, at, r, secs)
	if get_parent().has_method("net_send"):
		get_parent().net_send("bfx", [what, at, r, secs])


## Alle Spieler treffen, die zwischen r0 und r1 um at stehen; wer hoch genug springt, dem macht eine Bodenwelle nichts.
func _hurt_ring(at: Vector3, r0: float, r1: float, dmg: float, jump := false) -> void:
	for p in get_parent().players():
		if not is_instance_valid(p) or not p.has_method("take_damage"):
			continue
		var d := Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length()
		if d < r0 or d > r1 or absf(p.global_position.y - at.y) > 3.0:
			continue
		if jump and (p.global_position.y < at.y - 90.0 or absf(p.global_position.y - get_parent().ground_y(p.global_position.x, p.global_position.z)) > 0.45) and p.global_position.y > at.y + 0.45:
			continue
		p.take_damage(dmg, at)
		if "knock" in p:
			p.knock *= 1.6


## Sprung: der Kreis am Boden zeigt, wo er landet.
func _sp_leap(p: Node3D) -> void:
	var from := global_position
	var to := p.global_position
	to.y = get_parent().ground_y(to.x, to.z) if from.y < to.y + 6.0 and absf(get_parent().ground_y(to.x, to.z) - to.y) < 1.5 else to.y
	_fx("mark", to, 3.6, 1.2)
	if not await _wait(0.5):
		return
	var t := 0.0
	while t < 0.68:
		await get_tree().physics_frame
		if hp <= 0 or not is_inside_tree():
			return
		t += get_physics_process_delta_time()
		var k := clampf(t / 0.68, 0.0, 1.0)
		global_position = from.lerp(to, k) + Vector3.UP * sin(k * PI) * 4.0
	_fx("slam", to, 3.6, 0.0)
	_hurt_ring(to, 0.0, 3.6, damage)
	await _wait(0.8)


## Beben: drei Wellen laufen nach außen, man kann über sie springen.
func _sp_quake() -> void:
	if not await _wait(1.0):
		return
	var at := global_position
	_fx("slam", at, 2.5, 0.0)
	_hurt_ring(at, 0.0, 2.5, damage * 0.8)
	for i in 3:
		_fx("wave", at, 4.5 + i * 2.5, 0.0)
		_hurt_ring(at, 2.5 + i * 2.5, 5.0 + i * 2.5, damage * 0.55, true)
		if not await _wait(0.35):
			return


## Feuerregen: Kreise um die Spieler, kurz darauf fällt dort Feuer.
func _sp_rain() -> void:
	var spots: Array[Vector3] = []
	for p in get_parent().players():
		spots.append(p.global_position)
		for i in 3:
			var o := Vector2.from_angle(randf() * TAU) * randf_range(2.5, 6.0)
			spots.append(p.global_position + Vector3(o.x, 0, o.y))
	for i in spots.size():
		var g: float = get_parent().ground_y(spots[i].x, spots[i].z)
		if absf(g - spots[i].y) < 3.0:
			spots[i].y = g
		_fx("mark", spots[i], 2.0, 1.45)
	if not await _wait(1.1):
		return
	for s in spots:
		_fx("fire", s, 2.0, 0.35)
	if not await _wait(0.35):
		return
	for s in spots:
		_hurt_ring(s, 0.0, 2.0, damage * 0.6)
	await _wait(0.4)


## Bewegt sich um step, bleibt aber an Wänden und Abgründen stehen.
func _glide(step: Vector3) -> void:
	if not test_move(global_transform.translated(Vector3.UP * 0.4), step):
		global_position += step
		var g: float = get_parent().ground_y(global_position.x, global_position.z)
		if absf(g - global_position.y) < 1.2:
			global_position.y = g


## Sturmstich: gerade Linie, 9 m weit.
func _sp_dash(p: Node3D) -> void:
	if not await _wait(0.35):
		return
	if is_instance_valid(p):   # Mitspieler kann gerade gegangen sein
		_face(p.global_position)   # bis hierher zielt er nach
	if not await _wait(0.2):
		return
	var dir := global_basis.z.normalized()
	Sfx.play("swing", global_position + Vector3.UP, 0.0, 0.1)
	var hit := []
	var t := 0.0
	while t < 0.4:
		await get_tree().physics_frame
		if hp <= 0 or not is_inside_tree():
			return
		var dt := get_physics_process_delta_time()
		t += dt
		_glide(dir * 22.0 * dt)
		for q in get_parent().players():
			if q not in hit and q.global_position.distance_to(global_position + dir * 0.8) < 1.9:
				hit.append(q)
				q.take_damage(damage * 1.2, global_position)
	await _wait(0.45)


## Wirbel: dreht sich dreimal und kommt dabei auf den Spieler zu.
func _sp_whirl(p: Node3D) -> void:
	if not await _wait(0.4):
		return
	var t := 0.0
	var beat := 0.0
	while t < 1.2:
		await get_tree().physics_frame
		if hp <= 0 or not is_inside_tree():
			return
		var dt := get_physics_process_delta_time()
		t += dt
		beat -= dt
		if is_instance_valid(p):
			var to := p.global_position - global_position
			to.y = 0.0
			if to.length() > 1.4:
				_glide(to.normalized() * 4.2 * dt)
		if beat <= 0.0:
			beat = 0.4
			Sfx.play("swing", global_position + Vector3.UP, -2.0, 0.15)
			_hurt_ring(global_position, 0.0, 2.9, damage * 0.35)
	await _wait(0.4)


## Troll: reißt einen Felsbrocken aus dem Boden und schleudert ihn.
func _sp_boulder(p: Node3D) -> void:
	if not await _wait(0.6):
		return
	_fx("slam", global_position + global_basis.z * 1.2, 0.8, 0.0)
	if not await _wait(0.47) or not is_instance_valid(p):
		return
	_face(p.global_position)
	var from := global_position + Vector3.UP * 3.0 + global_basis.z * 1.0
	var aim := p.global_position + Vector3.UP * 0.9
	var b := Area3D.new()
	b.set_script(preload("res://scripts/projectile.gd"))
	b.source = self
	get_parent().add_child(b)
	b.fall = 9.0
	var fly := from.distance_to(aim) / 17.0
	b.setup(from, aim + Vector3.UP * 0.5 * 9.0 * fly * fly, 17.0, damage * 1.1, Color(0.42, 0.4, 0.38), 0.42, false, true)
	await _wait(0.5)


## Bilder zu den Sonderangriffen (läuft bei allen): mark = Warnkreis, slam = Aufprall, wave = Bodenwelle, fire = fallendes Feuer.
static func special_fx(what: String, at: Vector3, r: float, secs: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	var sc := tree.current_scene
	match what:
		"mark", "wave":
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.93
			tm.outer_radius = 1.0
			tm.rings = 48
			tm.ring_segments = 6
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(1.0, 0.25, 0.08, 0.85) if what == "mark" else Color(0.62, 0.5, 0.34, 0.8)
			m.no_depth_test = what == "mark"   # sonst verdeckt hohes Gras die Warnung
			tm.material = m
			ring.mesh = tm
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sc.add_child(ring)
			ring.global_position = at + Vector3.UP * 0.18
			var tw := ring.create_tween()
			if what == "mark":   # zieht sich zu, bis es einschlägt
				tw.tween_property(ring, "scale", Vector3(r, 1.0, r), secs).from(Vector3(r * 1.5, 1.0, r * 1.5))
			else:
				tw.tween_property(ring, "scale", Vector3(r, 5.0, r), 0.35).from(Vector3(r - 2.5, 5.0, r - 2.5))
				tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.35)
				for i in 14:
					var a := TAU * i / 14.0
					FxLib.burst(sc, at + Vector3(cos(a) * r, 0.2, sin(a) * r), Color(0.45, 0.35, 0.25), 6, 3.0, 0.12)
			tw.tween_callback(ring.queue_free)
		"slam":
			Sfx.play("explosion", at, -2.0, 0.1)
			for i in 10:
				var a := TAU * i / 10.0
				FxLib.burst(sc, at + Vector3(cos(a) * r * 0.6, 0.3, sin(a) * r * 0.6), Color(0.45, 0.35, 0.25), 10, 4.0, 0.13)
			FxLib.stain(sc, at, r * 0.8, Color(0.1, 0.075, 0.05, 0.85))
			FxLib.puff(sc, at + Vector3.UP * 0.1, Color(0.5, 0.43, 0.33), 22, 5.0, 0.4)
		"fire":
			var Look := preload("res://scripts/shot_look.gd")
			var orb: MeshInstance3D = Look._mesh(Look._ball(), Look.orb_mat("fire", 0.0, 0.4))
			orb.scale = Vector3.ONE * 1.1
			sc.add_child(orb)
			orb.global_position = at + Vector3(2.5, 14.0, 0)
			var tw := orb.create_tween()
			tw.tween_property(orb, "global_position", at + Vector3.UP * 0.4, secs).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(func():
				Sfx.play("explosion", at, -5.0, 0.15)
				FxLib.burst(sc, at + Vector3.UP * 0.4, Color(1.0, 0.45, 0.1), 26, 5.0, 0.14)
				orb.queue_free())


## Bodenwelle beim Stampfen (auch beim Mitspieler zu sehen).
static func slam_fx(at: Vector3) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	Sfx.play("explosion", at, 0.0, 0.1)
	FxLib.stain(tree.current_scene, at, 2.4, Color(0.1, 0.075, 0.05, 0.85))   # aufgewühlte Erde
	FxLib.puff(tree.current_scene, at + Vector3.UP * 0.1, Color(0.5, 0.43, 0.33), 22, 5.0, 0.4)
	for i in 12:
		var a := TAU * i / 12.0
		FxLib.burst(tree.current_scene, at + Vector3(cos(a) * 2.5, 0.3, sin(a) * 2.5), Color(0.45, 0.35, 0.25), 10, 4.0, 0.12)


## Ork bei halbem Leben: 30 % Chance auf Wut (+30 % Schaden und Tempo).
func _check_rage() -> void:
	if kind != "orc" or rage_checked or hp <= 0 or hp > float(get_meta("max_hp", STATS[kind].hp)) * 0.5:
		return
	rage_checked = true
	if randf() >= 0.3:
		return
	enraged = true
	damage *= 1.3
	speed *= 1.3
	if anim and anim.has_animation("rage"):   # Wutgebrüll, danach sprintet er
		AnimUtil.once(anim, "rage")
		attack_cd = maxf(attack_cd, 1.1)   # Gebrüll ausspielen, nicht gleich zuschlagen
		act_n += 1
		act_anim = "rage"
	elif anim:
		anim.speed_scale = 1.3
	FxLib.burst(self, global_position + Vector3.UP * 1.6, Color(1, 0.2, 0.1), 30, 4.0, 0.08)
	_damage_number(0, global_position + Vector3.UP * 2.2, "RAGE!")
	# rot glühende Augen / Aura
	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.15, 0.05)
	glow.light_energy = 1.6
	glow.omni_range = 2.5
	glow.position.y = 1.6
	add_child(glow)
	_update_label()


## Nächster Spieler (im Mehrspieler auch die Mitspieler beim Host).
func _near_player() -> Node3D:
	var w := get_parent()
	if not Net.active or not w.has_method("players"):
		return player
	var best: Node3D = player
	var bd := INF
	for p in w.players():
		if is_instance_valid(p):
			var d := global_position.distance_squared_to(p.global_position)
			if d < bd:
				bd = d
				best = p
	return best


## Wer oben auf einem Bogenturm steht, ist nicht direkt erreichbar: erst muss der Turm fallen.
## Leute eines fremden Königs, mit dem ein Vertrag besteht: greifen nicht an und nehmen keinen Schaden (diplomacy.gd).
## Friedliche Brückenwache: kein Ziel für Dorfwachen, Türme und Trupp, aber verwundbar.
func minds_own() -> bool:
	return has_meta("post") and not alerted and aggro_range <= 0.0


func at_peace() -> bool:
	return kind.begins_with("r%s_" % kind.substr(1, 1)) and get_parent().get("diplo") != null and get_parent().diplo.peace(int(kind.substr(1, 1)))


func _pick_target() -> Node3D:
	var t := _pick_target_raw()
	if t != null and not t.is_in_group("structures"):
		var m = t.get("manning")
		if m != null and is_instance_valid(m) and m.get("id") == "archer_tower" and m.hp > 0:
			return m
	return t


func _pick_target_raw() -> Node3D:
	if at_peace():
		alerted = false
		provoked = 0.0
		return null
	var me := _near_player()
	var pd := me.global_position.distance_to(global_position) if me else INF
	if wild != null:
		return get_parent().wildlife.target(self)
	if guard:
		if not alerted and pd < aggro_range and (not (has_meta("mine") or has_meta("dungeon")) or absf(me.global_position.y - global_position.y) < 4.0):
			alerted = true   # Höhlenwächter merken nichts von jemandem, der oben drüber läuft
		elif alerted and pd > GIVE_UP and provoked <= 0.0:
			alerted = false   # Spieler entkommen: zurück zur Ruine
		if alerted and provoked > 0.0 and provoker and is_instance_valid(provoker):
			return provoker
		return me if alerted else null
	# Rammbock: geht gezielt auf Tore und Mauern los – am liebsten auf die schwächste Stelle
	if STATS[kind].get("ram", false):
		var wall: Node3D = null
		var wd := 70.0
		for s in get_tree().get_nodes_in_group("structures"):
			if s.id in ["gate", "stone_gate", "drawbridge", "palisade", "stone_wall", "rampart"] and s.hp > 0:
				var d: float = global_position.distance_to(s.global_position) * (0.6 if s.id == "gate" else 1.0) * (0.45 + 0.55 * s.hp / maxf(s.max_hp, 1.0))
				if d < wd:
					wd = d
					wall = s
		if wall:
			return wall
	# Bewohner zuerst. Den Spieler nur, wenn er angreift oder direkt im Weg steht.
	if provoked > 0.0 and provoker and is_instance_valid(provoker):
		return provoker
	# Spieler in der Nähe wird bemerkt (Ratten und Wölfe wittern ihn früher)
	var notice := 8.0 if base_kind in ["rat", "wolf"] else 6.0
	if provoked > 0.0 or (pd < notice and absf(me.global_position.y - global_position.y) < 3.0):
		_tgt = me
		_tgt_until = Time.get_ticks_msec() / 1000.0 + 3.0
		return me
	if STATS[kind].get("ranged", false):   # Schützen halten die Geschütze nieder, damit die anderen durchkommen
		var gunner := _gunner() if _no_shot < Time.get_ticks_msec() else null
		if gunner:
			return gunner
	if raid != "":
		var prey: Node3D = get_parent().raid.target(self)
		if prey:
			return prey
		raid = ""
	var now := Time.get_ticks_msec() / 1000.0
	# Am gewählten Ziel dranbleiben (sonst rennt er zwischen zwei Bewohnern hin und her)
	if _tgt != null and is_instance_valid(_tgt) and _tgt != me and now < _tgt_until and _tgt.has_method("is_alive") 			and _tgt.is_alive() and _tgt.get("sleeping") != 1:
		return _tgt
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("inhabitants") + get_tree().get_nodes_in_group("workers"):
		if n.is_alive() and n.get("sleeping") != 1:   # in der Hütte Schlafende sieht er nicht
			var d := global_position.distance_to(n.global_position)
			if d > 9.0 and n.is_in_group("workers") and mount == null:   # Reiter jagen, wer draußen ist:   # alle wollen zum Totem, Arbeiter nur, wenn sie im Weg sind
				d += 1000.0
			if n == _tgt:
				d *= 0.7   # bisheriges Ziel bevorzugen
			if d < best_d:
				best_d = d
				best = n
	_tgt = best if best else player
	_tgt_until = now + 6.0
	return _tgt


const GUNNER_R := 22.0


## Nächster Schütze des Dorfs an einem Geschütz oder auf einem Turm in Schussweite.
func _gunner() -> Node3D:
	var best: Node3D = null
	var bd := GUNNER_R * GUNNER_R
	for n in get_tree().get_nodes_in_group("workers"):
		if n.manning == null or not n.is_alive():
			continue
		var d := global_position.distance_squared_to(n.global_position) * (0.6 if n == _tgt else 1.0)
		if d < bd:
			bd = d
			best = n
	if best:
		_tgt = best
		_tgt_until = Time.get_ticks_msec() / 1000.0 + 3.0
	return best


var raid := ""             # was er im Dorf holen will (raid.gd), "" = das Signalfeuer
var raid_left := 0
var raid_at: Node3D = null
var _asleep := false
var SLEEP_DIST := 50.0   # Leistung: unbemerkte Wächter ruhen ab 50 m (vorher 70; sie bemerken einen erst ab höchstens 20 m)
var sleep_hp := 0.0
var _tgt: Node3D = null   # zuletzt gewähltes Ziel (nicht ständig wechseln)
var _tgt_until := 0.0
var _step_t := 0.0   # Rüstungsschritte des Schwarzen Ritters


## Sammelpunkt / Rückzug: gibt den Punkt zurück, auf den er gerade zuläuft (oder INF).
func _regroup(delta: float, target: Node3D) -> Vector3:
	if retreat_t > 0.0 or flee_t > 0.0:
		retreat_t -= delta
		var away := Vector3(global_position.x, 0, global_position.z)
		return global_position + (away.normalized() if away.length() > 1.0 else Vector3.FORWARD) * 8.0
	if rally == Vector3.INF:
		return Vector3.INF
	var now := Time.get_ticks_msec() / 1000.0
	var close := target != null and target.global_position.distance_to(global_position) < 7.0
	if now > rally_until or provoked > 0.0 or close:
		rally = Vector3.INF   # alle zusammen los!
		return Vector3.INF
	if Vector2(rally.x - global_position.x, rally.z - global_position.z).length() < 2.5:
		return global_position   # angekommen: warten
	return rally


var _far := false     # weiter als 12 m von der Kamera
var _light := false   # letzter Schritt war nur Laufen
var _owed := 0.0      # noch nicht verrechnete Zeit


func _physics_process(delta: float) -> void:
	_bar_tick()
	if puppet:
		if hp <= 0:   # Host meldet 0 Leben, die Todesmeldung kam aber nicht an: trotzdem umfallen
			remote_die()
			return
		_puppet(delta)
		return
	var step := delta
	_owed += delta
	if _far and not _light and hp > 0 and not _busy and climb == null and engine == null and mount == null and boss_phase < 2 and not _asleep and stun <= 0.0:
		_light = true   # Leistung: weiter weg denkt er nur in jedem zweiten Schritt, laufen tut er in jedem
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
	if hp <= 0:   # auf 0 gesetzt, ohne über take_damage zu sterben (z. B. Kreiswächter): jetzt richtig fallen
		hp = 0.001
		take_damage(1.0, true)
		return
	if _busy:   # mitten im Sonderangriff: der bewegt ihn selbst
		return
	if boss_phase >= 2 and hp > 0:
		_boss_tick(delta)
	if hp > 0 and SPECIALS.has(kind) and _special_tick(delta):
		return
	var near := _near_player() if guard and not alerted else player
	if guard and not alerted and is_instance_valid(near) and global_position.distance_squared_to(near.global_position) > SLEEP_DIST * SLEEP_DIST:
		if not _asleep and anim:   # Wächter weit weg und unbemerkt: ruhen, auch die Animation (spart viel Rechenzeit)
			_asleep = true
			anim.pause()
		# ganz aus und nur alle ~0.4 s wieder nachsehen (Hunderte Burgwächter kosteten sonst jedes Bild)
		# ganz anhalten (bleibt aber treffbar); die Welt weckt ihn (world._wake_foes), wenn jemand kommt oder er getroffen wird
		sleep_hp = hp
		disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		process_mode = Node.PROCESS_MODE_DISABLED
		add_to_group("sleeping_foes")
		return
	if _asleep:
		_asleep = false
		if anim:
			anim.play()
	attack_cd -= delta
	provoked -= delta
	slowed -= delta
	stun -= delta
	if flee_t > 0.0:
		flee_t -= delta
		if flee_t <= 0.0:
			_escape()
			return
	fire_cd -= delta
	if engine:
		engine.tick(delta)
		return
	if climb != null:
		_climb(delta)
		return
	if base_kind == "rival_king":   # sitzt am Feuer; wird er angegriffen, eilen ihm alle zu Hilfe
		if provoked > 0.0:
			get_parent().rivals.alarm(get_meta("rival", 0), provoker if provoker and is_instance_valid(provoker) else _near_player())
		_king_shoot(delta)
		return
	if not is_on_floor():
		velocity.y -= gravity * step
	var roams := guard or base_kind == "rival_scout" or has_meta("back")   # hat ohne Gegner ein eigenes Ziel ("back": Krieger auf dem Heimweg)
	var target: Node3D = null if base_kind == "rival_scout" or (has_meta("back") and provoked <= 0.0) else _pick_target()
	var goal := target.global_position if target else home
	var regroup := _regroup(delta, target)
	if regroup != Vector3.INF:   # sammeln oder zurückziehen: kein Ziel, direkt dorthin
		target = null
		goal = regroup
	var stuck := has_node("Held")   # Fallgrube oder Netz: kommt nicht vom Fleck und schlägt nicht zu
	if stuck:
		attack_cd = maxf(attack_cd, 0.4)
	var walk_speed := speed * (0.3 if slowed > 0.0 else 1.0) * (0.0 if stun > 0.0 or stuck else 1.0)
	if kind == "wraith":
		_update_cloak(delta, target)
		if cloak_t > 0.0:
			walk_speed *= 1.3   # unsichtbar schleicht er sich schneller heran
	var reach: float = STATS[kind].get("reach", 1.6) + _girth(target) if target else 1.0
	var ranged: bool = STATS[kind].get("ranged", false)
	if ranged and target:
		reach = STATS[kind].get("range", CAST_RANGE) - 2.0   # Abstand halten und zaubern/schießen
		if _no_shot > Time.get_ticks_msec():   # Mauer dazwischen: näher heran statt davor stehen
			reach = 2.5
	if sentry:
		goal = home
		reach = 0.6
		if target and ranged:   # vom Posten aus schießen, nicht herunterlaufen
			reach = 999.0
	elif target == null and (has_meta("rival") or has_meta("royal")) and roams:   # Leute der fremden Lager gehen ihrer Arbeit nach, Soldaten des Königs heim
		goal = (get_parent().tax if has_meta("royal") else get_parent().rivals).goal(self, delta)
		walk_speed = speed * (0.95 if base_kind == "rival_scout" else 0.7)
		reach = 0.7
		var rv := _path_goal(delta, null, 1.0, goal)
		if rv != Vector3.INF:
			goal = rv
			reach = 0.3
	elif wild != null and target == null:
		var g: Array = get_parent().wildlife.goal(self)
		goal = g[0]
		walk_speed = speed * g[1]
		reach = 0.7
	elif guard and target == null:
		# Herumwandern: zu zufälligen Punkten in/an der Ruine, dort kurz verweilen
		goal = _wander(delta)
		walk_speed = speed * 0.45
		reach = 0.6
		if Vector2(home.x - global_position.x, home.z - global_position.z).length() > WANDER_RADIUS + 4.0:   # weit weg: auf einem richtigen Weg nach Hause
			var back := _path_goal(delta, null, 1.0, home)
			if back != Vector3.INF:
				goal = back
				walk_speed = speed * 0.7
				reach = 0.3
	var td := INF   # Abstand zum Ziel (nicht zum nächsten Wegpunkt)
	if target:
		td = Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
	if kind == "witch" and target and td < 24.0:
		_witch_tick(delta)
	var strike := reach   # echte Reichweite (reach gilt gleich für den nächsten Wegpunkt)
	var on_crown := crown_until > 0.0 and _crown_fight(target)
	if not (target == null and roams) and not sentry and not on_crown:
		var follow := _path_goal(delta, target, reach)
		if follow != Vector3.INF:   # Wegpunkt um (oder durch) Mauern
			goal = follow
			reach = 0.3
	var to := goal - global_position
	to.y = 0
	var dist := to.length()
	var moving := false
	if dist > 0.05 and mount == null:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 8 * delta)
	if _pose and target and td < STATS[kind].range + 4.0:
		_aim_t = maxf(_aim_t, 0.5)   # Schütze legt an
	if target and (sentry or (ranged and td <= reach and _see)):   # Schützen (auch auf Türmen) drehen sich zum Ziel
		rotation.y = lerp_angle(rotation.y, atan2(target.global_position.x - global_position.x, target.global_position.z - global_position.z), 8 * delta)
	var bank := _bank()   # Erdstufe auf seinem Weg: abtragen, bis er hinaufspringen kann
	var smash: Node = blocker if is_instance_valid(blocker) else (wall_goal if is_instance_valid(wall_goal) else null)
	if carried and smash and smash.is_in_group("structures") and get_parent().has_method("place_enemy_ladder"):
		if get_parent().place_enemy_ladder(global_position, smash):
			_drop_ladder(false)
			path_t = 0.0
			smash = null
			attack_cd = 0.6
	if mount and not (mount.ride(delta, target, td, goal, walk_speed / speed) or mount):   # gerade abgesessen: ab dem nächsten Bild zu Fuß
		velocity.x = 0
		velocity.z = 0
	elif mount:
		moving = mount.v > 0.3
	elif STATS[kind].get("fire", false) and target and attack_cd <= 0 and fire_cd <= 0 and td > 4.5 and td < 24.0:
		# Häuptling: Feuerbälle aus dem Stab
		fire_cd = randf_range(5.0, 8.0)
		attack_cd = 1.8
		_fire(target)
		velocity.x = 0
		velocity.z = 0
	elif bank != Vector2i.MAX and attack_cd <= 0:
		attack_cd = 1.2
		_dig_bank(bank)
		velocity.x = 0
		velocity.z = 0
	elif smash and attack_cd <= 0:
		# Bauwerk im Weg: draufhauen
		attack_cd = 1.2
		_attack(smash)
		velocity.x = 0
		velocity.z = 0
	elif dist > reach:
		var dir := to / dist
		velocity.x = dir.x * walk_speed
		velocity.z = dir.z * walk_speed
		moving = true
	else:
		velocity.x = 0
		velocity.z = 0
		if kind == "orc_archer" and target and not sentry and not carried:
			# schwerer zu treffen: beim Schießen seitlich hin und her gehen
			strafe_t -= delta
			if (strafe_t <= 0.0 or (strafe != 0.0 and is_on_wall())) and not _shooting():
				strafe = -strafe if strafe != 0.0 else (1.0 if randf() < 0.5 else -1.0)
				strafe_t = randf_range(1.2, 2.6)
			var side := global_transform.basis.x * strafe * speed * 0.55
			velocity.x = side.x
			velocity.z = side.z
		if target and attack_cd <= 0 and (sentry or td <= strike + 0.8) and (not sentry or td < STATS[kind].get("range", CAST_RANGE) + 4.0):
			if carried:   # kein Mauerstück auf dem Weg: Leiter fallen lassen und mit der Keule kämpfen
				_drop_ladder(true)
				attack_cd = 0.8
			elif ranged:
				attack_cd = 2.8 if kind == "orc_archer" else ({"bow": 2.6, "crossbow": 3.6}.get(STATS[kind].get("shooter", ""), 2.2))
				_cast(target)
			else:
				attack_cd = 1.2
				_attack(target)
		elif target is CharacterBody3D and not ranged and not sentry and not carried and stun <= 0.0 and attack_cd < 0.7 and attack_cd > 0.1:
			_ring(delta, target)
	if (velocity.x != 0.0 or velocity.z != 0.0) and is_inside_tree():
		_wade_t -= delta
		if _wade_t <= 0.0:   # im Wasser geht es langsam voran
			_wade_t = 0.15
			var dp: float = get_parent().water_level(global_position.x, global_position.z) - global_position.y if get_parent().has_method("wade") else 0.0
			_wade = get_parent().wade(dp) if dp > 0.15 else 1.0
			if dp > 1.5 and dp < 90.0:   # im tiefen Wasser schwimmt er statt über den Grund zu laufen
				velocity.y = maxf(velocity.y, 2.2)
		velocity.x *= _wade
		velocity.z *= _wade
		walk_speed *= _wade
	if knock.length() > 2.0:   # weggestoßen: eigene Bewegung aussetzen
		velocity.x = knock.x
		velocity.z = knock.z
		moving = false
	else:
		velocity.x += knock.x
		velocity.z += knock.z
	if stuck:
		velocity = Vector3(0, minf(velocity.y, 0.0), 0)
	knock = knock.move_toward(Vector3.ZERO, 18.0 * delta)
	if moving:
		# nicht ineinanderlaufen: Abstand zu anderen Gegnern halten
		var push := Vector3.ZERO
		var me_at := global_position
		var cell := Vector2i(floori(me_at.x), floori(me_at.z))
		var crowd: Dictionary = preload("res://scripts/foes.gd").crowd(get_tree())
		for cx in range(-1, 2):
			for cz in range(-1, 2):
				for q: Vector3 in crowd.get(cell + Vector2i(cx, cz), []):
					var dv := me_at - q
					if absf(dv.y) > 3.0:
						continue
					dv.y = 0
					var l := dv.length()
					if l < 0.9 and l > 0.01:
						push += dv / l * (0.9 - l)
		velocity.x += push.x * 3.0
		velocity.z += push.z * 3.0
		# brennendes Pech meiden: um die Lache herum statt hindurch
		var avoid := _pitch_avoid(Vector3(velocity.x, 0, velocity.z))
		velocity.x += avoid.x * walk_speed
		velocity.z += avoid.z * walk_speed
		if unstick_t > 0.0:
			unstick_t -= delta
			velocity.x += unstick.x * walk_speed
			velocity.z += unstick.z * walk_speed
	move_and_slide()
	# Blockiert? Bauwerk merken, sonst über Geländestufen springen.
	var real := get_real_velocity()
	if moving and Vector2(real.x, real.z).length() < walk_speed * 0.3:
		stuck_t += delta
		if stuck_t > 0.6 and blocker == null and unstick_t <= 0.0:   # zur wirklich freien Seite ausweichen
			unstick = _free_side(goal)
			unstick_t = 0.7
			_hang_check(to)
		if stuck_t > 1.2 and path_t > 0.3:   # Weg passt nicht mehr: gleich neu planen
			path_t = 0.0
	else:
		stuck_t = 0.0
	blocker = null
	var on_foe := false   # steht auf einem anderen Gegner oder läuft gegen einen
	var on_struct := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var c := col.get_collider()
		if c and c != self and c.is_in_group("enemies"):
			on_foe = true
			if col.get_normal().y > 0.3:   # obendrauf: seitlich herunterrutschen, nicht stapeln
				var off: Vector3 = global_position - (c as Node3D).global_position
				off.y = 0.0
				if off.length() < 0.05:
					off = Vector3(randf() - 0.5, 0, randf() - 0.5)
				global_position += off.normalized() * 0.12
				velocity.y = minf(velocity.y, 0.0)
		if c and c.is_in_group("structures"):
			on_struct = true
		if c and c.is_in_group("rival_built"):   # am Torpfosten des eigenen Lagers nicht hochhüpfen
			on_foe = true
		# Mit Plan nur das Bauwerk auf dem Weg zerschlagen (oder wenn er festhängt)
		if c and c.is_in_group("structures") and (path_pts.is_empty() or c == wall_goal or stuck_t > 1.5):
			blocker = c
	if moving and stuck_t > 1.2 and blocker == null and not on_foe and not on_struct:   # Mauer, die der Weg nicht kannte: Stelle merken, anderer Weg
		stuck_t = 0.0
		path_t = 0.0
		_prowl_to = Vector3.INF
		if get_parent().has_method("nav_bump"):
			get_parent().nav_bump(global_position + Vector3(to.x, 0, to.z).normalized() * 0.7)
		if guard and target == null:
			_new_wander_goal()
	if moving and blocker == null and not on_foe and is_on_wall() and is_on_floor() and _can_jump_over():
		velocity.y = 8.0
	var strafing := (kind == "orc_archer" or _ringing) and Vector2(velocity.x, velocity.z).length() > 0.3 and not moving
	_ringing = false
	if not strafing:
		strafe = 0.0
	if moving:
		_loop("walk", walk_speed / 2.6)
		_armor_step(delta)
	elif strafing:
		if anim and anim.has_animation("strafe_l"):
			_loop("strafe_l" if strafe > 0.0 else "strafe_r")
		else:
			_loop("walk", speed * 0.5 / 2.6)
	else:
		_loop("idle")
	if global_position.y < -70 and guard and home != Vector3.ZERO and home.y > -60:   # Wache durch den Boden gefallen: zurück ins Lager statt verschwinden
		global_position = home + Vector3.UP * 1.0
		velocity = Vector3.ZERO
		return
	if global_position.y < -70:   # aus der Welt gefallen: zählt als besiegt (sonst endet die Welle nie)
		set_physics_process(false)
		if hp > 0:
			hp = 0.0
			killed.emit(self)
		queue_free()


var _ringing := false


## Zwischen zwei Hieben ums Ziel herum: weg vom Kameraden daneben (so umringen sie es statt zu drängeln), allein ab und zu ein Schritt zur Seite.
func _ring(delta: float, target: Node3D) -> void:
	strafe_t -= delta
	if strafe_t <= 0.0:
		strafe_t = randf_range(0.5, 1.1)
		strafe = 0.0 if randf() < 0.6 else (1.0 if randf() < 0.5 else -1.0)
		var near := 1.9
		var me := Vector2i(floori(global_position.x), floori(global_position.z))
		var crowd: Dictionary = preload("res://scripts/foes.gd").crowd(get_tree())
		for cx in range(-2, 3):
			for cz in range(-2, 3):
				for q: Vector3 in crowd.get(me + Vector2i(cx, cz), []):
					var d := q - global_position
					var l := Vector2(d.x, d.z).length()
					if l > 0.05 and l < near and absf(d.y) < 2.0:
						near = l
						strafe = -signf(d.dot(global_transform.basis.x))
	if strafe == 0.0:
		return
	var side := global_transform.basis.x.normalized() * strafe
	var to := global_position + side * 0.8
	if global_position.y > -20.0 and absf(get_parent().ground_y(to.x, to.z) - global_position.y) > 1.1:   # keinen Schritt über eine Kante
		strafe = 0.0
		return
	_ringing = true
	velocity.x = side.x * speed * 0.5
	velocity.z = side.z * speed * 0.5


var _wade := 1.0
var _wade_t := 0.0
var _dig_n := 0
var _dig_at := Vector2i.MAX


## Nächstes Feld auf seinem Weg, das als Erdstufe höher liegt, als er springen kann (MAX = keins).
func _bank() -> Vector2i:
	if path_pts.is_empty() or path_walls[0] != null or base_kind in NO_DIG or carried:
		return Vector2i.MAX
	var w := get_parent()
	var me := Vector2i(floori(global_position.x), floori(global_position.z))
	var q := Vector2i(floori(path_pts[0].x), floori(path_pts[0].z))
	if maxi(absi(q.x - me.x), absi(q.y - me.y)) != 1 or w.h_at(q.x, q.y) - global_position.y < 1.4 or not w.can_burrow(me, q):
		return Vector2i.MAX
	return q


## Ein Hieb in die Erde; nach dem zweiten fällt ein Block (alle sehen es).
func _dig_bank(c: Vector2i) -> void:
	var w := get_parent()
	if c != _dig_at:
		_dig_at = c
		_dig_n = 0
	AnimUtil.once(anim, "attack")
	act_n += 1
	act_anim = "attack"
	Sfx.play("step_dirt", global_position + Vector3.UP * 0.5, -6.0)
	_dig_n += 1
	if _dig_n < 2:
		return
	_dig_n = 0
	var h: int = w.h_at(c.x, c.y) - 1
	w.net_send("dig", [c.x, c.y, h])
	w._dig_apply(c.x, c.y, h)
	FxLib.burst(w, Vector3(c.x + 0.5, h + 1.0, c.y + 0.5), Color(0.36, 0.25, 0.14), 16, 2.5, 0.09)
	path_t = maxf(path_t, 0.3)


## Weicht er immer wieder an derselben Stelle aus (jedes Ausweichen setzt stuck_t zurück), dann um die Stelle herum planen;
## hilft das auch nicht, auf den nächsten Wegpunkt setzen.
var _hang_at := Vector3.INF
var _hang_n := 0


func _hang_check(to: Vector3) -> void:
	if _hang_at.distance_to(global_position) > 1.5:
		_hang_at = global_position
		_hang_n = 0
	_hang_n += 1
	if _hang_n < 2 or not get_parent().has_method("nav_bump"):
		return
	get_parent().nav_bump(global_position + Vector3(to.x, 0, to.z).normalized() * 0.7)
	if _hang_n >= 6 and not path_pts.is_empty() and path_walls[0] == null and path_pts[0].distance_to(global_position) < 2.5:
		global_position = path_pts[0] + Vector3.UP * 0.4
		_hang_at = Vector3.INF
	path_t = 0.0


## Ausweichrichtung, wenn er festhängt: eine Seite (oder schräg zurück), die wirklich frei ist,
## bevorzugt die, die näher zum Ziel führt.
func _free_side(goal: Vector3) -> Vector3:
	var right := global_transform.basis.x
	right.y = 0
	right = right.normalized()
	var back := -global_transform.basis.z
	back.y = 0
	back = back.normalized()
	var to_goal := goal - global_position
	to_goal.y = 0
	to_goal = to_goal.normalized()
	var best := Vector3.ZERO
	var best_s := -INF
	for cand: Vector3 in [right, -right, (right + back).normalized(), (-right + back).normalized(), back]:
		if test_move(global_transform, cand * 0.7):
			continue
		var sc := cand.dot(to_goal) + randf() * 0.2
		if sc > best_s:
			best_s = sc
			best = cand
	return best if best != Vector3.ZERO else right * (1.0 if randf() < 0.5 else -1.0)


## Schub weg von brennenden Pechlachen in der Nähe (seitlich herum, nicht nur zurück).
func _pitch_avoid(vel: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for p in get_tree().get_nodes_in_group("pitch_puddles"):
		var dv: Vector3 = global_position - p.global_position
		dv.y = 0
		var r: float = p.radius + 1.0
		var l := dv.length()
		if l >= r or l < 0.01:
			continue
		var away := dv / l
		var side := Vector3(-away.z, 0, away.x)
		if side.dot(vel) < 0.0:
			side = -side
		out += (away * 0.6 + side * 0.8) * (1.0 - l / r) * 1.6
	return out


## Springen lohnt nur, wenn es 1,25 m höher (Sprunghöhe) nach vorne frei ist.
func _can_jump_over() -> bool:
	var fwd := global_transform.basis.z   # Blickrichtung (Geschwindigkeit ist nach dem Abgleiten verfälscht)
	fwd.y = 0
	var from := global_transform.translated(Vector3.UP * 1.25)
	return not test_move(from, fwd.normalized() * 0.6)


func _wander(delta: float) -> Vector3:
	var flat := Vector3(global_position.x - wander_goal.x, 0, global_position.z - wander_goal.z)
	wander_time += delta
	if wander_goal == Vector3.ZERO or wander_time > 8.0:
		_new_wander_goal()
	elif flat.length() < 0.8:
		if wander_wait <= 0:
			wander_wait = randf_range(1.5, 4.5)
		wander_wait -= delta
		if wander_wait <= 0:
			_new_wander_goal()
		return global_position   # stehen bleiben und umschauen
	return wander_goal


func _new_wander_goal() -> void:
	var np = get_parent().get("nav_pitch")
	wander_wait = 0.0
	wander_time = 0.0
	for i in 12:   # nicht ins Pech und nicht gegen eine Mauer wandern
		var a := randf() * TAU
		var r := sqrt(randf()) * WANDER_RADIUS
		wander_goal = home + Vector3(cos(a) * r, 0, sin(a) * r)
		if not np is Dictionary:
			break
		var ok := _walk_clear(wander_goal)
		for t in [0.25, 0.5, 0.75, 1.0]:   # auch der gerade Weg dorthin führt nicht hindurch
			var q: Vector3 = global_position.lerp(wander_goal, t)
			if np.has(Vector2i(floori(q.x), floori(q.z))):
				ok = false
		if ok:
			return
	if np is Dictionary:   # nichts frei: hier stehen bleiben und es später wieder versuchen
		wander_goal = global_position


## Gerade Strecke dorthin ohne Mauer? (Mitte und beide Schultern, kniehoch)
func _walk_clear(to: Vector3) -> bool:
	var from := global_position + Vector3.UP * 0.7
	var end := Vector3(to.x, from.y, to.z)
	var dir := end - from
	if dir.length() < 0.1:
		return true
	var side := Vector3(-dir.z, 0, dir.x).normalized() * (float(STATS[kind].radius) * 0.8)
	for o: Vector3 in [Vector3.ZERO, side, -side]:
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + o, end + o, 1, [get_rid()]))
		if not hit.is_empty():
			return false
	return true


## Sieht er das Ziel? Was Spieler gebaut haben, zählt als frei: Bauten werden zerschlagen oder beschossen wie bisher.
func _sees(delta: float, t: Node3D) -> bool:
	_see_t -= delta
	if _see_t <= 0.0:
		_see_t = randf_range(0.35, 0.55)
		var from := global_position + Vector3.UP * maxf(0.6, float(STATS[kind].height) * 0.65)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, t.global_position + Vector3.UP * 1.1, 1, [get_rid()]))
		_see = hit.is_empty() or hit.collider == t
		for g in ["player", "workers", "inhabitants", "structures"]:
			_see = _see or hit.collider.is_in_group(g)
	return _see


## Ziel nicht erreichbar (z. B. oben auf einer Ruine): in der Nähe umherstreifen.
func _prowl(delta: float) -> Vector3:
	_prowl_t -= delta
	if _prowl_to == Vector3.INF or _prowl_t <= 0.0 or Vector2(_prowl_to.x - global_position.x, _prowl_to.z - global_position.z).length() < 0.8:
		_prowl_t = randf_range(2.0, 3.5)
		_prowl_to = global_position
		for i in 8:
			var p := global_position + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(2.5, 6.0)
			if _walk_clear(p):
				_prowl_to = p
				break
	return _prowl_to


## Kultist: lila Kugel auf das Ziel schießen.
func _cast(target: Node3D) -> void:
	if STATS[kind].has("shooter"):
		act_n += 1
		act_anim = "shoot"
		_aim_t = 1.6
		_shoot_rival(target)
		return
	var a := "cast" if anim and anim.has_animation("cast") else "attack"   # Kultist reckt den Stab
	if strafe != 0.0 and anim and anim.has_animation("shoot_l"):   # Bogenschütze schießt im Seitwärtsgehen
		a = "shoot_l" if strafe > 0.0 else "shoot_r"
	AnimUtil.once(anim, a)
	act_n += 1
	act_anim = a
	if kind == "orc_archer":
		_shoot_arrow(target)
		return
	Sfx.play("magic", global_position + Vector3.UP * 1.5, -4.0)
	await get_tree().create_timer(0.62, false).timeout   # der Stab stößt zum Ziel (motion.gd _wave)
	if hp <= 0 or stun > 0.0 or not is_instance_valid(target):
		return
	if randi() % 7 == 0:
		_special_volley(target)
		return
	var from := _staff_tip() if _weapon else global_position + Vector3.UP * 1.4 + global_transform.basis.z * 0.6
	var to := target.global_position + Vector3.UP * 1.1
	if not _clear_shot(from, to, target):
		return
	var col := Color(0.35, 1.0, 0.3) if kind == "witch" else Color(0.65, 0.15, 1.0)
	FxLib.burst(get_parent(), from, col, 10, 1.6, 0.05)
	_orb(from, to, col)


## Freie Schussbahn? (Gelände, Mauern, Zinnen auf Ebene 1; das Ziel selbst zählt nicht als Hindernis)
func _clear_shot(from: Vector3, to: Vector3, target: Node) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var free: bool = hit.is_empty() or hit.collider == target or hit.collider.is_in_group("player") or hit.collider.is_in_group("workers") or hit.collider.is_in_group("inhabitants")
	if not free:
		_no_shot = Time.get_ticks_msec() + 6000
	return free


var _no_shot := 0   # bis dahin (ms) war die Schussbahn versperrt


const KING_RANGE := 26.0
const KING_DAMAGE := 11.0
var _king_bow: Node3D


## Fremder König: kommt ihm ein Spieler nahe, dreht er sich um und schießt; steht eine Mauer dazwischen, im hohen Bogen darüber.
func _king_shoot(delta: float) -> void:
	var t := _near_player()
	if t == null or not is_instance_valid(t) or t.get("downed") != null and t.downed > 0.0:
		return
	var to := t.global_position - global_position
	var d := Vector2(to.x, to.z).length()
	if d > KING_RANGE or absf(to.y) > 14.0:
		return
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, 5.0 * delta))
	if attack_cd > 0.0 or at_peace():
		return
	attack_cd = randf_range(1.9, 2.6)
	var from := global_position + Vector3.UP * 1.0 + Vector3(to.x, 0, to.z).normalized() * 0.7
	var aim := t.global_position + Vector3(randf_range(-0.4, 0.4), 1.0 + randf_range(-0.2, 0.3), randf_range(-0.4, 0.4))
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.source = self
	var v := (aim - from).normalized() * 26.0
	if not _clear_shot(from, aim, t):
		var g := 14.0
		var up := 1.9   # steil hinauf (62 Grad)
		var drop := d * up - (aim.y - from.y)
		if d < 5.0 or drop <= 0.5:
			p.free()
			return
		var flat := sqrt(g * d * d / (2.0 * drop))
		v = Vector3(to.x, 0, to.z).normalized() * flat + Vector3.UP * flat * up
		var fly := d / flat
		var a := from
		for k in range(1, 11):   # Bahn stückweise prüfen: Dach oder Turm im Weg?
			var s := fly * k / 10.0
			var b := from + v * s + Vector3.DOWN * g * s * s / 2.0
			if not _clear_shot(a, b, t):
				p.free()
				return
			a = b
		p.fall = g
	Sfx.play("bow", global_position + Vector3.UP, -3.0)
	get_tree().current_scene.add_child(p)
	p.setup(from, from + v, v.length(), KING_DAMAGE * Game.rule("rv_dmg"), Color(0.45, 0.3, 0.15), 0.06, false)


## Schützen der fremden Lager: Bogen bzw. Armbrust in der linken Hand, Haltung aus work_pose.gd (wie die eigenen Arbeiter).
var _pose: Node = null
var _aim_t := 0.0    # so lange (s) hält er die Waffe im Anschlag


func _make_shooter(what: String) -> void:
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty() or sks[0].find_bone("wrist.L") < 0:
		return
	var sk: Skeleton3D = sks[0]
	_pose = preload("res://scripts/work_pose.gd").new()
	sk.add_child(_pose)
	var att_r := BoneAttachment3D.new()
	att_r.bone_name = "wrist.R"
	sk.add_child(att_r)
	_pose.tool = Node3D.new()
	att_r.add_child(_pose.tool)
	var att := BoneAttachment3D.new()
	att.bone_name = "wrist.L"
	sk.add_child(att)
	var hold := Node3D.new()
	hold.position = Vector3(0, 0.08, 0.02)
	var held: Node3D = AnimUtil.crossbow_model() if what == "crossbow" else AnimUtil.bow_model()
	var turn := Basis.IDENTITY if what == "crossbow" else Basis(Vector3.BACK, PI / 2)   # im Anschlag: Bogen senkrecht
	hold.basis = preload("res://scripts/rival.gd").hand_fix(sk, model, "wrist.L") * Basis(Vector3.RIGHT, PI / 2) * turn.inverse()
	att.add_child(hold)
	_pose.bow = hold
	hold.add_child(held)
	set_process(true)


func _process(delta: float) -> void:
	if _pose == null:
		set_process(false)
		return
	_aim_t -= delta
	_pose.aim = move_toward(_pose.aim, 1.0 if _aim_t > 0.0 else 0.0, delta * 4.0)
	if STATS[kind].shooter == "crossbow":
		_pose.draw = 0.75   # rechte Hand am Kolben
	else:
		_pose.draw = move_toward(_pose.draw, 1.0 if _aim_t > 0.0 else 0.0, delta * 1.4)


func _shoot_rival(target: Node3D) -> void:
	var xb: bool = STATS[kind].shooter == "crossbow"
	await get_tree().create_timer(0.3 if xb else 0.6, false).timeout
	if hp <= 0 or stun > 0.0 or not is_instance_valid(target) or not is_inside_tree():
		return
	var fwd := global_transform.basis.z
	var from := global_position + Vector3.UP * 1.35 + fwd * 0.6
	var to := target.global_position + Vector3.UP * 1.1
	if not _clear_shot(from, to, target):
		return
	var miss := 0.2 if xb else 0.45   # die Armbrust trifft genauer
	to += Vector3(randf_range(-miss, miss), randf_range(-0.2, 0.3), randf_range(-miss, miss))
	Sfx.play("ballista" if xb else "bow", global_position + Vector3.UP, -6.0)
	if _pose and not xb:
		_pose.draw = 0.0
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.source = self
	get_tree().current_scene.add_child(p)
	p.setup(from, to, 44.0 if xb else 28.0, damage, Color(0.3, 0.3, 0.32) if xb else Color(0.45, 0.3, 0.15), 0.06, false)


## Ork-Bogenschütze: Bogen heben, Sehne ziehen, Pfeil loslassen (passend zur Animation).
func _flex_bow() -> void:
	if not is_instance_valid(_weapon):
		return
	var tw := create_tween()
	tw.tween_interval(0.3)
	tw.tween_method(func(k: float): AnimUtil.bend(_weapon, k), 0.0, 0.75, 0.42)
	tw.tween_method(func(k: float): AnimUtil.bend(_weapon, k), 0.75, 0.0, 0.05)


func _shoot_arrow(target: Node3D) -> void:
	_flex_bow()
	await get_tree().create_timer(0.72, false).timeout
	if hp <= 0 or stun > 0.0 or not is_instance_valid(target):
		return
	Sfx.play("bow", global_position + Vector3.UP, -5.0)
	var fwd := global_transform.basis.z
	var from := global_position + Vector3.UP * 1.0 + fwd * 0.7
	var to := target.global_position + Vector3.UP * 1.1
	if not _clear_shot(from, to, target):
		return   # Mauer oder Zinne im Weg: nicht hindurchschießen
	to += Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.3), randf_range(-0.4, 0.4))   # nicht jeder Pfeil sitzt
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.source = self
	get_tree().current_scene.add_child(p)
	p.setup(from, to, 26.0, damage, Color(0.45, 0.3, 0.15), 0.06, false)


func _orb(from: Vector3, to: Vector3, col: Color) -> void:
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	get_tree().current_scene.add_child(p)
	p.setup(from, to, 11.0, damage, col)


## Spezialangriff (1:7): 5 Kugeln kurz nacheinander im Fächer, 5° Abstand.
## Die erste landet 10° rechts neben dem Ziel (aus Sicht des Ziels), die
## letzte 10° links davon.
func _special_volley(target: Node3D) -> void:
	FxLib.burst(self, global_position + Vector3.UP * 1.6, Color(0.8, 0.3, 1.0), 24, 3.0, 0.07)
	var aim := target.global_position + Vector3.UP * 1.1
	for i in 5:
		if hp <= 0:
			return
		if is_instance_valid(target):
			aim = target.global_position + Vector3.UP * 1.1
		var from := global_position + Vector3.UP * 1.4 + global_transform.basis.z * 0.6
		var dir := aim - from
		var flat := Vector3(dir.x, 0, dir.z).normalized()
		var target_right := (-flat).cross(Vector3.UP)   # rechts aus Sicht des Ziels
		var ang := deg_to_rad(10.0 - i * 5.0)
		var shot := dir + target_right * tan(ang) * Vector3(dir.x, 0, dir.z).length()
		_orb(from, from + shot, Color(0.95, 0.35, 1.0))
		await get_tree().create_timer(0.14, false).timeout


## Skelett: in Einzelteile zerfallen, die liegen bleiben.
func _shatter() -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] if model else null
	if skel == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.68, 0.56)
	for part in SKELETON_PARTS:
		var bi := skel.find_bone(part[0])
		if bi < 0:
			continue
		var a: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
		var b := a + Vector3.UP * 0.15
		if part[1] != "":
			var ei := skel.find_bone(part[1])
			if ei >= 0:
				b = skel.global_transform * skel.get_bone_global_pose(ei).origin
		var r: float = part[2]
		var piece := RigidBody3D.new()
		piece.collision_layer = 0
		piece.collision_mask = 1
		var mi := MeshInstance3D.new()
		var cs := CollisionShape3D.new()
		if part[0] == "head":
			var sm := SphereMesh.new()
			sm.radius = r
			sm.height = r * 2.1
			mi.mesh = sm
			var sh := SphereShape3D.new()
			sh.radius = r
			cs.shape = sh
			b = a + Vector3.UP * 0.12
		else:
			var length := maxf(a.distance_to(b), r * 2.5)
			var cm := CapsuleMesh.new()
			cm.radius = r
			cm.height = length
			mi.mesh = cm
			var csh := CapsuleShape3D.new()
			csh.radius = r
			csh.height = length
			cs.shape = csh
		mi.material_override = m
		piece.add_child(mi)
		piece.add_child(cs)
		get_tree().current_scene.add_child(piece)
		var dir := (b - a).normalized()
		if dir.length() < 0.5:
			dir = Vector3.UP
		piece.global_position = (a + b) / 2
		piece.global_basis = Basis(Quaternion(Vector3.UP, dir))
		piece.apply_central_impulse(Vector3(randf_range(-1, 1), randf_range(0.5, 2.0), randf_range(-1, 1)) * 0.6)
		piece.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.05)
		get_tree().create_timer(40.0, false).timeout.connect(piece.queue_free)


## Kopfgeld: so viel Gold bringt ein besiegter Gegner.
## Gold je Abschuss im Mittel (0.4 = in 4 von 10 Fällen 1 Gold). Abgestimmt mit dem Wellenlohn:
## Kills + Wellen + Raubzüge bringen etwa 1–2 Arbeiter alle 2 Tage.
const BOUNTY := {"siege_tower": 6.0, "siege_catapult": 4.0, "ice_wolf": 0.6, "scorpion": 0.7, "ladder": 0.4, "rat": 0.3, "wolf": 0.4, "wild_wolf": 0.0, "bear": 0.0, "orc": 0.4, "orc_archer": 0.5, "skeleton": 0.5, "cultist": 1.0, "spider": 0.5, "dwarf": 1.0, "wraith": 1.0, "witch": 2.0, "skeleton_small": 0.1, "ram": 2.0, "troll": 3.0, "chief": 25.0, "dark_knight": 40.0, "king": 150.0}
const VOICE := {"ladder": "grunt", "orc": "grunt", "orc_archer": "grunt", "dwarf": "grunt", "chief": "roar", "dark_knight": "knight", "king": "roar", "troll": "roar", "wolf": "growl", "bear": "bear", "spider": "hiss", "rat": "squeak", "wraith": "whisper", "skeleton": "bones", "skeleton_small": "bones", "witch": "whisper"}


## Stimme beim Angriff (nicht jedes Mal, damit es nicht nervt).
func _shooting() -> bool:
	return anim != null and anim.is_playing() and anim.current_animation in AnimUtil.ACTIONS


func _voice(chance := 0.5) -> void:
	if VOICE.has(base_kind) and randf() < chance:
		Sfx.play(VOICE[base_kind], global_position + Vector3.UP, -4.0, 0.12, 0.6)


## Halbmesser dicker Ziele (Totem): man steht an seinem Rand, nicht in der Mitte.
static func _girth(target: Node) -> float:
	return target.girth if "girth" in target else 0.0


## Einzelne Bewegung zeigen, auch beim Mitspieler ("" = aufwachen).
func act(clip: String) -> void:
	if clip == "":
		clip = "idle"
	AnimUtil.once(anim, clip)
	act_n += 1
	act_anim = clip


func _attack(target: Node) -> void:
	if target is Node3D and target.global_position.y < global_position.y - 20.0:
		return   # Spieler sitzt drinnen in der Stube
	if STATS[kind].get("ram", false):
		_ram_hit(target)
		return
	AnimUtil.once(anim, "attack")
	act_n += 1
	act_anim = "attack"
	_voice()
	Sfx.play("swing", global_position + Vector3.UP, -10.0, 0.15)
	var push_k: float = mount.force() if mount else 1.0
	await get_tree().create_timer(0.47, false).timeout   # Treffer, wenn die Waffe unten ist (nach dem Ausholen)
	if hp > 0 and stun <= 0.0 and is_instance_valid(target) and target.is_inside_tree() and is_inside_tree() and target.has_method("take_damage"):
		if target.global_position.distance_to(global_position) < 3.6 + _girth(target) * 2.0:   # auch Schützen auf Geschützen
			Sfx.play("hit_wood" if target.is_in_group("structures") else "hit", target.global_position + Vector3.UP, -6.0, 0.1, 0.15)
			if target.is_in_group("player"):
				target.take_damage(damage * push_k, global_position)
				if push_k > 1.4:   # Anprall im Galopp
					target.knock *= 1.4
				if kind == "troll":   # Keulenschlag schleudert weit weg
					target.knock *= 1.8
					target.shake = maxf(target.shake, 0.6)
				elif kind == "wraith":   # eisige Berührung raubt Ausdauer – nur dem Getroffenen (Mitspieler: übers Netz)
					target.chill()
			else:
				target.take_damage(damage * push_k * (0.5 if base_kind == "wraith" and not target is CharacterBody3D else 1.0))   # Geisterhände schaden Bauten und Feuer weniger
				if raid != "" and target == raid_at:
					get_parent().raid.bite(self, target)
			if leader.get("trait") == "fire" and (target.is_in_group("structures") or target.is_in_group("player")):
				preload("res://scripts/pitch.gd").ignite(target, 3.0, 4.0)
			elif leader.get("trait") == "blood":
				hp = minf(hp + damage * 1.5, float(get_meta("max_hp", hp)))
				_update_label()
			if base_kind == "spider":
				_poison(target)
			if STATS[kind].get("chill", false) and target.has_method("chill"):   # Eiswolf: Biss lähmt wie Kälte
				target.chill()


## Umfärben (Eiswolf weiß, Skorpion sandfarben): Farbe mit der Textur multipliziert, Werte über 1 hellen auf.
func _tint(root: Node, c: Color, skin := "") -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var m = mi.get_active_material(si)
			if m is BaseMaterial3D:
				m = m.duplicate()
				if skin != "":   # dunkle Textur lässt sich nicht aufhellen: eigenes Fell
					m.albedo_texture = load(skin)
					m.albedo_color = c
				else:
					m.albedo_color = Color(m.albedo_color.r * c.r, m.albedo_color.g * c.g, m.albedo_color.b * c.b, m.albedo_color.a)
				mi.set_surface_override_material(si, m)


## Spinnengift: 4 Sekunden lang 2 Schaden pro Sekunde (ohne Rückstoß).
func _poison(target: Node) -> void:
	if target.has_method("poison"):   # Spieler: rechnet das Gift selbst (Mitspieler auf seinem Rechner)
		target.poison()
		return
	for i in 4:
		await get_tree().create_timer(1.0, false).timeout
		if not is_instance_valid(target):
			return
		if target.has_method("is_alive") and not target.is_alive():
			return
		target.take_damage(2.0)
		FxLib.burst(target, target.global_position + Vector3.UP * 1.2, Color(0.4, 0.8, 0.1), 6, 1.5, 0.05)


## trap: Schaden aus einer Falle (kein Wegstoßen, kein Verfolgen des Spielers).
func take_damage(amount: float, trap := false) -> void:
	if hp <= 0 or at_peace():
		return
	if puppet:
		_puppet_hit(amount, trap)
		return
	if leader.get("trait") == "stone":
		amount *= 0.65
	hp -= amount
	if not leader.is_empty() and hp > 0 and hp < float(get_meta("max_hp", hp)) * 0.3:
		flee()
	if mount:
		var full := float(get_meta("max_hp", STATS[kind].hp))
		if hp <= 0 or trap and amount >= 1.0 and mount.v > 4.0 or amount >= full * 0.3 or hp < full * 0.4:   # aus dem Sattel geholt
			mount.drop(true)
	_check_rage()
	_check_boss_phase()
	# schwer verwundet: manche ziehen sich kurz zurück (nicht Bosse, Wächter und Rammböcke)
	if hp > 0 and not _retreated and not guard and engine == null and leader.is_empty() and amount >= 1.0 and hp < float(get_meta("max_hp", STATS[kind].hp)) * 0.25 			and base_kind not in ["chief", "dark_knight", "troll", "ram", "rat", "wolf"] and randf() < 0.4:
		_retreated = true
		retreat_t = 5.0
		rally = Vector3.INF
	_update_label()
	if amount >= 1.0:   # Spitzpfähle ticken in kleinen Schritten: keine Effekte
		var chest: Vector3 = global_position + Vector3.UP * STATS[kind].height * 0.6
		if hp > 0 and randf() < 0.35:
			_voice(1.0)
		FxLib.flash(model)
		FxLib.burst(self, chest, STATS[kind].get("blood", Color(0.45, 0.03, 0.02)), 16 if hp > 0 else 40, 3.5 if hp > 0 else 5.0)
		_stain()
		_damage_number(amount, chest)
	if wild != null and hp > 0:
		get_parent().wildlife.hurt.call_deferred(self)
	elif guard and not trap and not alerted:
		alerted = true   # angeschossen/angegriffen: verfolgt den Spieler, Kameraden in der Nähe auch
		provoked = 15.0
		for o in get_tree().get_nodes_in_group("enemies"):
			if o != self and o.guard and not o.alerted and o.global_position.distance_to(global_position) < 12.0:
				o.alerted = true
				o.provoked = 10.0
	var hitter: Node3D = provoker if provoker and is_instance_valid(provoker) else player
	if hitter and amount >= 1.0 and not trap:
		provoked = maxf(provoked, 6.0)
		var push := (global_position - hitter.global_position)
		push.y = 0
		var force := 3.0 + minf(amount, 30.0) * 0.15
		if base_kind == "rat" or base_kind == "wolf":
			force *= 1.6
		elif STATS[kind].get("heavy", false):
			force *= 0.25   # ein Troll lässt sich kaum wegstoßen
		if not sentry:   # Schützen auf Posten werden nicht heruntergestoßen
			knock = push.normalized() * force * (0.2 if mount else 1.0)
		if is_on_floor() and mount == null:
			velocity.y = 3.0
		if amount >= 6.0 and hp > 0 and mount == null:
			_stagger()
	if hp <= 0:
		set_physics_process(false)
		collision_layer = 0
		if Net.active and net_id != 0:
			Net.send("edie", [net_id])
		var b: float = BOUNTY.get(kind, 0.5) * (1.0 + Game.ring_bonus("gold")) * Game.rule("gold")
		var blood_moon: bool = get_parent().get("nights") != null and get_parent().nights.on("blood")
		if blood_moon:   # Blutmond: doppeltes Gold, manchmal Eisen
			b *= 2.0
			if randf() < 0.1:
				get_parent().drop_items(global_position + Vector3.UP * 0.8, {"iron": 2})
		var coins := floori(b) + (1 if randf() < b - floorf(b) else 0)
		if coins > 0:
			get_parent().drop_items(global_position + Vector3.UP * 0.8, {"gold": coins})
		# Ringe erkämpfen: der König trägt den Königsring, Häuptlinge und selten Trolle einen anderen
		if kind == "king":
			_drop_ring("ring_king")
		elif kind in ["chief", "dark_knight"] and not guard:
			_drop_ring("ring_gold")
		elif kind == "troll" and randf() < 0.05:
			_drop_ring(["ring_strength", "ring_guard", "ring_life"].pick_random())
		if "kill_count" in get_parent():
			get_parent().kill_count += 1
		if kind == "chief" and guard:   # Burgherr besiegt: Häuptlingshelm (Baupläne nur von Alten, Jungem und Truhen)
			get_parent().drop_items(global_position + Vector3.UP * 0.8, {"chief_helmet": 1})
		if has_meta("bag"):   # Diebesgut des Plünderers
			get_parent().drop_items(global_position + Vector3.UP * 0.8, get_meta("bag"))
		if is_in_group("wave_foes") or base_kind == "rival_warrior" and not guard:
			get_parent().note_death(global_position)
		if has_meta("drops"):   # Schlüssel, Dungeon-Beute
			get_parent().drop_items(global_position + Vector3.UP * 0.8, get_meta("drops"))
			for id in get_meta("drops"):
				if str(id).begins_with("key_"):
					Game.announce_all("%s has dropped!" % Game.item_name(id))
		if has_meta("dungeon_boss") and get_parent().has_method("dungeon_boss_down"):
			get_parent().dungeon_boss_down.call_deferred(get_meta("dungeon_boss"))
		if has_meta("mine") and get_parent().has_method("mine_guard_down"):
			get_parent().mine_guard_down.call_deferred(get_meta("mine"))
		if has_meta("castle") and get_parent().has_method("castle_won"):   # Burgherr: Burg ist erobert
			get_parent().castle_won.call_deferred(global_position)
			FxLib.burst(get_parent(), global_position + Vector3.UP * 2.0, Color(1, 0.8, 0.3), 50, 5.0, 0.09)
			Sfx.ui("levelup", 0.0)
		killed.emit(self)
		_death_fx()


func _drop_ring(id: String) -> void:
	get_parent().drop_items(global_position + Vector3.UP * 0.8, {id: 1})
	Game.announce_all("A %s has dropped!\n%s – pick it up and drag it to a ring slot in the inventory (Tab)" % [Game.item_name(id), Game.RINGS[id].desc])
	FxLib.burst(get_parent(), global_position + Vector3.UP * 1.5, Color(1, 0.85, 0.3), 30, 4.0, 0.07)


## Umfallen und verschwinden (auch beim Abbild, wenn der Host meldet: gefallen).
func _death_fx() -> void:
	if has_node("Banner"):
		get_node("Banner").hide()
	if engine:
		engine.collapse()
		label.hide()
		get_tree().create_timer(0.5, false).timeout.connect(queue_free)
		return
	if true:
		if kind in ["skeleton", "skeleton_small"]:
			Sfx.play("bones", global_position + Vector3.UP, 0.0)
		elif base_kind in ["wolf", "rat", "spider", "wraith"]:
			Sfx.play(VOICE[base_kind], global_position + Vector3.UP, 0.0, 0.25, 0.0)
		else:
			Sfx.play("die", global_position + Vector3.UP, -2.0, 0.1 if kind != "troll" and kind != "chief" else 0.0, 0.1)
		if anim and not anim.has_animation("dead") and anim.has_animation("dead2") and randf() < 0.5:   # zweite Todesart: nach hinten umfallen
			AnimUtil.once(anim, "dead2")
			label.hide()
			get_tree().create_timer(4.0, false).timeout.connect(queue_free)
			return
		if anim and anim.has_animation("dead"):   # eigene Sterbe-Animation statt Umkippen
			AnimUtil.once(anim, "dead")
			label.hide()
			get_tree().create_timer(4.0, false).timeout.connect(queue_free)
			return
		if anim:
			anim.stop()
		if kind in ["skeleton", "skeleton_small"]:
			_shatter()
			model.hide()
			label.hide()
			get_tree().create_timer(0.1, false).timeout.connect(queue_free)
			return
		var tw := create_tween()
		if base_kind == "rival_king":   # fällt vom Baumstumpf, der bleibt stehen: rückwärts oder zur Seite
			if _king_bow:
				_king_bow.hide()
			tw.tween_property(model, ["rotation:x", "rotation:z"].pick_random(), -PI / 2, 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.parallel().tween_property(model, "position:y", 0.24, 0.55)
		elif kind == "rat":
			tw.tween_property(self, "rotation:z", PI / 2, 0.3)   # kippt auf die Seite
		else:
			tw.tween_property(self, "rotation:x", -PI / 2, 0.4)
		if base_kind in ["spider", "scorpion"] and randf() < 0.5:   # zweite Todesart ohne Becken (Spinne): überschlägt sich auf den Rücken
			tw.kill()
			tw = create_tween()
			tw.tween_property(self, "position:y", position.y + STATS[kind].height * 0.9, 0.35)
			tw.parallel().tween_property(self, "rotation:x", -PI, 0.45)
		tw.tween_interval(1.5)
		tw.tween_callback(queue_free)


# ---------------------------------------------------------------- Mehrspieler-Abbild
## Zustand für Mitspieler: [id, Art, Platz, Drehung, Leben, Angriffe, Angriffsart, Burgherr, trägt Leiter, Tarnung, Wut]
func snap() -> Array:
	return [net_id, kind, global_position, rotation.y, hp, act_n, act_anim, has_meta("castle"), carried != null, cloak_alpha, enraged, boss_phase, level, get_meta("circle", -1), leader, mount.coat if mount else -1]


## Augen der Kreiswächter im Kopfknochen: [rechtes Auge, linkes Auge, Halbmesser]
const CIRCLE_EYES := {
	"skeleton": [Vector3(-0.04, 0.083, 0.09), Vector3(0.046, 0.083, 0.09), 0.018],
	"wraith": [Vector3(-0.042, 0.197, 0.115), Vector3(0.04, 0.197, 0.115), 0.018],
	"cultist": [Vector3(-0.036, 0.09, 0.105), Vector3(0.041, 0.09, 0.105), 0.013],
	"troll": [Vector3(-0.06, 0.25, 0.35), Vector3(0.066, 0.25, 0.35), 0.018],
}


## Wächter eines Steinkreises: Kreis merken und blau glühende Augen (unterscheidet sie von normalen Gegnern).
func circle_mark(i: int) -> void:
	set_meta("circle", i)
	if has_meta("circle_eyes"):
		return
	set_meta("circle_eyes", true)
	var s: Dictionary = STATS[kind]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.55, 0.85, 1.0)
	var eyes := Node3D.new()
	eyes.name = "CircleEyes"
	eyes.position = Vector3(0, s.height * 0.86, minf(s.radius, 0.5) * 0.55)
	var spots := [Vector3(-0.08, 0, 0) * maxf(s.height / 1.8, 0.8), Vector3(0.08, 0, 0) * maxf(s.height / 1.8, 0.8)]
	var rad := 0.045 * maxf(s.height / 1.8, 0.8)
	var sks: Array = model.find_children("*", "Skeleton3D", true, false) if model else []
	if CIRCLE_EYES.has(kind) and not sks.is_empty() and sks[0].find_bone("head") >= 0:   # sitzen im Schädel und gehen mit jeder Bewegung mit
		var ba := BoneAttachment3D.new()
		ba.bone_name = "head"
		sks[0].add_child(ba)
		eyes.position = Vector3.ZERO
		ba.add_child(eyes)
		spots = CIRCLE_EYES[kind].slice(0, 2)
		rad = CIRCLE_EYES[kind][2]
	else:
		add_child(eyes)
	for at in spots:
		var e := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = rad
		sp.height = sp.radius * 2.0
		sp.radial_segments = 10
		sp.rings = 6
		e.mesh = sp
		e.material_override = m
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.position = at
		eyes.add_child(e)
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.5, 0.8, 1.0)
	lt.light_energy = 0.8
	lt.omni_range = 2.2
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 25.0
	lt.distance_fade_length = 10.0
	lt.position = (spots[0] + spots[1]) * 0.5 + Vector3(0, 0, 0.12)
	eyes.add_child(lt)


func puppet_start(s: Array) -> void:
	collision_layer = 4 | 512   # Mitspieler können ihn treffen
	collision_mask = 0
	global_position = s[2]
	rotation.y = s[3]
	_p_pos = s[2]
	_p_rot = s[3]
	act_n = s[5]
	if engine:
		engine.remote_act(s[6], true)
	if s.size() > 12:
		set_level(int(s[12]))
	if s.size() > 13 and int(s[13]) >= 0:
		circle_mark(int(s[13]))
	if s.size() > 14 and not s[14].is_empty():
		make_leader(s[14])
	if s.size() > 15 and int(s[15]) >= 0 and mount == null:
		set_mount(int(s[15]))
	if s[7]:
		set_meta("castle", -1)
		make_castle_boss()


func puppet_apply(s: Array) -> void:
	if hp <= 0 and not is_physics_processing():
		return   # fällt schon um: ein verspätetes Paket holt ihn nicht zurück
	_p_pos = s[2]
	_p_rot = s[3]
	_p_seen = 0.0
	if not is_equal_approx(hp, s[4]):
		hp = s[4]
		_update_label()
	if s[5] != act_n:
		act_n = s[5]
		if s[6] == "shoot":
			_aim_t = 1.6
			if _pose and STATS[kind].shooter == "bow":
				get_tree().create_timer(0.6, false).timeout.connect(func(): if is_instance_valid(self) and _pose: _pose.draw = 0.0)
		if engine:
			engine.remote_act(s[6], false)
		if anim and anim.has_animation(s[6]):
			AnimUtil.once(anim, s[6])
			if kind == "orc_archer":
				_flex_bow()
		_voice(0.4)
	if not s[8] and carried != null:
		_drop_ladder(false)
	if kind == "wraith" and not is_equal_approx(cloak_alpha, s[9]):
		cloak_alpha = s[9]
		_apply_cloak()
	if s.size() > 15 and int(s[15]) < 0 and mount:
		mount.drop(true)
	if s[10] and not enraged:
		enraged = true
		_update_label()
	if s.size() > 11 and int(s[11]) > boss_phase:
		boss_phase = int(s[11])
		_boss_phase_fx()


func _puppet(delta: float) -> void:
	_p_seen += delta
	var before := global_position
	global_position = global_position.lerp(_p_pos, minf(1.0, delta * 10.0))
	if global_position.distance_to(_p_pos) > 6.0:
		global_position = _p_pos
	rotation.y = lerp_angle(rotation.y, _p_rot, minf(1.0, delta * 10.0))
	var sp := Vector2(global_position.x - before.x, global_position.z - before.z).length() / maxf(delta, 0.001)
	_p_speed = lerpf(_p_speed, sp, minf(1.0, delta * 6.0))
	if engine:
		engine.roll(_p_speed, delta)
	if anim and not (anim.current_animation in AnimUtil.ACTIONS and anim.is_playing()):
		if _p_speed > 0.4:
			_armor_step(get_physics_process_delta_time())
		var side := global_transform.basis.x.dot(global_position - before)   # seitwärts (Bogenschütze)
		if _p_speed > 0.4 and anim.has_animation("strafe_l") and absf(side) > 0.6 * (global_position - before).length():
			_loop("strafe_l" if side > 0.0 else "strafe_r")
		else:
			_loop("walk" if _p_speed > 0.4 else "idle", clampf(_p_speed / maxf(speed, 0.5), 0.6, 1.6) if _p_speed > 0.4 else 1.0)
	# lange keine Nachricht und weit weg: Abbild weg (kommt wieder, wenn man näher kommt)
	if _p_seen > 4.0 and player and global_position.distance_to(player.global_position) > 130.0:   # Abstand zur Sendegrenze (115 m): kein ständiges Neu-Anlegen
		queue_free()


## Mitspieler trifft das Abbild: sofort sichtbar, Schaden rechnet der Host.
func _puppet_hit(amount: float, trap: bool) -> void:
	if trap:
		return   # Fallen wirken nur beim Host
	if amount >= 1.0:
		var chest: Vector3 = global_position + Vector3.UP * STATS[kind].height * 0.6
		FxLib.flash(model)
		if amount >= 6.0:
			_stagger()
		FxLib.burst(self, chest, STATS[kind].get("blood", Color(0.45, 0.03, 0.02)), 12, 3.0)
		_stain()
		_damage_number(amount, chest)
	Net.send("ehit", [net_id, amount, multiplayer.get_unique_id()])


## Fleck am Boden: kleiner Spritzer je Treffer, großer beim Tod; dazu aufgewirbelter Staub.
func _stain() -> void:
	var b: Color = STATS[kind].get("blood", Color(0.45, 0.03, 0.02)).darkened(0.35)
	var o := Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
	if hp <= 0 or randf() < 0.5:
		FxLib.stain(self, global_position + o, randf_range(0.7, 1.0) if hp <= 0 else randf_range(0.25, 0.45), Color(b.r, b.g, b.b, 0.8))
	FxLib.puff(self, global_position + Vector3.UP * 0.06, Color(0.5, 0.43, 0.33), 6, 1.6, 0.13)


func remote_die() -> void:
	if hp <= 0 and not is_physics_processing():
		return
	hp = 0
	if mount:
		mount.drop(true)
	set_physics_process(false)
	collision_layer = 0
	_update_label()
	FxLib.burst(self, global_position + Vector3.UP * STATS[kind].height * 0.6, STATS[kind].get("blood", Color(0.45, 0.03, 0.02)), 40, 5.0)
	_stain()
	killed.emit(self)
	_death_fx()


func _loop(n: String, sp := 1.0) -> void:
	if mount:
		n = "idle"
		sp = 1.0
	if carried and anim and anim.has_animation("ladder_" + n):
		AnimUtil.loop(anim, "ladder_" + n, sp)
		return
	if anim2:   # Rammbock-Träger gehen mit dem Stamm unter den Armen
		for ap in [anim, anim2]:
			AnimUtil.loop(ap, "carry", sp if n == "walk" else 0.15)
	else:
		if n == "walk" and anim and anim.has_meta("stride"):   # eigenes Modell: Schrittweite passend zum echten Tempo
			var v: float = sp * 2.6 / anim.get_meta("stride", 1.0)   # m/s (so rechnet der Aufrufer: walk_speed / 2.6), kurze Beine: mehr Schritte
			if enraged and anim.has_animation("sprint"):
				n = "sprint"
				sp = clampf(v / 5.5, 0.6, 1.3)   # RunFast macht etwa 5,5 m/s
			elif v > 3.2:
				n = "run"
				sp = clampf(v / 4.5, 0.6, 1.3)   # Running etwa 4,5 m/s
			else:
				sp = clampf(v / 1.8, 0.6, 1.6)   # Walking etwa 1,8 m/s (normaler Ork ~2,6 m/s: zügiges Gehen)
		AnimUtil.loop(anim, n, sp)


## Normale Orks tragen eine Holzkeule in der rechten Hand.


func _give_club(m: Node3D) -> void:
	var skels := m.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty() or m.find_child("Club", true, false) != null:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_name = "hand.R"
	skels[0].add_child(ba)
	var hold := Node3D.new()
	hold.name = "Club"
	hold.position.y = CLUB_PALM
	hold.basis = AnimUtil.grip(skels[0], "hand.R", -20.0)
	hold.add_child(AnimUtil.item_model("club", Vector3.ZERO, 0.0, 0.0, CLUB_SCALE))
	ba.add_child(hold)


## Waffen der neuen Figuren: [Knochen, Modell, Abstand Handgelenk–Faustmitte, Neigung (Grad, positiv = Spitze hoch), Größe]
const ARMS := {
	"orc_archer": [["hand.L", "bow", 0.095, 0.0, 0.8]],
	"skeleton": [["hand.R", "sword", 0.09, -15.0, 0.62], ["forearm.L", "arm_schild", 0.14, 0.0, 0.85]],
	"skeleton_small": [["hand.R", "sword", 0.10, -15.0, 0.62]],
	"troll": [["hand.R", "arm_keule_troll", 0.2, -25.0, 1.15]],
	"orc_chief": [["hand.R", "arm_keule_feuer", 0.13, -18.0, 0.95]],
	"cultist": [["hand.R", "arm_stab", 0.09, 82.0, 0.86]],
	"dark_knight": [["hand.R", "arm_schwert_dunkel", 0.115, -25.0, 1.1]],
	"witch": [["hand.R", "arm_stab_hexe", 0.085, 82.0, 0.86]],
}
var _weapon: Node3D


func _arm(list: Array) -> void:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	anim.set_meta("stride", sk.get_bone_global_rest(sk.find_bone("hips")).origin.y * model.scale.y / 0.98)
	for w in list:
		var ba := BoneAttachment3D.new()
		ba.bone_name = w[0]
		sk.add_child(ba)
		_weapon = Node3D.new()
		_weapon.position = Vector3(0, w[2], 0)
		if w[1] == "arm_schild":   # am Unterarm, nach außen und etwas nach vorn
			_weapon.basis = sk.get_bone_global_rest(sk.find_bone(w[0])).basis.orthonormalized().inverse() * Basis(Vector3.UP, deg_to_rad(65.0))
		else:
			_weapon.basis = AnimUtil.grip(sk, w[0], w[3])
		match w[1]:
			"bow": _weapon.add_child(AnimUtil.bow_model())
			"sword": _weapon.add_child(AnimUtil.item_model("sword_iron", Vector3.ZERO, 0.0, 0.0, 1.0, Color(0.72, 0.6, 0.48)))
			_:
				_weapon.add_child(AnimUtil.item_model(w[1], Vector3.ZERO, 0.0, 0.0, w[4]))
				for mi in _weapon.find_children("*", "MeshInstance3D", true, false):
					for i in mi.mesh.get_surface_count():   # Godot vergisst beim ersten Material die Farbe der Ecken
						mi.mesh.surface_get_material(i).vertex_color_use_as_albedo = true
		ba.add_child(_weapon)


## Axt des Zwergs in der rechten Faust: Stiel nach vorn, Schneide nach unten (bei hängendem Arm).
func _give_axe(m: Node3D) -> void:
	anim.set_meta("stride", 0.7)
	var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	var ba := BoneAttachment3D.new()
	ba.bone_name = "hand.R"
	sk.add_child(ba)
	var hold := Node3D.new()
	hold.position = Vector3(0, 0.075, 0)
	hold.basis = AnimUtil.grip(sk, "hand.R", 15.0)
	hold.add_child(AnimUtil.item_model("axe", Vector3(0, 0.3, 0), 0.0, -PI / 2, 0.85))
	ba.add_child(hold)


const CLUB_SCALE := 1.1
const CLUB_PALM := 0.1    # Meter vom Handgelenk bis zur Faustmitte


## Zwei Orks hintereinander, der Stamm mit Eisenkappe rechts unter ihren Armen.
func _make_ram(s: Dictionary) -> void:
	model = Node3D.new()
	add_child(model)
	for i in 2:
		var o: Node3D = load(s.scene).instantiate()
		o.scale = Vector3.ONE * s.scale
		o.position = Vector3(0, 0, RAM_Z[i])
		model.add_child(o)
		var ap := AnimUtil.setup(o, "melee")
		if i == 0:
			anim = ap
		else:
			anim2 = ap
	for z in RAM_Z:   # Kollision für beide Träger
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = s.radius
		cap.height = s.height
		cs.shape = cap
		cs.position = Vector3(0, s.height / 2, z)
		add_child(cs)
	ram_log = Node3D.new()
	ram_log.position = Vector3(RAM_X, RAM_Y, 0.35)
	model.add_child(ram_log)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.28, 0.14)
	wood.roughness = 0.95
	var lm := CylinderMesh.new()
	lm.top_radius = 0.19
	lm.bottom_radius = 0.22
	lm.height = 3.2
	lm.material = wood
	var log_mi := MeshInstance3D.new()
	log_mi.mesh = lm
	log_mi.rotation.x = PI / 2
	ram_log.add_child(log_mi)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.33, 0.33, 0.36)
	iron.metallic = 0.7
	iron.roughness = 0.45
	var cm := CylinderMesh.new()
	cm.top_radius = 0.23
	cm.bottom_radius = 0.25
	cm.height = 0.3
	cm.material = iron
	var cap := MeshInstance3D.new()
	cap.mesh = cm
	cap.rotation.x = PI / 2
	cap.position.z = 1.6
	ram_log.add_child(cap)
	for z in [-1.0, 0.0, 1.0]:   # Eisenringe
		var rm := TorusMesh.new()
		rm.inner_radius = 0.19
		rm.outer_radius = 0.25
		rm.material = iron
		var ring := MeshInstance3D.new()
		ring.mesh = rm
		ring.rotation.x = PI / 2
		ring.position.z = z
		ram_log.add_child(ring)

const Parts := preload("res://scripts/parts.gd")
const RAM_Y := 1.19   # Höhe des Stamms (unter dem rechten Arm)
const RAM_X := -0.58  # rechte Seite der Träger
const RAM_Z := [0.8, -0.8]   # vorderer und hinterer Träger


## Anlauf, Stoß gegen das Bauwerk. An einer Mauer zerbricht der Stamm.
func _ram_hit(target: Node) -> void:
	var tw := create_tween()
	tw.tween_property(model, "position:z", -0.5, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(model, "position:z", 0.6, 0.18).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await tw.finished
	if hp <= 0 or ram_broken or not is_instance_valid(target):
		model.position.z = 0.0
		return
	var tip := global_position + global_basis * Vector3(RAM_X, RAM_Y, 2.4)
	Sfx.play("ram", tip, 2.0, 0.05, 0.2)
	if target.is_in_group("structures"):
		target.take_damage(damage * 10.0)   # Rammbock: Mauern und Tore zerbrechen schnell
		FxLib.burst(get_parent(), tip, Color(0.55, 0.45, 0.3), 24, 4.0, 0.09)
		if player and player.global_position.distance_to(global_position) < 18.0:
			player.shake = maxf(player.shake, 0.35)
		_break_ram(tip)
	else:
		if target.has_method("take_damage") and target.global_position.distance_to(global_position) < 4.0 + _girth(target):
			if target.is_in_group("player"):
				target.take_damage(damage, global_position)
			else:
				target.take_damage(damage)
		var back := create_tween()
		back.tween_property(model, "position:z", 0.0, 0.4)


## Der Stamm splittert, die beiden Träger ziehen ihre Keulen und kämpfen weiter.
func _break_ram(tip: Vector3) -> void:
	ram_broken = true
	Sfx.play("break", tip, 2.0)
	var world := get_parent()
	for i in 9:   # Splitter und Stammstücke
		var piece := RigidBody3D.new()
		piece.collision_layer = 0
		piece.collision_mask = 1
		var big := i < 3
		var size := Vector3(0.36, 0.36, randf_range(0.6, 0.9)) if big else Vector3(0.08, 0.08, randf_range(0.25, 0.5))
		var mi := MeshInstance3D.new()
		mi.mesh = Parts.splinter(size, big)
		piece.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		piece.add_child(cs)
		world.add_child(piece)
		var along := randf_range(-1.0, 1.0) if big else randf_range(0.4, 1.0)
		piece.global_position = global_position + global_basis * Vector3(RAM_X, RAM_Y, 0.35 + along * 1.5)
		piece.global_basis = global_basis * Basis(Vector3.UP, randf_range(-0.6, 0.6))
		piece.apply_central_impulse(Vector3(randf_range(-2, 2), randf_range(1.5, 4.0), randf_range(-2, 2)) * (1.0 if big else 0.4))
		piece.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.3)
		get_tree().create_timer(10.0, false).timeout.connect(piece.queue_free)
	FxLib.burst(world, tip, Color(0.62, 0.48, 0.3), 30, 5.0, 0.07)
	_damage_number(0, tip + Vector3.UP, "CRASH!")
	# Träger werden zu normalen Orks mit Keulen. Der Rammbock zählt als Gegner, bis beide tot sind.
	ram_left = 2
	for i in 2:
		var o = world._spawn_enemy("orc", global_position + global_basis * Vector3(0, 0.1, RAM_Z[i]))
		o.rotation.y = rotation.y
		o.killed.connect(_on_carrier_killed)
	remove_from_group("enemies")
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	model.hide()
	label.hide()


func _on_carrier_killed(_e: Node) -> void:
	ram_left -= 1
	if ram_left <= 0:
		hp = 0.0
		killed.emit(self)
		queue_free()


## Freie Bahn bis zum Ziel? Dann läuft er ihm direkt nach (alle 0,2 s geprüft, viel billiger als eine Wegsuche).
func _straight(delta: float, dest: Vector3, flat: float) -> bool:
	_direct_t -= delta
	if _direct_t <= 0.0:
		_direct_t = randf_range(0.15, 0.25)
		var w := get_parent()
		var h := roundi(global_position.y)
		_direct = flat < 14.0 and absf(dest.y - global_position.y) < 1.5 and not w._site_cells.has(Vector2i(floori(dest.x), floori(dest.z))) \
			and not w._site_cells.has(Vector2i(floori(global_position.x), floori(global_position.z))) \
			and w._nav_clear(Vector2(global_position.x, global_position.z), Vector2(dest.x, dest.z), h, true, 0.6 if STATS[kind].radius > 0.5 else 0.4)
	return _direct


## Nächster Wegpunkt (Vector3.INF = direkt aufs Ziel). Plant alle 2-3 s neu, früher, wenn das Ziel weggelaufen ist; pro Bild
## rechnet nur ein Gegner, damit es nicht ruckelt.
## at: ohne Ziel zu diesem Punkt laufen (Wächter auf dem Heimweg).
func _path_goal(delta: float, target: Node3D, reach: float, at := Vector3.INF) -> Vector3:
	var w := get_parent()
	if (target == null and at == Vector3.INF) or not w.has_method("enemy_path"):
		path_pts.clear()
		wall_goal = null
		return Vector3.INF
	var dest := target.global_position if target else at
	if w.bigcave.site_at(global_position) >= 0:   # große Höhle: Wegpunkte statt Gelände
		path_pts.clear()
		wall_goal = null
		return w.bigcave.step(global_position, dest, target != null and _sees(delta, target))
	var flat := Vector2(dest.x - global_position.x, dest.z - global_position.z).length()
	var open := target == null or _sees(delta, target)
	path_t -= delta
	_plan_age += delta
	if target != path_target:
		path_t = minf(path_t, 0.0)
	elif target != null and open and _straight(delta, dest, flat):
		path_pts.clear()
		path_walls.clear()
		wall_goal = null
		path_t = minf(path_t, 0.2)   # sobald etwas im Weg ist, gleich planen
		return Vector3.INF
	elif target != null and _plan_age > (0.35 + flat * 0.02 if path_found else 1.5) and _plan_at.distance_to(dest) > maxf(1.0, flat * 0.12):
		path_t = minf(path_t, 0.0)   # Ziel ist weitergelaufen: nicht erst zur alten Stelle rennen
	if path_t <= 0.0 and w.path_ready():
		path_t = randf_range(2.0, 3.0)
		path_target = target
		_plan_at = dest
		_plan_age = 0.0
		path_pts.clear()
		path_walls.clear()
		path_found = true
		if flat > reach + 1.0 or not open:
			var bc := 0.0 if carried else speed * (6.0 if mount else 1.2) / maxf(damage, 1.0)   # Reiter suchen lieber die Lücke; Leiterträger: Mauern sind kein Hindernis
			w.path_wary = not w.nav_dread.is_empty() and not guard and not base_kind in w.raid.DULL
			var r: Dictionary = w.enemy_path(global_position, dest, maxf(reach - 0.3, 0.8) if open or flat > reach + 2.0 else 0.9, bc, STATS[kind].radius > 0.5, 0.0 if carried or mount or base_kind in NO_DIG else speed * w.BURROW_S)
			w.path_wary = false
			path_pts = r.pts
			path_walls = r.walls
			path_found = r.found
			path_leg = r.get("leg", false)
			if r.partial:   # noch nicht alles abgetastet: gleich weitersuchen
				path_t = 0.35
			elif not r.found:
				path_t = randf_range(3.0, 5.0)
	wall_goal = null
	if flat <= reach + 0.5 and open:   # nah dran, aber eine Mauer dazwischen: weiter dem Weg folgen
		return Vector3.INF
	while not path_pts.is_empty():
		var p: Vector3 = path_pts[0]
		var d := Vector2(p.x - global_position.x, p.z - global_position.z).length()
		var wl = path_walls[0]
		if wl != null and is_instance_valid(wl) and wl.is_in_group("enemy_ladders"):
			if wl.hp <= 0:   # Leiter zerhackt: neuen Weg suchen
				path_pts.clear()
				path_walls.clear()
				path_t = 0.0
				return Vector3.INF
			var ft: Vector3 = wl.foot()
			if Vector2(ft.x - global_position.x, ft.z - global_position.z).length() < 0.7:
				_start_climb(wl)
				path_pts.pop_front()
				path_walls.pop_front()
				return Vector3.INF
			return ft
		if wl != null:
			if not is_instance_valid(wl) or wl.hp <= 0:
				path_walls[0] = null   # zerschlagen: durch die Lücke weiter
				continue
			if d < 1.6:
				wall_goal = wl
			return p
		if d < (2.3 if mount else 0.6):
			path_pts.pop_front()
			path_walls.pop_front()
			if path_pts.is_empty() and path_leg:   # am Burgtor: gleich den Rest des Weges suchen
				path_leg = false
				path_t = 0.0
				return p
			continue
		return p
	if target != null and not open and flat < 14.0:   # Weg zu Ende, Mauer dazwischen: nicht dagegen laufen
		if path_found:
			path_t = minf(path_t, 0.4)
		return _prowl(delta)
	return Vector3.INF


## Ork-Häuptling: Stab nach vorn recken, Spitze glüht auf, dann Feuerball (selten drei im Fächer).
const WINDUP := 0.7
func _fire(target: Node3D) -> void:
	AnimUtil.once(anim, "cast")
	act_n += 1
	act_anim = "cast"
	Sfx.play("roar", global_position + Vector3.UP * 3.0, 2.0, 0.05)
	# Vorwarnung: die Stabspitze glüht auf, bevor der Feuerball kommt
	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.5, 0.1)
	glow.omni_range = 4.0
	var Look := preload("res://scripts/shot_look.gd")
	var orb: MeshInstance3D = Look._mesh(Look._ball(), Look.orb_mat("fire", 0.0, 0.4))
	glow.add_child(orb)
	glow.top_level = true
	add_child(glow)   # hängt an ihm: verschwindet er beim Ausholen, bleibt kein Licht in der Welt stehen
	var t := 0.0
	while t < WINDUP:
		await get_tree().process_frame
		if hp <= 0 or not is_instance_valid(glow):
			break
		t += get_process_delta_time()
		var k := t / WINDUP
		glow.global_position = _staff_tip()
		glow.light_energy = 3.0 * k + sin(t * 40.0) * 0.4
		orb.scale = Vector3.ONE * 0.3 * (0.2 + 0.8 * k) * (1.0 + sin(t * 30.0) * 0.1)
	glow.queue_free()
	if hp <= 0 or not is_instance_valid(target):
		return
	var tip := _staff_tip()
	var aim := target.global_position + Vector3.UP * 1.0
	var n := 3 if randi() % 5 == 0 else 1   # selten ein Fächer aus drei
	for i in n:
		var side := global_basis.x * (float(i) - float(n - 1) / 2.0) * 2.2
		var fb := Area3D.new()
		fb.set_script(preload("res://scripts/fireball.gd"))
		fb.source = self
		get_parent().add_child(fb)
		fb.setup(tip, aim + side, 15.0, damage * (0.8 if n == 1 else 0.5))


## Spitze von Feuerkeule oder Zauberstab in der rechten Faust.
func _staff_tip() -> Vector3:
	if _weapon:
		return _weapon.to_global(Vector3(0, 0.95 if base_kind == "chief" or kind in ["chief", "king"] else 0.75, 0))
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		var sk: Skeleton3D = skels[0]
		var bi := sk.find_bone("hand.L")
		if bi >= 0:
			var hp3: Vector3 = sk.global_transform * sk.get_bone_global_pose(bi).origin
			return hp3 + Vector3.UP * 0.9 + global_basis.z * 0.5
	return global_position + Vector3.UP * 3.2 + global_basis.z * 1.0


# ---------------------------------------------------------------- Leiterträger
## Arme nach oben strecken (eigene Animationen ohne Armschwingen) und Leiter auflegen.
func _take_ladder() -> void:
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if anim == null or skels.is_empty():
		return
	var sk: Skeleton3D = skels[0]
	var hand_y := _make_ladder_anims(sk)
	carried = Node3D.new()
	SiegeLadder.make_ladder(carried, CARRY_LEN)
	carried.rotation.x = PI / 2   # flach, Holme nach vorn
	carried.position = Vector3(0, hand_y - 0.42, -CARRY_LEN / 2.0 + 0.2)
	model.add_child(carried)


## Kopien von idle/walk, in denen beide Arme senkrecht nach oben zeigen.
## Gibt die Höhe der Hände (Modell-Raum, ohne Skalierung) zurück.
func _make_ladder_anims(sk: Skeleton3D) -> float:
	var arm := {}   # Knochen -> Drehung (lokal)
	var hand_y := 0.0
	for side in ["L", "R"]:
		var sx := 1.0 if side == "L" else -1.0
		var up_i := sk.find_bone("upperarm." + side)
		var fo_i := sk.find_bone("forearm." + side)
		var ha_i := sk.find_bone("hand." + side)
		if up_i < 0 or fo_i < 0:
			return 2.0
		var parent_g := sk.get_bone_global_rest(sk.get_bone_parent(up_i)).basis.orthonormalized()
		var up_rest := sk.get_bone_global_rest(up_i)
		var fo_rest := sk.get_bone_global_rest(fo_i)
		var up_g := _aim(up_rest.basis.orthonormalized(), Vector3(0.12 * sx, 1.0, 0.04).normalized())
		var fo_g := _aim(fo_rest.basis.orthonormalized(), Vector3(0.02 * sx, 1.0, 0.0).normalized())
		arm["upperarm." + side] = (parent_g.inverse() * up_g).get_rotation_quaternion()
		arm["forearm." + side] = (up_g.inverse() * fo_g).get_rotation_quaternion()
		var l1 := up_rest.origin.distance_to(fo_rest.origin)
		var l2 := fo_rest.origin.distance_to(sk.get_bone_global_rest(ha_i).origin) if ha_i >= 0 else 0.2
		hand_y = up_rest.origin.y + l1 + l2 + 0.08
	if anim.has_animation("ladder_walk"):
		return hand_y
	var lib := anim.get_animation_library("")
	for n in ["idle", "walk"]:
		if not anim.has_animation(n):
			continue
		var a: Animation = anim.get_animation(n).duplicate(true)
		for t in a.get_track_count():
			var bone := String(a.track_get_path(t).get_concatenated_subnames())
			if arm.has(bone) and a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				while a.track_get_key_count(t) > 0:
					a.track_remove_key(t, 0)
				a.rotation_track_insert_key(t, 0.0, arm[bone])
		lib.add_animation("ladder_" + n, a)
	return hand_y


## Knochen-Ausrichtung so drehen, dass seine Länge (y) in Richtung dir zeigt.
static func _aim(b: Basis, dir: Vector3) -> Basis:
	return Basis(Quaternion(b.y.normalized(), dir)) * b


## Leiter weg: angelehnt (lean = false) oder einfach fallen gelassen. Danach kämpft er mit der Keule.
func _drop_ladder(fall: bool) -> void:
	if carried == null:
		return
	if fall:
		var tw := carried.create_tween()
		var c := carried
		tw.tween_property(c, "position:y", 0.2, 0.35).set_ease(Tween.EASE_IN)
		tw.tween_interval(3.0)
		tw.tween_callback(c.queue_free)
		Sfx.play("hit_wood", global_position + Vector3.UP, -4.0)
	else:
		carried.queue_free()
	carried = null
	AnimUtil.loop(anim, "idle")
	_give_club(model)


## Ork-Leiter hinaufklettern, über die Mauer steigen und drüben hinunterspringen.
func _start_climb(lad: Node) -> void:
	climb = lad
	climb_phase = 1
	climb_t = 0.0
	velocity = Vector3.ZERO
	knock = Vector3.ZERO
	collision_mask = 0   # durch die Mauerkante hindurch
	var to: Vector2 = lad.lean if "lean" in lad else Vector2(lad.dir)
	rotation.y = atan2(to.x, to.y)


func _climb(delta: float) -> void:
	climb_t += delta
	var lad := climb
	var ok := is_instance_valid(lad)
	if not ok or climb_t > 12.0:
		_end_climb()
		return
	var top: float = lad.top + 0.15
	if climb_phase == 1:
		var ft: Vector3 = lad.shaft() if lad.has_method("shaft") else lad.foot()   # Belagerungsturm: innen hinauf
		global_position.x = move_toward(global_position.x, ft.x, delta * 2.0)
		global_position.z = move_toward(global_position.z, ft.z, delta * 2.0)
		global_position.y += delta * 2.2 * (0.3 if slowed > 0.0 else 1.0)
		_loop("walk", 1.2)
		if global_position.y >= top:
			global_position.y = top
			climb_phase = 2
	else:
		var to: Vector2 = lad.land_at() if lad.has_method("land_at") else Vector2(lad.land) + Vector2(0.5, 0.5)
		var flat := Vector2(to.x - global_position.x, to.y - global_position.z)
		if flat.length() < 0.15:
			_end_climb()
			return
		if lad.has_method("shaft") and flat.length() < absf(lad.land.x - lad.cell.x) + absf(lad.land.y - lad.cell.y) - 3.8 and _crown_foe() != null:
			crown_until = Time.get_ticks_msec() / 1000.0 + 15.0   # oben steht jemand: erst auf der Mauer kämpfen
			_end_climb()
			return
		var stepv := flat.normalized() * minf(flat.length(), delta * 2.4)
		global_position.x += stepv.x
		global_position.z += stepv.y
		_loop("walk", 1.0)


## Wer steht auf gleicher Höhe oben auf der Mauer?
func _crown_foe() -> Node3D:
	var best: Node3D = null
	var bd := 9.0
	for n in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("workers"):
		if n is Node3D and absf(n.global_position.y - global_position.y) < 1.3 and not (n.has_method("is_alive") and not n.is_alive()):
			var d := global_position.distance_to(n.global_position)
			if d < bd:
				bd = d
				best = n
	return best


## Kampf auf der Mauerkrone: geradewegs auf den Gegner dort zu, ohne Wegsuche (die kennt nur den Boden).
func _crown_fight(target: Node3D) -> bool:
	var f := _crown_foe()
	if f == null or Time.get_ticks_msec() / 1000.0 > crown_until:
		crown_until = 0.0
		return false
	_tgt = f
	_tgt_until = Time.get_ticks_msec() / 1000.0 + 1.0
	return target == f


func _end_climb() -> void:
	climb = null
	climb_phase = 0
	collision_mask = 1 | 4 | 8
	velocity = Vector3.ZERO
	path_t = minf(path_t, 0.3)


func _armor_step(delta: float) -> void:
	if mount:
		return
	if kind != "dark_knight":
		return
	_step_t -= delta
	if _step_t <= 0.0:
		_step_t = 0.55
		Sfx.play("armor_step", global_position, -2.0, 0.1, 0.0)
