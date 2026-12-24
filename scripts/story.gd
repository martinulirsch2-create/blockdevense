extends Node
## Die Geschichte des Signalfeuers: was auf den losen Seiten des Buchs steht (torn_book.gd), wie oft man nachgelegt hat und wie es ausgeht.
## Gezählt wird bei jedem Spieler gleich (Opfer und Morgen sieht jeder), über das Ende entscheidet der Host.

const FED := 0.7        # ab diesem Anteil geopferter Abende kann es erwachen
const STARVED := 0.25   # bis zu diesem Anteil ist es schwach genug zum Zerbrechen
const LAST_NIGHTS := 20 # so viele Nächte oder der Tod des Orkkönigs: dann steht die Wahl an
const FINALE := 1.6     # letzte Nacht: so viel stärker, dazu der Blutmond

## [ab so vielen überstandenen Nächten, genährt, dazwischen, hungrig]
const LORE := [
	[3, "'This fire is older than the kings. When it burns, traders and settlers find the way through the hills. When it is dark, the land forgets that we are here.'"],
	[6, "'The orcs see it too. The father of their king came to put the fire out, and he died at my door. The son has not forgotten. Every night he sends more.'"],
	[9, "'A high fire calls everyone: carts by day, claws by night. We had full barns and fresh graves. I would light it again.'",
		"'Some evenings I had no wood to spare. They came all the same. For an orc, an ember is enough.'",
		"'I let the fire burn low so that they would not see us. The traders stopped coming. The orcs did not.'"],
	[12, "'They blow the horn at midnight, when the flame stands highest. I have learned to sleep until I hear it, and not one breath longer.'"],
	[15, "'There were nine towers once, each in sight of the next. If ours burns high enough, the others may answer. When their king lies dead, or after the twentieth night: pile up all you have and light it.'",
		"'I never could decide how high the fire should burn. When their king lies dead, or after the twentieth night, you will have to.'",
		"'Perhaps it is better to let it go out and live quietly. When their king lies dead, or after the twentieth night, one could dare it. They would come once more, all of them, to make sure.'"],
]
const ENDINGS := {
	"feed": {"name": "The Chain of Fires", "choice": "Light the great fire", "color": Color(1.0, 0.35, 0.2),
		"text": "The flame stood higher than the hills. Just before dawn a second light answered in the north, then a third. In the morning the roads were full of carts. The orcs still come, more than ever, but nobody in this land stands alone any more."},
	"burn": {"name": "The Quiet Valley", "choice": "Let the fire go out", "color": Color(0.6, 1.0, 0.65),
		"text": "You let it burn down to a glow just big enough for a kettle. The stars came back over the valley. A few still find their way here, friend and foe, but the great hunt is over. In spring a small green shoot stood in the ashes, and you let it grow."},
	"watch": {"name": "The Long Watch", "choice": "Keep it burning and stand guard", "color": Color(1.0, 0.85, 0.45),
		"text": "Someone has to stay awake, so you stay. Every night they come, every morning you count your people, and all are still there. One day your children will ask why the fire must never go out. You will show them how to stack the wood, and how to hold a bow."},
}

var world: Node
var seen := 0         # Morgen, seit das Totem Opfer annimmt
var given := 0        # Abende, an denen geopfert wurde
var finale := ""      # gewähltes Ende, das noch eine letzte Nacht kostet
var finale_wave := 0
var ending := ""


func save() -> Dictionary:
	return {"seen": seen, "given": given, "finale": finale, "finale_wave": finale_wave, "ending": ending}


func load_from(s: Dictionary) -> void:
	for k in s:
		set(k, s[k])


func share() -> float:
	return minf(1.0, float(given) / maxi(seen, 1))


func _due() -> Array:
	var i: int = Game.lore.size()
	return LORE[i] if i < LORE.size() and Game.intro_done() and Game.waves_done >= LORE[i][0] else []


## Nach genug Nächten findet sich eine lose Seite: sie liegt dann im zerrissenen Buch. Welche Fassung, hängt vom Nachlegen ab.
func turn_pages() -> void:
	while not _due().is_empty():
		var i := 1
		if _due().size() > 2:
			i = 1 if share() >= FED else (3 if share() <= STARVED else 2)
		Game.lore.append(i)
		if Game.has_book and world.player and world.player.hud:
			world.player.hud.book.new_page()
			Game.notify("A loose page of the torn book turned up")


func ready_to_choose() -> bool:
	return ending == "" and finale == "" and (world.royal_done or world.citadel_done or Game.waves_done >= LAST_NIGHTS)


## Warum dieses Ende (noch) nicht geht, "" = frei.
func why_not(id: String) -> String:
	if id == "feed" and share() < FED:
		return "Only if you stoked the fire on at least 7 of 10 evenings"
	if id == "burn" and share() > STARVED:
		return "Only if you stoked the fire on at most 1 of 4 evenings"
	return ""


func choose(id: String) -> void:
	if Net.is_client():
		world.net_send("choose", [id])
		return
	if not ready_to_choose() or why_not(id) != "":
		return
	if id == "watch":
		finish(id)
		return
	set_finale(id, world.wave + 1)
	world.net_send("finale", [id, finale_wave])


func set_finale(id: String, w: int) -> void:
	finale = id
	finale_wave = w
	world.get_node("Camp/Totem").vision_t = 4.0
	Sfx.ui("roar", -4.0)
	Game.announce("The Last Night\nEverything that ever saw this fire will come at midnight.")


## Eine Nacht ist überstanden (Host).
func night_paid() -> void:
	if finale != "" and world.wave >= finale_wave:
		finish(finale)


func finish(id: String) -> void:
	world.net_send("ending", [id])
	show(id)


func show(id: String) -> void:
	ending = id
	finale = ""
	var e: Dictionary = ENDINGS[id]
	Game.unlock_achievement("end_" + id)
	var tot = world.get_node("Camp/Totem")
	tot.vision_t = 6.0
	preload("res://scripts/fx.gd").burst(world, tot.global_position + Vector3.UP * 2.0, e.color, 80, 6.0, 0.12)
	Sfx.ui("roar" if id == "feed" else "victory", 0.0)
	var fresh: Array = preload("res://scripts/profile.gd").bank(world, {"ended": 1})
	var hud = world.player.hud
	hud.show_end(e.name, world.end_stats(), func(): hud.close_end(), "Keep playing")
	hud.end_note(e.text, Color(1, 0.95, 0.85))
	hud.end_echoes(fresh)
	hud.add_end_row(Net.my_name if Net.active else "You", Game.stats)
	Net.share_stats()


## Wie stark kommende Nächte sind und was sie einbringen.
func wave_mult() -> float:
	return FINALE if finale != "" else (1.4 if ending == "feed" else 1.0)
