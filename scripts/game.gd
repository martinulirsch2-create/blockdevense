extends Node
## Globaler Spielzustand (Autoload "Game"): Inventar, Geld, Hotbar,
## Baupläne, Aufträge, Leben des Spielers und Meldungen.

const Profile := preload("res://scripts/profile.gd")
signal inventory_changed
signal hotbar_changed
signal message(text: String)       # jemand spricht -> Dialogfeld
signal notified(text: String)      # kleine Meldung am Rand (+1 Holz ...)
signal announced(text: String)     # große Ansage (Welle!)
signal quest_changed
signal status_changed
signal alerted(text: String)      # Warnung oben (NPC wird angegriffen)
signal player_hit(amount: float)  # Spieler getroffen -> roter Blitz
signal chat(text: String)          # Mehrspieler: Chatzeile "Name: Text"

const ITEM_NAMES := {
	"stick": "Sticks",
	"pebble": "Pebbles",
	"wood": "Wood",
	"stone": "Stone",
	"iron": "Iron Bars",
	"iron_ore": "Iron Ore",
	"nail": "Nails",
	"plank": "Planks",
	"stone_brick": "Stone Blocks",
	"copper_ore": "Copper Ore",
	"copper_helmet": "Copper Helmet",
	"copper_armor": "Copper Breastplate",
	"copper_legs": "Copper Greaves",
	"copper_boots": "Copper Boots",
	"iron_helmet": "Iron Helmet",
	"chief_helmet": "Chieftain's Helmet",
	"iron_legs": "Iron Greaves",
	"iron_boots": "Iron Boots",
	"axe": "Stone Axe",
	"pickaxe": "Stone Pickaxe",
	"hand_axe": "Hand Axe",
	"wood_axe": "Wooden Axe",
	"wood_pickaxe": "Wooden Pickaxe",
	"bow": "Bow",
	"crossbow": "Crossbow",
	"ak47": "AK-47",
	"sword": "Wooden Sword",
	"arrow": "Pebble Arrows",
	"feather_arrow": "Feather Arrows",
	"feather": "Feathers",
	"stone_ball": "Stone Balls",
	"dirt": "Dirt",
	"shovel": "Shovel",
	"iron_axe": "Iron Axe",
	"iron_pickaxe": "Iron Pickaxe",
	"iron_sword": "Iron Sword",
	"silver_sword": "Silver Sword",
	"silver_arrow": "Silver Arrows",
	"armor": "Iron Breastplate",
	"wheat": "Wheat",
	"flour": "Flour", "smoked_meat": "Smoked Meat", "smoked_fish": "Smoked Fish", "honey": "Honey", "wax": "Beeswax", "candle": "Candles",
	"straw_bed": "Straw Bed", "wood_bed": "Wooden Bed", "canopy_bed": "Four-Poster Bed", "stump_table": "Log Table", "dining_table": "Dining Table", "feast_table": "Feast Table",
	"stick_shelf": "Shelf", "clothes_chest": "Clothes Chest", "wardrobe": "Wardrobe", "hide_rug": "Hide Rug", "wool_carpet": "Wool Carpet", "chandelier": "Chandelier",
	"potato": "Potatoes",
	"carrot": "Carrots",
	"mushroom": "Mushrooms",
	"water_bucket": "Water Bucket",
	"pitch_bucket_full": "Bucket of Pitch",
	"mushroom_soup": "Mushroom Soup",
	"heal_potion": "Healing Potion",
	"mana_potion": "Mana Potion",
	"bread": "Bread",
	"baked_potato": "Baked Potatoes",
	"hoe": "Hoe",
	"sapling": "Saplings",
	"seed_wheat": "Wheat Seeds",
	"seed_potato": "Seed Potatoes",
	"seed_carrot": "Carrot Seeds",
	"fish": "Raw Fish",
	"cooked_fish": "Fried Fish",
	"fishing_rod": "Fishing Rod",
	"throw_net": "Throwing Net",
	"treasure_map": "Treasure Map",
	"fine_rod": "Fine Fishing Rod",
	"meat": "Raw Meat",
	"cooked_meat": "Cooked Meat",
	"hide": "Hides",
	"egg": "Eggs",
	"fried_egg": "Fried Eggs",
	"wool": "Wool",
	"copper_bar": "Copper Bars",
	"silver_ore": "Silver Ore",
	"crystal": "Cave Crystal",
	"silver_bar": "Silver Bars",
	"beam": "Beams",
	"stone_tip": "Stone Tips",
	"cobble": "Cobblestones",
	"coal": "Coal",
	"fur_vest": "Fur Vest",
	"fur_boots": "Fur Boots",
	"fur_helmet": "Fur Cap",
	"fur_legs": "Fur Trousers",
	"pitch": "Pitch",
	"bucket": "Bucket",
	"ring_strength": "Ring of Strength",
	"ring_guard": "Ring of Protection",
	"ring_archer": "Archer's Ring",
	"ring_swift": "Wind Ring",
	"ring_life": "Ring of Life",
	"ring_stamina": "Ring of Endurance",
	"ring_gold": "Gold Ring",
	"ring_king": "King's Ring",
	"ring_frost": "Frost Ring",
	"ring_hearth": "Hearth Ring",
	"ring_oasis": "Oasis Ring",
	"heal_staff": "Healer's Staff", "shield": "Wooden Shield",
	"wand_arcane": "Hazel Staff", "wand_fire": "Copper Staff", "wand_frost": "Opal Staff",
	"key_t1": "Bronze Key (Temple)",
	"key_t2": "Silver Key (Temple)",
	"key_t3": "Gold Key (Temple)",
	"key_d1": "Bronze Key (Mine)",
	"key_d2": "Silver Key (Mine)",
	"key_d3": "Gold Key (Mine)",
}
## Ringe: findet man in Truhen oder erkämpft sie (Bosse, selten Trolle). Zwei Ringplätze beim Spieler.
## melee/bow: mehr Schaden, armor: Schutz, speed: Lauftempo, regen: schneller heilen,
## stamina: weniger Ausdauer verbrauchen, gold: mehr Gold für besiegte Gegner (alles Anteile, 0.2 = 20 %)
const RINGS := {
	"ring_strength": {"desc": "+25 % melee damage", "melee": 0.25},
	"ring_guard": {"desc": "+3 armor", "armor_pts": 3.0},
	"ring_archer": {"desc": "+25 % bow damage", "bow": 0.25},
	"ring_swift": {"desc": "+12 % movement speed", "speed": 0.12},
	"ring_life": {"desc": "heals twice as fast", "regen": 1.0},
	"ring_stamina": {"desc": "-35 % stamina use", "stamina": 0.35},
	"ring_gold": {"desc": "+50 % gold from enemies", "gold": 0.5},
	"ring_king": {"desc": "+15 % damage, +2 armor, +8 % speed", "melee": 0.15, "bow": 0.15, "armor_pts": 2.0, "speed": 0.08},
	# nur bei den Karawanen (caravan.gd ROADS), je Strecke einer
	"ring_frost": {"desc": "Cold and winter no longer drain hunger, +2 armor", "cold": 1.0, "armor_pts": 2.0},
	"ring_hearth": {"desc": "-40 % hunger", "hunger": 0.4},
	"ring_oasis": {"desc": "-45 % thirst", "thirst": 0.45},
}
const RING_SLOTS := ["ring1", "ring2"]


## Summe einer Ringwirkung aus beiden Ringplätzen (z. B. "melee" -> 0.25).
func ring_bonus(key: String) -> float:
	var b := 0.0
	for sl in RING_SLOTS:
		b += RINGS.get(player_gear.get(sl, ""), {}).get(key, 0.0)
	return b


## Passt der Gegenstand in diesen Platz des Spielers (Rüstung oder Ring)?
func player_slot_ok(id: String, slot: String) -> bool:
	if id in RINGS:
		return slot in RING_SLOTS
	return gear_slot(id) == slot
## Essbares: Heilung beim Essen (Linksklick mit dem Essen in der Hand)
const EDIBLE := {"mushroom_soup": 18.0, "mushroom": 0.0, "carrot": 6.0, "potato": 4.0, "baked_potato": 15.0, "bread": 25.0, "fish": 2.0, "cooked_fish": 20.0, "meat": 3.0, "cooked_meat": 25.0, "egg": 2.0, "fried_egg": 18.0, "smoked_meat": 25.0, "smoked_fish": 22.0, "honey": 20.0}
## Wie satt das Essen macht (Hunger 0-100)
## Tränke (player.gd _quaff): Heiltrank = Leben, Manatrank = Anteil des Manas, den jeder Stab zurückbekommt.
const POTIONS := {"heal_potion": 50.0, "mana_potion": 0.5}
const NUTRITION := {"mushroom_soup": 35.0, "mushroom": 4.0, "carrot": 10.0, "potato": 8.0, "baked_potato": 30.0, "bread": 40.0, "fish": 8.0, "cooked_fish": 35.0, "meat": 10.0, "cooked_meat": 45.0, "egg": 6.0, "fried_egg": 30.0, "smoked_meat": 48.0, "smoked_fish": 38.0, "honey": 15.0}
## Was der Koch (und der Ofen) daraus macht: roh -> [gekocht, so viele rohe für 1 Stück]
const COOK := {"flour": ["bread", 1], "fish": ["cooked_fish", 1], "meat": ["cooked_meat", 1], "potato": ["baked_potato", 1], "wheat": ["bread", 3], "egg": ["fried_egg", 1]}
const FOOD_ITEMS := ["fish", "cooked_fish", "meat", "cooked_meat", "potato", "baked_potato", "wheat", "bread", "carrot", "mushroom", "mushroom_soup", "egg", "fried_egg", "flour", "smoked_meat", "smoked_fish", "honey"]
## Werkzeuge/Waffen: einzeln in der Hotbar, ohne Stückzahl
## Rohstoffe (gibt der Alles-Knopf je 100 Mal)
const RESOURCES := ["wood", "stone", "stick", "pebble", "iron", "iron_ore", "copper_ore", "dirt", "arrow", "stone_ball",
	"wheat", "potato", "carrot", "sapling", "seed_wheat", "seed_potato", "seed_carrot", "fish", "meat", "mushroom", "hide", "egg", "wool", "copper_bar", "pitch", "nail", "plank", "stone_brick", "feather", "feather_arrow", "silver_ore", "silver_bar", "silver_arrow", "beam", "stone_tip", "cobble", "coal"]
## Ausrüstung für Arbeiter: welche Gegenstände in welchen Platz passen
## (4 Rüstungsplätze, ein Werkzeug, eine Waffe)
const GEAR := {
	"head": ["fur_helmet", "copper_helmet", "iron_helmet", "chief_helmet"],
	"chest": ["fur_vest", "copper_armor", "armor"],
	"legs": ["fur_legs", "copper_legs", "iron_legs"],
	"feet": ["fur_boots", "copper_boots", "iron_boots"],
	"tool": ["hoe", "hand_axe", "wood_axe", "axe", "iron_axe", "wood_pickaxe", "pickaxe", "iron_pickaxe", "shovel", "fishing_rod", "fine_rod", "bucket", "bow"],   # Bogen: für den Jäger
	"weapon": ["sword", "iron_sword", "silver_sword", "heal_staff", "wand_arcane", "wand_fire", "wand_frost"],   # Stäbe nur für die Heilerin (worker.gd can_equip)
	"shield": ["shield"],   # nur der Spieler
}
const WORKER_STAFFS := ["heal_staff", "wand_arcane", "wand_fire", "wand_frost"]
const GEAR_NAMES := {"shield": "Shield", "head": "Head", "chest": "Chest", "legs": "Legs", "feet": "Feet", "tool": "Tool", "weapon": "Weapon", "ring1": "Ring", "ring2": "Ring"}
## Schutz je Rüstungsteil (Anteil weniger Schaden, wird addiert)
const ARMOR_VALUE := {"fur_vest": 0.07, "fur_boots": 0.02, "fur_helmet": 0.03, "fur_legs": 0.05, "copper_helmet": 0.06, "copper_armor": 0.12, "copper_legs": 0.09, "copper_boots": 0.03,
	"iron_helmet": 0.09, "armor": 0.17, "iron_legs": 0.12, "iron_boots": 0.05, "chief_helmet": 0.16}


## Rüstung des Spielers (Kopf, Brust, Beine, Füße).
var player_gear := {"head": "", "chest": "", "legs": "", "feet": "", "shield": "", "ring1": "", "ring2": ""}


## Rüstungswert als ganze Zahl je Teil (ersetzt ARMOR_VALUE, das bleibt für alte Verweise stehen).
## Jeder Punkt hält ARMOR_PER_POINT des Schadens ab: volle Eisenrüstung 19 Punkte = gut 47 %.
const ARMOR_POINTS := {"fur_boots": 1, "fur_vest": 2, "fur_helmet": 1, "fur_legs": 2, "copper_boots": 2, "copper_helmet": 3, "copper_legs": 4, "copper_armor": 5,
	"iron_boots": 3, "iron_helmet": 4, "iron_legs": 5, "armor": 7, "chief_helmet": 6}
const ARMOR_PER_POINT := 0.025
## Wärme je Teil (Grad, die die Kleidung gegen Kälte schützt): Fell wärmt, Metall kaum.
const WARMTH := {"fur_boots": 4, "fur_vest": 8, "fur_helmet": 4, "fur_legs": 6, "copper_boots": 1, "copper_helmet": 1, "copper_legs": 2, "copper_armor": 2,
	"iron_boots": 1, "iron_helmet": 1, "iron_legs": 2, "armor": 2, "chief_helmet": 3}


func armor_points_of(gear: Dictionary) -> int:
	var a := 0
	for k in ["head", "chest", "legs", "feet"]:
		a += int(ARMOR_POINTS.get(gear.get(k, ""), 0))
	return a


func player_armor_points() -> int:
	return armor_points_of(player_gear) + roundi(ring_bonus("armor_pts")) + roundi(ts("armor_flat"))   # Rüstungsteile + Ringe


func player_warmth() -> float:
	var a := 0.0
	for k in ["head", "chest", "legs", "feet"]:
		a += WARMTH.get(player_gear[k], 0)
	return a


func player_armor() -> float:
	return minf(player_armor_points() * ARMOR_PER_POINT, 0.8)


## Rüstungsteil aus dem Vorrat anlegen (ein vorher getragenes kommt zurück).
func equip_player(id: String, want := "") -> bool:
	var slot := gear_slot(id)
	if id in RINGS:   # Ring: in den gewünschten oder ersten freien Ringplatz
		slot = want if want in RING_SLOTS else ("ring1" if player_gear.ring1 == "" or player_gear.ring2 != "" else "ring2")
	if not player_gear.has(slot) or count(id) <= 0:
		return false
	remove_items({id: 1})
	if player_gear[slot] != "":
		add_item(player_gear[slot], 1)
	player_gear[slot] = id
	inventory_changed.emit()
	return true


func unequip_player(slot: String) -> void:
	if player_gear.get(slot, "") == "":
		return
	add_item(player_gear[slot], 1)
	player_gear[slot] = ""
	inventory_changed.emit()


## Passt der Gegenstand in einen Ausrüstungsplatz? Gibt den Platz zurück (oder "").
static func gear_slot(id: String) -> String:
	for slot in GEAR:
		if id in GEAR[slot]:
			return slot
	return ""


static func is_gear(id: String) -> bool:
	return gear_slot(id) != ""
const TOOLS := ["hand_axe", "wood_axe", "wood_pickaxe", "axe", "pickaxe", "bow", "crossbow", "sword", "iron_axe", "iron_pickaxe", "iron_sword", "silver_sword", "hoe", "shovel", "fishing_rod", "fine_rod", "throw_net", "bucket", "water_bucket", "pitch_bucket_full", "wand_arcane", "wand_fire", "wand_frost"]

## Alle Baupläne. Sichtbar im Baumenü erst, wenn freigeschaltet.
const BLUEPRINTS := {
	"wood_block": {"name": "Wooden Block", "cat": "Material", "hidden": true, "cost": {"wood": 4}, "hp": 15.0, "color": Color(0.55, 0.38, 0.2)},
	"beam": {"name": "Beams", "cat": "Walls & Gates", "per_m": "per meter", "cost": {"beam": 2}, "hp": 120.0, "color": Color(0.62, 0.45, 0.26)},   # Ware aus dem Sägewerk; über F oder in der Hand verlegbar (Kosten je Meter: world.beam_cost)
	"platform": {"name": "Wooden Platform", "cat": "Walls & Gates", "cost": {"plank": 2, "nail": 2}, "hp": 60.0, "color": Color(0.62, 0.45, 0.26)},   # 1x1 m Boden auf Balken: erst damit begehbar und bebaubar
	"bracket": {"name": "Triangle Bracket", "cat": "Walls & Gates", "cost": {"beam": 1, "nail": 4}, "hp": 90.0, "color": Color(0.62, 0.45, 0.26)},   # ragt ein Feld aus dem Mauerwerk, ohne Boden darunter
	"wall_step": {"name": "Wall Ramp", "cat": "Walls & Gates", "cost": {"stone": 4, "stone_brick": 2}, "hp": 250.0, "color": Color(0.52, 0.52, 0.54)},   # Steigung auf der Mauerkrone zum höheren Mauerstück
	"railing": {"name": "Railing", "cat": "Walls & Gates", "cost": {"stick": 4, "nail": 2}, "hp": 40.0, "color": Color(0.62, 0.45, 0.26)},   # am Rand von Mauern und Balken
	"stairs": {"name": "Stairs", "cat": "Walls & Gates", "cost": {"wood": 6, "plank": 8, "nail": 8}, "hp": 140.0, "color": Color(0.62, 0.45, 0.26)},   # lehnt an Mauer oder Balken, Länge nach Höhe
	"rope_bridge": {"name": "Rope Bridge", "cat": "Walls & Gates", "per_m": "per meter, from 3 m also hide", "cost": {"plank": 2, "stick": 2}, "hp": 120.0, "color": Color(0.62, 0.45, 0.26)},   # Kosten je Länge: high_build.rope_cost
	"hoarding": {"name": "Hoarding", "cat": "Walls & Gates", "cost": {"plank": 8, "stick": 4, "nail": 8}, "hp": 220.0, "color": Color(0.62, 0.45, 0.26)},   # überdachter Wehrgang mit Scharte und Wurfspalt
	"stone_pile": {"name": "Throwing Stones", "cat": "Walls & Gates", "cost": {"stone": 10, "wood": 2}, "hp": 80.0, "color": Color(0.5, 0.5, 0.52)},   # [E] Steine nehmen, Linksklick wirft
	"round_tower": {"name": "Round Stone Tower", "cat": "Walls & Gates", "cost": {"stone": 60, "stone_brick": 40, "beam": 6, "nail": 20, "iron": 6}, "hp": 3200.0, "color": Color(0.56, 0.56, 0.58)},
	"dirt_block": {"name": "Dirt Block", "cat": "Material", "hidden": true, "cost": {"dirt": 4}, "hp": 8.0, "color": Color(0.45, 0.32, 0.2)},
	"stone_block": {"name": "Stone Block", "cat": "Material", "hidden": true, "cost": {"stone": 4}, "hp": 25.0, "color": Color(0.5, 0.5, 0.52)},
	"palisade": {"name": "Wooden Palisade", "cat": "Walls & Gates", "cost": {"wood": 8}, "hp": 150.0, "color": Color(0.45, 0.3, 0.15)},
	"spikes": {"name": "Spike Stake", "cat": "Traps & Pitch", "cost": {"stick": 2, "pebble": 6}, "hp": 60.0, "color": Color(0.5, 0.35, 0.18)},
	"stone_wall": {"name": "Stone Wall", "cat": "Walls & Gates", "cost": {"stone": 12}, "hp": 650.0, "color": Color(0.52, 0.52, 0.54)},
	"rampart": {"name": "Rampart", "cat": "Walls & Gates", "cost": {"stone": 6, "stone_brick": 10}, "hp": 1400.0, "color": Color(0.56, 0.56, 0.58)},
	"ladder": {"name": "Ladder", "cat": "Walls & Gates", "cost": {"wood": 4, "stick": 8}, "hp": 60.0, "color": Color(0.55, 0.38, 0.2)},
	"stone_gate": {"name": "Stone Gate", "cat": "Walls & Gates", "cost": {"stone": 30, "stone_brick": 10, "plank": 10, "iron": 4, "nail": 8}, "hp": 1500.0, "color": Color(0.52, 0.52, 0.54)},   # großes Tor, 3 Felder breit
	"gate": {"name": "Wooden Gate", "cat": "Walls & Gates", "cost": {"wood": 4, "plank": 8, "iron": 2, "nail": 4}, "hp": 260.0, "color": Color(0.5, 0.34, 0.17)},
	"pit_trap": {"name": "Pit Trap", "cat": "Traps & Pitch", "cost": {"stick": 14}, "hp": 80.0, "color": Color(0.32, 0.22, 0.12)},
	"net_trap": {"name": "Net Trap", "hidden": true, "cat": "Traps & Pitch", "cost": {"stick": 6, "wool": 4}, "hp": 100.0, "color": Color(0.6, 0.5, 0.35)},
	"crystal_lamp": {"name": "Crystal Lamp", "cat": "Settlement", "cost": {"crystal": 2, "stone": 4}, "hp": 90.0, "color": Color(0.5, 0.5, 0.55)},
	"log_trap": {"name": "Log Trap", "cat": "Traps & Pitch", "cost": {"wood": 24, "stick": 8, "nail": 4}, "hp": 260.0, "color": Color(0.45, 0.32, 0.18)},
	"hut": {"name": "Hut", "cat": "Settlement", "cost": {"wood": 36, "stone": 12, "nail": 8}, "hp": 500.0, "color": Color(0.55, 0.38, 0.2)},
	"house": {"name": "House", "cat": "Settlement", "cost": {"wood": 30, "plank": 20, "stone_brick": 12, "nail": 14}, "hp": 1200.0, "color": Color(0.58, 0.42, 0.24)},
	"big_house": {"name": "Town House", "cat": "Settlement", "cost": {"wood": 30, "plank": 40, "stone_brick": 24, "nail": 24, "iron": 4}, "hp": 2500.0, "color": Color(0.6, 0.45, 0.26)},
	"path": {"name": "Cobbled Path", "cat": "Settlement", "cost": {"stone_brick": 1, "pebble": 2}, "hp": 80.0, "color": Color(0.36, 0.35, 0.32)},   # schneller laufen (Spieler und Arbeiter)
	"fence": {"name": "Animal Fence", "cat": "Settlement", "cost": {"wood": 1, "stick": 4}, "hp": 60.0, "color": Color(0.55, 0.4, 0.22)},   # hält Hühner und Schafe drin, Menschen steigen drüber
	"bridge": {"name": "Bridge", "cat": "Settlement", "cost": {"wood": 6, "plank": 12, "nail": 6}, "hp": 300.0, "color": Color(0.5, 0.36, 0.2)},   # schnappt quer über einen Bach
	"campfire": {"name": "Campfire", "cat": "Settlement", "cost": {"wood": 6, "stone": 4}, "hp": 60.0, "color": Color(0.9, 0.5, 0.2)},   # wärmt; mit Holz oder Kohle nachlegen
	"torch": {"name": "Torch", "cat": "Settlement", "cost": {"wood": 2, "stick": 2}, "hp": 20.0, "color": Color(0.9, 0.6, 0.2)},
	"forge": {"name": "Forge", "cat": "Workshops", "cost": {"stone": 30, "wood": 16}, "hp": 450.0, "color": Color(0.45, 0.44, 0.43)},
	"anvil": {"name": "Anvil", "cat": "Workshops", "cost": {"wood": 10, "stone": 10, "iron": 4}, "hp": 400.0, "color": Color(0.3, 0.3, 0.32)},   # Eisenwaffen, Rüstungen, Eimer
	"magic_table": {"hidden": true, "name": "Magic Table", "cat": "Workshops", "cost": {"stone": 30, "wood": 10, "silver_bar": 2}, "hp": 300.0, "color": Color(0.45, 0.42, 0.5)},   # entfernt: Magie nur noch am Opferaltar
	"altar": {"name": "Sacrificial Altar", "cat": "Workshops", "cost": {"stone": 40, "wood": 10, "silver_ore": 2}, "hp": 400.0, "color": Color(0.42, 0.4, 0.45)},
	# Zauberstäbe (Baupläne aus dem Magie-Baum im Buch des Wissens)
	"wand_arcane": {"name": "Hazel Staff", "cat": "Weapons", "cost": {"stick": 3, "silver_ore": 1}, "item": "wand_arcane", "bench": true},
	"wand_fire": {"name": "Copper Staff", "cat": "Weapons", "cost": {"stick": 3, "pitch": 2, "copper_bar": 1}, "item": "wand_fire", "bench": true},
	"wand_frost": {"name": "Opal Staff", "cat": "Weapons", "cost": {"stick": 3, "silver_bar": 1}, "item": "wand_frost", "bench": true},
	"research_table": {"name": "Research Table", "cat": "Workshops", "cost": {"wood": 16, "stone": 8, "stick": 6}, "hp": 300.0, "color": Color(0.46, 0.3, 0.16)},
	"workbench": {"name": "Workbench", "cat": "Workshops", "cost": {"wood": 12, "stone": 4}, "hp": 120.0, "color": Color(0.5, 0.34, 0.18)},
	# Gegenstände: werden hergestellt statt gebaut ("item"); "bench" = nur an einer Werkbank
	# Holzwerkzeug: zum Start, sehr schwach und schnell kaputt. Steinwerkzeug kommt etwas später (Junge, 4. Auftrag).
	"hand_axe": {"name": "Hand Axe", "cat": "Tool", "cost": {"stick": 2, "pebble": 3}, "item": "hand_axe"},
	"wood_axe": {"name": "Wooden Axe", "cat": "Tool", "cost": {"wood": 2, "stick": 4}, "item": "wood_axe", "hidden": true},
	"wood_pickaxe": {"name": "Wooden Pickaxe", "cat": "Tool", "cost": {"wood": 3, "stick": 4}, "item": "wood_pickaxe", "hidden": true},
	"axe": {"name": "Stone Axe", "cat": "Tool", "cost": {"stick": 6, "pebble": 4}, "item": "axe", "bench": true},
	"pickaxe": {"name": "Stone Pickaxe", "cat": "Tool", "cost": {"wood": 4, "stick": 4, "stone": 6}, "item": "pickaxe", "bench": true},
	"shovel": {"name": "Shovel", "cat": "Tool", "cost": {"wood": 4, "stick": 4, "stone": 2}, "item": "shovel", "bench": true},
	"hoe": {"name": "Hoe", "cat": "Tool", "cost": {"wood": 4, "stick": 4, "stone": 2}, "item": "hoe", "bench": true},
	"shield": {"name": "Wooden Shield", "cat": "Weapons", "cost": {"plank": 4, "nail": 4, "hide": 1}, "item": "shield", "bench": true},
	"heal_staff": {"name": "Healer's Staff", "cat": "Weapons", "cost": {"stick": 4, "mushroom": 3, "feather": 1}, "item": "heal_staff", "bench": true},   # für die Heilerin; selbst zaubern kann man damit nicht
	"sword": {"name": "Wooden Sword", "cat": "Weapons", "cost": {"wood": 6, "stick": 2}, "item": "sword"},
	"bow": {"name": "Bow", "cat": "Weapons", "cost": {"wood": 6, "stick": 6}, "item": "bow", "bench": true},
	"crossbow": {"name": "Crossbow", "cat": "Weapons", "cost": {"plank": 4, "stick": 4, "iron": 2, "hide": 1}, "item": "crossbow", "bench": true},   # Talentbaum (Bogenschießen)
	"ak47": {"name": "AK-47", "cat": "Weapons", "cost": {"stick": 1}, "item": "ak47", "hidden": true},   # ausgeblendet (SHOW_AK47)
	"iron_axe": {"name": "Iron Axe", "cat": "Tool", "cost": {"iron": 6, "stick": 4}, "item": "iron_axe", "anvil": true},
	"iron_pickaxe": {"name": "Iron Pickaxe", "cat": "Tool", "cost": {"iron": 6, "stick": 4}, "item": "iron_pickaxe", "anvil": true},
	"iron_sword": {"name": "Iron Sword", "cat": "Weapons", "cost": {"iron": 10, "wood": 2}, "item": "iron_sword", "anvil": true},
	# Silber: etwas schwächer als Eisen, aber gegen Untote (Skelette, Geister) mehr als doppelt so stark
	"silver_sword": {"name": "Silver Sword", "cat": "Weapons", "cost": {"silver_bar": 4, "iron": 2, "wood": 2}, "item": "silver_sword", "anvil": true},
	"armor": {"name": "Iron Breastplate", "cat": "Armor", "cost": {"iron": 16}, "item": "armor", "anvil": true},
	"copper_helmet": {"name": "Copper Helmet", "cat": "Armor", "cost": {"copper_bar": 4}, "item": "copper_helmet", "anvil": true},
	"copper_armor": {"name": "Copper Breastplate", "cat": "Armor", "cost": {"copper_bar": 6}, "item": "copper_armor", "anvil": true},
	"copper_legs": {"name": "Copper Greaves", "cat": "Armor", "cost": {"copper_bar": 6}, "item": "copper_legs", "anvil": true},
	"copper_boots": {"name": "Copper Boots", "cat": "Armor", "cost": {"copper_bar": 4}, "item": "copper_boots", "anvil": true},
	"iron_helmet": {"name": "Iron Helmet", "cat": "Armor", "cost": {"iron": 8}, "item": "iron_helmet", "anvil": true},
	"iron_legs": {"name": "Iron Greaves", "cat": "Armor", "cost": {"iron": 12}, "item": "iron_legs", "anvil": true},
	"iron_boots": {"name": "Iron Boots", "cat": "Armor", "cost": {"iron": 6}, "item": "iron_boots", "anvil": true},
	"ballista": {"name": "Crossbow Turret", "cat": "Siege Weapons", "cost": {"wood": 16, "iron": 6, "stick": 8, "nail": 4}, "hp": 220.0, "color": Color(0.45, 0.3, 0.15)},
	"archer_tower": {"name": "Bow Tower", "cat": "Siege Weapons", "cost": {"wood": 24, "stick": 12}, "hp": 260.0, "color": Color(0.5, 0.34, 0.17)},
	"crossbow_tower": {"name": "Crossbow Tower", "cat": "Siege Weapons", "cost": {"wood": 12, "plank": 16, "stone_brick": 4, "iron": 4, "stick": 8, "nail": 6}, "hp": 320.0, "color": Color(0.45, 0.3, 0.15)},
	"wall_crossbow": {"name": "Crossbow Station", "cat": "Siege Weapons", "hidden": true, "cost": {"wood": 16, "iron": 4, "stick": 8, "nail": 2}, "hp": 200.0, "color": Color(0.45, 0.3, 0.15)},
	"catapult": {"name": "Catapult", "cat": "Siege Weapons", "cost": {"wood": 12, "plank": 12, "stone_brick": 6, "stick": 12, "nail": 6}, "hp": 260.0, "color": Color(0.48, 0.33, 0.17)},
	"cannon": {"name": "Cannon", "cat": "Siege Weapons", "cost": {"plank": 8, "iron": 20, "stone_brick": 4}, "hp": 300.0, "color": Color(0.42, 0.28, 0.14)},
	"bread": {"name": "Bread", "cat": "Food", "cost": {"wheat": 6}, "item": "bread", "oven": true},
	"baked_potato": {"name": "Baked Potatoes", "cat": "Food", "cost": {"potato": 4, "wood": 2}, "item": "baked_potato", "amount": 2, "oven": true},
	"sticks": {"name": "Sticks", "cat": "Material", "cost": {"wood": 1}, "item": "stick", "amount": 3, "bench": true},
	"nails": {"name": "Nails", "cat": "Material", "cost": {"iron": 1}, "item": "nail", "amount": 4, "bench": true},
	"pebbles": {"name": "Pebbles", "cat": "Material", "cost": {"stone": 1}, "item": "pebble", "amount": 3, "bench": true},
	"arrows": {"name": "Pebble Arrows", "cat": "Ammunition", "cost": {"stick": 5, "pebble": 5}, "item": "arrow", "amount": 5},
	# Federpfeile: mit Federn (vom Huhn) befiedert – fliegen flacher und treffen härter
	"feather_arrows": {"name": "Feather Arrows", "cat": "Ammunition", "cost": {"stick": 5, "pebble": 5, "feather": 5}, "item": "feather_arrow", "amount": 5},
	"silver_arrows": {"name": "Silver Arrows", "cat": "Ammunition", "cost": {"stick": 5, "silver_bar": 1, "feather": 5}, "item": "silver_arrow", "amount": 5},
	"stone_balls": {"name": "Stone Balls", "cat": "Ammunition", "cost": {"stone": 4}, "item": "stone_ball", "amount": 3, "bench": true},
	"storage": {"name": "Material Storage", "cat": "Settlement", "cost": {"wood": 16}, "hp": 300.0, "color": Color(0.5, 0.35, 0.18)},
	"personal_chest": {"name": "Personal Chest", "cat": "Settlement", "cost": {"wood": 12}, "hp": 300.0, "color": Color(0.4, 0.24, 0.1)},   # jeder Spieler sieht darin nur seine eigenen Sachen
	"ammo_depot": {"name": "Ammo Depot", "cat": "Siege Weapons", "cost": {"wood": 24, "stone": 12, "nail": 4}, "hp": 300.0, "color": Color(0.45, 0.32, 0.18)},
	"ammo_box": {"name": "Ammo Crate", "cat": "Siege Weapons", "cost": {"wood": 8}, "hp": 90.0, "color": Color(0.55, 0.4, 0.2)},
	"stable": {"name": "Stable", "cat": "Settlement", "cost": {"wood": 40, "plank": 16, "nail": 10, "wheat": 12}, "hp": 350.0, "color": Color(0.5, 0.36, 0.2)},   # mit Reitpferd (horse.gd)
	"farmhouse": {"name": "Farmhouse", "cat": "Workshops", "cost": {"wood": 40, "stone": 10, "nail": 6}, "hp": 400.0, "color": Color(0.6, 0.45, 0.25)},   # Bauer und Jäger brauchen ihn
	"food_storage": {"name": "Food Storage", "cat": "Settlement", "cost": {"wood": 20, "nail": 4}, "hp": 250.0, "color": Color(0.55, 0.4, 0.22)},
	"oven": {"name": "Oven", "cat": "Workshops", "cost": {"stone": 20, "wood": 4}, "hp": 300.0, "color": Color(0.55, 0.5, 0.48)},
	"fishing_rod": {"name": "Fishing Rod", "cat": "Tool", "cost": {"stick": 6, "wood": 2}, "item": "fishing_rod"},
	"throw_net": {"name": "Throwing Net", "cat": "Tool", "cost": {"hide": 2, "pebble": 6}, "item": "throw_net", "bench": true},   # fängt Schafe und Hühner (throw_net.gd)
	"fine_rod": {"name": "Fine Fishing Rod", "cat": "Tool", "cost": {"stick": 4, "iron": 1, "hide": 1}, "item": "fine_rod"},   # Talentbaum (Angeln)
	"heal_potion": {"name": "Healing Potion", "cat": "Food", "cost": {"mushroom": 2, "carrot": 2, "water_bucket": 1}, "item": "heal_potion", "oven": true, "returns": {"bucket": 1}},
	"mana_potion": {"name": "Mana Potion", "cat": "Food", "cost": {"mushroom": 3, "silver_ore": 1, "water_bucket": 1}, "item": "mana_potion", "oven": true, "returns": {"bucket": 1}},
	"mushroom_soup": {"name": "Mushroom Soup", "cat": "Food", "cost": {"mushroom": 3, "water_bucket": 1}, "item": "mushroom_soup", "oven": true, "returns": {"bucket": 1}},
	"cooked_fish": {"name": "Fried Fish", "cat": "Food", "cost": {"fish": 2, "wood": 2}, "item": "cooked_fish", "oven": true},
	"cooked_meat": {"name": "Cooked Meat", "cat": "Food", "cost": {"meat": 2, "wood": 2}, "item": "cooked_meat", "oven": true},
	"fried_egg": {"name": "Fried Eggs", "cat": "Food", "cost": {"egg": 2, "wood": 1}, "item": "fried_egg", "oven": true},
	"felt": {"name": "Felt (Hides)", "cat": "Material", "cost": {"wool": 2}, "item": "hide", "bench": true},
	"iron_bar": {"name": "Iron Bars", "cat": "Material", "cost": {"iron_ore": 2, "wood": 2}, "item": "iron", "forge": true},
	"copper_bar": {"name": "Copper Bars", "cat": "Material", "cost": {"copper_ore": 2, "wood": 1}, "item": "copper_bar", "forge": true},
	"silver_bar": {"name": "Silver Bars", "cat": "Material", "cost": {"silver_ore": 2, "wood": 2}, "item": "silver_bar", "forge": true},
	"fur_vest": {"name": "Fur Vest", "cat": "Armor", "cost": {"hide": 8}, "item": "fur_vest", "bench": true},
	"fur_boots": {"name": "Fur Boots", "cat": "Armor", "cost": {"hide": 4}, "item": "fur_boots", "bench": true},
	"fur_helmet": {"name": "Fur Cap", "cat": "Armor", "cost": {"hide": 3}, "item": "fur_helmet", "bench": true},
	"fur_legs": {"name": "Fur Trousers", "cat": "Armor", "cost": {"hide": 6}, "item": "fur_legs", "bench": true},
	"market_post": {"name": "Market Square", "cat": "Settlement", "cost": {"wood": 12, "stick": 4}, "hp": 500.0, "color": Color(0.5, 0.36, 0.2)},   # Mitte des Marktplatzes
	"worker_stall": {"name": "Worker Trader's Stall", "cat": "Settlement", "cost": {"wood": 24, "stick": 8}, "hp": 500.0, "color": Color(0.55, 0.38, 0.2)},   # nur auf dem Marktplatz
	"resource_stall": {"name": "Resource Trader's Stall", "cat": "Settlement", "cost": {"wood": 24, "plank": 12, "nail": 8}, "hp": 500.0, "color": Color(0.4, 0.5, 0.25)},   # ab Siedlung, nur auf dem Marktplatz
	"arms_stall": {"name": "Arms Dealer's Stall", "cat": "Settlement", "cost": {"plank": 20, "beam": 4, "iron": 6, "nail": 12}, "hp": 500.0, "color": Color(0.5, 0.25, 0.2)},   # ab Dorf, nur auf dem Marktplatz
	"well": {"name": "Well", "cat": "Settlement", "cost": {"stone": 8, "stone_brick": 8, "wood": 4, "plank": 4}, "hp": 400.0, "color": Color(0.5, 0.5, 0.52)},
	"water_barrel": {"name": "Water Barrel", "cat": "Settlement", "hidden": true, "cost": {"wood": 12}, "hp": 120.0, "color": Color(0.5, 0.34, 0.17)},
	"bucket": {"name": "Bucket", "cat": "Tool", "cost": {"wood": 8, "iron": 2}, "item": "bucket", "anvil": true},
	"pitch_bucket": {"name": "Pitch Bucket", "cat": "Traps & Pitch", "cost": {"wood": 6, "iron": 2}, "hp": 80.0, "color": Color(0.45, 0.3, 0.16)},
	"brazier": {"name": "Brazier", "cat": "Traps & Pitch", "cost": {"iron": 4, "nail": 4}, "hp": 120.0, "color": Color(0.2, 0.2, 0.22)},   # Feuerschale: mit Pech füllen, gespannten Bogen hineinhalten -> der Pfeil brennt
	"pitch_nose": {"name": "Pitch Nose", "cat": "Traps & Pitch", "cost": {"wood": 12, "iron": 4}, "hp": 200.0, "color": Color(0.42, 0.29, 0.15)},
	# Produktionsgebäude (Forschung): verarbeiten Rohstoffe; "station" = nur dort herstellbar
	"sawmill": {"name": "Sawmill", "cat": "Workshops", "cost": {"wood": 40, "stone": 10, "nail": 10, "iron": 2}, "hp": 500.0, "color": Color(0.5, 0.35, 0.18)},
	"arrow_workshop": {"name": "Arrow Workshop", "cat": "Workshops", "cost": {"wood": 40, "stone": 10, "stick": 20, "nail": 8}, "hp": 450.0, "color": Color(0.5, 0.36, 0.2)},
	"stonemason": {"name": "Stonemason", "cat": "Workshops", "cost": {"wood": 20, "stone": 40, "nail": 6}, "hp": 650.0, "color": Color(0.55, 0.55, 0.56)},
	"charcoal_kiln": {"name": "Charcoal Kiln", "cat": "Workshops", "cost": {"wood": 30, "stone": 20, "dirt": 10}, "hp": 400.0, "color": Color(0.32, 0.27, 0.22)},   # Köhler: Holz -> Kohle
	"foundry": {"name": "Foundry", "cat": "Workshops", "cost": {"stone": 50, "stone_brick": 10, "wood": 20, "iron": 2}, "hp": 700.0, "color": Color(0.5, 0.48, 0.46)},   # Gießer: Erz + Kohle -> Barren
	"planks": {"name": "Planks", "cat": "Material", "cost": {"wood": 2}, "item": "plank", "amount": 4, "station": "sawmill", "hidden": true},   # macht nur der Säger
	"stone_bricks": {"name": "Stone Blocks", "cat": "Material", "cost": {"stone": 3}, "item": "stone_brick", "amount": 2, "station": "stonemason", "hidden": true},   # macht nur der Steinmetz
	"planks_hand": {"name": "Planks (by hand)", "cat": "Material", "cost": {"wood": 5}, "item": "plank", "amount": 1, "bench": true},   # Sägewerk: 2 Holz -> 4 Bretter
	"stone_bricks_hand": {"name": "Stone Blocks (by hand)", "cat": "Material", "cost": {"stone": 5}, "item": "stone_brick", "amount": 1, "bench": true},   # Steinmetz: 3 Stein -> 2 Blöcke
	# Möbel für die Wohnhäuser (FURNITURE): an der Werkbank gemacht, im Hausfenster (E) aufgestellt
	"straw_bed": {"name": "Straw Bed", "cat": "Furniture", "cost": {"wood": 4, "wheat": 6}, "item": "straw_bed", "bench": true},
	"wood_bed": {"name": "Wooden Bed", "cat": "Furniture", "cost": {"plank": 8, "nail": 4, "wool": 2}, "item": "wood_bed", "bench": true},
	"canopy_bed": {"name": "Four-Poster Bed", "cat": "Furniture", "cost": {"plank": 14, "nail": 8, "wool": 8}, "item": "canopy_bed", "bench": true},
	"stump_table": {"name": "Log Table", "cat": "Furniture", "cost": {"wood": 6}, "item": "stump_table", "bench": true},
	"dining_table": {"name": "Dining Table", "cat": "Furniture", "cost": {"plank": 8, "nail": 4}, "item": "dining_table", "bench": true},
	"feast_table": {"name": "Feast Table", "cat": "Furniture", "cost": {"plank": 14, "nail": 8, "silver_bar": 1}, "item": "feast_table", "bench": true},
	"stick_shelf": {"name": "Shelf", "cat": "Furniture", "cost": {"wood": 3, "stick": 6}, "item": "stick_shelf", "bench": true},
	"clothes_chest": {"name": "Clothes Chest", "cat": "Furniture", "cost": {"plank": 6, "nail": 4, "iron": 1}, "item": "clothes_chest", "bench": true},
	"wardrobe": {"name": "Wardrobe", "cat": "Furniture", "cost": {"plank": 12, "nail": 8, "copper_bar": 1}, "item": "wardrobe", "bench": true},
	"hide_rug": {"name": "Hide Rug", "cat": "Furniture", "cost": {"hide": 2}, "item": "hide_rug", "bench": true},
	"wool_carpet": {"name": "Wool Carpet", "cat": "Furniture", "cost": {"wool": 6}, "item": "wool_carpet", "bench": true},
	"chandelier": {"name": "Chandelier", "cat": "Furniture", "cost": {"iron": 2, "candle": 6}, "item": "chandelier", "bench": true},
	"candle": {"name": "Candles", "cat": "Material", "cost": {"wax": 1}, "item": "candle", "amount": 2, "bench": true},
	# Arbeiten von selbst (works.gd): Vorräte aus dem Lebensmittellager, Ware dorthin zurück
	"windmill": {"name": "Windmill", "cat": "Workshops", "cost": {"wood": 30, "plank": 24, "stone_brick": 20, "nail": 12}, "hp": 600.0, "color": Color(0.7, 0.66, 0.58)},
	"watermill": {"name": "Watermill", "cat": "Workshops", "cost": {"wood": 26, "plank": 28, "stone_brick": 24, "nail": 14}, "hp": 650.0, "color": Color(0.6, 0.6, 0.6)},
	"smokehouse": {"name": "Smokehouse", "cat": "Workshops", "cost": {"wood": 20, "stone": 12, "nail": 6}, "hp": 350.0, "color": Color(0.42, 0.3, 0.2)},
	"beehives": {"name": "Beehives", "cat": "Workshops", "cost": {"plank": 8, "wheat": 10, "nail": 4}, "hp": 150.0, "color": Color(0.8, 0.62, 0.3)},
	"drawbridge": {"name": "Drawbridge", "cat": "Walls & Gates", "cost": {"beam": 6, "plank": 24, "iron": 8, "nail": 16}, "hp": 900.0, "color": Color(0.45, 0.31, 0.18)},   # Torrahmen mit Klappbrücke über den Graben
	"flour_bread": {"name": "Bread (Flour)", "cat": "Food", "cost": {"flour": 3, "wood": 1}, "item": "bread", "oven": true},
	"honey_potion": {"name": "Healing Potion (Honey)", "cat": "Food", "cost": {"honey": 2, "mushroom": 1, "water_bucket": 1}, "item": "heal_potion", "amount": 2, "oven": true, "returns": {"bucket": 1}},
	"watchtower": {"name": "Watchtower", "cat": "Walls & Gates", "cost": {"wood": 12, "plank": 12, "stone": 8, "nail": 8}, "hp": 300.0, "color": Color(0.5, 0.34, 0.17)},
}
## Reiter im Baumenü (in dieser Reihenfolge; leere Reiter werden nicht gezeigt)
const CATEGORIES := ["Settlement", "Workshops", "Walls & Gates", "Traps & Pitch", "Siege Weapons", "Furniture", "Material", "Tool", "Weapons", "Ammunition", "Armor", "Food"]
const HOTBAR_SIZE := 9

var inventory: Dictionary = {}
var money: int = 0
var opened_chests: Array = []   # Truhen, die DIESER Spieler schon geplündert hat ("x,z"); jeder Spieler darf jede einmal
var waves_done := 0   # abgewehrte Wellen (schaltet spätere Aufträge frei)
var has_axe := false
## Haltbarkeit: so viele Einsätze hält ein Werkzeug / eine Waffe, dann zerbricht es (das nächste gleiche ist neu).
const DURABILITY := {"hand_axe": 60, "wood_axe": 45, "wood_pickaxe": 45, "axe": 160, "pickaxe": 160, "shovel": 160, "hoe": 130, "sword": 140, "bow": 120, "crossbow": 180, "fishing_rod": 60, "throw_net": 25, "fine_rod": 160,
	"iron_axe": 520, "iron_pickaxe": 520, "iron_sword": 460, "silver_sword": 380,
	"wand_arcane": 150, "wand_fire": 220, "wand_frost": 300}   # Stäbe: so viel Mana fasst der Stab, leer = am Opferaltar auffüllen
## Stäbe nutzen sich daneben auch ab: nach so vielen Zaubern zerbrechen sie.
const WAND_LIFE := {"wand_arcane": 400, "wand_fire": 600, "wand_frost": 900}
var wand_wear := {}   # Stab -> Zauber, die das benutzte Stück schon gewirkt hat
const WANDS := ["wand_arcane", "wand_fire", "wand_frost"]
## Silber trifft Untote besonders hart (Silberschwert, Silberpfeile).
const UNDEAD := ["skeleton", "skeleton_small", "wraith"]
const SILVER_BONUS := 2.2

func silver_mult(target: Node) -> float:
	return SILVER_BONUS if target != null and target.get("kind") in UNDEAD else 1.0


const SHOW_AK47 := false   # AK-47 ausgeblendet (nicht gelöscht)
var wear := {}   # Gegenstands-ID -> schon verbrauchte Einsätze des gerade benutzten Stücks
var blueprints: Array[String] = []
var hotbar: Array[String] = []
var inv_order: Array = []   # Reihenfolge der Inventarplätze ("" = leer), per Ziehen sortierbar
var cheat_carry := false     # "Alles bekommen": unendlich tragen (Gewicht und Plätze)
var inv_n: Array = []       # je Platz: Größe eines abgeteilten Stapels, 0 = Hauptstapel (scripts/piles.gd)
var selected := 0
var quests: Dictionary = {}
var has_book := false          # zerrissenes Buch gefunden (torn_book.gd); jeder Spieler für sich
var book_at := 0               # zuletzt aufgeschlagene Doppelseite
var lore: Array = []           # lose Seiten: welche Fassung (story.gd)
var npc_progress: Dictionary = {}   # Bewohner-Name -> [Auftrag, schon angesprochen]; pro Spieler
var player_hp := 100.0
const STAMINA_MAX := 150.0
var player_stamina := STAMINA_MAX
var wave_text := ""
var clock_text := ""   # Tageszeit, von der Welt gesetzt
var camp_name := ""    # Lagerstufe (Lager, Siedlung, Dorf, Burgdorf)
signal look_changed           # der Spieler bekommt andere Kleidung
var camp_level := 1:
	set(v):
		var old := look_model()
		camp_level = v
		if look_model() != old:
			look_changed.emit()


## Figur der Spieler: am Anfang ein Bettler in Lumpen, ab der Siedlung (Lagerstufe 2) richtig gekleidet.
func look_model() -> String:
	return "res://assets/models/player%s.glb" % ("_start" if camp_level < 2 else "")


var ui_open := false
## Pfeilwahl (R halten): "auto" = Brand-, Silber-, Feder-, Kieselpfeile in dieser Reihenfolge
var arrow_pick := "auto"
var wave_dir := Vector3.INF   # Wachturm: woher die nächste Welle kommt (Kompass)
# Forschung beim Gelehrten: id -> {name, desc, cost (Gegenstände + "gold"), time (s), blueprint (optional)}
## Alle Bauwerke und alles Nützliche (Kupfer, Eisen, Brandpfeile ...). Die einfachen Holzbauten kosten fast nichts.
const RESEARCH := {
	# Die ersten Bauten: billig, ohne Gold und ab Stufe 1
	"palisades": {"name": "Palisades", "desc": "Wooden palisade and gate.", "cost": {"wood": 12, "stick": 6}, "time": 0.0, "blueprint": ["palisade", "gate"]},
	"spike_stakes": {"name": "Spike Stakes", "desc": "Sharp stakes for in front of the wall.", "cost": {"stick": 8, "pebble": 8}, "time": 0.0, "blueprint": ["spikes"]},
	"watchtowers": {"name": "Watchtowers", "desc": "Watchtower and bow tower.", "cost": {"wood": 25, "stone": 10}, "time": 0.0, "blueprint": ["watchtower", "archer_tower"]},
	"crossbow_towers": {"name": "Crossbow Towers", "desc": "Crossbow tower and crossbow turret: they shoot by themselves.", "cost": {"wood": 25, "stone": 25, "iron": 4, "gold": 40}, "time": 0.0, "blueprint": ["crossbow_tower"]},
	"pitch_noses": {"name": "Pitch Nose", "desc": "Pours hot pitch from the wall.", "cost": {"pitch": 6, "wood": 20, "gold": 40}, "time": 0.0, "blueprint": ["pitch_nose"]},
	"catapults": {"name": "Catapult", "desc": "Hurls stones far over your walls.", "cost": {"wood": 40, "iron": 10, "gold": 120}, "time": 0.0, "blueprint": ["catapult"]},
	"cannons": {"name": "Cannon", "desc": "The strongest gun for your walls.", "cost": {"iron": 20, "copper_bar": 6, "pitch": 8, "gold": 250}, "time": 0.0, "blueprint": ["cannon"]},
	"village": {"name": "Village", "desc": "Market square, trader's stall, hut, well, storage, water barrel, fence and bridge.", "cost": {"wood": 12, "stone": 6}, "time": 0.0,
		"blueprint": ["market_post", "worker_stall", "hut", "well", "storage", "personal_chest", "food_storage", "water_barrel", "fence", "bridge"]},
	"stoves": {"name": "Stove Building", "desc": "Oven for bread, meat and potions.", "cost": {"stone": 12, "wood": 6}, "time": 0.0, "blueprint": ["oven"]},
	"smithy": {"name": "Forge", "desc": "Forge and anvil: smelt ore, forge metal.", "cost": {"stone": 25, "wood": 20}, "time": 0.0, "blueprint": ["forge", "anvil"]},
	"horses": {"name": "Horse Keeping", "desc": "Stable for horses you have tamed.", "cost": {"wood": 30, "wheat": 10, "hide": 3, "gold": 60}, "time": 0.0, "blueprint": ["stable"]},
	"copper": {"name": "Smithing", "desc": "Copper armor and the foundry.", "cost": {"copper_bar": 6, "hide": 4, "wood": 20, "gold": 40}, "time": 60.0,
		"blueprint": ["copper_helmet", "copper_armor", "copper_legs", "copper_boots", "foundry"]},
	"iron_tools": {"name": "Iron Tools", "desc": "Iron axe and pickaxe.", "cost": {"iron": 10, "wood": 20, "gold": 50}, "time": 60.0,
		"blueprint": ["iron_axe", "iron_pickaxe"]},
	"iron_weapons": {"name": "Iron Weapons", "desc": "Iron sword.", "cost": {"iron": 15, "wood": 20, "hide": 4, "gold": 80}, "time": 75.0, "blueprint": ["iron_sword"]},
	"iron_armor": {"name": "Iron Armor", "desc": "Iron armor.", "cost": {"iron": 25, "copper_bar": 5, "gold": 120}, "time": 100.0,
		"blueprint": ["armor"]},
	"fire_arrows": {"name": "Braziers", "desc": "Brazier and pitch bucket for fire arrows.", "cost": {"pitch": 8, "wood": 30, "arrow": 20}, "time": 60.0, "blueprint": ["brazier", "pitch_bucket"]},
	"scouting": {"name": "Cartography", "desc": "Shows castles and camps on the map.", "cost": {"wood": 20, "hide": 4, "gold": 60}, "time": 45.0},
	"tools": {"name": "Toolcraft", "desc": "Tools last 25 % longer.", "cost": {"wood": 40, "stone": 30, "iron": 8}, "time": 60.0},
	"farming": {"name": "Farmhouse", "desc": "Farmhouse. Crops grow 15 % faster.", "cost": {"wood": 30, "seed_wheat": 10, "bread": 5}, "time": 60.0, "blueprint": ["farmhouse"]},
	"masonry": {"name": "Masonry", "desc": "New stone buildings: +20 % health.", "cost": {"stone": 80, "iron": 10}, "time": 90.0},
	"medicine": {"name": "Medicine", "desc": "Healing 30 % faster.", "cost": {"cooked_meat": 10, "bread": 10, "hide": 5}, "time": 90.0},
	"warcraft": {"name": "Art of War", "desc": "Workers and warriors: +15 % damage.", "cost": {"iron": 20, "wood": 40, "gold": 150}, "time": 120.0},
	# Verbesserungen bestehender Bauten und Waffen
	"hardened_wood": {"name": "Hardened Wood", "desc": "Wooden buildings: +15 % health.", "cost": {"wood": 60, "pitch": 6, "gold": 60}, "time": 75.0},
	"sharp_bolts": {"name": "Sharper Projectiles", "desc": "Turrets and siege weapons: +10 % damage.", "cost": {"iron": 12, "wood": 30, "gold": 80}, "time": 90.0},
	"whetstone": {"name": "Whetstone", "desc": "Swords, axes, pickaxes: +10 % damage.", "cost": {"stone": 30, "iron": 6, "gold": 50}, "time": 60.0},
	# neue Baupläne
	"fortification": {"name": "Fortification", "desc": "Stone block, stone wall, rampart, ladder.", "cost": {"stone": 60, "wood": 30, "iron": 6, "gold": 80}, "time": 90.0,
		"blueprint": ["stone_block"]},
	# Bauen in der Höhe
	"beams": {"name": "Beam Construction", "desc": "Beams and platforms between two supports.", "cost": {"wood": 40, "plank": 10, "nail": 10, "gold": 50}, "time": 60.0, "blueprint": ["beam"]},
	"railings": {"name": "Railings", "desc": "Railings against falling.", "cost": {"stick": 20, "nail": 8, "gold": 30}, "time": 45.0, "blueprint": ["railing"]},
	"stairways": {"name": "Stairs", "desc": "Stairs for walls and beams.", "cost": {"plank": 16, "nail": 12, "gold": 50}, "time": 60.0, "blueprint": ["stairs"]},
	"brackets": {"name": "Triangle Brackets", "desc": "Juts out of walls and carries buildings.", "cost": {"beam": 4, "nail": 16, "iron": 4, "gold": 80}, "time": 75.0, "blueprint": ["bracket"]},
	"wall_steps": {"name": "Wall Ramps", "desc": "Ramp between wall heights.", "cost": {"stone": 40, "stone_brick": 10, "gold": 60}, "time": 60.0, "blueprint": ["wall_step"]},
	"hoardings": {"name": "Hoardings", "desc": "Roofed gallery for walls.", "cost": {"plank": 20, "beam": 4, "nail": 20, "gold": 90}, "time": 75.0, "blueprint": ["hoarding"]},
	"stone_piles": {"name": "Throwing Stones", "desc": "Stones to throw down.", "cost": {"stone": 40, "wood": 10, "gold": 40}, "time": 45.0, "blueprint": ["stone_pile"]},
	"rope_bridges": {"name": "Rope Bridges", "desc": "Rope bridges between two walls or over a moat, up to 30 fields long.", "cost": {"plank": 20, "hide": 6, "stick": 30, "gold": 80}, "time": 75.0, "blueprint": ["rope_bridge"]},
	"round_tower": {"name": "Round Stone Tower", "desc": "Tall tower for siege weapons.", "cost": {"stone": 120, "stone_brick": 60, "iron": 16, "gold": 350}, "time": 180.0, "blueprint": ["round_tower"]},
	# Produktionsgebäude
	"sawmill": {"name": "Sawmill", "desc": "Sawmill and charcoal kiln.", "cost": {"wood": 60, "stone": 20, "iron": 4, "gold": 60}, "time": 75.0, "blueprint": ["sawmill", "charcoal_kiln"]},
	"arrow_workshop": {"name": "Arrow Workshop", "desc": "A fletcher makes arrows.", "cost": {"wood": 40, "stick": 30, "pebble": 20, "gold": 50}, "time": 60.0, "blueprint": ["arrow_workshop"]},
	"altar": {"name": "Sacrificial Cult", "desc": "Sacrifice items for elements.", "cost": {"stone": 40, "bread": 5, "gold": 60}, "time": 60.0, "blueprint": ["altar"]},
	"stonemason": {"name": "Stonemason", "desc": "Turns stone into blocks.", "cost": {"stone": 60, "wood": 30, "iron": 4, "gold": 80}, "time": 90.0, "blueprint": ["stonemason"]},
	# Zauberstäbe
	"staff_hazel": {"name": "Hazel Staff", "desc": "Staff grade 1: mana shots and simple spells.", "cost": {"stick": 20, "silver_ore": 2, "gold": 80}, "time": 0.0, "blueprint": ["wand_arcane"]},
	"staff_copper": {"name": "Copper Staff", "desc": "Staff grade 2: hits harder, needed for the Fireball.", "cost": {"copper_bar": 6, "pitch": 6, "gold": 150}, "time": 0.0, "blueprint": ["wand_fire"]},
	"staff_opal": {"name": "Opal Staff", "desc": "Staff grade 3: needed for Lightning Shot and Frost Shard.", "cost": {"silver_bar": 4, "feather": 15, "gold": 220}, "time": 0.0, "blueprint": ["wand_frost"]},
	# Werkstatt-Verbesserungen (Forschungstisch): schneller arbeiten, zählt, wenn jemand im Team sie hat
	"saw_fast1": {"name": "Sharp Saw Blades", "desc": "Sawmill and kiln 15 % faster.", "cost": {"wood": 40, "iron": 4, "gold": 40}, "time": 0.0},
	"saw_fast2": {"name": "Water Wheel", "desc": "Another 15 % faster.", "cost": {"plank": 20, "iron": 8, "gold": 90}, "time": 0.0},
	"mason_fast1": {"name": "Chisel Set", "desc": "Stonemason 15 % faster.", "cost": {"stone": 40, "iron": 4, "gold": 40}, "time": 0.0},
	"mason_fast2": {"name": "Stone Saw", "desc": "Another 15 % faster.", "cost": {"stone_brick": 15, "iron": 8, "gold": 90}, "time": 0.0},
	"fletch_fast1": {"name": "Fletching Jig", "desc": "Arrow workshop 15 % faster.", "cost": {"stick": 30, "feather": 10, "gold": 40}, "time": 0.0},
	"fletch_fast2": {"name": "Arrow Press", "desc": "Another 15 % faster.", "cost": {"plank": 15, "iron": 6, "gold": 90}, "time": 0.0},
	"smelt_fast1": {"name": "Bellows", "desc": "Foundry 15 % faster.", "cost": {"hide": 6, "wood": 30, "gold": 50}, "time": 0.0},
	"smelt_fast2": {"name": "Blast Furnace", "desc": "Another 15 % faster.", "cost": {"stone_brick": 20, "iron": 10, "gold": 100}, "time": 0.0},
}
## Forschungstisch: Werkstättenbaum. Je Werkstatt erst das Gebäude (Knoten in der Mitte des Asts), dann ihre Verbesserungen.
## Kennungen aus RESEARCH; bezahlt wird sofort mit Rohstoffen und Gold.
const WORKSHOP_TREE := [
	{"hub": "palisades", "icon": "palisade", "branches": [["spike_stakes", "pitch_noses"], ["watchtowers", "crossbow_towers", "catapults", "cannons"]]},
	{"hub": "village", "icon": "market_post", "branches": [["stoves", "smithy"], ["horses"]]},
	{"hub": "sawmill", "icon": "sawmill", "branches": [["saw_fast1", "saw_fast2"], ["hardened_wood", "sharp_bolts"]]},
	{"hub": "stonemason", "icon": "stonemason", "branches": [["mason_fast1", "mason_fast2"], ["fortification", "masonry"]]},
	{"hub": "arrow_workshop", "icon": "arrow_workshop", "branches": [["fletch_fast1", "fletch_fast2"], ["fire_arrows"]]},
	{"hub": "copper", "icon": "foundry", "branches": [["smelt_fast1", "smelt_fast2"], ["iron_tools", "tools", "whetstone"], ["iron_weapons", "iron_armor", "warcraft"]]},
	{"hub": "farming", "icon": "farmhouse", "branches": [["medicine", "scouting"]]},
	{"hub": "beams", "icon": "beam", "branches": [["railings", "stairways"], ["brackets", "hoardings", "stone_piles"], ["rope_bridges"], ["wall_steps", "round_tower"]]},   # Bauen in der Höhe
	# ausgeblendet: Stäbe gibt es nur noch im Skilltree (TreeData.STAFFS)
	# {"hub": "staff_hazel", "icon": "wand_arcane", "branches": [["staff_copper", "staff_opal"]]},
]
## Gebäude -> Verbesserungen, die es schneller machen (je +15 %)
const WORKSHOP_SPEED := {"sawmill": ["saw_fast1", "saw_fast2"], "charcoal_kiln": ["saw_fast1", "saw_fast2"], "stonemason": ["mason_fast1", "mason_fast2"],
	"arrow_workshop": ["fletch_fast1", "fletch_fast2"], "foundry": ["smelt_fast1", "smelt_fast2"]}
var _rtree := {}


func workshop_speed(building: String) -> float:
	var m := 1.0
	for r in WORKSHOP_SPEED.get(building, []):
		if team_has(r):
			m += 0.15
	return m


func research_tree_data() -> Dictionary:
	if _rtree.is_empty():
		_rtree = TreeData.build_research(WORKSHOP_TREE, RESEARCH)
	return _rtree


func rtree_has(id: String) -> bool:
	return id == "start" or research_known(id)


## Warum ein Knoten im Werkstättenbaum (noch) nicht geht; "" = kaufbar.
func rtree_lock(id: String) -> String:
	if rtree_has(id):
		return "learned"
	var near := false
	for l in research_tree_data()[id].links:
		near = near or rtree_has(l)
	if not near:
		return "not connected"
	if level < int(RESEARCH_REQ.get(id, {"lv": 1}).lv):
		return "from level %d" % RESEARCH_REQ[id].lv
	return "" if can_pay(research_cost(id)) else "missing: " + research_cost_text(research_cost(id))


func rtree_learn(id: String) -> bool:
	if not research_tree_data().has(id) or rtree_lock(id) != "" or Net.world() == null:
		return false
	var c := research_cost(id)
	for k in c:
		if k == "gold":
			add_money(-int(c[k]))
		else:
			remove_items({k: c[k]})
	Net.world().finish_research(id)
	tree_changed.emit()
	return true
## Forschungstisch: je Kategorie liegt immer nur die nächste Stufe aus. Was schon erforscht
## oder anders bekannt ist (Auftrag, Truhe), wird übersprungen.
const RESEARCH_TREE := {
	"Weapons": ["fire_arrows", "whetstone", "iron_weapons", "warcraft"],
	"Armor": ["copper", "iron_armor"],
	"Tool": ["iron_tools", "tools"],
	"Defense": ["hardened_wood", "sharp_bolts", "fortification", "masonry", "beams", "railings", "stairways", "brackets", "wall_steps", "hoardings", "stone_piles", "rope_bridges", "round_tower"],
	"Camp & Living": ["farming", "medicine", "scouting"],
	"Production Buildings": ["sawmill", "stonemason"],
	"Ammunition": ["arrow_workshop"],
	"Cult": ["altar", "staff_hazel", "staff_copper", "staff_opal"],
}


## Nächste offene Forschung einer Kategorie ("" = alles erforscht) und die wievielte Stufe das ist.
func research_next(cat: String) -> String:
	for id in RESEARCH_TREE[cat]:
		if not research_known(id):
			return id
	return ""
var research := {}           # fertig erforscht: id -> true (pro Spieler: jeder forscht für sich)
var research_active := ""    # wird gerade erforscht
var research_left := 0.0     # Sekunden bis fertig
var research_paid := {}      # schon eingezahlt: id -> {Rohstoff: Menge} (pro Spieler)


## Was für diese Forschung noch fehlt (Rohstoff -> Menge).
## Kosten einer Forschung. Jeder Spieler forscht für sich; der Gelehrte hat Forschungsbonus x1.2
## (Kosten und Forschungszeit geteilt durch 1.2).
const SCHOLAR_RESEARCH := 1.2


## Forschung wirkt in der gemeinsamen Welt über den, dem etwas gehört:
## Bauten tragen die Forschung ihres Erbauers (Bits), Felder die des Pflanzers;
## gemeinsame Arbeiter nutzen die Forschung des ganzen Teams (team_has).
const PERK_BITS := {"masonry": 1, "hardened_wood": 2, "sharp_bolts": 4, "farming": 8}


func my_perks() -> int:
	var b := 0
	for id in PERK_BITS:
		if research.has(id):
			b |= PERK_BITS[id]
	return b


## Hat irgendein Spieler im Spiel das erforscht? (der Host kennt die Listen der Mitspieler: Net.team_research)
func team_has(id: String) -> bool:
	if research.has(id):
		return true
	for ids in Net.team_research.values():
		if id in ids:
			return true
	return false


func research_mult() -> float:
	return (SCHOLAR_RESEARCH if player_class == "gelehrter" else 1.0) * (1.0 + ts("research_save"))   # Talentbaum, Wissen


func research_cost(id: String) -> Dictionary:
	var out := {}
	for k in RESEARCH[id].cost:
		out[k] = maxi(1, ceili(RESEARCH[id].cost[k] / research_mult()))
	return out


func research_owed(id: String) -> Dictionary:
	var out := {}
	var paid: Dictionary = research_paid.get(id, {})
	var cost := research_cost(id)
	for k in cost:
		var n: int = cost[k] - int(paid.get(k, 0))
		if n > 0:
			out[k] = n
	return out


## Einen Rohstoff so weit einzahlen, wie man ihn hat. Gibt die eingezahlte Menge zurück.
func pay_research(id: String, res: String) -> int:
	var have: int = money if res == "gold" else count(res)
	var n := mini(have, int(research_owed(id).get(res, 0)))
	if n <= 0:
		return 0
	if res == "gold":
		add_money(-n)
	else:
		remove_items({res: n})
	add_research_paid(id, res, n, true)   # gemeinsam: geht an alle Mitspieler
	return n


func add_research_paid(id: String, res: String, n: int, share := false) -> void:
	if not research_paid.has(id):
		research_paid[id] = {}
	research_paid[id][res] = int(research_paid[id].get(res, 0)) + n
	if share and Net.active and Net.world():
		Net.world().net_send("rpay", [id, res, n])


## Opferaltar: Forschungspunkte (pro Spieler). 1 Punkt = Wert von 1 Gold.
var research_points := 0


## Wert eines Gegenstands in Gold: Händlerpreis, sonst Summe seiner Baukosten, sonst 1.
func item_value(id: String) -> float:
	var base: Dictionary = preload("res://scripts/trader.gd").PRICES
	if id == "gold":
		return 1.0
	if base.has(id):
		return base[id]
	if BLUEPRINTS.has(id) and BLUEPRINTS[id].get("item", "") == id:
		var v := 0.0
		for k in BLUEPRINTS[id].cost:
			v += float(base.get(k, 1.0)) * BLUEPRINTS[id].cost[k]
		return v
	return 1.0


## Die vier Elemente: Opfer am Altar geben je nach Gegenstand Feuer, Wasser, Luft und Erde
## (pro Spieler). Damit bezahlt man Forschungen: jede Forschungsrichtung braucht ihr Element.
const ELEMENTS := ["fire", "water", "air", "earth"]
const ELEMENT_NAMES := {"fire": "Fire", "water": "Water", "air": "Air", "earth": "Earth"}
const ELEMENT_COLORS := {"fire": Color(1.0, 0.5, 0.2), "water": Color(0.45, 0.7, 1.0), "air": Color(0.85, 0.95, 0.95), "earth": Color(0.7, 0.55, 0.3)}
## Woraus ein Gegenstand "besteht": Wortteile der Kennung -> Element (unsichtbar, nur am Altar nach dem ersten Opfer zu sehen)
const ELEMENT_HINTS := {
	"fire": ["coal", "torch", "pitch", "fire", "bread", "baked", "cooked", "bar", "nail", "brick", "forge", "soup", "chief", "sword", "helmet", "armor"],
	"water": ["fish", "water", "bucket", "mushroom", "soup", "carrot", "potato", "wheat", "seed", "sapling", "frost", "meat", "berry"],
	"air": ["feather", "arrow", "bow", "arcane", "wand", "ring", "string", "seed", "ballista", "bolt"],
	"earth": ["stone", "pebble", "ore", "dirt", "iron", "copper", "silver", "wood", "plank", "stick", "block", "axe", "pickaxe", "shovel", "hoe",
		"helmet", "armor", "legs", "boots", "vest", "sword", "ball", "hide", "meat", "potato", "carrot", "sapling"],
}
## Forschungsrichtung -> Element, mit dem sie bezahlt wird
const RESEARCH_ELEMENT := {"Weapons": "fire", "Tool": "fire", "Armor": "earth", "Defense": "earth",
	"Camp & Living": "water", "Production Buildings": "water", "Ammunition": "air", "Cult": "air"}
var elements := {"fire": 0, "water": 0, "air": 0, "earth": 0}
var sacrificed := {}   # id -> true: schon einmal geopfert (dann zeigt der Altar seine Elemente)


## Elemente von n Stück: zusammen etwa ihr Goldwert (mindestens 1), aufgeteilt nach den Wortteilen der Kennung.
func item_elements(id: String, n := 1) -> Dictionary:
	var w := {}
	var sum := 0.0
	for e in ELEMENTS:
		var k := 0.0
		for h in ELEMENT_HINTS[e]:
			if h in id:
				k += 1.0
		w[e] = k
		sum += k
	if sum <= 0.0:
		w["earth"] = 1.0
		sum = 1.0
	var total := maxi(1, roundi(item_value(id) * n * (1.5 if magic_research.has("sacrifice") else 1.0)))   # Opferkunst: +50 %
	var out := {}
	var given := 0
	for e in ELEMENTS:
		out[e] = int(floor(total * w[e] / sum))
		given += out[e]
	var order := ELEMENTS.duplicate()
	order.sort_custom(func(a, b): return w[a] > w[b])
	var i := 0
	while given < total:   # Rest an die stärksten Elemente
		out[order[i % order.size()]] += 1
		given += 1
		i += 1
	return out


func elements_text(el: Dictionary, skip_zero := true) -> String:
	var parts := []
	for e in ELEMENTS:
		if int(el.get(e, 0)) > 0 or not skip_zero:
			parts.append("%d %s" % [int(el.get(e, 0)), ELEMENT_NAMES[e]])
	return ", ".join(parts)


func research_element(id: String) -> String:
	for cat in RESEARCH_TREE:
		if id in RESEARCH_TREE[cat]:
			return RESEARCH_ELEMENT.get(cat, "earth")
	return "earth"


## Opfert n Stück; gibt die erhaltenen Elemente zurück (leer, wenn nichts geopfert wurde).
func sacrifice(id: String, n: int) -> Dictionary:
	n = mini(n, count(id))
	if n <= 0:
		return {}
	var got := item_elements(id, n)
	for e in ELEMENTS:
		elements[e] = int(elements[e]) + int(got[e])
	remove_items({id: n})
	sacrificed[id] = true
	return got


## Zahlt mit dem Element der Forschungsrichtung, was für diese Forschung noch fehlt (1 Punkt = 1 Gold Wert).
func pay_research_points(id: String) -> int:
	var el := research_element(id)
	var have := int(elements[el])
	var spent := 0
	var owed := research_owed(id)
	for k in owed:
		var v := maxf(item_value(k), 0.1)
		var n := mini(int(owed[k]), int(floor((have - spent) / v)))
		if n > 0:
			spent += ceili(n * v)
			add_research_paid(id, k, n, true)
	elements[el] = have - spent
	return spent


func has_research(id: String) -> bool:
	return research.has(id)


## Erforscht – oder alle Baupläne der Forschung schon anders gefunden?
func research_known(id: String) -> bool:
	if research.has(id):
		return true
	var bps: Array = RESEARCH[id].get("blueprint", [])
	return not bps.is_empty() and bps.all(func(b): return b in blueprints)


## Kann man das bezahlen? (Gold zählt mit)
func can_pay(cost: Dictionary) -> bool:
	for id in cost:
		if (money if id == "gold" else count(id)) < cost[id]:
			return false
	return true


func research_cost_text(cost: Dictionary) -> String:
	var bits := []
	for id in cost:
		var have: int = money if id == "gold" else count(id)
		bits.append("%s %d/%d" % ["Gold" if id == "gold" else item_name(id), mini(have, cost[id]), cost[id]])
	return ", ".join(PackedStringArray(bits))


# ------------------------------------------------------------ Spielregeln (beim Erstellen eines Spiels gewählt)
## Jede Regel: Anzeigename, Erklärung und wählbare Stufen [Name, Faktor]. Gespeichert mit der Welt,
## Mitspieler bekommen sie vom Host mit der Welt.
const RULE_DEFS := [
	{"key": "tempo", "tab": "game", "name": "Game Speed", "desc": "How fast days and nights pass",
		"opts": [["Leisurely", 0.6], ["Normal", 1.0], ["Brisk", 1.4], ["Rapid", 2.0]]},
	{"key": "intro", "tab": "game", "name": "Tutorial", "desc": "The torn book and the first three stages of the fire teach the basics. Off: you know the whole book, own a hand axe and gain experience from the start",
		"opts": [["Off", 0.0], ["On", 1.0]]},
	{"key": "count", "tab": "foes", "name": "Enemy Count", "desc": "How many enemies each wave brings",
		"opts": [["Few", 0.6], ["Fewer", 0.8], ["Normal", 0.9], ["Advanced", 1.0], ["More", 1.25], ["Hordes", 1.6], ["Hosts", 2.0]]},
	{"key": "hp", "tab": "foes", "name": "Enemy Health", "desc": "How much the enemies can take",
		"opts": [["Fragile", 0.6], ["Soft", 0.8], ["Normal", 0.9], ["Advanced", 1.0], ["Tough", 1.3], ["Armored", 1.6], ["Unyielding", 2.0]]},
	{"key": "dmg", "tab": "foes", "name": "Enemy Damage", "desc": "How hard the enemies hit",
		"opts": [["Gentle", 0.5], ["Mild", 0.75], ["Normal", 0.88], ["Advanced", 1.0], ["Hard", 1.3], ["Brutal", 1.6], ["Deadly", 2.0]]},
	{"key": "roam", "tab": "foes", "name": "Stragglers", "desc": "Enemies that appear at night between the waves",
		"opts": [["None", 0.0], ["Few", 0.5], ["Normal", 0.75], ["Advanced", 1.0], ["Many", 1.6]]},
	{"key": "gold", "tab": "game", "name": "Rewards", "desc": "Gold for kills, waves and raids",
		"opts": [["Meager", 0.6], ["Scarce", 0.8], ["Advanced", 1.0], ["Normal", 1.15], ["Rich", 1.3], ["Lavish", 1.7]]},
	{"key": "grow", "tab": "life", "name": "Plant Growth", "desc": "How fast crops and saplings ripen",
		"opts": [["Very slow", 0.5], ["Normal", 1.0], ["Faster", 2.0], ["Fast", 4.0]]},
	{"key": "death", "tab": "game", "name": "On Death", "desc": "What happens to your inventory when you die (equipped armor and rings stay)",
		"opts": [["Keep inventory", 0.0], ["Drop inventory", 1.0], ["Lose inventory", 2.0]]},
	{"key": "map", "tab": "game", "name": "Map", "desc": "Hidden: the world is revealed as you explore. Revealed: the whole map including camps and castles is visible from the start",
		"opts": [["Hidden", 1.0], ["Revealed", 0.0]]},
	{"key": "tax", "tab": "game", "name": "Royal Taxes", "desc": "From the stage Village on, a distant king demands gold and goods every few days. Whoever refuses meets his soldiers",
		"opts": [["Off", 0.0], ["Light", 0.6], ["Normal", 0.8], ["Advanced", 1.0], ["Heavy", 1.4]]},
	{"key": "speed", "tab": "foes", "name": "Enemy Speed", "desc": "How fast the enemies move",
		"opts": [["Slow", 0.8], ["Normal", 1.0], ["Fast", 1.15], ["Rushing", 1.3]]},
	{"key": "boss", "tab": "foes", "name": "Boss Strength", "desc": "Health and damage of chieftains and other bosses, on top of the values above",
		"opts": [["Weak", 0.6], ["Weaker", 0.8], ["Normal", 1.0], ["Strong", 1.3], ["Mighty", 1.6]]},
	{"key": "rv_often", "tab": "rivals", "name": "Aggression: how often", "desc": "Days between two attacks of the same king. They never attack during a night wave",
		"opts": [["Never", 0.0], ["Rarely (5 days)", 0.6], ["Normal (4 days)", 0.75], ["Advanced (3 days)", 1.0], ["Often (2 days)", 1.5], ["Constantly (daily)", 3.0]]},
	{"key": "rv_size", "tab": "rivals", "name": "Aggression: how many", "desc": "Warriors per attack (Advanced: 13 on day 5, one more each day). Killing the workers of a king brings an even bigger revenge",
		"opts": [["Few (max. 12)", 0.5], ["Normal (max. 18)", 0.75], ["Advanced (max. 24)", 1.0], ["Many (max. 36)", 1.5], ["Army (max. 48)", 2.0]]},
	{"key": "rv_grow", "tab": "rivals", "name": "Building Speed", "desc": "How fast the rival villages grow compared with your own camp",
		"opts": [["Slow", 0.6], ["Slower", 0.8], ["Normal", 0.9], ["Like you", 1.0], ["Faster", 1.25], ["Fast", 1.5]]},
	{"key": "rv_hp", "tab": "rivals", "name": "Warrior Health", "desc": "How much the people of the rival kings can take",
		"opts": [["Fragile", 0.6], ["Soft", 0.8], ["Normal", 0.9], ["Advanced", 1.0], ["Tough", 1.3], ["Armored", 1.6]]},
	{"key": "rv_dmg", "tab": "rivals", "name": "Warrior Damage", "desc": "How hard the warriors of the rival kings hit",
		"opts": [["Gentle", 0.5], ["Mild", 0.75], ["Normal", 0.88], ["Advanced", 1.0], ["Hard", 1.3], ["Brutal", 1.6]]},
	{"key": "xp", "tab": "game", "name": "Experience", "desc": "How fast you gain levels",
		"opts": [["Slow", 0.6], ["Normal", 1.0], ["Faster", 1.5], ["Fast", 2.5]]},
	{"key": "hunger", "tab": "life", "name": "Hunger and Thirst", "desc": "How fast you get hungry and thirsty",
		"opts": [["Slow", 0.5], ["Slower", 0.75], ["Normal", 0.88], ["Advanced", 1.0], ["Faster", 1.25], ["Fast", 1.6]]},
	{"key": "cold", "tab": "life", "name": "Cold and Heat", "desc": "Damage from freezing and overheating",
		"opts": [["Off", 0.0], ["Mild", 0.5], ["Normal", 0.75], ["Advanced", 1.0], ["Harsh", 1.5]]},
]
## Reiter im Fenster der Spielregeln (rules_panel.gd): [Kennung, Name].
const RULE_TABS := [["foes", "Enemies"], ["rivals", "AI Rivals"], ["game", "Game"], ["life", "Survival"]]
## Schwierigkeitsstufen setzen mehrere Regeln auf einmal (Spieltempo, Pflanzen, Erfahrung und "Beim Tod" bleiben, wie sie sind).
const DIFFICULTIES := [
	["Easy", {"count": 0.8, "hp": 0.8, "dmg": 0.75, "roam": 0.5, "gold": 1.3, "map": 0.0, "speed": 1.0, "boss": 1.0,   # leicht: Karte aufgedeckt
		"rv_often": 0.6, "rv_size": 0.5, "rv_grow": 0.8, "rv_hp": 0.8, "rv_dmg": 0.75, "hunger": 0.75, "cold": 0.5, "tax": 0.6}],
	["Normal", {"count": 0.9, "hp": 0.9, "dmg": 0.88, "roam": 0.75, "gold": 1.15, "map": 1.0, "speed": 1.0, "boss": 1.0,   # Mitte zwischen leicht und dem früheren Normal
		"rv_often": 0.75, "rv_size": 0.75, "rv_grow": 0.9, "rv_hp": 0.9, "rv_dmg": 0.88, "hunger": 0.88, "cold": 0.75, "tax": 0.8}],
	["Advanced", {"count": 1.0, "hp": 1.0, "dmg": 1.0, "roam": 1.0, "gold": 1.0, "map": 1.0, "speed": 1.0, "boss": 1.0,
		"rv_often": 1.0, "rv_size": 1.0, "rv_grow": 1.0, "rv_hp": 1.0, "rv_dmg": 1.0, "hunger": 1.0, "cold": 1.0, "tax": 1.0}],
	["Hard", {"count": 1.25, "hp": 1.3, "dmg": 1.3, "roam": 1.6, "gold": 0.8, "map": 1.0, "speed": 1.0, "boss": 1.0,
		"rv_often": 1.5, "rv_size": 1.5, "rv_grow": 1.25, "rv_hp": 1.3, "rv_dmg": 1.3, "hunger": 1.25, "cold": 1.5, "tax": 1.4}],
	["Nightmare", {"count": 1.6, "hp": 1.6, "dmg": 1.6, "roam": 1.6, "gold": 0.6, "map": 1.0, "speed": 1.0, "boss": 1.0,
		"rv_often": 3.0, "rv_size": 2.0, "rv_grow": 1.5, "rv_hp": 1.6, "rv_dmg": 1.6, "hunger": 1.6, "cold": 1.5, "tax": 1.4}],
]
const DIFFICULTIES_HIDDEN := ["Nightmare"]   # nicht zur Wahl (alte Welten damit laufen weiter)
const DIFFICULTY_TEXT := {
	"Easy": "Easy – weaker enemies, small and rare attacks, the whole map is visible",
	"Normal": "Normal – a fair challenge: the waves grow steadily, mistakes are forgiven",
	"Advanced": "Advanced – hard work, but it can be won: every wave needs good defenses",
	"Hard": "Hard – more and tougher enemies, the rival kings attack often and with many warriors",
}
var rules := default_rules()


static func default_rules() -> Dictionary:
	var r := {}
	for d in RULE_DEFS:
		r[d.key] = 1.0
	return r


## Regeln für eine neue Welt: Stufe Normal.
static func new_rules() -> Dictionary:
	var r := default_rules()
	r.merge(DIFFICULTIES[1][1], true)
	return r


## Faktor einer Regel (1.0 = Fortgeschritten).
func rule(key: String) -> float:
	return float(rules.get(key, 1.0))


## Regeln aus einem Spielstand. Ältere Stände kennen die neuen Regler nicht: die kommen dann von ihrer Schwierigkeitsstufe.
func rules_from_save(saved: Dictionary) -> Dictionary:
	var r := default_rules()
	r.merge(saved, true)
	if not saved.is_empty() and not saved.has("rv_size"):
		for d in DIFFICULTIES:
			if ["count", "hp", "dmg", "roam", "gold", "map"].all(func(k): return is_equal_approx(float(r[k]), d[1][k])):
				r.merge(d[1], true)
	return r


## Name der Schwierigkeit, wenn die Regeln genau einer Stufe entsprechen, sonst "Eigene".
func difficulty_name(r: Dictionary = rules) -> String:
	for d in DIFFICULTIES:
		var same := true
		for k in d[1]:
			if not is_equal_approx(float(r.get(k, 1.0)), d[1][k]):
				same = false
		if same:
			return d[0]
	return "Custom"


const PLANT_SPEED := 0.2   # alle Pflanzen (Feldfrüchte, Setzlinge) wachsen nur 0.2-mal so schnell
var growth_mult := 1.0   # Wetter: bei Regen wachsen Pflanzen schneller
var hunger := 100.0   # 100 = satt, 0 = verhungert (kostet Leben)
var body_temp := 37.0   # Körpertemperatur (°C): unter 35 kostet es Leben
var felt_temp := 15.0   # gefühlte Temperatur samt Kleidung (Anzeige)
var save_path := "user://save.dat"   # Tests nutzen eine eigene Datei
var again := false          # nach einer Niederlage: Hauptmenü öffnet gleich die Auswahl für die neue Welt
var load_pending := false   # Hauptmenü "Spiel fortsetzen": die Welt lädt den Spielstand
var load_path := ""         # welcher Spielstand geladen wird ("" = save_path)
var load_data := {}         # Mehrspieler: Welt-Paket vom Host (statt aus einer Datei)
## Drei Speicherplätze zum Selbstspeichern und einer für das automatische Speichern am Morgen.
const SAVE_SLOTS := ["user://save.dat", "user://save2.dat", "user://save3.dat"]
const AUTO_SAVE := "user://autosave.dat"
var thirst := 100.0   # 100 = getrunken, 0 = verdurstet (kostet Leben)

## Talente des Spielers. Früher: Leveln durch Tun. Jetzt: alles Tun gibt Erfahrung (XP) für EINE Stufe,
## jede Stufe bringt einen Talentpunkt; die Punkte verteilt man im Buch des Wissens (Taste K) auf die Talente.
const SKILLS := {
	"wood": {"name": "Woodcutting", "info": "fell trees faster, more wood"},
	"mining": {"name": "Mining", "info": "mine stone faster, more ore"},
	"digging": {"name": "Digging", "info": "dig faster, find seeds more often"},
	"farming": {"name": "Agriculture", "info": "bigger harvest"},
	"fishing": {"name": "Fishing", "info": "fish bite faster"},
	"cooking": {"name": "Cooking", "info": "sometimes an extra portion"},
	"combat": {"name": "Melee", "info": "more damage with sword and tools"},
	"archery": {"name": "Archery", "info": "more damage with the bow"},
	"endurance": {"name": "Stamina", "info": "sprinting costs less, stamina comes back faster"},
	"vitality": {"name": "Vitality", "info": "you heal faster"},
	"crafting": {"name": "Crafting", "info": "tools and weapons wear out slower"},
	# Magie (eigener Reiter im Buch, erst ab MAGIC_LEVEL)
	"arcane": {"name": "Arcane Magic", "info": "arcane missiles hit harder and seek their target better"},
	"mana": {"name": "Mana Flow", "info": "more mana, mana comes back faster"},
	"pyromancy": {"name": "Fire Magic", "info": "fireballs explode bigger and set things on fire"},
	"cryomancy": {"name": "Frost Magic", "info": "frost shards freeze enemies longer"},
}
const MAGIC := ["arcane", "mana", "pyromancy", "cryomancy"]
const MAGIC_LEVEL := 10   # vorher 15
const MAGIC_WANDS := {"pyromancy": "wand_fire", "cryomancy": "wand_frost"}   # Arkanstab: Einstieg, ohne Talent
## Zauber je Stab: Mana, Abklingzeit, Schaden, Talent
const SPELLS := {"wand_arcane": {"mana": 8.0, "cd": 0.45, "dmg": 9.0, "talent": "arcane"},
	"wand_fire": {"mana": 22.0, "cd": 1.1, "dmg": 16.0, "talent": "pyromancy"},
	"wand_frost": {"mana": 14.0, "cd": 0.7, "dmg": 7.0, "talent": "cryomancy"}}
var mana := 60.0
## Stäbe: Grundschaden und Güte (Stufe). Bessere Stäbe können mehr Zauber wirken.
const WAND_TIER := {"wand_arcane": 1, "wand_fire": 2, "wand_frost": 3}
const WAND_DMG := {"wand_arcane": 5.0, "wand_fire": 8.0, "wand_frost": 11.0}
## Zauber (Taste R mit Stab in der Hand wechselt): Zusatzschaden obendrauf und eine eigene Wirkung.
## talent/need: welches Magietalent mit welchem Rang; tier: Mindest-Güte des Stabs.
## node: Talentbaum-Wirkung, die den Zauber freischaltet ("" = von Anfang an); tier: Mindest-Güte des Stabs; elem: Elementarzauber.
const SPELL_DEFS := {
	"primitive": {"name": "Primitive Shot", "mana": 5.0, "cd": 0.4, "bonus": 2.0, "node": "", "tier": 1, "speed": 30.0, "fx": "flies straight", "short": "straight shot"},
	"arcane": {"name": "Seeking Shot", "mana": 8.0, "cd": 0.45, "bonus": 4.0, "node": "spell_seek", "tier": 1, "speed": 26.0, "fx": "seeks its target", "short": "seeks its target"},
	"poison": {"name": "Poison Bomb", "mana": 12.0, "cd": 0.6, "bonus": 2.0, "node": "spell_poison", "tier": 1, "speed": 24.0, "elem": true, "fx": "poison cloud: 3 damage per second, 5 s", "short": "poison cloud 3/s"},
	"fire": {"name": "Fireball", "mana": 22.0, "cd": 1.1, "bonus": 8.0, "node": "spell_fire", "tier": 2, "speed": 18.0, "elem": true, "fx": "explodes and sets on fire", "short": "explosion, burning"},
	"lightning": {"name": "Lightning Shot", "mana": 16.0, "cd": 0.7, "bonus": 6.0, "node": "spell_lightning", "tier": 3, "speed": 46.0, "elem": true, "fx": "fast lightning, sometimes jumps further", "short": "lightning, chain"},
	"frost": {"name": "Frost Shard", "mana": 14.0, "cd": 0.7, "bonus": 2.0, "node": "spell_frost", "tier": 3, "speed": 32.0, "elem": true, "fx": "freezes (enemies only crawl)", "short": "freezes"},
}
const SPELL_ORDER := ["primitive", "arcane", "poison", "fire", "lightning", "frost"]
var spell_pick := "primitive"

## Magie-Forschung (Reiter Magie im Buch): sofort gegen Gold und Elemente, ab dem zweiten Knoten am gebauten Magietisch.
const MAGIC_RESEARCH := {
	# Magietisch entfernt (Grafik steckt jetzt im Opferaltar, dort wird Magie erforscht):
	# "magic_table": {"name": "Magietisch", "desc": "Bauplan Magietisch – an ihm erforschst du alles Weitere der Magie.", "cost": {"gold": 60, "air": 20}, "req": []},
	# Giftzauber ausgeblendet: Zauber gibt es jetzt im Talentbaum
	"mana_flow": {"hidden": true, "name": "Mana Flow", "desc": "Your mana slowly refills by itself – without this research only at the sacrificial altar.", "cost": {"gold": 50, "water": 15}, "req": []},
	"spell_poison": {"hidden": true, "name": "Poison Spell", "desc": "Spell Poison Missile: poisons, 3 damage per second for 5 s (plus Arcane Magic rank 3).", "cost": {"gold": 80, "water": 30}, "req": []},
	"spell_power": {"name": "Spell Amplification", "desc": "The bonus damage of all spells rises by 30 %.", "cost": {"gold": 120, "fire": 40}, "req": []},
	"sacrifice": {"name": "Art of Sacrifice", "desc": "Sacrifices at the altar yield 50 % more elements.", "cost": {"gold": 100, "earth": 30}, "req": []},
	"wand_fire": {"name": "Copper Staff", "desc": "Blueprint Copper Staff: grade 2, base damage 6.4 – all spells hit harder, Fireball needs at least this staff.", "cost": {"gold": 150, "fire": 50}, "req": ["spell_power"]},
	"wand_frost": {"name": "Opal Staff", "desc": "Blueprint Opal Staff: grade 3, base damage 8.8 – Lightning Shot and Frost Shard need it.", "cost": {"gold": 220, "earth": 60, "water": 30}, "req": ["wand_fire"]},
	"spell_master": {"name": "Master Spells", "desc": "All spells use 25 % less staff charge and hit 20 % harder.", "cost": {"gold": 300, "fire": 40, "water": 40, "air": 40, "earth": 40}, "req": ["wand_frost"]},
}
const MAGIC_RESEARCH_BP := {"wand_fire": "wand_fire", "wand_frost": "wand_frost"}
var magic_research := {}   # id -> true


## Am Altar erforscht – oder den Stab schon am Forschungstisch gelernt?
func magic_known(id: String) -> bool:
	return magic_research.has(id) or MAGIC_RESEARCH_BP.get(id, "") in blueprints


## Warum diese Magie-Forschung (noch) nicht geht; "" = geht.
func magic_research_lock(id: String) -> String:
	if magic_known(id):
		return "already researched"
	for r in MAGIC_RESEARCH[id].req:
		if not magic_known(r):
			return "needs first: " + MAGIC_RESEARCH[r].name
	if Net.world() and not Net.world().has_structure("altar"):
		return "needs a built sacrificial altar"
	var miss := []
	for k in MAGIC_RESEARCH[id].cost:
		var c: int = MAGIC_RESEARCH[id].cost[k]
		if (money if k == "gold" else int(elements.get(k, 0))) < c:
			miss.append("%d %s" % [c, "Gold" if k == "gold" else ELEMENT_NAMES[k]])
	return "" if miss.is_empty() else "missing " + ", ".join(miss)


func magic_research_cost_text(id: String) -> String:
	var parts := []
	for k in MAGIC_RESEARCH[id].cost:
		parts.append("%d %s" % [MAGIC_RESEARCH[id].cost[k], "Gold" if k == "gold" else ELEMENT_NAMES[k]])
	return ", ".join(parts)


func learn_magic_research(id: String, free := false) -> bool:
	if not free and magic_research_lock(id) != "":
		return false
	if not free:
		for k in MAGIC_RESEARCH[id].cost:
			if k == "gold":
				add_money(-int(MAGIC_RESEARCH[id].cost[k]))
			else:
				elements[k] = int(elements[k]) - int(MAGIC_RESEARCH[id].cost[k])
	magic_research[id] = true
	if MAGIC_RESEARCH_BP.has(id):
		unlock_blueprint(MAGIC_RESEARCH_BP[id])
	if not free:
		announce("Magic researched: %s" % MAGIC_RESEARCH[id].name)
		Sfx.ui("levelup", -8.0)
	return true


## Zauberverstärkung und Meisterzauber.
func spell_mana(sid: String) -> float:
	return SPELL_DEFS[sid].mana * (0.75 if magic_research.has("spell_master") else 1.0)


## Warum dieser Zauber mit diesem Stab (noch) nicht geht; "" = geht.
func spell_lock(sid: String, wand: String) -> String:
	var d: Dictionary = SPELL_DEFS[sid]
	if d.node != "" and ts(d.node) <= 0.0:
		return "learn in the talent tree first: %s" % d.name
	if int(WAND_TIER.get(wand, 0)) < d.tier:
		return "needs a better staff (%s)" % item_name(WAND_TIER.find_key(d.tier))
	return ""


func spell_damage(sid: String, wand: String) -> float:
	var d: Dictionary = SPELL_DEFS[sid]
	var bonus: float = d.bonus * (1.0 + (ts("prim_dmg") if sid == "primitive" else 0.0)) * (1.3 if magic_research.has("spell_power") else 1.0)
	return (WAND_DMG.get(wand, 5.0) + bonus) * (1.2 if magic_research.has("spell_master") else 1.0) * (1.0 + (ts("elem_dmg") if d.get("elem", false) else 0.0)) * MAGIC_NERF


const MAGIC_NERF := 0.8   # alle Zauber (Stäbe) 20 % schwächer


## Magietalente kosten statt Talentpunkten Gold und das Element ihrer Schule (steigt mit dem Rang).
const MAGIC_TALENT_ELEMENT := {"arcane": "air", "mana": "water", "pyromancy": "fire", "cryomancy": "earth"}


func magic_talent_cost(id: String) -> Dictionary:
	var r := int(talents.get(id, 0)) + 1
	return {"gold": 15 * r, MAGIC_TALENT_ELEMENT[id]: 8 * r}


func magic_cost_lock(id: String) -> String:
	var c := magic_talent_cost(id)
	var miss := []
	if money < int(c.gold):
		miss.append("%d gold" % c.gold)
	for e in c:
		if e != "gold" and int(elements.get(e, 0)) < int(c[e]):
			miss.append("%d %s" % [c[e], ELEMENT_NAMES[e]])
	return "" if miss.is_empty() else "missing " + ", ".join(miss)


func magic_unlocked() -> bool:
	return level >= magic_level()


## Ab dieser Stufe öffnet sich die Magie (Magier: viel früher).
const MAGE_MAGIC_LEVEL := 7   # vorher 5
func magic_level() -> int:
	return MAGE_MAGIC_LEVEL if player_class == "magier" else MAGIC_LEVEL


## Stufe, ab der ein Talent lernbar ist (Magietalente beim Magier um denselben Abstand früher).
func talent_lv(id: String) -> int:
	var lv: int = TALENT_TREE.get(id, {"lv": 1}).lv
	return lv - (MAGIC_LEVEL - magic_level()) if id in MAGIC else lv


func mana_max() -> float:
	return 60.0 * (1.0 + ts("mana_max")) * (1.4 if player_class == "magier" else 1.0)


func mana_regen() -> float:
	if not magic_research.has("mana_flow"):
		return 0.0   # Mana kommt erst mit der Forschung Manafluss von selbst wieder (sonst am Opferaltar)
	return 1.2 * (1.0 + ts("mana_regen")) * (1.3 if player_class == "magier" else 1.0)
const TALENT_MAX := 10   # Ränge je Talent
## Talentbaum (von unten nach oben): ab welcher Stufe, und welches Talent vorher mindestens Rang 1 haben muss.
## Drei Äste aus dem Handwerk: Rohstoffe (links), Körper & Kampf (Mitte), Versorgung & Jagd (rechts).
const TALENT_TREE := {
	"crafting": {"lv": 1, "req": []},
	# je Ebene 2–3 Stufen später: erst ein paar Punkte verteilen, dann öffnet sich die nächste
	"wood": {"lv": 3, "req": ["crafting"]}, "mining": {"lv": 5, "req": ["wood"]}, "digging": {"lv": 8, "req": ["mining"]},
	"vitality": {"lv": 3, "req": ["crafting"]}, "cooking": {"lv": 5, "req": ["vitality"]}, "endurance": {"lv": 8, "req": ["cooking"]}, "combat": {"lv": 11, "req": ["endurance"]},
	"farming": {"lv": 3, "req": ["crafting"]}, "fishing": {"lv": 5, "req": ["farming"]}, "archery": {"lv": 8, "req": ["fishing"]},
	"arcane": {"lv": MAGIC_LEVEL, "req": []}, "mana": {"lv": MAGIC_LEVEL + 1, "req": ["arcane"]},
	"pyromancy": {"lv": MAGIC_LEVEL + 2, "req": ["arcane"]}, "cryomancy": {"lv": MAGIC_LEVEL + 2, "req": ["arcane"]},
}
## Forschungen: Mindeststufe und was vorher erforscht sein muss (Holz/Stein -> Kupfer -> Eisen -> Kriegskunst).
const RESEARCH_REQ := {
	"watchtowers": {"lv": 2, "req": []}, "crossbow_towers": {"lv": 4, "req": []}, "pitch_noses": {"lv": 4, "req": []}, "catapults": {"lv": 6, "req": []}, "cannons": {"lv": 9, "req": []},
	"smithy": {"lv": 2, "req": []}, "horses": {"lv": 3, "req": []},
	"arrow_workshop": {"lv": 2, "req": []}, "fire_arrows": {"lv": 3, "req": ["arrow_workshop"]}, "copper": {"lv": 3, "req": []},
	"iron_tools": {"lv": 4, "req": []}, "tools": {"lv": 5, "req": ["iron_tools"]}, "whetstone": {"lv": 6, "req": ["tools"]},
	"iron_weapons": {"lv": 6, "req": ["iron_tools"]}, "iron_armor": {"lv": 7, "req": ["copper", "iron_tools"]}, "warcraft": {"lv": 10, "req": ["iron_weapons", "iron_armor"]},
	"farming": {"lv": 2, "req": []}, "medicine": {"lv": 4, "req": ["farming"]}, "scouting": {"lv": 5, "req": ["medicine"]},
	"sawmill": {"lv": 3, "req": []}, "stonemason": {"lv": 5, "req": ["sawmill"]}, "fortification": {"lv": 6, "req": ["stonemason"]}, "masonry": {"lv": 8, "req": ["fortification"]},
	"altar": {"lv": 4, "req": []},
	"staff_hazel": {"lv": 4, "req": []}, "staff_copper": {"lv": 8, "req": ["staff_hazel"]}, "staff_opal": {"lv": 12, "req": ["staff_copper"]},
	"beams": {"lv": 4, "req": ["sawmill"]}, "railings": {"lv": 4, "req": ["beams"]}, "stairways": {"lv": 5, "req": ["beams"]}, "stone_piles": {"lv": 8, "req": ["hoardings"]}, "brackets": {"lv": 6, "req": ["beams"]}, "wall_steps": {"lv": 6, "req": ["stonemason"]},
	"hoardings": {"lv": 8, "req": ["brackets"]}, "rope_bridges": {"lv": 9, "req": ["hoardings"]}, "round_tower": {"lv": 14, "req": ["masonry", "wall_steps"]},
	"hardened_wood": {"lv": 3, "req": []}, "sharp_bolts": {"lv": 6, "req": ["hardened_wood"]},
}


## Warum ein Talent (noch) nicht geht; "" = lernbar (sofern Punkte da sind).
func talent_lock(id: String) -> String:
	var t: Dictionary = TALENT_TREE.get(id, {"lv": 1, "req": []})
	if level < talent_lv(id):
		return "from level %d" % talent_lv(id)
	for r in t.req:
		if int(talents.get(r, 0)) < 1:
			return "learn %s first" % SKILLS[r].name
	return ""


## Warum eine Forschung (noch) nicht geht; "" = möglich.
func research_lock(id: String) -> String:
	var t: Dictionary = RESEARCH_REQ.get(id, {"lv": 1, "req": []})
	if level < t.lv:
		return "from level %d" % t.lv
	for r in t.req:
		if not research_known(r):
			return "research %s first" % RESEARCH[r].name
	return ""
var level := 1
var xp := 0.0             # Erfahrung auf dem Weg zur nächsten Stufe
var talent_points := 0    # noch nicht verteilte Punkte
var talents := {}         # Talent -> Rang (0..TALENT_MAX)
signal level_up(level: int)
signal xp_gained(amount: float)   # für die aufsteigenden +XP-Zahlen


const MAX_LEVEL := 100


func xp_need(lv: int) -> float:
	return 40.0 + lv * 25.0


## Talentpunkt ausgeben. Gibt false zurück, wenn es nicht geht.
func learn_talent(id: String) -> bool:
	if int(talents.get(id, 0)) >= TALENT_MAX or talent_lock(id) != "":
		return false
	if id in MAGIC:   # Magie: Gold + Element statt Talentpunkt
		if magic_cost_lock(id) != "":
			return false
		var c := magic_talent_cost(id)
		add_money(-int(c.gold))
		for e in c:
			if e != "gold":
				elements[e] = int(elements[e]) - int(c[e])
	elif talent_points <= 0:
		return false
	else:
		talent_points -= 1
	talents[id] = int(talents.get(id, 0)) + 1
	# Stab-Baupläne gibt es jetzt über die Magie-Forschung (MAGIC_RESEARCH), nicht mehr über das Talent
	skill_up.emit(id, talents[id])
	Sfx.ui("levelup", -8.0)
	return true

# ------------------------------------------------------------ Neuer Talentbaum (scripts/skill_tree_data.gd, Fenster: scripts/skill_tree.gd)
const TreeData := preload("res://scripts/skill_tree_data.gd")
const USE_TREE := true   # false = altes Talentsystem (11 Talente mit je 10 Rängen)
var tree := {}           # gelernte Knoten: id -> true
var tree_nodes := {}     # alle Knoten (einmal gebaut)
var _tstat := {}         # Summe je Wirkung (Zwischenspeicher)
signal tree_changed


func tree_data() -> Dictionary:
	if tree_nodes.is_empty():
		tree_nodes = TreeData.build()
	return tree_nodes


## Summe einer Wirkung aus allen gelernten Knoten (0.04 = 4 %).
func ts(stat: String) -> float:
	if _tstat.is_empty() and not tree.is_empty():
		_tstat["_"] = 0.0
		var nd := tree_data()
		for id in tree:
			if nd.has(id) and nd[id].stat != "":
				_tstat[nd[id].stat] = float(_tstat.get(nd[id].stat, 0.0)) + float(nd[id].val)
				for x in nd[id].get("extra", []):   # special end nodes: mixed bonuses
					_tstat[x[0]] = float(_tstat.get(x[0], 0.0)) + float(x[1])
	return float(_tstat.get(stat, 0.0))


const NPC_RENAME := {"Junge": "Boy", "Alter Mann": "Old Man", "Gelehrter": "Scholar"}


## Easy mode: the whole talent tree is visible (otherwise only the next steps).
func easy_mode() -> bool:
	return ["count", "hp", "dmg"].all(func(k): return rule(k) <= DIFFICULTIES[0][1][k] + 0.001)   # auch wenn andere Regler verstellt sind


## Maximum health (talent tree: a few percent more).
func hp_max() -> float:
	return 100.0 * (1.0 + ts("hp_max")) * cls("hp")


func tree_has(id: String) -> bool:
	return id == "start" or tree.has(id)


## Stab-Knoten, dessen Bauplan schon bekannt ist (Forschungstisch, alter Spielstand, Magier): kostet nichts mehr.
func _staff_known(n: Dictionary) -> bool:
	return TreeData.STAFFS.has(n.stat) and TreeData.STAFFS[n.stat][0] in blueprints


## Kosten eines Magie-Knotens: Gold und das Element seines Astes (steigt mit jedem gelernten Magie-Knoten).
func node_magic_cost(id: String) -> Dictionary:
	var nd := tree_data()
	if TreeData.STAFFS.has(nd[id].stat):   # Stäbe: feste Preise, je Stufe das Dreifache
		var s: Array = TreeData.STAFFS[nd[id].stat]
		return {"gold": 0} if _staff_known(nd[id]) else {"gold": s[1], String(nd[id].elem): s[2]}
	var k := 0
	for t in tree:
		if nd.has(t) and nd[t].get("magic", false) and nd[t].kind != "hub":
			k += 1
	var big := 2 if nd[id].kind == "big" else 1
	return {"gold": (8 + 2 * k) * big, String(nd[id].get("elem", "fire")): (15 + 4 * k) * big}   # Elemente deutlich teurer


## Warum ein Knoten (noch) nicht lernbar ist; "" = lernbar.
func tree_lock(id: String) -> String:
	var n: Dictionary = tree_data()[id]
	if tree_has(id):
		return "learned"
	var near := false
	for l in n.links:
		if tree_has(l):
			near = true
	if not near:
		return "not connected"
	if n.get("magic", false) and not magic_unlocked():
		return "Magic from level %d" % magic_level()
	if n.kind == "hub" and level < int(n.lv):
		return "from level %d" % n.lv
	if _node_points(n) > talent_points:
		return "no talent points – gain experience"
	if n.get("magic", false) and n.kind != "hub":
		var c := node_magic_cost(id)
		var miss := []
		for e in c:
			if (money if e == "gold" else int(elements.get(e, 0))) < int(c[e]):
				miss.append("%d %s" % [c[e], "Gold" if e == "gold" else ELEMENT_NAMES[e]])
		return "" if miss.is_empty() else "missing " + ", ".join(miss)
	return ""


## Talentpunkte eines Knotens: Werkstationen und große Knoten 1, kleine 1, kleine Magieknoten 0 (die kosten Gold und Elemente).
func _node_points(n: Dictionary) -> int:
	if n.get("magic", false) and n.kind == "small" or _staff_known(n):
		return 0
	return 1


## Was der Knoten kostet (Text).
func tree_cost_text(id: String) -> String:
	var n: Dictionary = tree_data()[id]
	if _staff_known(n):
		return "free (you already know this blueprint)"
	if n.get("magic", false) and n.kind != "hub":
		var c := node_magic_cost(id)
		var parts := ["1 talent point"] if _node_points(n) > 0 else []
		for e in c:
			parts.append("%d %s" % [c[e], "Gold" if e == "gold" else ELEMENT_NAMES[e]])
		return ", ".join(parts)
	return "1 talent point"


func learn_node(id: String) -> bool:
	if not tree_data().has(id) or tree_lock(id) != "":
		return false
	var n: Dictionary = tree_data()[id]
	if n.stat == "rod_bp":   # Talentbaum: Bauplan der feinen Angel
		unlock_blueprint("fine_rod")
	if n.stat == "xbow_bp":   # Talentbaum: Bauplan der Armbrust
		unlock_blueprint("crossbow")
	if n.get("unlock", false):   # nur der Opferaltar wird im Talentbaum freigeschaltet
		unlock_blueprint(n.station, false)
	if n.get("magic", false) and n.kind != "hub":
		var c := node_magic_cost(id)
		add_money(-int(c.gold))
		for e in c:
			if e != "gold":
				elements[e] = int(elements[e]) - int(c[e])
	talent_points -= _node_points(n)
	if TreeData.STAFFS.has(n.stat):   # erst nach dem Bezahlen: ein bekannter Bauplan kostet nichts
		unlock_blueprint(TreeData.STAFFS[n.stat][0], false)   # jeder lernt seine Stäbe selbst
	tree[id] = true
	_tstat.clear()
	tree_changed.emit()
	Sfx.ui("levelup", -8.0)
	return true


# ------------------------------------------------------------ Klassen (am Anfang gewählt, je Spieler)
const CLASSES := {
	"krieger": {"name": "Warrior", "role": "Frontline Fighter", "color": Color(0.86, 0.15, 0.15),
		"desc": "The iron backbone of every settlement: keeps wild animals and raiders away with sword and armor.",
		"perks": ["Iron Skin: armor protects 50 % more, plus 15 % less damage", "Born Fighter: 25 % more health and 25 % more melee damage", "Tireless March: sprinting costs 35 % less stamina", "Weapon Care: swords last four times as long"],
		"start": {"sword": 1, "bread": 5, "heal_potion": 2}},
	"schuetze": {"name": "Marksman", "role": "Ranged Combat & Hunting", "color": Color(0.09, 0.64, 0.29),
		"desc": "Takes out dangers from afar and crafts precise arrows.",
		"perks": ["Master of Arrows: twice as many arrows when crafting", "Eagle Eye: bow and crossbow hit 50 % harder", "Steady Hand: the bow draws 40 % faster", "Light Foot: moves 8 % faster"],
		"start": {"bow": 1, "arrow": 60, "heal_potion": 1}},
	"bauer": {"name": "Farmer", "role": "Provider & Builder", "color": Color(0.85, 0.47, 0.02),
		"desc": "Tends fields, fells timber and makes sure basket and flask stay full.",
		"perks": ["Rich Harvest: 50 % more yield from harvest, wood and stone", "Strong Arms: fells trees and breaks stone 30 % faster", "Iron Stomach: hunger and thirst half as fast", "Seeds: starts with seeds"],
		"start": {"seed_wheat": 6, "seed_potato": 4, "seed_carrot": 4, "bread": 5}},
	"gelehrter": {"name": "Scholar", "role": "Research & Knowledge", "color": Color(0.01, 0.52, 0.78),
		"desc": "Keeper of the old tomes: gains experience faster and unlocks research more cheaply.",
		"perks": ["Thirst for Knowledge: 20 % more experience", "Master of the Book: research bonus ×1.2 (fewer resources, done faster)", "2 talent points after the introduction"],
		"start": {"bread": 3}},
	"magier": {"name": "Mage", "role": "Sorcery & the Arcane", "color": Color(0.58, 0.3, 0.9),
		"desc": "Tames fire, frost and arcane forces – where others still chop wood, they already hurl spells.",
		"perks": ["Early Magic: uses a staff from the start and can recharge it from level %d (others cast from level %d)" % [MAGE_MAGIC_LEVEL, MAGIC_LEVEL], "Mana Spring: the altar charges your staffs 30 % faster", "Starts with the Hazel Staff"],
		"start": {"wand_arcane": 1, "bread": 3}},
}
var player_class := ""   # "" = noch nicht gewählt (Klassenauswahl erscheint)
var xp_unlocked := false   # Erfahrung (und die grüne Flasche) erst nach der Einleitung am Totem
const INTRO_TOTEM := 3     # so viele Aufträge des Totems (totem.gd) gehören zur Einleitung
const QUEST_VER := 4   # 4 = nur noch 5 Aufträge, Bauwerke kommen vom Forschungstisch
# früher:       # 2 = gekürzte Einleitung, 3 = Totem statt Junge und altem Mann (alte Spielstände werden umgerechnet)


func intro_stage() -> int:
	return mini(int(npc_progress.get("Totem", [0, false])[0]), INTRO_TOTEM)


func intro_done() -> bool:
	return intro_stage() >= INTRO_TOTEM


## Regel "Tutorial: aus": alles, was die Einleitung gibt, sofort (totem.gd ruft das bei jedem Spieler auf).
func skip_intro(quests: Array) -> void:
	for id in load("res://scripts/torn_book.gd").plans():
		unlock_blueprint(id, false)
	has_book = true
	for q in quests.slice(intro_stage(), INTRO_TOTEM):
		add_money(q.reward.get("gold", 0))
	npc_progress["Totem"] = [INTRO_TOTEM, false]
	set_quest("Totem", {})
	if not has_axe:
		give_axe()
	check_intro(true)
	quest_changed.emit()


## Nach jedem erledigten Auftrag: ist die Einleitung geschafft, gibt es ab jetzt Erfahrung.
func check_intro(quiet := false) -> void:
	if xp_unlocked or not intro_done():
		return
	xp_unlocked = true
	scholar_start()
	if not quiet:
		announce("Introduction complete!\nFrom now on you gain experience – the green flask shows how far it is to the next level.")
		Sfx.ui("levelup", -2.0)
## Klassenabzeichen (tools/make_class_badges.gd): über Mitspielern, am Regal, in Buch und Auswahl
const CLASS_BADGES := {"krieger": preload("res://assets/ui/class_krieger.png"), "schuetze": preload("res://assets/ui/class_schuetze.png"),
	"bauer": preload("res://assets/ui/class_bauer.png"), "gelehrter": preload("res://assets/ui/class_gelehrter.png"),
	"magier": preload("res://assets/ui/class_magier.png")}


## Klassen-Faktor für eine Wirkung (1.0 = ohne Klasse).
func cls(key: String) -> float:
	match [player_class, key]:
		["krieger", "armor"]: return 1.5
		["krieger", "sprint"]: return 0.65
		["krieger", "melee"], ["krieger", "hp"]: return 1.25
		["schuetze", "arrows"]: return 2.0
		["schuetze", "bow"]: return 1.5
		["schuetze", "draw"]: return 0.7
		["schuetze", "speed"]: return 1.08
		["bauer", "harvest"]: return 1.5
		["bauer", "needs"]: return 0.5
		["bauer", "work"]: return 1.3
		["gelehrter", "xp"]: return 1.2
		["gelehrter", "tech"]: return 1.0 / SCHOLAR_RESEARCH
	return 1.0


var scholar_paid := false   # Gelehrter: hat seine 2 Start-Talentpunkte schon


## Gelehrter: 2 Start-Talentpunkte, sobald er Erfahrung sammelt – egal ob er selbst, ein Mitspieler oder
## der Host die Einleitung geschafft hat. Nur einmal.
func scholar_start() -> void:
	if player_class == "gelehrter" and xp_unlocked and not scholar_paid:
		scholar_paid = true
		talent_points += 2
		notify("Scholar: +2 talent points (talent tree: K)")
		quest_changed.emit()


func choose_class(id: String) -> void:
	player_class = id
	var c: Dictionary = CLASSES[id]
	for item in c.start:
		add_item(item, c.start[item])
	scholar_start()   # sonst erst nach der Einleitung (check_intro)
	if id == "magier":
		unlock_blueprint("wand_arcane", false)


## Ertrag mit Klassen-Bonus (Bauer): 50 % mehr, Bruchteile per Zufall.
func harvest_amount(n: int) -> int:
	var f := n * cls("harvest")
	return int(f) + (1 if randf() < f - int(f) else 0)
const SKILL_MAX := 100
signal skill_up(id: String, level: int)
var skill_xp := {}   # id -> Erfahrung auf der aktuellen Stufe
var skill_lv := {}   # id -> Stufe (1-100)


func skill(id: String) -> int:
	return skill_lv.get(id, 1)


## Erfahrung für die nächste Stufe: wächst mit der Stufe (etwa dreimal so viel wie früher).
func skill_need(lv: int) -> float:
	return 10.0 + lv * 1.5


## 0 ohne Talentpunkte, 1 bei vollem Talent (TALENT_MAX Ränge).
func skill_frac(id: String) -> float:
	return clampf(float(talents.get(id, 0)) / TALENT_MAX, 0.0, 1.0)


const HARVEST_XP := 1.0 / 3.0   # Bäume, Steine und Felder ernten gibt nur noch ein Drittel
const XP_RATE := 0.7   # 40 % schneller leveln (vorher 0.5)
const LEARN_BY_DOING := false   # altes System (jede Fähigkeit levelt einzeln) – ausgeschaltet, nicht gelöscht


## Trefferzonen bei Gegnern: Kopf (oberstes Fünftel) mehr Schaden und Extra-Erfahrung,
## Beine (unteres Drittel) weniger Schaden, dafür humpelt der Gegner kurz.
const ZONE_HEAD_BOW := 1.75
const ZONE_HEAD_MELEE := 1.4
const ZONE_LEGS := 0.8


func hit_zone(n: Node, at: Vector3) -> String:
	if not is_instance_valid(n) or not n.is_in_group("enemies"):
		return "body"
	if n.has_node("HitBody"):
		return n.get_node("HitBody").zone_at(at)
	var y := at.y
	var h: float = n.STATS[n.kind].height
	var r: float = (y - n.global_position.y) / maxf(h, 0.3)
	if r > 0.78:
		return "head"
	if r < 0.33:
		return "legs"
	return "body"


## Schaden nach Trefferzone (at = Treffpunkt); Bein-Treffer bremsen, Kopf-Treffer zeigen "Kopftreffer!".
func zone_damage(n: Node, at: Vector3, dmg: float, melee: bool) -> float:
	match hit_zone(n, at):
		"head":
			if n.has_method("_damage_number"):
				n._damage_number(0, n.global_position + Vector3.UP * (n.STATS[n.kind].height + 0.35), "Headshot!")
			add_xp("combat" if melee else "archery", 1.0)
			Sfx.play("headshot", n.global_position + Vector3.UP * n.STATS[n.kind].height, 2.0, 0.05, 0.05)   # "Tock-Pling"
			return dmg * (ZONE_HEAD_MELEE if melee else ZONE_HEAD_BOW * (1.0 + ts("headshot")))
		"legs":
			if "slowed" in n:
				n.slowed = maxf(n.slowed, 1.5)   # humpelt kurz
			return dmg * ZONE_LEGS
	return dmg


## Talente, deren Voraussetzung (Vor-Talent, Mindeststufe) fehlt, werden zurückgegeben – als freie Punkte.
## Betrifft vor allem umgerechnete alte Spielstände.
func _fix_talent_order() -> void:
	var changed := true
	while changed:
		changed = false
		for id in TALENT_TREE:
			var r := int(talents.get(id, 0))
			if r > 0 and talent_lock(id) != "":
				talents.erase(id)
				talent_points += r
				changed = true


## Alte Spielstände: Einleitung wurde gekürzt (Junge 6 -> 4, alter Mann 4 -> 3 Aufträge) – Fortschritt umrechnen.
func _convert_quests() -> void:
	if npc_progress.has("Boy"):
		var s := int(npc_progress["Boy"][0])
		npc_progress["Boy"] = [[0, 1, 2, 2, 3, 4, 4][mini(s, 6)], false]
		if s >= 2:   # Brotrezepte gibt es jetzt schon beim Holzauftrag (früher erst beim letzten)
			for b in ["bread", "baked_potato"]:
				if b not in blueprints:
					blueprints.append(b)
		quests.erase("Boy")
	if npc_progress.has("Old Man"):
		var s := int(npc_progress["Old Man"][0])
		if s == 1 and "sword" not in blueprints:
			blueprints.append("sword")   # Holzblöcke und Schwert sind jetzt ein Auftrag
		npc_progress["Old Man"] = [[0, 1, 1][s] if s < 3 else s - 1, false]   # 1 = Holzblöcke fertig: Schwert dazu, gemeinsamer Auftrag erledigt
		quests.erase("Old Man")


## Erfahrung für einen Treffer des Spielers (Nahkampf/Bogen): nur an Gegnern, Wild und Feindgeschützen,
## für den tödlichen Treffer gibt es deutlich mehr.
const KILL_XP := {"enemies": 6.0, "animals": 3.0, "foe_guns": 12.0}


func hit_xp(target: Node, hp_before: float, skill: String) -> void:
	for g in KILL_XP:
		if is_instance_valid(target) and target.is_in_group(g):
			add_xp(skill, 0.6)
			if hp_before > 0.0 and float(target.get("hp")) <= 0.0:
				add_xp(skill, KILL_XP[g] * (1.0 + ts("xp_kill")))
			return


## Gruppen-Erfahrung: was ein Spieler verdient, wird gesammelt und regelmäßig an nahe Mitspieler geschickt.
const GROUP_XP_SHARE := 0.25
const GROUP_XP_RANGE := 30.0
var group_xp_pool := 0.0


## Anteil von einem Mitspieler (schon mit seinen Faktoren gerechnet) – wird nicht weitergeteilt.
func add_group_xp(amount: float) -> void:
	if LEARN_BY_DOING or not xp_unlocked or amount <= 0.0:
		return
	_gain_xp(amount * GROUP_XP_SHARE)


func _gain_xp(gain: float) -> void:
	if level >= MAX_LEVEL:
		xp = 0.0
		return
	xp += gain
	xp_gained.emit(gain)
	while xp >= xp_need(level):
		xp -= xp_need(level)
		level += 1
		talent_points += 1
		if level >= MAX_LEVEL:
			xp = 0.0
		notify("Level %d reached! +1 talent point (talent tree: K)" % level)
		level_up.emit(level)
		Sfx.ui("levelup", -4.0)
		if level == magic_level():
			notify("Magic opens up to you: staffs and spells in the talent tree (K)")


## Erfahrung aus einer Tätigkeit: füllt die grüne Flasche; volle Flasche = nächste Stufe + 1 Talentpunkt.
func add_xp(id: String, amount := 1.0) -> void:
	if not LEARN_BY_DOING:
		if not xp_unlocked:
			return   # vor dem Ende der Einleitung gibt es keine Erfahrung
		var gain := amount * XP_RATE * rule("xp") * cls("xp") * (1.0 + ts("xp_all") + (ts("xp_craft") if id in ["crafting", "cooking"] else 0.0))
		group_xp_pool += gain   # Mehrspieler: Mitspieler in der Nähe bekommen einen Anteil (world.gd)
		_gain_xp(gain)
		return
	var lv := skill(id)
	if lv >= SKILL_MAX:
		return
	var xp: float = skill_xp.get(id, 0.0) + amount * XP_RATE
	while xp >= skill_need(lv) and lv < SKILL_MAX:
		xp -= skill_need(lv)
		lv += 1
		skill_lv[id] = lv
		skill_up.emit(id, lv)
		Sfx.ui("levelup", -4.0)
	skill_xp[id] = xp


func _ready() -> void:
	for b in BINDS:
		if not InputMap.has_action(b[0]):
			InputMap.add_action(b[0])
	reset_keys(false)
	_words = preload("res://scripts/lang.gd").new()
	TranslationServer.add_translation(_words)
	settings_changed.connect(_apply_settings)
	load_settings()
	add_child(preload("res://scripts/pad.gd").new())
	DisplayServer.window_set_title(TITLE)   # der Projektname bleibt: an ihm hängt der Ordner der Spielstände
	var ui := preload("res://scripts/ui_style.gd")
	ThemeDB.fallback_font = ui.body_font()   # Buchschrift für alle Texte
	ThemeDB.get_default_theme().merge_with(ui.make_theme())   # mittelalterlicher Look überall (auch in CanvasLayern)
	get_tree().root.theme = ui.make_theme()
	reset()


var _words: Translation


func _exit_tree() -> void:
	if _auto_task >= 0:   # Autospeichern noch zu Ende schreiben
		WorkerThreadPool.wait_for_task_completion(_auto_task)
	TranslationServer.remove_translation(_words)   # sonst fragt die Engine beim Beenden ein schon gelöschtes Skript


## Eigene Truhe im Lager: ein Inhalt je Spieler, gehört zu seinem Spielstand (geht nicht verloren, wenn die Truhe zerstört wird).
const CHEST_SLOTS := 27
var _chest = null


func chest_inv():
	if _chest == null:
		_chest = load("res://scripts/inv.gd").new(CHEST_SLOTS)
	return _chest


func reset() -> void:
	_chest = null
	Net.guest_saves.clear()
	inv_order = []
	inv_n = []
	cheat_carry = false
	opened_chests = []
	stats = {}
	research = {}
	research_points = 0
	elements = {"fire": 0, "water": 0, "air": 0, "earth": 0}
	sacrificed = {}
	mana = 60.0
	research_active = ""
	research_left = 0.0
	research_paid = {}
	camp_level = 1
	camp_name = ""
	inventory.clear()
	wear.clear()
	wand_wear.clear()
	money = 0
	has_axe = false
	waves_done = 0
	blueprints.clear()
	blueprints.append("hand_axe")   # Faustkeil und Lagerfeuer kann man von Anfang an bauen
	blueprints.append("campfire")
	player_gear = {"head": "", "chest": "", "legs": "", "feet": "", "shield": "", "ring1": "", "ring2": ""}
	quests.clear()
	npc_progress.clear()
	has_book = false
	book_at = 0
	lore = []
	hotbar.clear()
	hotbar.resize(HOTBAR_SIZE)
	hotbar.fill("")
	selected = 0
	# von Anfang an: AK-47 im letzten Hotbar-Platz, Bauplan bekannt (zurzeit ausgeblendet)
	if SHOW_AK47:
		blueprints.append("ak47")
		inventory["ak47"] = 1
		hotbar[HOTBAR_SIZE - 1] = "ak47"
	player_hp = 100.0
	player_stamina = STAMINA_MAX
	hunger = 100.0
	body_temp = 37.0
	thirst = 100.0
	wave_dir = Vector3.INF
	skill_xp.clear()
	skill_lv.clear()
	level = 1
	xp = 0.0
	talent_points = 0
	talents = {}
	tree = {}
	_tstat.clear()
	spell_pick = "primitive"
	magic_research = {}
	player_class = ""
	scholar_paid = false
	xp_unlocked = false
	wave_text = ""
	ui_open = false
	letters = []
	achievements = []


const TITLE := "Balefire Watch"   # altes Wort für Signalfeuer, dazu die Nachtwache

## Belegbare Tasten: [Aktion, Beschreibung, Taste oder Maustaste]
const BINDS := [["move_forward", "Forward", KEY_W], ["move_back", "Backward", KEY_S], ["move_left", "Left", KEY_A], ["move_right", "Right", KEY_D],
	["jump", "jump", KEY_SPACE], ["sprint", "sprint", KEY_SHIFT], ["interact", "use, talk, open", KEY_E], ["dash", "Dash", KEY_V],
	["attack", "hit, mine, build", -MOUSE_BUTTON_LEFT], ["demolish", "rotate building, block", -MOUSE_BUTTON_RIGHT], ["tear_down", "demolish (hold)", KEY_X], ["wheel", "arrows, spells (hold)", KEY_R],
	["inventory", "Inventory", KEY_TAB], ["build_menu", "Build menu", KEY_F], ["workers_menu", "Workers", KEY_G], ["map", "Map", KEY_M],
	["skill_book", "Talent tree", KEY_K], ["production", "Production", KEY_H], ["drop", "drop one, ask worker", KEY_Q], ["news", "Latest news", KEY_Z], ["letter", "Open letter", KEY_B], ["book", "Torn book", KEY_L], ["diplomacy", "Diplomacy", KEY_J], ["chat", "Chat", KEY_T], ["squad", "troops: follow / hold, hold key: attack", KEY_C]]


func reset_keys(keep := true) -> void:
	for b in BINDS:
		var ev: InputEvent
		if b[2] < 0:
			ev = InputEventMouseButton.new()
			ev.button_index = -b[2]
		else:
			ev = InputEventKey.new()
			ev.set("keycode" if b[0] == "news" else "physical_keycode", b[2])   # Neuigkeiten: die Taste, auf der Z steht
		_set_key(b[0], ev)
	if keep:
		_save_settings()


func _set_key(action: String, ev: InputEvent) -> void:
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, ev)


## Neue Taste für eine Aktion; ist sie schon vergeben, bekommt die andere Aktion die bisherige.
func bind_key(action: String, ev: InputEvent) -> void:
	var old: InputEvent = InputMap.action_get_events(action)[0]
	for b in BINDS:
		if b[0] != action and key_of(ev) == key_of(InputMap.action_get_events(b[0])[0]):
			_set_key(b[0], old)
	_set_key(action, ev)
	_save_settings()


## Kennzahl einer Taste, auf die Tastatur des Spielers bezogen (Maus negativ).
static func key_of(ev: InputEvent) -> int:
	if ev is InputEventMouseButton:
		return -ev.button_index
	if ev.keycode != KEY_NONE:
		return ev.keycode
	var k := DisplayServer.keyboard_get_label_from_physical(ev.physical_keycode) if DisplayServer.get_name() != "headless" else KEY_NONE
	return k if k != KEY_NONE else ev.physical_keycode


func key_text(action: String) -> String:
	var k := key_of(InputMap.action_get_events(action)[0])
	if k < 0:
		return {1: "Left click", 2: "Right click", 3: "Middle click"}.get(-k, "Mouse %d" % -k)
	return OS.get_keycode_string(k)


## Tastenhinweise wie [E] auf die eigene Belegung umschreiben (Text ist dann schon übersetzt).
func fit_keys(text: String) -> String:
	for p in [["[E]", "interact"], ["[F]", "build_menu"], ["[Q]", "drop"]]:
		if p[0] in text:
			text = text.replace(p[0], "\u0001" + p[1])
	for p in ["interact", "build_menu", "drop"]:
		text = text.replace("\u0001" + p, "[%s]" % tr(key_text(p)))
	return text


# ------------------------------------------------------------ Inventar
func item_name(id: String) -> String:
	return ITEM_NAMES.get(id, id)


func count(id: String) -> int:
	if id == "pitch":   # ein voller Pecheimer zählt als Pech (wird beim Verbrauchen ausgeleert)
		return inventory.get(id, 0) + inventory.get("pitch_bucket_full", 0) * PITCH_PER_BUCKET
	return inventory.get(id, 0)


const PITCH_PER_BUCKET := 2


## Gefüllter/geleerter Eimer: ein Stück wird zum anderen; lag es in der Hotbar, bleibt es auf demselben Platz.
func swap_item(from: String, to: String) -> void:
	var slot := hotbar.find(from)
	inventory[from] = inventory.get(from, 0) - 1
	inventory[to] = inventory.get(to, 0) + 1
	if inventory[from] <= 0 and slot >= 0:
		hotbar[slot] = to if not hotbar.has(to) else ""
		hotbar_changed.emit()
	inventory_changed.emit()


## Inventar: höchstens 4 Reihen zu 6 Plätzen (je Sorte ein Platz; was in der Hotbar liegt, zählt nicht).
const INV_SLOTS := 24
signal inventory_full(id: String, amount: int)   # Welt lässt es vor dem Spieler fallen


func used_slots() -> int:
	var n := 0
	for id in inventory:
		if inventory[id] > 0 and not hotbar.has(id):
			n += 1
	return n


## Gewicht je Stück in kg. Traglast CARRY_MAX: z. B. Grundausrüstung (~15 kg) + 25 Holz + 20 Stein.
## Darüber wird man langsamer (player.gd: weight_mult), bis höchstens auf 40 % Tempo bei doppelter Last.
const CARRY_MAX := 75.0
const WEIGHT := {
	"stick": 0.2, "pebble": 0.2, "wood": 1.0, "stone": 1.5, "iron": 1.0, "iron_ore": 2.0, "nail": 0.05, "plank": 0.5,
	"stone_brick": 1.5, "copper_ore": 2.0, "copper_bar": 1.0, "silver_ore": 2.0, "silver_bar": 1.0, "beam": 2.0, "stone_tip": 0.3,
	"cobble": 1.5, "coal": 0.5, "dirt": 1.5, "hide": 1.0, "feather": 0.02, "pitch": 0.5, "bucket": 1.0, "water_bucket": 3.0,
	"pitch_bucket_full": 2.0, "stone_ball": 2.0,
	"copper_helmet": 2.0, "copper_armor": 6.0, "copper_legs": 4.0, "copper_boots": 2.0, "iron_helmet": 2.5, "chief_helmet": 3.0,
	"iron_legs": 5.0, "iron_boots": 2.5, "armor": 8.0, "fur_vest": 2.5, "fur_boots": 1.0, "fur_helmet": 0.8, "fur_legs": 1.5,
	"axe": 2.0, "pickaxe": 2.5, "hand_axe": 1.0, "wood_axe": 1.5, "wood_pickaxe": 1.5, "shovel": 2.0, "hoe": 1.5,
	"iron_axe": 2.5, "iron_pickaxe": 3.0, "bow": 1.0, "crossbow": 2.0, "ak47": 4.0, "sword": 2.0, "iron_sword": 2.5, "silver_sword": 2.5,
	"fishing_rod": 0.8, "fine_rod": 0.8, "throw_net": 1.0, "treasure_map": 0.1, "wand_arcane": 1.0, "wand_fire": 1.0, "wand_frost": 1.0, "heal_staff": 1.0, "shield": 3.0,
	"arrow": 0.05, "feather_arrow": 0.05, "silver_arrow": 0.06,
	"wheat": 0.2, "potato": 0.3, "carrot": 0.2, "mushroom": 0.1, "mushroom_soup": 0.5, "heal_potion": 0.3, "mana_potion": 0.3, "bread": 0.4, "baked_potato": 0.3,
	"fish": 0.5, "cooked_fish": 0.4, "meat": 0.5, "cooked_meat": 0.4, "egg": 0.1, "fried_egg": 0.2, "wool": 0.3, "flour": 0.2, "smoked_meat": 0.3, "smoked_fish": 0.3, "honey": 0.3, "wax": 0.1, "candle": 0.1,
	"sapling": 0.5, "seed_wheat": 0.02, "seed_potato": 0.1, "seed_carrot": 0.02,
}


## Gewicht eines Stücks: Tabelle, sonst Ringe/Schlüssel fast nichts, Blöcke schwer, Rest 0,5 kg.
func item_weight(id: String) -> float:
	if WEIGHT.has(id):
		return WEIGHT[id]
	if id.begins_with("ring_") or id.begins_with("key_") or id.begins_with("seed_"):
		return 0.05
	if id.ends_with("_block"):
		return 2.0
	if furn_tier(id) > 0:
		return 5.0
	return 0.5


## Was der Spieler gerade trägt (Inventar und Hotbar, Baupläne nicht).
func carried_weight() -> float:
	var w := 0.0
	for id in inventory:
		if inventory[id] > 0:
			w += item_weight(id) * inventory[id]
	return w


func carry_max() -> float:
	return CARRY_MAX * (1.0 + ts("carry"))   # Talentbaum: Nebenast an "Second Wind"


## Tempo-Faktor durch Last: bis zur Traglast 1, darüber sinkt es, bei doppelter Last 0,4.
func weight_mult() -> float:
	if cheat_carry:
		return 1.0
	var over := carried_weight() / carry_max() - 1.0
	return 1.0 if over <= 0.0 else clampf(1.0 - over * 0.6, 0.4, 1.0)


func has_room(id: String) -> bool:
	return cheat_carry or count(id) > 0 or hotbar.has(id) or used_slots() < INV_SLOTS


var net_slot := -1   # aus diesem Hotbarplatz wurde das Netz geworfen: dorthin kommt es zurück


func add_item(id: String, amount: int = 1) -> void:
	if amount > 0 and not has_room(id):
		notify("Inventory full")
		inventory_full.emit(id, amount)
		return
	inventory[id] = count(id) + amount
	if id == "hand_axe":
		has_axe = true   # der erste Faustkeil: das Spiel hat begonnen (Wellen usw.)
	if id == "silver_ore":
		unlock_blueprint("silver_bar", false)   # erstes Silbererz: Silberbarren in der Schmiede
	if id == "silver_bar":
		unlock_blueprint("silver_sword", false)   # erster Silberbarren: Silberwaffen
		unlock_blueprint("silver_arrows", false)
	if id == "throw_net" and net_slot >= 0:
		if hotbar[net_slot] == "" and not hotbar.has(id):
			hotbar[net_slot] = id
			hotbar_changed.emit()
		net_slot = -1
	inventory_changed.emit()
	if amount > 0:
		Sfx.ui("pickup", -14.0)


## Tod: Inventar je nach Spielregel "Beim Tod" behalten, an der Stelle fallen lassen (5 Minuten
## einsammelbar) oder ganz verlieren. Gibt zurück, was weg ist; Baupläne in der Hotbar bleiben.
func lose_inventory() -> Dictionary:
	var mode := rule("death")
	if mode < 0.5:
		return {}
	var lost := {}
	for id in inventory:
		if inventory[id] > 0:
			lost[id] = inventory[id]
	inventory.clear()
	wear.clear()
	wand_wear.clear()
	for i in hotbar.size():
		if lost.has(hotbar[i]):
			hotbar[i] = ""
	hotbar_changed.emit()
	inventory_changed.emit()
	select_slot(selected)
	return lost


## Inventar ordnen: Werkzeuge, Ausrüstung, Rohstoffe, Essen, Saatgut, Rest – je nach Name.
func sort_inventory() -> void:
	var ids := []
	for id in inventory:
		if inventory[id] > 0:
			ids.append(id)
	ids.sort_custom(func(a, b):
		var ga := _sort_group(a)
		var gb := _sort_group(b)
		return ga < gb if ga != gb else item_name(a) < item_name(b))
	var d := {}
	for id in ids:
		d[id] = inventory[id]
	inventory = d
	inventory_changed.emit()


func _sort_group(id: String) -> int:
	if id in TOOLS:
		return 0
	for slot in GEAR:
		if id in GEAR[slot]:
			return 1
	if id in RESOURCES:
		return 2
	if id in FOOD_ITEMS or EDIBLE.has(id) or POTIONS.has(id):
		return 3
	if id.begins_with("seed_"):
		return 4
	return 5


# ------------------------------------------------------------ Spielstand
func has_save() -> bool:
	return newest_save() != ""


## Zuletzt geschriebener Spielstand (Speicherplätze und Autospeicher) oder "".
func newest_save() -> String:
	var best := ""
	var best_t := -1
	for p in SAVE_SLOTS + [AUTO_SAVE]:
		if FileAccess.file_exists(p):
			var t := FileAccess.get_modified_time(p)
			if t > best_t:
				best_t = t
				best = p
	return best


func read_save(path := "") -> Dictionary:
	if _auto_task >= 0:   # erst zu Ende schreiben
		WorkerThreadPool.wait_for_task_completion(_auto_task)
		_auto_task = -1
	var f := FileAccess.open(path if path != "" else save_path, FileAccess.READ)
	if f == null:
		return {}
	var d = f.get_var()
	return d if d is Dictionary else {}


func write_save(d: Dictionary, path := "") -> bool:
	d.saved_at = Time.get_datetime_string_from_system(false, true)
	var target := path if path != "" else save_path
	if path == AUTO_SAVE:   # Autospeichern: Schreiben im Hintergrund, damit das Spiel nicht kurz hängt
		var bytes := var_to_bytes(d)
		if _auto_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_auto_task)
		_auto_task = WorkerThreadPool.add_task(_write_safe.bind(target, bytes))
		return true
	return _write_safe(target, var_to_bytes(d))


var _auto_task := -1


## Erst daneben schreiben, dann austauschen: stürzt der PC beim Speichern ab, bleibt der alte Stand heil.
func _write_safe(target: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(target + ".neu", FileAccess.WRITE)
	if f == null:
		return false
	f.store_32(bytes.size())
	var ok := f.store_buffer(bytes)
	f.close()
	return ok and DirAccess.rename_absolute(target + ".neu", target) == OK


## Kurzbeschreibung eines Spielstands für die Menüs ("" = leer).
func save_info(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var d := read_save(path)
	if d.is_empty():
		return "damaged"
	var h: float = d.get("hour", 0.0)
	var txt := "Day %d, %02d:%02d" % [d.get("day", 1), int(h), int(fmod(h, 1.0) * 60.0)]
	var at: String = d.get("saved_at", "")
	if at.length() >= 16:   # "2026-12-06 15:02:11" -> "06.12. 15:02"
		txt += "  ·  saved %s.%s. %s" % [at.substr(8, 2), at.substr(5, 2), at.substr(11, 5)]
	return txt


## Eigener Zustand (Vorrat, Pläne, Fähigkeiten ...) für den Spielstand.
## Statistik dieses Spielers (für die Übersicht am Spielende).
var stats := {}
const STAT_NAMES := {"built": "Built", "trees": "Trees felled", "stones": "Stones mined", "downed": "Knocked down"}


func add_stat(k: String, n := 1) -> void:
	stats[k] = stats.get(k, 0) + n


## Erfolge: [Kennung, Name, Beschreibung]. Freigeschaltet wird in world.gd (_check_achievements).
const ACHIEVEMENTS := [
	["tree1", "First Tree", "Fell your first tree."],
	["trees25", "Lumberjack", "Fell 25 trees."],
	["stones25", "Stonebreaker", "Mine 25 stones."],
	["built50", "Master Builder", "Build 50 things."],
	["taxfree", "No Masters", "Defeat the king's soldiers three times and never pay taxes again."],
	["wave1", "First Defense", "Fend off the first attack wave."],
	["wave10", "Invincible", "Fend off 10 attack waves."],
	["kills100", "A Hundred Foes", "Defeat 100 enemies together."],
	["rich", "Rich as a Prince", "Own 1000 gold at once."],
	["week", "One Week", "Survive seven days."],
	["workers5", "Village Community", "Have five workers in the camp."],
	["camp3", "Growing Village", "Upgrade the camp to level 3."],
	["castle", "Castle Stormer", "Conquer a castle."],
	["doors", "Keymaster", "Unlock three dungeon doors."],
	["temple", "Temple Cleanser", "Defeat the High Priest in the cultist temple."],
	["dwarf", "Kingslayer of the Deep", "Defeat the Dwarf King in the dwarven mine."],
	["nights20", "Twenty Dawns", "Survive 20 nights in one world."],
	["moons", "Four Moons", "Survive every kind of special night."],
	["nemesis", "Third Time Lucky", "Kill a leader who has already escaped twice."],
	["level20", "Seasoned", "Reach level 20."],
	["rich5000", "Dragon's Hoard", "Own 5000 gold at once."],
	["castles3", "Lord of Three Castles", "Conquer three castles in one world."],
	["royal", "Crown in the Mud", "Defeat the Orc King."],
	["offer10", "Good Keeper", "Stoke the beacon for the night ten times."],
	["refuse10", "Not One Log", "Survive ten nights without stoking the fire even once."],
	["winter5", "Frostbitten", "Survive five nights in the Endless Winter."],
	["moon5", "Red Sky", "Survive five nights under the Eternal Blood Moon."],
	["end_feed", "The Chain of Fires", "Light the great fire."],
	["end_burn", "The Quiet Valley", "Let the beacon go out."],
	["end_watch", "The Long Watch", "Stand guard forever."],
]
var achievements: Array = []   # freigeschaltete Kennungen (pro Spieler, im Spielstand)


func unlock_achievement(id: String) -> void:
	if id in achievements:
		return
	achievements.append(id)
	if Profile.d().ach.has(id):   # schon in einer anderen Welt geschafft
		return
	Profile.d().ach[id] = true
	Profile.save()
	for a in ACHIEVEMENTS:
		if a[0] == id:
			notify("🏆 Achievement: %s" % tr(a[1]))   # dezent am Rand statt großem Banner
	Sfx.ui("notify", -12.0)


func save_state() -> Dictionary:
	return {"stats": stats.duplicate(), "inventory": inventory.duplicate(), "money": money, "has_axe": has_axe, "blueprints": Array(blueprints),
		"hotbar": Array(hotbar), "selected": selected, "quests": quests.duplicate(true), "hunger": hunger, "thirst": thirst,
		"skill_xp": skill_xp.duplicate(), "skill_lv": skill_lv.duplicate(), "waves_done": waves_done,
		"level": level, "xp": xp, "talent_points": talent_points, "talents": talents.duplicate(), "tree": tree.keys(), "spell_pick": spell_pick, "magic_research": magic_research.keys(), "player_class": player_class, "research_points": research_points, "elements": elements.duplicate(), "sacrificed": sacrificed.keys(),
		"xp_unlocked": xp_unlocked, "scholar_paid": scholar_paid, "quest_ver": QUEST_VER,
		"research": research.duplicate(), "research_active": research_active, "research_left": research_left, "research_paid": research_paid.duplicate(true),
		"player_gear": player_gear.duplicate(), "axe_item": true, "wear": wear.duplicate(), "chests": opened_chests.duplicate(),
		"achievements": achievements.duplicate(), "inv_order": inv_order.duplicate(), "inv_n": inv_n.duplicate(), "cheat_carry": cheat_carry, "wand_wear": wand_wear.duplicate(), "npc_progress": npc_progress.duplicate(true), "has_book": has_book, "book_at": book_at, "lore": lore.duplicate(), "chest_slots": chest_inv().slots.duplicate(true)}


## Ältere Spielstände: fertige Feuerpfeile werden überall (Rucksack, Lager, Arbeiter, Mitspieler) zu normalen Pfeilen.
func no_fire_arrows(v):
	if v is Array:
		for i in v.size():
			if v[i] is String:
				if v[i] == "fire_arrow":
					v[i] = "arrow"
			elif v[i] is Array or v[i] is Dictionary:
				no_fire_arrows(v[i])
	elif v is Dictionary:
		if v.has("fire_arrow") and (v.fire_arrow is int or v.fire_arrow is float):
			v["arrow"] = v.get("arrow", 0) + v.fire_arrow
			v.erase("fire_arrow")
		for k in v:
			if v[k] is String:
				if v[k] == "fire_arrow":
					v[k] = "arrow"
			elif v[k] is Array or v[k] is Dictionary:
				no_fire_arrows(v[k])


func load_state(d: Dictionary) -> void:
	_chest = null
	if d.has("chest_slots"):
		chest_inv().slots = d.chest_slots.duplicate(true)
		chest_inv().resize(CHEST_SLOTS)
	inventory = d.get("inventory", {})
	stats = d.get("stats", {})
	wear = d.get("wear", {})
	money = d.get("money", 0)
	has_axe = d.get("has_axe", false)
	waves_done = d.get("waves_done", 0)
	opened_chests = d.get("chests", []).duplicate()
	achievements = d.get("achievements", []).duplicate()
	for a in achievements:   # ältere Spielstände: ins Profil übernehmen
		Profile.d().ach[a] = true
	inv_order = d.get("inv_order", []).duplicate()
	inv_n = d.get("inv_n", []).duplicate()
	cheat_carry = d.get("cheat_carry", false)
	wand_wear = d.get("wand_wear", {}).duplicate()
	blueprints.assign(d.get("blueprints", []))
	if "arrows" in blueprints and "feather_arrows" not in blueprints:   # ältere Spielstände: Federpfeile gehören dazu
		blueprints.append("feather_arrows")
	if "farmhouse" in blueprints and "throw_net" not in blueprints:   # ältere Spielstände: Tiere fängt man jetzt
		blueprints.append("throw_net")
	if "workbench" in blueprints:   # ältere Spielstände: Bretter/Steinblöcke von Hand
		for b in ["planks_hand", "stone_bricks_hand", "path", "fence", "bridge"]:
			if b not in blueprints:
				blueprints.append(b)
	if "fire_arrows" in blueprints:   # ältere Spielstände: fertige Feuerpfeile gibt es nicht mehr, dafür die Feuerschale
		blueprints.erase("fire_arrows")
		if "brazier" not in blueprints:
			blueprints.append("brazier")
	for pair in [["sawmill", "charcoal_kiln"], ["copper_helmet", "foundry"]]:   # ältere Spielstände: neue Gebäude der schon erforschten Pläne
		if pair[0] in blueprints and pair[1] not in blueprints:
			blueprints.append(pair[1])
	for bp in blueprints.duplicate():   # ältere Spielstände: fehlende Extras nachreichen
		_add_extras(bp)
	hotbar.assign(d.get("hotbar", []))
	hotbar.resize(HOTBAR_SIZE)
	for i in HOTBAR_SIZE:
		if hotbar[i] == null:
			hotbar[i] = ""
	if hotbar.count("arrow") > 1:   # aus alten Feuerpfeilen wurden Pfeile: nur ein Platz
		hotbar[hotbar.rfind("arrow")] = ""
	selected = d.get("selected", 0)
	quests = d.get("quests", {})
	npc_progress = d.get("npc_progress", {}).duplicate(true)
	for old in NPC_RENAME:   # older saves: German NPC names as keys
		for dict_ref in [npc_progress, quests]:
			if dict_ref.has(old):
				dict_ref[NPC_RENAME[old]] = dict_ref[old]
				dict_ref.erase(old)
	if d.has("research"):   # Forschung pro Spieler (ältere Stände: steht in der Welt, world.gd)
		research = d.research.duplicate()
		research_active = d.get("research_active", "")
		research_left = d.get("research_left", 0.0)
		research_paid = d.get("research_paid", {}).duplicate(true)
	if "beam" in blueprints and not "platform" in blueprints:   # ältere Spielstände: Boden gehört zu den Balken
		blueprints.append("platform")
	if "farmhouse" in blueprints:   # ältere Spielstände: der Bauernhof kam vom Händler, jetzt ist er eine Forschung
		research["farming"] = true
		for b in BLUEPRINT_EXTRAS.farmhouse:   # Stall (Dez 2026): Eier braten, Wolle filzen
			if b not in blueprints:
				blueprints.append(b)
	if int(d.get("quest_ver", 1)) < 2:
		_convert_quests()
	if int(d.get("quest_ver", 1)) < 3:   # das Totem überspringt selbst, was schon bekannt ist (totem.gd)
		quests.clear()
	if int(d.get("quest_ver", 1)) == 3 and npc_progress.has("Totem"):
		var old := int(npc_progress["Totem"][0])
		npc_progress["Totem"] = [0 if old < 7 else (3 if old == 7 else (4 if old < 10 else 5)), false]
		quests.erase("Totem")
	if int(d.get("quest_ver", 1)) < 3 and "sword" in blueprints and not npc_progress.has("Totem"):   # Einleitung noch beim Jungen und alten Mann gemacht
		npc_progress["Totem"] = [INTRO_TOTEM, false]
	has_book = d.get("has_book", intro_done())   # ältere Spielstände: das Logbuch las man am Feuer
	book_at = d.get("book_at", 0)
	lore = d.get("lore", [])
	if not d.has("lore"):
		for i in int(stats.get("lore", 0)):
			lore.append(1)
	if int(d.get("quest_ver", 1)) < 4 and "workbench" in blueprints and "research_table" not in blueprints:
		blueprints.append("research_table")
	for b in ["hand_axe", "campfire"]:
		if b not in blueprints:
			blueprints.append(b)
	if "worker_stall" in blueprints and "market_post" not in blueprints:   # früher war der Stand selbst die Marktmitte
		blueprints.append("market_post")
	xp_unlocked = d.get("xp_unlocked", false)
	check_intro(true)
	hunger = d.get("hunger", 100.0)
	thirst = d.get("thirst", 100.0)
	skill_xp = d.get("skill_xp", {})
	skill_lv = d.get("skill_lv", {})
	player_class = d.get("player_class", "")
	if d.has("level"):
		level = int(d.level)
		xp = float(d.get("xp", 0.0))
		talent_points = int(d.get("talent_points", 0))
		talents = d.get("talents", {})
		spell_pick = d.get("spell_pick", "arcane") if d.get("spell_pick", "arcane") in SPELL_DEFS else "arcane"
		magic_research = {}
		for r in d.get("magic_research", []):
			if r in MAGIC_RESEARCH:
				magic_research[r] = true
		research_points = int(d.get("research_points", 0))
		elements = {"fire": 0, "water": 0, "air": 0, "earth": 0}
		for e in d.get("elements", {}):
			elements[e] = int(d.elements[e])
		sacrificed = {}
		for id in d.get("sacrificed", []):
			sacrificed[id] = true
		if research_points > 0:   # alter Spielstand: Forschungspunkte gleichmäßig auf die Elemente verteilen
			for e in ELEMENTS:
				elements[e] += ceili(research_points / 4.0)
			research_points = 0
	else:   # alter Spielstand: geübte Fähigkeiten werden zu Talenträngen (je 10 Stufen ein Rang)
		level = 1
		xp = 0.0
		talents = {}
		for sid in skill_lv:
			var r := mini(TALENT_MAX, (int(skill_lv[sid]) - 1) / 10)
			if r > 0:
				talents[sid] = r
				level += r
		talent_points = 0
	_fix_talent_order()
	tree = {}
	for t in d.get("tree", []):
		tree[t] = true
	_tstat.clear()
	if d.has("scholar_paid"):
		scholar_paid = d.scholar_paid
	else:   # älterer Spielstand: 2 Punkte über die Stufe hinaus = hatte er schon
		var have := talent_points
		for t in tree:
			if tree_data().has(t):
				have += _node_points(tree_data()[t])
		scholar_paid = have >= level + 1
	scholar_start()
	if USE_TREE and not talents.is_empty():   # alter Spielstand: Talentränge werden freie Punkte, Magieränge Gold und Elemente zurück
		for sid in talents:
			var r := int(talents[sid])
			if sid in MAGIC:
				money += roundi(7.5 * r * (r + 1))
				var el: String = MAGIC_TALENT_ELEMENT[sid]
				elements[el] = int(elements.get(el, 0)) + 4 * r * (r + 1)
			else:
				talent_points += r
		talents = {}
	if spell_pick not in SPELL_ORDER:
		spell_pick = "primitive"
	player_gear = {"head": "", "chest": "", "legs": "", "feet": "", "shield": "", "ring1": "", "ring2": ""}
	player_gear.merge(d.get("player_gear", {}), true)
	if SHOW_AK47 and "ak47" not in blueprints:   # alter Spielstand: AK-47 nachreichen
		blueprints.append("ak47")
		if count("ak47") <= 0:
			inventory["ak47"] = 1
	for gone in ["wood_block"] + ([] if has_research("rope_bridges") else ["rope_bridge"]):   # ältere Spielstände: Holzblock gibt es nicht mehr, Hängebrücke nur per Forschung
		blueprints.erase(gone)
		for i in HOTBAR_SIZE:
			if hotbar[i] == gone:
				hotbar[i] = ""
	if not SHOW_AK47:   # ausgeblendet: kein Bauplan; wer sie im Pausenmenü geholt hat, behält sie
		blueprints.erase("ak47")
	if has_axe and not d.get("axe_item", false):   # alter Spielstand: Axt war kein Gegenstand
		inventory["axe"] = count("axe") + 1
		if "axe" not in blueprints:
			blueprints.append("axe")
	inventory_changed.emit()
	hotbar_changed.emit()
	quest_changed.emit()


func has_items(req: Dictionary) -> bool:
	for id in req:
		if count(id) < req[id]:
			return false
	return true


func remove_items(req: Dictionary) -> void:
	for id in req:
		if id == "pitch":   # erst loses Pech, dann Pecheimer ausleeren (der leere Eimer bleibt)
			var need: int = req[id] - inventory.get("pitch", 0)
			while need > 0 and inventory.get("pitch_bucket_full", 0) > 0:
				swap_item("pitch_bucket_full", "bucket")
				inventory["pitch"] = inventory.get("pitch", 0) + PITCH_PER_BUCKET
				need -= PITCH_PER_BUCKET
			inventory[id] = inventory.get(id, 0) - req[id]
			continue
		inventory[id] = count(id) - req[id]
		if inventory[id] <= 0 and id in hotbar:
			hotbar[hotbar.find(id)] = ""   # aufgebraucht: Hotbarplatz wird frei
			hotbar_changed.emit()
	inventory_changed.emit()


func cost_text(req: Dictionary) -> String:
	var parts := []
	for id in req:
		parts.append("%d %s" % [req[id], item_name(id)])
	return ", ".join(PackedStringArray(parts))


## Werkzeug/Waffe einmal benutzt: nutzt sich ab und zerbricht irgendwann.
func use_tool(id: String, n := 1) -> void:
	if not DURABILITY.has(id) or count(id) <= 0:
		return
	if player_class == "krieger" and id.ends_with("sword") and randf() < 0.75:
		return   # Waffenpflege
	if randf() < minf(0.8, ts("craft_dur") + (ts("fish_dur") if id in ["fishing_rod", "fine_rod"] else 0.0)):
		return   # Talentbaum: weniger Abnutzung
	wear[id] = wear.get(id, 0) + n
	if wear[id] >= max_wear(id):
		wear[id] = 0
		remove_items({id: 1})
		notify("%s broke!" % item_name(id))
		Sfx.ui("demolish", -4.0)
	else:
		hotbar_changed.emit()   # Haltbarkeitsbalken neu zeichnen


## Zauber gewirkt: kostet Mana aus dem Stab (am Opferaltar wieder auffüllbar) und nutzt ihn ein wenig ab.
func use_wand(id: String, cost: int) -> void:
	if count(id) <= 0:
		return
	if randf() >= ts("charge_save"):
		wear[id] = minf(float(wear.get(id, 0)) + cost, max_wear(id))
		if wand_mana(id) <= 0.0:
			notify("%s has no mana left – put it in the sacrificial altar to refill it" % item_name(id))
	if randf() >= minf(0.8, ts("craft_dur")):
		wand_wear[id] = int(wand_wear.get(id, 0)) + 1
	if wand_wear.get(id, 0) >= WAND_LIFE[id]:
		wand_wear.erase(id)
		wear.erase(id)
		remove_items({id: 1})
		notify("%s broke!" % item_name(id))
		Sfx.ui("demolish", -4.0)
	hotbar_changed.emit()


## Mana im Stab 0..1.
func wand_mana(id: String) -> float:
	return 1.0 - float(wear.get(id, 0)) / max_wear(id)


## Abnutzung eines Stücks als eine Zahl, um sie beim Fallenlassen mitzugeben (Stäbe: Zauber × 1000 + verbrauchtes Mana).
func pack_wear(id: String) -> float:
	return float(wear.get(id, 0)) + 1000.0 * int(wand_wear.get(id, 0))


func unpack_wear(id: String, w: float) -> void:
	if id in WANDS:
		wand_wear[id] = maxi(int(wand_wear.get(id, 0)), floori(w / 1000.0))
		w = fmod(w, 1000.0)
	wear[id] = maxf(float(wear.get(id, 0)), w)


## Rest-Haltbarkeit 0..1 (1 = neu).
func durability(id: String) -> float:
	if id in WANDS:
		return 1.0 - float(wand_wear.get(id, 0)) / WAND_LIFE[id]
	if not DURABILITY.has(id):
		return 1.0
	return 1.0 - float(wear.get(id, 0)) / max_wear(id)


## Haltbarkeit eines Werkzeugs (mit Werkzeugkunde 50 % mehr).
func max_wear(id: String) -> float:
	return DURABILITY[id] * (1.25 if research.has("tools") else 1.0)


func add_money(amount: int, share := true) -> void:
	money += amount
	if share:
		Net.share_gold(amount)   # Mehrspieler: Gold gehört allen
	inventory_changed.emit()
	if amount > 0:
		Sfx.ui("coin", -6.0)


# ------------------------------------------------------------ Werkzeug & Hotbar
func give_axe() -> void:
	has_axe = true   # merkt sich: das Spiel hat begonnen (Wellen usw.)
	add_item("hand_axe", 1)   # zum Start ein Faustkeil: fällt Bäume und schlägt Stein, beides mühsam
	if "hand_axe" not in hotbar:
		put_in_hotbar("hand_axe")
	inventory_changed.emit()


func put_in_hotbar(id: String) -> void:
	var idx := hotbar.find(id)
	if idx == -1:
		if hotbar[selected] == "" :
			idx = selected
		else:
			idx = hotbar.find("")
			if idx == -1:
				idx = selected if not hotbar[selected].ends_with("axe") else HOTBAR_SIZE - 1
		hotbar[idx] = id
	selected = idx
	held_bp = ""
	hotbar_changed.emit()


## Legt einen Gegenstand auf einen bestimmten Hotbarplatz (per Ziehen).
## Liegt er schon woanders in der Hotbar, wird er dorthin verschoben.
func set_hotbar_slot(i: int, id: String) -> void:
	var old := hotbar.find(id)
	if old != -1:
		hotbar[old] = ""
	hotbar[i] = id
	hotbar_changed.emit()


## Gegenstand herstellen (Spitzhacke, Bogen, Pfeile). Gibt eine Fehlermeldung
## zurück oder "" bei Erfolg.
func craft(id: String, near_bench: bool, near_oven := false, near_forge := false, near_station := false, near_anvil := false) -> String:
	var bp: Dictionary = BLUEPRINTS[id]
	if bp.has("station"):
		return "Workers do that in the %s." % BLUEPRINTS[bp.station].name
	if bp.get("forge", false) and not near_forge:
		return "That only works at the forge."
	if bp.get("anvil", false) and not near_anvil:
		return "That only works at the anvil."
	if bp.get("bench", false) and not near_bench and not (near_anvil and bp.cost.has("iron")):
		return "You need a workbench nearby for that."
	if bp.get("oven", false) and not near_oven:
		return "That only works at an oven."
	# mehrere Werkzeuge und Rüstungen gehen: die Arbeiter brauchen auch welche
	if not has_items(bp.cost):
		return "Not enough material: " + cost_text(bp.cost)
	var slots := []   # Hotbarplätze der verbrauchten Eimer (dort landet der leere Eimer wieder)
	for c in bp.cost:
		if hotbar.has(c) and bp.has("returns"):
			slots.append(hotbar.find(c))
	var free_craft: bool = bp.cat != "Food" and not bp.has("returns") and randf() < ts("craft_free")   # Talentbaum: manchmal kostet das Herstellen nichts
	if not free_craft:
		remove_items(bp.cost)
	var amount: int = bp.get("amount", 1)
	if bp.get("item", "") in ["arrow", "feather_arrow"] and cls("arrows") > 1.0:
		amount = roundi(amount * cls("arrows"))   # Schütze: mehr Pfeile
	if bp.cat != "Food":
		add_xp("crafting", 0.5)   # Herstellen ist auch eine Handlung
	if bp.cat == "Food":   # Kochen: übt und gibt manchmal eine Portion extra
		add_xp("cooking", 2.0)
		if randf() < ts("cook_extra"):
			amount += 1
	for r in bp.get("returns", {}):   # z. B. Pilzsuppe: der Wassereimer wird wieder zum leeren Eimer (gleicher Hotbarplatz)
		add_item(r, bp.returns[r])
		if slots.size() > 0 and hotbar[slots[0]] == "" and not hotbar.has(r):
			hotbar[slots[0]] = r
			hotbar_changed.emit()
	add_item(bp.item, amount)
	if bp.item in TOOLS:   # nur Werkzeuge und Waffen kommen in die Hotbar, alles andere ins Inventar
		var free := hotbar.find("")
		if bp.item not in hotbar and free != -1:
			hotbar[free] = bp.item
			hotbar_changed.emit()
	return ""


## Ersten freien Hotbarplatz belegen (Shift+Klick im Inventar).
func quick_to_hotbar(id: String) -> void:
	if id in hotbar:
		return
	var free := hotbar.find("")
	if free != -1:
		set_hotbar_slot(free, id)


## Tauscht zwei Hotbarplätze.
func swap_hotbar(a: int, b: int) -> void:
	var t := hotbar[a]
	hotbar[a] = hotbar[b]
	hotbar[b] = t
	hotbar_changed.emit()


func clear_hotbar_slot(i: int) -> void:
	hotbar[i] = ""
	hotbar_changed.emit()


func select_slot(i: int) -> void:
	held_bp = ""   # Hotbar gewählt: der Bauplan aus dem Baumenü wird wieder weggelegt
	selected = clampi(i, 0, HOTBAR_SIZE - 1)
	hotbar_changed.emit()


## Bauplan direkt aus dem Baumenü in die Hand nehmen, ohne einen Hotbarplatz zu belegen.
## Bleibt in der Hand (mehrmals bauen), bis man 1–9 drückt oder am Mausrad dreht.
var held_bp := ""


func hold_blueprint(id: String) -> void:
	held_bp = id
	hotbar_changed.emit()


func selected_item() -> String:
	return held_bp if held_bp != "" else hotbar[selected]


func slot_name(id: String) -> String:
	if id in TOOLS:
		return item_name(id) if count(id) < 2 else "%s ×%d" % [item_name(id), count(id)]
	if BLUEPRINTS.has(id):
		return BLUEPRINTS[id].name
	return "%s
%d" % [item_name(id), count(id)]


# ------------------------------------------------------------ Baupläne
## Diese Baupläne bekommt man zusammen mit einem anderen dazu.
## Wohnhäuser und wie viele Arbeiter darin schlafen (Grafiken für Wohnhaus/Stadthaus folgen).
const HOUSE_BEDS := {"hut": 1, "house": 2, "big_house": 4}

## Möbel je Art, von einfach bis edel. In eine Hütte passt nur die erste Stufe, ins Wohnhaus bis zur zweiten, ins Stadthaus alle.
## Jede Stufe macht die Bewohner um einen Punkt zufriedener (worker.gd mood_extras).
const FURNITURE := {"Bed": ["straw_bed", "wood_bed", "canopy_bed"], "Table": ["stump_table", "dining_table", "feast_table"],
	"Cupboard": ["stick_shelf", "clothes_chest", "wardrobe"], "Comfort": ["hide_rug", "wool_carpet", "chandelier"]}
const FURN_TIER := {"hut": 1, "house": 2, "big_house": 3}


## Stufe eines Möbelstücks (0 = keins).
func furn_tier(item: String) -> int:
	for k in FURNITURE:
		if item in FURNITURE[k]:
			return FURNITURE[k].find(item) + 1
	return 0



const BLUEPRINT_EXTRAS := {
	"beam": ["platform"],
	"workbench": ["sticks", "pebbles", "nails", "planks_hand", "stone_bricks_hand", "path", "shovel", "dirt_block", "hoe", "fur_vest", "fur_boots", "fur_helmet", "fur_legs", "bucket", "torch", "shield", "heal_staff"],   # Fackel, Wachturm und Armbrustgeschütz lagen früher in Truhen
	"armor": ["iron_helmet", "iron_legs", "iron_boots", "forge", "anvil"],
	"iron_axe": ["forge", "anvil"],
	"iron_pickaxe": ["forge", "anvil"],
	"iron_sword": ["forge", "anvil"],
	"silver_sword": ["forge", "anvil"],
	"copper_helmet": ["anvil"],
	"palisade": ["gate"],
	"spikes": ["pit_trap", "log_trap"],
	"pitch_nose": ["pitch_bucket"],
	"oven": ["iron_bar", "mushroom_soup", "heal_potion", "mana_potion"],
	"farmhouse": ["throw_net", "fried_egg", "felt", "beehives", "smokehouse", "windmill", "watermill"],
	"windmill": ["flour_bread"],
	"beehives": ["candle", "honey_potion"],
	"hut": ["straw_bed", "stump_table", "stick_shelf", "hide_rug"],
	"house": ["wood_bed", "dining_table", "clothes_chest", "wool_carpet"],
	"big_house": ["canopy_bed", "feast_table", "wardrobe", "chandelier"],
	"copper_bar": ["iron_bar"],
	"forge": ["iron_bar", "copper_bar", "anvil"],   # Barren schmilzt man nur in der Schmiede, geschmiedet wird am Amboss
	"iron_bar": ["forge"],                 # wer Barren schmelzen darf, kann auch die Schmiede bauen (ohne Eisen)
	"stone_block": ["stone_wall", "rampart", "ladder", "stone_gate", "drawbridge"],
	"ballista": ["arrows", "feather_arrows", "ammo_depot", "ammo_box", "wall_crossbow"],
	"crossbow_tower": ["ballista", "arrows", "feather_arrows", "ammo_depot", "ammo_box", "wall_crossbow"],
	"archer_tower": ["arrows", "feather_arrows", "ammo_depot", "ammo_box"],
	"catapult": ["stone_balls", "ammo_depot", "ammo_box"],
	"cannon": ["stone_balls", "ammo_depot", "ammo_box"],
}


## Baupläne aus Forschungen gehören nur dem, der sie erforscht hat.
func research_blueprint(id: String) -> bool:
	for r in RESEARCH:
		if id in RESEARCH[r].get("blueprint", []):
			return true
	return false


func unlock_blueprint(id: String, share := true) -> bool:
	if id != "" and id not in blueprints:
		blueprints.append(id)
		if share:
			Net.send("bp", [id])   # Mehrspieler: Baupläne gehören allen (außer aus Forschungen)
		_add_extras(id)
		inventory_changed.emit()
		return true
	return false


## Mitgelieferte Baupläne, auch die der Extras (Palisade → Bogenturm → Pfeile, Munitionskiste).
func _add_extras(id: String) -> void:
	for extra in BLUEPRINT_EXTRAS.get(id, []):   # z. B. Werkbank bringt die Grundrezepte gleich mit
		if extra not in blueprints:
			blueprints.append(extra)
			_add_extras(extra)


## Name des Bauplans samt der Pläne, die man dazubekommt ("Holzpalisade + Holztor").
func blueprint_title(id: String) -> String:
	var names := [BLUEPRINTS[id].name]
	for extra in BLUEPRINT_EXTRAS.get(id, []):
		if BLUEPRINTS[extra].cat != "Furniture":   # Möbel würden die Zeile sprengen
			names.append(BLUEPRINTS[extra].name)
	return " + ".join(PackedStringArray(names))


# ------------------------------------------------------------ Aufträge & Status
func set_quest(giver: String, need: Dictionary) -> void:
	if need.is_empty():
		quests.erase(giver)
	else:
		quests[giver] = need
	quest_changed.emit()


## Die HUD-Kugel liest Leben und Ausdauer jedes Bild selbst.
func set_player_hp(hp: float) -> void:
	player_hp = hp


func set_wave_text(text: String) -> void:
	if text != wave_text:
		wave_text = text
		status_changed.emit()


func set_ui_open(open: bool) -> void:
	ui_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


## Jemand spricht (Dialogfeld unten).
func say(text: String) -> void:
	message.emit(text)


## Kleine Randmeldung (Aufsammeln, Holz ...).
func notify(text: String) -> void:
	notified.emit(text)


## Große Ansage in der Bildmitte (Wellen, Truhen ...).
func announce(text: String) -> void:
	announced.emit(text)


func alert(text: String) -> void:
	alerted.emit(text)


## Warnung bei allen Spielern (z. B. Bewohner angegriffen: der Angriff läuft nur beim Host).
func alert_all(text: String) -> void:
	alert(text)
	Net.world_event("alert", [text])   # nicht über die Welt: auch während ein Befehl des Mitspielers läuft


## Randmeldung / große Ansage bei allen Spielern (für alles, was nur der Host rechnet: Arbeiter, Lager ...).
func notify_all(text: String) -> void:
	notify(text)
	Net.world_event("report", [text])


## Brief für diesen Spieler (letters.gd): from = Absender, seal = Farbe des Siegels.
signal letter_came
var letters: Array = []   # ungelesene Briefe


func letter(title: String, text: String, from: String, seal := Color(0.6, 0.12, 0.1)) -> void:
	letters.append({"title": title, "text": text, "from": from, "seal": seal})
	while letters.size() > 5:   # nur die neuesten
		letters.remove_at(0)
	letter_came.emit()


func letter_all(title: String, text: String, from: String, seal := Color(0.6, 0.12, 0.1)) -> void:
	letter(title, text, from, seal)
	Net.world_event("letter", [title, text, from, seal])


## Zeitlupe: steps = [[Tempo, echte Sekunden], ...]. Im Mehrspieler nie (sonst liefen die Welten auseinander).
func slow_motion(steps: Array) -> void:
	if Net.active or Engine.time_scale != 1.0:
		return
	for s in steps:
		Engine.time_scale = s[0]
		await get_tree().create_timer(s[1], true, false, true).timeout
	Engine.time_scale = 1.0


func announce_all(text: String) -> void:
	announce(text)
	Net.world_event("announce", [text, "", 0.0])


# ------------------------------------------------------------ Einstellungen (user://settings.cfg)
signal settings_changed
signal language_changed
var language := ""   # "en" oder "de", anfangs wie das Betriebssystem
var settings := {"quality": 1.0, "vsync": 1.0, "fps": 0.0, "master": 1.0, "sens": 1.0, "view": 300.0, "fov": 75.0, "res3d": 0.85, "auto": 1.0, "border": 1.0}   # res3d: 3D-Auflösung (Leistung), Oberfläche bleibt scharf


## Automatische Anpassung (gfx_auto.gd): [3D-Auflösung, Gras-Weite, Grafikstufe tiefer, Sichtweite höchstens]
const GFX_STEPS := [[1.0, 1.0, 0, 999.0], [0.88, 0.85, 0, 260.0], [0.78, 0.65, 1, 220.0], [0.7, 0.5, 2, 180.0], [0.6, 0.35, 2, 140.0]]
var gfx_step := 0


func gfx_quality() -> int:
	return maxi(0, int(settings.quality) - GFX_STEPS[gfx_step][2])


func gfx_res() -> float:
	return maxf(0.45, settings.res3d * GFX_STEPS[gfx_step][0])


func gfx_view() -> float:
	return minf(settings.view, GFX_STEPS[gfx_step][3])


## Wie weit Gras steht (1 = voll): auf der niedrigen Stufe kürzer
func gfx_grass() -> float:
	return (0.6 if int(settings.quality) == 0 else 1.0) * GFX_STEPS[gfx_step][1]


func load_settings() -> void:
	var c := ConfigFile.new()
	var ok := c.load(Profile.file("settings.cfg")) == OK
	set_language(c.get_value("game", "language", "de" if OS.get_locale_language() == "de" else "en"), false)
	for k in settings:
		settings[k] = float(c.get_value("game", k, settings[k]))
	for b in BINDS:
		var ev = c.get_value("keys", b[0], null)
		if ev is InputEvent:
			_set_key(b[0], ev)
	_apply_settings()
	if not ok:
		return
	if bool(c.get_value("game", "fullscreen", false)) and not Engine.is_embedded_in_editor():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func set_setting(k: String, v) -> void:
	settings[k] = v
	_save_settings()
	settings_changed.emit()


func set_language(l: String, keep := true) -> void:
	language = l
	TranslationServer.set_locale(l)
	language_changed.emit()
	if keep:
		_save_settings()


func _apply_settings() -> void:
	Engine.max_fps = int(settings.fps)
	if DisplayServer.get_name() != "headless":
		var want := DisplayServer.VSYNC_ENABLED if settings.vsync > 0.5 else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != want:
			DisplayServer.window_set_vsync_mode(want)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(settings.master, 0.0001)))


func _save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("game", "language", language)
	for b in BINDS:
		c.set_value("keys", b[0], InputMap.action_get_events(b[0])[0])
	for k in settings:
		c.set_value("game", k, settings[k])
	c.set_value("game", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	c.save(Profile.file("settings.cfg"))


func toggle_fullscreen() -> void:
	if Engine.is_embedded_in_editor():
		notify("Fullscreen only works in its own window.")
		return
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_save_settings()


## F11: Vollbild an/aus (gilt überall, auch in Menüs).
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F11:
		get_viewport().set_input_as_handled()
		if Engine.is_embedded_in_editor():
			notify("Fullscreen only works in its own window (turn off embedding in the Godot editor).")
			return
		toggle_fullscreen()
