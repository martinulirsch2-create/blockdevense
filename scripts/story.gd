extends Node
## Die Geschichte des Totems: was es erzählt, wie oft man ihm geopfert hat und wie es ausgeht.
## Gezählt wird bei jedem Spieler gleich (Opfer und Morgen sieht jeder), über das Ende entscheidet der Host.

const FED := 0.7        # ab diesem Anteil geopferter Abende kann es erwachen
const STARVED := 0.25   # bis zu diesem Anteil ist es schwach genug zum Zerbrechen
const LAST_NIGHTS := 20 # so viele Nächte oder der Tod des Orkkönigs: dann steht die Wahl an
const FINALE := 1.6     # letzte Nacht: so viel stärker, dazu der Blutmond

## [ab so vielen überstandenen Nächten, genährt, dazwischen, hungrig]
const LORE := [
	[3, "You ask what I am. I was a bare rock once. A village laid its dead at my foot, cut a face into me and asked me to keep them. I kept them. All of them."],
	[6, "The village is gone. The Orc King came over the hills to put out my fire, and I swallowed his father. That is why he hates this place. You only live on it."],
	[9, "You give, and I grow. Do you feel how warm the ground is? Every orc that falls at your wall seeps down to me.",
		"Sometimes you give, sometimes you do not. It makes no difference. Every orc that falls at your wall seeps down to me.",
		"You give me nothing, and still I eat. Every orc that falls at your wall seeps down to me. Did you never wonder where the bodies go?"],
	[12, "It is not a war horn they hear at midnight, little one. It is me. I call, they come, you kill, I eat. We are good at this, you and I."],
	[15, "Only a little more, and I can walk again. When the king lies dead, or after the twentieth night, come to me. Feed me one last time.",
		"You cannot decide what I am to you. When the king lies dead, or after the twentieth night, you will have to.",
		"I am thin. I can hear the dead inside me, and they ask for you. When the king lies dead, or after the twentieth night, you could break me. You will not dare."],
]
const ENDINGS := {
	"feed": {"name": "The Devourer Wakes", "choice": "Feed it one last time", "color": Color(1.0, 0.35, 0.2),
		"text": "It took everything: the orcs, their king, the fire. Then it tore itself out of the ground and walked. It bowed to you, once. Now the villages beyond the hills hang up their lanterns at dusk and whisper your name, and hope it is not hungry."},
	"burn": {"name": "The Dead Go Home", "choice": "Break it and set the dead free", "color": Color(0.6, 1.0, 0.65),
		"text": "The stone cracked, and for one breath the whole valley was full of voices. Then they were gone. No horn at midnight, no claws at the gate. In the morning a small green shoot stood in the ashes. You let it grow, and you give it only water."},
	"watch": {"name": "The Long Watch", "choice": "Keep the fire small and stand guard", "color": Color(1.0, 0.85, 0.45),
		"text": "You neither fed it nor broke it. Someone has to stay awake, so you stay. Every night they come, every morning you count your people, and all are still there. One day your children will ask what is sleeping in the stone. You will teach them how to hold a bow."},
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
	var i: int = Game.stats.get("lore", 0)
	return LORE[i] if i < LORE.size() and Game.intro_done() and Game.waves_done >= LORE[i][0] else []


func has_lore() -> bool:
	return not _due().is_empty()


func tell() -> void:
	var l := _due()
	var i := 1
	if l.size() > 2:
		i = 1 if share() >= FED else (3 if share() <= STARVED else 2)
	Game.add_stat("lore")
	Game.say("%s: %s" % ["Totem", l[i]])


func ready_to_choose() -> bool:
	return ending == "" and finale == "" and (world.royal_done or world.citadel_done or Game.waves_done >= LAST_NIGHTS)


## Warum dieses Ende (noch) nicht geht, "" = frei.
func why_not(id: String) -> String:
	if id == "feed" and share() < FED:
		return "Only if you made an offering on at least 7 of 10 evenings"
	if id == "burn" and share() > STARVED:
		return "Only if you made an offering on at most 1 of 4 evenings"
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
	Game.announce("The Last Night\nEverything it ever called will come at midnight.")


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
