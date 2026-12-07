extends Node
## Globaler Spielzustand (Autoload "Game"): Inventar, Geld, Hotbar,
## Baupläne, Aufträge, Leben des Spielers und Meldungen.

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
	"stick": "Stöcke",
	"pebble": "Kieselsteine",
	"wood": "Holz",
	"stone": "Stein",
	"iron": "Eisen",
	"copper_ore": "Kupfererz",
	"copper_helmet": "Kupferhelm",
	"copper_armor": "Kupferbrustpanzer",
	"copper_legs": "Kupferbeinschienen",
	"copper_boots": "Kupferstiefel",
	"iron_helmet": "Eisenhelm",
	"chief_helmet": "Häuptlingshelm",
	"iron_legs": "Eisenbeinschienen",
	"iron_boots": "Eisenstiefel",
	"axe": "Holzaxt",
	"pickaxe": "Steinspitzhacke",
	"bow": "Bogen",
	"sword": "Holzschwert",
	"arrow": "Pfeile",
	"stone_ball": "Steinkugeln",
	"dirt": "Erde",
	"shovel": "Schaufel",
	"iron_axe": "Eisenaxt",
	"iron_pickaxe": "Eisenspitzhacke",
	"iron_sword": "Eisenschwert",
	"armor": "Eisenbrustpanzer",
	"wheat": "Weizen",
	"potato": "Kartoffeln",
	"carrot": "Karotten",
	"bread": "Brot",
	"baked_potato": "Ofenkartoffeln",
	"hoe": "Hacke",
	"sapling": "Setzlinge",
	"seed_wheat": "Weizensamen",
	"seed_potato": "Saatkartoffeln",
	"seed_carrot": "Karottensamen",
	"fish": "Rohe Fische",
	"cooked_fish": "Gebratener Fisch",
	"fishing_rod": "Angel",
	"meat": "Rohes Fleisch",
	"cooked_meat": "Gebratenes Fleisch",
	"hide": "Felle",
	"copper_bar": "Kupferbarren",
	"fur_vest": "Fellweste",
	"fur_boots": "Fellstiefel",
	"pitch": "Pech",
	"bucket": "Eimer",
	"fire_arrow": "Brandpfeile",
	"ring_strength": "Kraftring",
	"ring_guard": "Schutzring",
	"ring_archer": "Schützenring",
	"ring_swift": "Windring",
	"ring_life": "Lebensring",
	"ring_stamina": "Ausdauerring",
	"ring_gold": "Goldring",
	"ring_king": "Königsring",
	"key_t1": "Bronzeschlüssel (Tempel)",
	"key_t2": "Silberschlüssel (Tempel)",
	"key_t3": "Goldschlüssel (Tempel)",
	"key_d1": "Bronzeschlüssel (Mine)",
	"key_d2": "Silberschlüssel (Mine)",
	"key_d3": "Goldschlüssel (Mine)",
}
## Ringe: findet man in Truhen oder erkämpft sie (Bosse, selten Trolle). Zwei Ringplätze beim Spieler.
## melee/bow: mehr Schaden, armor: Schutz, speed: Lauftempo, regen: schneller heilen,
## stamina: weniger Ausdauer verbrauchen, gold: mehr Gold für besiegte Gegner (alles Anteile, 0.2 = 20 %)
const RINGS := {
	"ring_strength": {"desc": "+25 % Nahkampfschaden", "melee": 0.25},
	"ring_guard": {"desc": "+8 % Schutz", "armor": 0.08},
	"ring_archer": {"desc": "+25 % Bogenschaden", "bow": 0.25},
	"ring_swift": {"desc": "+12 % Lauftempo", "speed": 0.12},
	"ring_life": {"desc": "heilt doppelt so schnell", "regen": 1.0},
	"ring_stamina": {"desc": "-35 % Ausdauerverbrauch", "stamina": 0.35},
	"ring_gold": {"desc": "+50 % Gold von Gegnern", "gold": 0.5},
	"ring_king": {"desc": "+15 % Schaden, +6 % Schutz, +8 % Tempo", "melee": 0.15, "bow": 0.15, "armor": 0.06, "speed": 0.08},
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
const EDIBLE := {"carrot": 6.0, "potato": 4.0, "baked_potato": 15.0, "bread": 25.0, "fish": 2.0, "cooked_fish": 20.0, "meat": 3.0, "cooked_meat": 25.0}
## Wie satt das Essen macht (Hunger 0-100)
const NUTRITION := {"carrot": 10.0, "potato": 8.0, "baked_potato": 30.0, "bread": 40.0, "fish": 8.0, "cooked_fish": 35.0, "meat": 10.0, "cooked_meat": 45.0}
## Was der Koch (und der Ofen) daraus macht: roh -> [gekocht, so viele rohe für 1 Stück]
const COOK := {"fish": ["cooked_fish", 1], "meat": ["cooked_meat", 1], "potato": ["baked_potato", 1], "wheat": ["bread", 3]}
const FOOD_ITEMS := ["fish", "cooked_fish", "meat", "cooked_meat", "potato", "baked_potato", "wheat", "bread", "carrot"]
## Werkzeuge/Waffen: einzeln in der Hotbar, ohne Stückzahl
## Rohstoffe (gibt der Alles-Knopf je 100 Mal)
const RESOURCES := ["wood", "stone", "stick", "pebble", "iron", "copper_ore", "dirt", "arrow", "stone_ball",
	"wheat", "potato", "carrot", "sapling", "seed_wheat", "seed_potato", "seed_carrot", "fish", "meat", "hide", "copper_bar", "pitch", "fire_arrow"]
## Ausrüstung für Arbeiter: welche Gegenstände in welchen Platz passen
## (4 Rüstungsplätze, ein Werkzeug, eine Waffe)
const GEAR := {
	"head": ["copper_helmet", "iron_helmet", "chief_helmet"],
	"chest": ["fur_vest", "copper_armor", "armor"],
	"legs": ["copper_legs", "iron_legs"],
	"feet": ["fur_boots", "copper_boots", "iron_boots"],
	"tool": ["hoe", "axe", "iron_axe", "pickaxe", "iron_pickaxe", "shovel", "fishing_rod", "bucket"],
	"weapon": ["sword", "iron_sword"],
}
const GEAR_NAMES := {"head": "Kopf", "chest": "Brust", "legs": "Beine", "feet": "Füße", "tool": "Werkzeug", "weapon": "Waffe", "ring1": "Ring", "ring2": "Ring"}
## Schutz je Rüstungsteil (Anteil weniger Schaden, wird addiert)
const ARMOR_VALUE := {"fur_vest": 0.07, "fur_boots": 0.02, "copper_helmet": 0.06, "copper_armor": 0.12, "copper_legs": 0.09, "copper_boots": 0.03,
	"iron_helmet": 0.09, "armor": 0.17, "iron_legs": 0.12, "iron_boots": 0.05, "chief_helmet": 0.16}


## Rüstung des Spielers (Kopf, Brust, Beine, Füße).
var player_gear := {"head": "", "chest": "", "legs": "", "feet": "", "ring1": "", "ring2": ""}


func player_armor() -> float:
	var a := 0.0
	for k in player_gear:
		a += ARMOR_VALUE.get(player_gear[k], 0.0)
	return minf(a + ring_bonus("armor"), 0.8)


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
const TOOLS := ["axe", "pickaxe", "bow", "sword", "iron_axe", "iron_pickaxe", "iron_sword", "hoe", "shovel", "fishing_rod"]

## Alle Baupläne. Sichtbar im Baumenü erst, wenn freigeschaltet.
const BLUEPRINTS := {
	"wood_block": {"name": "Holzblock", "cat": "Blöcke", "cost": {"wood": 4}, "hp": 15.0, "color": Color(0.55, 0.38, 0.2)},
	"dirt_block": {"name": "Erdblock", "cat": "Blöcke", "cost": {"dirt": 4}, "hp": 8.0, "color": Color(0.45, 0.32, 0.2)},
	"stone_block": {"name": "Steinblock", "cat": "Blöcke", "cost": {"stone": 4}, "hp": 25.0, "color": Color(0.5, 0.5, 0.52)},
	"palisade": {"name": "Holzpalisade", "cat": "Verteidigung", "cost": {"wood": 8}, "hp": 150.0, "color": Color(0.45, 0.3, 0.15)},
	"spikes": {"name": "Spitzpfahl (schräg gerammt, Kiesel halten ihn)", "cat": "Verteidigung", "cost": {"stick": 2, "pebble": 6}, "hp": 60.0, "color": Color(0.5, 0.35, 0.18)},
	"stone_wall": {"name": "Steinmauer", "cat": "Verteidigung", "cost": {"stone": 12}, "hp": 650.0, "color": Color(0.52, 0.52, 0.54)},
	"rampart": {"name": "Wehrmauer (dick, begehbar, Zinnen)", "cat": "Verteidigung", "cost": {"stone": 24}, "hp": 1400.0, "color": Color(0.56, 0.56, 0.58)},
	"ladder": {"name": "Leiter (dockt an Mauern an)", "cat": "Verteidigung", "cost": {"wood": 4, "stick": 8}, "hp": 60.0, "color": Color(0.55, 0.38, 0.2)},
	"gate": {"name": "Holztor (nur für Freunde offen)", "cat": "Verteidigung", "cost": {"wood": 12, "iron": 2}, "hp": 260.0, "color": Color(0.5, 0.34, 0.17)},
	"pit_trap": {"name": "Fallgrube (bremst Gegner)", "cat": "Verteidigung", "cost": {"wood": 4, "stick": 6}, "hp": 90.0, "color": Color(0.32, 0.22, 0.12)},
	"hut": {"name": "Hütte (Zuhause für 1 Arbeiter)", "cat": "Handwerk", "cost": {"wood": 36, "stone": 12}, "hp": 400.0, "color": Color(0.55, 0.38, 0.2)},
	"torch": {"name": "Fackel", "cat": "Licht", "cost": {"wood": 2, "stick": 2}, "hp": 20.0, "color": Color(0.9, 0.6, 0.2)},
	"workbench": {"name": "Werkbank", "cat": "Handwerk", "cost": {"wood": 12, "stone": 4}, "hp": 120.0, "color": Color(0.5, 0.34, 0.18)},
	# Gegenstände: werden hergestellt statt gebaut ("item"); "bench" = nur an einer Werkbank
	"axe": {"name": "Holzaxt", "cat": "Werkzeug", "cost": {"stick": 6, "pebble": 4}, "item": "axe"},
	"pickaxe": {"name": "Steinspitzhacke", "cat": "Werkzeug", "cost": {"wood": 4, "stick": 4, "stone": 6}, "item": "pickaxe", "bench": true},
	"shovel": {"name": "Schaufel (gräbt Erde ab)", "cat": "Werkzeug", "cost": {"wood": 4, "stick": 4, "stone": 2}, "item": "shovel", "bench": true},
	"hoe": {"name": "Hacke", "cat": "Werkzeug", "cost": {"wood": 4, "stick": 4, "stone": 2}, "item": "hoe", "bench": true},
	"sword": {"name": "Holzschwert", "cat": "Waffen", "cost": {"wood": 6, "stick": 2}, "item": "sword"},
	"bow": {"name": "Bogen", "cat": "Waffen", "cost": {"wood": 6, "stick": 6}, "item": "bow", "bench": true},
	"iron_axe": {"name": "Eisenaxt", "cat": "Werkzeug", "cost": {"iron": 6, "stick": 4}, "item": "iron_axe", "bench": true},
	"iron_pickaxe": {"name": "Eisenspitzhacke", "cat": "Werkzeug", "cost": {"iron": 6, "stick": 4}, "item": "iron_pickaxe", "bench": true},
	"iron_sword": {"name": "Eisenschwert", "cat": "Waffen", "cost": {"iron": 10, "wood": 2}, "item": "iron_sword", "bench": true},
	"armor": {"name": "Eisenbrustpanzer", "cat": "Rüstung", "cost": {"iron": 16}, "item": "armor", "bench": true},
	"copper_helmet": {"name": "Kupferhelm", "cat": "Rüstung", "cost": {"copper_bar": 4}, "item": "copper_helmet", "bench": true},
	"copper_armor": {"name": "Kupferbrustpanzer", "cat": "Rüstung", "cost": {"copper_bar": 6}, "item": "copper_armor", "bench": true},
	"copper_legs": {"name": "Kupferbeinschienen", "cat": "Rüstung", "cost": {"copper_bar": 6}, "item": "copper_legs", "bench": true},
	"copper_boots": {"name": "Kupferstiefel", "cat": "Rüstung", "cost": {"copper_bar": 4}, "item": "copper_boots", "bench": true},
	"iron_helmet": {"name": "Eisenhelm", "cat": "Rüstung", "cost": {"iron": 8}, "item": "iron_helmet", "bench": true},
	"iron_legs": {"name": "Eisenbeinschienen", "cat": "Rüstung", "cost": {"iron": 12}, "item": "iron_legs", "bench": true},
	"iron_boots": {"name": "Eisenstiefel", "cat": "Rüstung", "cost": {"iron": 6}, "item": "iron_boots", "bench": true},
	"ballista": {"name": "Armbrustgeschütz", "cat": "Verteidigung", "cost": {"wood": 16, "iron": 6, "stick": 8}, "hp": 220.0, "color": Color(0.45, 0.3, 0.15)},
	"archer_tower": {"name": "Bogenturm", "cat": "Verteidigung", "cost": {"wood": 24, "stick": 12}, "hp": 260.0, "color": Color(0.5, 0.34, 0.17)},
	"crossbow_tower": {"name": "Armbrustturm", "cat": "Verteidigung", "cost": {"wood": 32, "stone": 12, "iron": 4, "stick": 8}, "hp": 320.0, "color": Color(0.45, 0.3, 0.15)},
	"wall_crossbow": {"name": "Armbruststation (Modul oben auf Steinmauern)", "cat": "Verteidigung", "cost": {"wood": 16, "iron": 4, "stick": 8}, "hp": 200.0, "color": Color(0.45, 0.3, 0.15)},
	"catapult": {"name": "Katapult", "cat": "Verteidigung", "cost": {"wood": 28, "stone": 16, "stick": 12}, "hp": 260.0, "color": Color(0.48, 0.33, 0.17)},
	"cannon": {"name": "Kanone", "cat": "Verteidigung", "cost": {"wood": 12, "iron": 20, "stone": 8}, "hp": 300.0, "color": Color(0.42, 0.28, 0.14)},
	"bread": {"name": "Brot", "cat": "Nahrung", "cost": {"wheat": 6}, "item": "bread"},
	"baked_potato": {"name": "Ofenkartoffeln (2 Stück)", "cat": "Nahrung", "cost": {"potato": 4, "wood": 2}, "item": "baked_potato", "amount": 2},
	"sticks": {"name": "Stöcke (4 Stück)", "cat": "Handwerk", "cost": {"wood": 1}, "item": "stick", "amount": 4, "bench": true},
	"pebbles": {"name": "Kieselsteine (3 Stück)", "cat": "Handwerk", "cost": {"stone": 1}, "item": "pebble", "amount": 3, "bench": true},
	"arrows": {"name": "Pfeile (5 Stück)", "cat": "Waffen", "cost": {"stick": 5, "pebble": 5}, "item": "arrow", "amount": 5},
	"stone_balls": {"name": "Steinkugeln (3 Stück)", "cat": "Waffen", "cost": {"stone": 4}, "item": "stone_ball", "amount": 3, "bench": true},
	"storage": {"name": "Werkstofflager (fester Platz im Lager, ausbaubar)", "cat": "Handwerk", "cost": {"wood": 16}, "hp": 300.0, "color": Color(0.5, 0.35, 0.18)},
	"ammo_depot": {"name": "Großes Munitionslager (fester Platz im Lager)", "cat": "Verteidigung", "cost": {"wood": 24, "stone": 12}, "hp": 300.0, "color": Color(0.45, 0.32, 0.18)},
	"ammo_box": {"name": "Munitionskiste (dockt an Geschütze an)", "cat": "Verteidigung", "cost": {"wood": 8}, "hp": 90.0, "color": Color(0.55, 0.4, 0.2)},
	"food_storage": {"name": "Lebensmittellager (fester Platz im Lager)", "cat": "Nahrung", "cost": {"wood": 20}, "hp": 250.0, "color": Color(0.55, 0.4, 0.22)},
	"oven": {"name": "Ofen (fester Platz im Lager)", "cat": "Nahrung", "cost": {"stone": 20, "wood": 4}, "hp": 300.0, "color": Color(0.55, 0.5, 0.48)},
	"fishing_rod": {"name": "Angel", "cat": "Werkzeug", "cost": {"stick": 6, "wood": 2}, "item": "fishing_rod"},
	"cooked_fish": {"name": "Gebratener Fisch (am Ofen)", "cat": "Nahrung", "cost": {"fish": 2, "wood": 2}, "item": "cooked_fish", "oven": true},
	"cooked_meat": {"name": "Gebratenes Fleisch (am Ofen)", "cat": "Nahrung", "cost": {"meat": 2, "wood": 2}, "item": "cooked_meat", "oven": true},
	"copper_bar": {"name": "Kupferbarren schmelzen (am Ofen)", "cat": "Handwerk", "cost": {"copper_ore": 2, "wood": 1}, "item": "copper_bar", "oven": true},
	"fur_vest": {"name": "Fellweste", "cat": "Rüstung", "cost": {"hide": 8}, "item": "fur_vest", "bench": true},
	"fur_boots": {"name": "Fellstiefel", "cat": "Rüstung", "cost": {"hide": 4}, "item": "fur_boots", "bench": true},
	"well": {"name": "Brunnen (Wasser zum Trinken)", "cat": "Nahrung", "cost": {"stone": 24, "wood": 8}, "hp": 400.0, "color": Color(0.5, 0.5, 0.52)},
	"water_barrel": {"name": "Wasserfass (Regen füllt es)", "cat": "Nahrung", "cost": {"wood": 12}, "hp": 120.0, "color": Color(0.5, 0.34, 0.17)},
	"bucket": {"name": "Eimer (zum Pechschöpfen)", "cat": "Werkzeug", "cost": {"wood": 8, "iron": 2}, "item": "bucket", "bench": true},
	"pitch_bucket": {"name": "Pecheimer (dockt an Pechnase an)", "cat": "Verteidigung", "cost": {"wood": 6, "iron": 2}, "hp": 80.0, "color": Color(0.45, 0.3, 0.16)},
	"fire_arrows": {"name": "Brandpfeile (5 Stück, setzen Gegner in Brand)", "cat": "Waffen", "cost": {"arrow": 5, "pitch": 2}, "item": "fire_arrow", "amount": 5, "bench": true},
	"pitch_nose": {"name": "Pechnase (gießt brennendes Pech, auf Mauern)", "cat": "Verteidigung", "cost": {"wood": 12, "iron": 4, "pitch": 4}, "hp": 200.0, "color": Color(0.42, 0.29, 0.15)},
	"watchtower": {"name": "Wachturm mit Glocke (warnt vor Wellen)", "cat": "Verteidigung", "cost": {"wood": 28, "stone": 8}, "hp": 300.0, "color": Color(0.5, 0.34, 0.17)},
}
const CATEGORIES := ["Blöcke", "Verteidigung", "Licht", "Handwerk", "Werkzeug", "Waffen", "Rüstung", "Nahrung"]
const HOTBAR_SIZE := 9

var inventory: Dictionary = {}
var money: int = 0
var opened_chests: Array = []   # Truhen, die DIESER Spieler schon geplündert hat ("x,z"); jeder Spieler darf jede einmal
var waves_done := 0   # abgewehrte Wellen (schaltet spätere Aufträge frei)
var has_axe := false
## Haltbarkeit: so viele Einsätze hält ein Werkzeug / eine Waffe, dann zerbricht es (das nächste gleiche ist neu).
const DURABILITY := {"axe": 160, "pickaxe": 160, "shovel": 160, "hoe": 130, "sword": 140, "bow": 120, "fishing_rod": 60,
	"iron_axe": 520, "iron_pickaxe": 520, "iron_sword": 460}
var wear := {}   # Gegenstands-ID -> schon verbrauchte Einsätze des gerade benutzten Stücks
var blueprints: Array[String] = []
var hotbar: Array[String] = []
var selected := 0
var quests: Dictionary = {}
var player_hp := 100.0
const STAMINA_MAX := 150.0
var player_stamina := STAMINA_MAX
var wave_text := ""
var clock_text := ""   # Tageszeit, von der Welt gesetzt
var camp_name := ""    # Lagerstufe (Lager, Siedlung, Dorf, Burgdorf)
var camp_level := 1
var ui_open := false
var wave_dir := Vector3.INF   # Wachturm: woher die nächste Welle kommt (Kompass)
# Forschung beim Gelehrten: id -> {name, desc, cost (Gegenstände + "gold"), time (s), blueprint (optional)}
## Alles Nützliche (Kupfer, Eisen, Brandpfeile ...). Pläne, die man erkämpfen muss (Katapult, Kanone ...), gibt es hier nicht.
const RESEARCH := {
	"copper": {"name": "Kupferschmiede", "desc": "Baupläne: Kupferhelm, -brustpanzer, -beinschienen und -stiefel.", "cost": {"copper_bar": 6, "hide": 4, "wood": 20, "gold": 40}, "time": 60.0,
		"blueprint": ["copper_helmet", "copper_armor", "copper_legs", "copper_boots"]},
	"iron_tools": {"name": "Eisenwerkzeug", "desc": "Baupläne: Eisenaxt und Eisenspitzhacke (doppelt so schnell).", "cost": {"iron": 10, "wood": 20, "gold": 50}, "time": 60.0,
		"blueprint": ["iron_axe", "iron_pickaxe"]},
	"iron_weapons": {"name": "Eisenwaffen", "desc": "Bauplan: Eisenschwert.", "cost": {"iron": 15, "wood": 20, "hide": 4, "gold": 80}, "time": 75.0, "blueprint": ["iron_sword"]},
	"iron_armor": {"name": "Eisenrüstung", "desc": "Baupläne: Eisenhelm, -brustpanzer, -beinschienen und -stiefel.", "cost": {"iron": 25, "copper_bar": 5, "gold": 120}, "time": 100.0,
		"blueprint": ["armor"]},
	"fire_arrows": {"name": "Brandpfeile", "desc": "Bauplan: Brandpfeile und Pecheimer.", "cost": {"pitch": 8, "wood": 30, "arrow": 20}, "time": 60.0, "blueprint": ["fire_arrows", "pitch_bucket"]},
	"scouting": {"name": "Kartenkunde", "desc": "Alle Burgen und Feindlager erscheinen auf der Karte.", "cost": {"wood": 20, "hide": 4, "gold": 60}, "time": 45.0},
	"tools": {"name": "Werkzeugkunde", "desc": "Werkzeuge halten 50 % länger.", "cost": {"wood": 40, "stone": 30, "iron": 8}, "time": 60.0},
	"farming": {"name": "Ackerbau", "desc": "Felder wachsen 40 % schneller.", "cost": {"wood": 30, "seed_wheat": 10, "bread": 5}, "time": 60.0},
	"masonry": {"name": "Steinmetzkunst", "desc": "Neue Steinbauten haben 50 % mehr Leben.", "cost": {"stone": 80, "iron": 10}, "time": 90.0},
	"medicine": {"name": "Heilkunde", "desc": "Du und die Arbeiter heilen doppelt so schnell.", "cost": {"cooked_meat": 10, "bread": 10, "hide": 5}, "time": 90.0},
	"warcraft": {"name": "Kriegskunst", "desc": "Arbeiter und Krieger treffen 30 % härter.", "cost": {"iron": 20, "wood": 40, "gold": 150}, "time": 120.0},
}
var research := {}           # fertig erforscht: id -> true (gehört allen)
var research_active := ""    # wird gerade erforscht
var research_left := 0.0     # Sekunden bis fertig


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
	{"key": "tempo", "name": "Spieltempo", "desc": "Wie schnell Tage und Nächte vergehen",
		"opts": [["Gemächlich", 0.6], ["Normal", 1.0], ["Flott", 1.4], ["Rasant", 2.0]]},
	{"key": "count", "name": "Gegneranzahl", "desc": "Wie viele Gegner jede Welle bringt",
		"opts": [["Wenige", 0.6], ["Weniger", 0.8], ["Normal", 1.0], ["Mehr", 1.25], ["Horden", 1.6], ["Heerscharen", 2.0]]},
	{"key": "hp", "name": "Gegnerleben", "desc": "Wie viel die Gegner aushalten",
		"opts": [["Zerbrechlich", 0.6], ["Weich", 0.8], ["Normal", 1.0], ["Zäh", 1.3], ["Gepanzert", 1.6], ["Unbeugsam", 2.0]]},
	{"key": "dmg", "name": "Gegnerschaden", "desc": "Wie hart die Gegner zuschlagen",
		"opts": [["Sanft", 0.5], ["Mild", 0.75], ["Normal", 1.0], ["Hart", 1.3], ["Brutal", 1.6], ["Tödlich", 2.0]]},
	{"key": "roam", "name": "Streuner", "desc": "Gegner, die nachts zwischen den Wellen auftauchen",
		"opts": [["Keine", 0.0], ["Wenige", 0.5], ["Normal", 1.0], ["Viele", 1.6]]},
	{"key": "gold", "name": "Belohnungen", "desc": "Gold für Abschüsse, Wellen und Raubzüge",
		"opts": [["Karg", 0.6], ["Knapp", 0.8], ["Normal", 1.0], ["Reich", 1.3], ["Üppig", 1.7]]},
	{"key": "grow", "name": "Pflanzenwachstum", "desc": "Wie schnell Feldfrüchte und Setzlinge reifen",
		"opts": [["Sehr langsam", 0.5], ["Normal", 1.0], ["Schneller", 2.0], ["Schnell", 4.0]]},
	{"key": "death", "name": "Beim Tod", "desc": "Was mit deinem Inventar passiert, wenn du stirbst (angelegte Rüstung und Ringe bleiben)",
		"opts": [["Inventar behalten", 0.0], ["Inventar fallen lassen", 1.0], ["Inventar verlieren", 2.0]]},
]
## Schwierigkeitsstufen setzen mehrere Regeln auf einmal (Spieltempo und Pflanzen bleiben, wie sie sind).
const DIFFICULTIES := [
	["Leicht", {"count": 0.8, "hp": 0.8, "dmg": 0.75, "roam": 0.5, "gold": 1.3}],
	["Normal", {"count": 1.0, "hp": 1.0, "dmg": 1.0, "roam": 1.0, "gold": 1.0}],
	["Schwer", {"count": 1.25, "hp": 1.3, "dmg": 1.3, "roam": 1.6, "gold": 0.8}],
	["Albtraum", {"count": 1.6, "hp": 1.6, "dmg": 1.6, "roam": 1.6, "gold": 0.6}],
]
var rules := default_rules()


static func default_rules() -> Dictionary:
	var r := {}
	for d in RULE_DEFS:
		r[d.key] = 1.0
	return r


## Faktor einer Regel (1.0 = Normal).
func rule(key: String) -> float:
	return float(rules.get(key, 1.0))


## Name der Schwierigkeit, wenn die Regeln genau einer Stufe entsprechen, sonst "Eigene".
func difficulty_name(r: Dictionary = rules) -> String:
	for d in DIFFICULTIES:
		var same := true
		for k in d[1]:
			if not is_equal_approx(float(r.get(k, 1.0)), d[1][k]):
				same = false
		if same:
			return d[0]
	return "Eigene"


const PLANT_SPEED := 0.2   # alle Pflanzen (Feldfrüchte, Setzlinge) wachsen nur 0.2-mal so schnell
var growth_mult := 1.0   # Wetter: bei Regen wachsen Pflanzen schneller
var hunger := 100.0   # 100 = satt, 0 = verhungert (kostet Leben)
var save_path := "user://save.dat"   # Tests nutzen eine eigene Datei
var load_pending := false   # Hauptmenü "Spiel fortsetzen": die Welt lädt den Spielstand
var load_path := ""         # welcher Spielstand geladen wird ("" = save_path)
var load_data := {}         # Mehrspieler: Welt-Paket vom Host (statt aus einer Datei)
## Drei Speicherplätze zum Selbstspeichern und einer für das automatische Speichern am Morgen.
const SAVE_SLOTS := ["user://save.dat", "user://save2.dat", "user://save3.dat"]
const AUTO_SAVE := "user://autosave.dat"
var thirst := 100.0   # 100 = getrunken, 0 = verdurstet (kostet Leben)

## Fähigkeiten des Spielers (Leveln durch Tun, Stufe 1-100)
const SKILLS := {
	"wood": {"name": "Holzfällen", "info": "schneller Bäume fällen, mehr Holz"},
	"mining": {"name": "Bergbau", "info": "schneller Stein abbauen, mehr Erz"},
	"digging": {"name": "Graben", "info": "schneller graben, öfter Samen"},
	"farming": {"name": "Ackerbau", "info": "größere Ernte"},
	"fishing": {"name": "Angeln", "info": "Fische beißen schneller an"},
	"cooking": {"name": "Kochen", "info": "manchmal eine Portion extra"},
	"combat": {"name": "Nahkampf", "info": "mehr Schaden mit Schwert und Werkzeug"},
	"archery": {"name": "Bogenschießen", "info": "mehr Schaden mit dem Bogen"},
	"endurance": {"name": "Ausdauer", "info": "Sprinten kostet weniger Kraft"},
}
const SKILL_MAX := 100
signal skill_up(id: String, level: int)
var skill_xp := {}   # id -> Erfahrung auf der aktuellen Stufe
var skill_lv := {}   # id -> Stufe (1-100)


func skill(id: String) -> int:
	return skill_lv.get(id, 1)


## Erfahrung für die nächste Stufe: wächst mit der Stufe (etwa dreimal so viel wie früher).
func skill_need(level: int) -> float:
	return 10.0 + level * 1.5


## 0 bei Stufe 1, 1 bei Stufe 100.
func skill_frac(id: String) -> float:
	return (skill(id) - 1) / float(SKILL_MAX - 1)


func add_xp(id: String, amount := 1.0) -> void:
	var lv := skill(id)
	if lv >= SKILL_MAX:
		return
	var xp: float = skill_xp.get(id, 0.0) + amount
	while xp >= skill_need(lv) and lv < SKILL_MAX:
		xp -= skill_need(lv)
		lv += 1
		skill_lv[id] = lv
		notify("%s: Stufe %d" % [SKILLS[id].name, lv])
		skill_up.emit(id, lv)
		Sfx.ui("levelup", -4.0)
	skill_xp[id] = xp


func _ready() -> void:
	_add_action("move_forward", KEY_W)
	_add_action("move_back", KEY_S)
	_add_action("move_left", KEY_A)
	_add_action("move_right", KEY_D)
	_add_action("jump", KEY_SPACE)
	_add_action("sprint", KEY_SHIFT)
	_add_action("interact", KEY_E)
	_add_action("inventory", KEY_TAB)
	_add_action("build_menu", KEY_F)
	_add_action("workers_menu", KEY_G)
	_add_action("map", KEY_M)
	_add_mouse_action("attack", MOUSE_BUTTON_LEFT)
	_add_mouse_action("demolish", MOUSE_BUTTON_RIGHT)
	load_settings()
	var ui := preload("res://scripts/ui_style.gd")
	ThemeDB.fallback_font = ui.body_font()   # Buchschrift für alle Texte
	ThemeDB.get_default_theme().merge_with(ui.make_theme())   # mittelalterlicher Look überall (auch in CanvasLayern)
	get_tree().root.theme = ui.make_theme()
	reset()


func reset() -> void:
	Net.guest_saves.clear()
	opened_chests = []
	stats = {}
	research = {}
	research_active = ""
	research_left = 0.0
	camp_level = 1
	camp_name = ""
	inventory.clear()
	wear.clear()
	money = 0
	has_axe = false
	waves_done = 0
	blueprints.clear()
	player_gear = {"head": "", "chest": "", "legs": "", "feet": "", "ring1": "", "ring2": ""}
	quests.clear()
	hotbar.clear()
	hotbar.resize(HOTBAR_SIZE)
	hotbar.fill("")
	selected = 0
	player_hp = 100.0
	player_stamina = STAMINA_MAX
	hunger = 100.0
	thirst = 100.0
	wave_dir = Vector3.INF
	skill_xp.clear()
	skill_lv.clear()
	wave_text = ""
	ui_open = false


func _add_action(action: String, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _add_mouse_action(action: String, button: MouseButton) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var mb := InputEventMouseButton.new()
	mb.button_index = button
	InputMap.action_add_event(action, mb)


# ------------------------------------------------------------ Inventar
func item_name(id: String) -> String:
	return ITEM_NAMES.get(id, id)


func count(id: String) -> int:
	return inventory.get(id, 0)


func add_item(id: String, amount: int = 1) -> void:
	inventory[id] = count(id) + amount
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
	if id in FOOD_ITEMS or EDIBLE.has(id):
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
	var f := FileAccess.open(path if path != "" else save_path, FileAccess.READ)
	if f == null:
		return {}
	var d = f.get_var()
	return d if d is Dictionary else {}


func write_save(d: Dictionary, path := "") -> bool:
	d.saved_at = Time.get_datetime_string_from_system(false, true)
	var f := FileAccess.open(path if path != "" else save_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(d)
	return true


## Kurzbeschreibung eines Spielstands für die Menüs ("" = leer).
func save_info(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var d := read_save(path)
	if d.is_empty():
		return "beschädigt"
	var h: float = d.get("hour", 0.0)
	var txt := "Tag %d, %02d:%02d Uhr" % [d.get("day", 1), int(h), int(fmod(h, 1.0) * 60.0)]
	var at: String = d.get("saved_at", "")
	if at.length() >= 16:   # "2026-12-06 15:02:11" -> "06.12. 15:02"
		txt += "  ·  gespeichert %s.%s. %s" % [at.substr(8, 2), at.substr(5, 2), at.substr(11, 5)]
	return txt


## Eigener Zustand (Vorrat, Pläne, Fähigkeiten ...) für den Spielstand.
## Statistik dieses Spielers (für die Übersicht am Spielende).
var stats := {}
const STAT_NAMES := {"built": "Gebaut", "trees": "Bäume gefällt", "stones": "Steine abgebaut", "downed": "Niedergeschlagen"}


func add_stat(k: String, n := 1) -> void:
	stats[k] = stats.get(k, 0) + n


## Erfolge: [Kennung, Name, Beschreibung]. Freigeschaltet wird in world.gd (_check_achievements).
const ACHIEVEMENTS := [
	["tree1", "Erster Baum", "Fälle deinen ersten Baum."],
	["trees25", "Holzfäller", "Fälle 25 Bäume."],
	["stones25", "Steinbrecher", "Baue 25 Steine ab."],
	["built50", "Baumeister", "Baue 50 Dinge."],
	["wave1", "Erste Verteidigung", "Wehre die erste Angriffswelle ab."],
	["wave10", "Unbezwingbar", "Wehre 10 Angriffswellen ab."],
	["kills100", "Hundert Feinde", "Besiegt zusammen 100 Gegner."],
	["rich", "Reich wie ein Fürst", "Besitze 1000 Gold auf einmal."],
	["week", "Eine Woche", "Überlebe sieben Tage."],
	["workers5", "Dorfgemeinschaft", "Habe fünf Arbeiter im Lager."],
	["camp3", "Wachsendes Dorf", "Baue das Lager auf Stufe 3 aus."],
	["castle", "Burgstürmer", "Erobere eine Burg."],
	["doors", "Schlüsselmeister", "Schließe drei Dungeon-Türen auf."],
	["temple", "Tempelreiniger", "Bezwinge den Hohepriester im Kultistentempel."],
	["dwarf", "Königsmörder der Tiefe", "Bezwinge den Zwergenkönig in der Zwergenmine."],
]
var achievements: Array = []   # freigeschaltete Kennungen (pro Spieler, im Spielstand)


func unlock_achievement(id: String) -> void:
	if id in achievements:
		return
	achievements.append(id)
	for a in ACHIEVEMENTS:
		if a[0] == id:
			notify("🏆 Erfolg: %s" % a[1])   # dezent am Rand statt großem Banner
	Sfx.ui("notify", -12.0)


func save_state() -> Dictionary:
	return {"stats": stats.duplicate(), "inventory": inventory.duplicate(), "money": money, "has_axe": has_axe, "blueprints": Array(blueprints),
		"hotbar": Array(hotbar), "selected": selected, "quests": quests.duplicate(true), "hunger": hunger, "thirst": thirst,
		"skill_xp": skill_xp.duplicate(), "skill_lv": skill_lv.duplicate(), "waves_done": waves_done,
		"player_gear": player_gear.duplicate(), "axe_item": true, "wear": wear.duplicate(), "chests": opened_chests.duplicate(),
		"achievements": achievements.duplicate()}


func load_state(d: Dictionary) -> void:
	inventory = d.get("inventory", {})
	stats = d.get("stats", {})
	wear = d.get("wear", {})
	money = d.get("money", 0)
	has_axe = d.get("has_axe", false)
	waves_done = d.get("waves_done", 0)
	opened_chests = d.get("chests", []).duplicate()
	achievements = d.get("achievements", []).duplicate()
	blueprints.assign(d.get("blueprints", []))
	blueprints.erase("pit_trap")   # Fallgrube gibt es nicht mehr
	for bp in blueprints.duplicate():   # ältere Spielstände: fehlende Extras nachreichen
		_add_extras(bp)
	hotbar.assign(d.get("hotbar", []))
	hotbar.resize(HOTBAR_SIZE)
	for i in HOTBAR_SIZE:
		if hotbar[i] == null:
			hotbar[i] = ""
	selected = d.get("selected", 0)
	quests = d.get("quests", {})
	hunger = d.get("hunger", 100.0)
	thirst = d.get("thirst", 100.0)
	skill_xp = d.get("skill_xp", {})
	skill_lv = d.get("skill_lv", {})
	player_gear = {"head": "", "chest": "", "legs": "", "feet": "", "ring1": "", "ring2": ""}
	player_gear.merge(d.get("player_gear", {}), true)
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
	wear[id] = wear.get(id, 0) + n
	if wear[id] >= max_wear(id):
		wear[id] = 0
		remove_items({id: 1})
		notify("%s ist zerbrochen!" % item_name(id))
		Sfx.ui("demolish", -4.0)
	else:
		hotbar_changed.emit()   # Haltbarkeitsbalken neu zeichnen


## Rest-Haltbarkeit 0..1 (1 = neu).
func durability(id: String) -> float:
	if not DURABILITY.has(id):
		return 1.0
	return 1.0 - float(wear.get(id, 0)) / max_wear(id)


## Haltbarkeit eines Werkzeugs (mit Werkzeugkunde 50 % mehr).
func max_wear(id: String) -> float:
	return DURABILITY[id] * (1.5 if research.has("tools") else 1.0)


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
	add_item("axe", 1)   # die Axt selbst ist ein normaler Gegenstand (herstellbar, Holzfällern gebbar)
	if "axe" not in hotbar:
		put_in_hotbar("axe")
	inventory_changed.emit()


func put_in_hotbar(id: String) -> void:
	var idx := hotbar.find(id)
	if idx == -1:
		if hotbar[selected] == "" :
			idx = selected
		else:
			idx = hotbar.find("")
			if idx == -1:
				idx = selected if hotbar[selected] != "axe" else HOTBAR_SIZE - 1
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
func craft(id: String, near_bench: bool, near_oven := false) -> String:
	var bp: Dictionary = BLUEPRINTS[id]
	if bp.get("bench", false) and not near_bench:
		return "Dafür brauchst du eine Werkbank in der Nähe."
	if bp.get("oven", false) and not near_oven:
		return "Das geht nur an einem Ofen."
	# mehrere Werkzeuge und Rüstungen gehen: die Arbeiter brauchen auch welche
	if not has_items(bp.cost):
		return "Nicht genug Material: " + cost_text(bp.cost)
	remove_items(bp.cost)
	var amount: int = bp.get("amount", 1)
	if bp.cat == "Nahrung":   # Kochen: übt und gibt manchmal eine Portion extra
		add_xp("cooking", 2.0)
		if randf() < skill_frac("cooking") * 0.5:
			amount += 1
	add_item(bp.item, amount)
	if bp.item == "armor" and count("armor") == 1:
		announce("Eisenbrustpanzer angelegt: du nimmst 35 % weniger Schaden.")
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
		return item_name(id)
	if BLUEPRINTS.has(id):
		return BLUEPRINTS[id].name
	return "%s
%d" % [item_name(id), count(id)]


# ------------------------------------------------------------ Baupläne
## Diese Baupläne bekommt man zusammen mit einem anderen dazu.
const BLUEPRINT_EXTRAS := {
	"workbench": ["sticks", "pebbles", "shovel", "dirt_block", "hoe", "fur_vest", "fur_boots", "water_barrel", "bucket"],
	"armor": ["iron_helmet", "iron_legs", "iron_boots"],
	"palisade": ["gate", "archer_tower"],
	"pitch_nose": ["pitch_bucket"],
	"stone_block": ["stone_wall", "rampart", "ladder"],
	"ballista": ["arrows", "ammo_depot", "ammo_box", "wall_crossbow"],
	"crossbow_tower": ["arrows", "ammo_depot", "ammo_box", "wall_crossbow"],
	"archer_tower": ["arrows", "ammo_depot", "ammo_box"],
	"catapult": ["stone_balls", "ammo_depot", "ammo_box"],
	"cannon": ["stone_balls", "ammo_depot", "ammo_box"],
}


func unlock_blueprint(id: String) -> bool:
	if id != "" and id != "pit_trap" and id not in blueprints:
		blueprints.append(id)
		Net.send("bp", [id])   # Mehrspieler: Baupläne gehören allen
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


# ------------------------------------------------------------ Einstellungen (user://settings.cfg)
signal settings_changed
const SETTINGS_CFG := "user://settings.cfg"
var settings := {"sens": 1.0, "view": 300.0, "fov": 75.0}


func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS_CFG) != OK:
		return
	for k in settings:
		settings[k] = float(c.get_value("game", k, settings[k]))
	if bool(c.get_value("game", "fullscreen", false)) and not Engine.is_embedded_in_editor():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func set_setting(k: String, v) -> void:
	settings[k] = v
	_save_settings()
	settings_changed.emit()


func _save_settings() -> void:
	var c := ConfigFile.new()
	for k in settings:
		c.set_value("game", k, settings[k])
	c.set_value("game", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	c.save(SETTINGS_CFG)


func toggle_fullscreen() -> void:
	if Engine.is_embedded_in_editor():
		notify("Vollbild geht nur im eigenen Fenster.")
		return
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	_save_settings()


## F11: Vollbild an/aus (gilt überall, auch in Menüs).
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F11:
		get_viewport().set_input_as_handled()
		if Engine.is_embedded_in_editor():
			notify("Vollbild geht nur im eigenen Fenster (im Godot-Editor die Einbettung ausschalten).")
			return
		toggle_fullscreen()
