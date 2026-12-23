extends Node
## Besondere Nächte (etwa jede dritte ab Nacht 3) und der Anführer mit Namen, der entkommen und stärker zurückkehren kann.
## Welche Nacht es wird, hängt nur von Weltsaat und Tag ab: bei allen Spielern gleich, ohne Netz.

const FxLib := preload("res://scripts/fx.gd")
const KINDS := {
	"blood": {"name": "Blood Moon", "warn": "The moon will bleed tonight.\nMore will come, and they carry more gold."},
	"fog": {"name": "Night of Fog", "warn": "A grey breath creeps up from the ground.\nTonight you will not see them coming."},
	"thunder": {"name": "Night of Thunder", "warn": "The sky is angry.\nTonight lightning strikes friend and foe."},
	"calm": {"name": "Silent Night", "warn": "Tonight the horde stays away.\nBut I am not sure that nobody comes..."},
}
const FROM := 3
const TRAITS := {
	"fire": {"name": "the Firebrand", "color": Color(1.0, 0.4, 0.08)},      # Treffer setzen Bauwerke und Spieler in Brand
	"stone": {"name": "Stonehide", "color": Color(0.6, 0.62, 0.66)},        # steckt ein Drittel weg
	"swift": {"name": "the Swift", "color": Color(0.3, 0.75, 1.0)},         # deutlich schneller
	"blood": {"name": "the Bloodthirsty", "color": Color(0.75, 0.04, 0.1)}, # heilt sich mit jedem Treffer
}
const NAMES := ["Grok", "Ushnak", "Morgrim", "Vargash", "Skarn", "Dreth", "Krull", "Zogar", "Bolgur", "Rakha"]
const LEADER_KINDS := ["orc", "dwarf", "skeleton"]
const BACK := 2          # nach so vielen Nächten ist ein Entkommener wieder da
const TOP_RANK := 5

var world: Node
var nemesis := {}        # {name, trait, kind, rank, back}: rank = wie oft er schon entkommen ist
var _bolt_t := 8.0


## Besonderheit der kommenden bzw. laufenden Nacht ("" = gewöhnlich). Der Tag zählt erst um 6 Uhr weiter.
func tonight() -> String:
	var n: int = world.day_count
	if world.story.ending == "burn":
		return ""
	if world.story.finale != "" or Game.rules.get("world", "") == "moon" and n >= FROM and not world.boss_wave(n):
		return "blood"
	if n < FROM or world.boss_wave(n) or world.boss_wave(world.wave + (1 if world.hour >= 12.0 else 0)):
		return ""
	var block := n / 3
	var pick: int = absi(hash([world.world_seed, "night", block])) % 3
	if world.boss_wave(block * 3 + pick):   # Bossnacht: eine Nacht daneben
		pick = (pick + 1) % 3
	if n % 3 != pick:
		return ""
	return KINDS.keys()[(block + absi(hash([world.world_seed, "nights"]))) % 4]   # reihum: keine Art fehlt lange


## Wie stark die Nacht gerade wirkt (abends einblenden, vor 6 Uhr ausblenden).
func strength() -> float:
	var h: float = world.hour
	return smoothstep(19.0, 21.0, h) if h >= 12.0 else 1.0 - smoothstep(4.5, 6.0, h)


func on(kind: String) -> bool:
	return strength() > 0.0 and tonight() == kind


func title() -> String:
	var k := tonight()
	return KINDS[k].name if k != "" else ""


## 18 Uhr: das Totem warnt (läuft bei jedem Spieler selbst).
func warn() -> void:
	var k := tonight()
	if k == "":
		return
	Game.announce("%s\n%s" % [KINDS[k].name, KINDS[k].warn])
	Sfx.ui("whisper", 0.0)
	world.get_node("Camp/Totem").vision_t = 3.0


## Farben und Dunst der Nacht, nach der normalen Tagesstimmung (world._update_daylight).
func tint() -> void:
	var k := strength() if tonight() != "" else 0.0
	var b := k if tonight() == "blood" else 0.0
	world.moon.light_color = Color(0.55, 0.65, 1.0).lerp(Color(1.0, 0.36, 0.27), b)
	var out: float = 1.0 - world.cave_dim
	var env: Environment = world.env
	if b > 0.0:
		var sky: ProceduralSkyMaterial = world.sky_mat
		sky.sky_top_color = sky.sky_top_color.lerp(Color(0.13, 0.015, 0.03), b * 0.9)
		sky.sky_horizon_color = sky.sky_horizon_color.lerp(Color(0.42, 0.06, 0.05), b * 0.9)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.9, 0.42, 0.42), b * 0.7)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.2, 0.03, 0.03), b * 0.8)
	elif k > 0.0 and tonight() == "thunder":   # giftig grün-violetter Himmel, kaltes Licht
		var sky: ProceduralSkyMaterial = world.sky_mat
		sky.sky_top_color = sky.sky_top_color.lerp(Color(0.06, 0.03, 0.13), k * 0.7)
		sky.sky_horizon_color = sky.sky_horizon_color.lerp(Color(0.1, 0.17, 0.16), k * 0.7)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.5, 0.6, 0.75), k * 0.6)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.07, 0.1, 0.12), k * 0.6)
	elif k > 0.0 and tonight() == "calm":   # stille, glasklare Nacht: türkiser Himmel, heller Mond
		var sky: ProceduralSkyMaterial = world.sky_mat
		sky.sky_top_color = sky.sky_top_color.lerp(Color(0.02, 0.12, 0.24), k * 0.8)
		sky.sky_horizon_color = sky.sky_horizon_color.lerp(Color(0.12, 0.38, 0.44), k * 0.8)
		world.moon.light_color = Color(0.62, 0.86, 1.0)
		world.moon.light_energy *= 1.0 + 0.2 * k
	elif k > 0.0 and tonight() == "fog":
		env.fog_density += 0.12 * k * out
		env.fog_sky_affect = lerpf(env.fog_sky_affect, 1.0, k)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.2, 0.23, 0.26), k * out)


func _process(delta: float) -> void:
	if Net.is_client() or world.game_over or strength() < 0.5 or tonight() != "thunder":
		return
	world.set_weather("storm")
	world.weather_t = maxf(world.weather_t, 20.0)
	_bolt_t -= delta
	if _bolt_t <= 0.0:
		_bolt_t = randf_range(9.0, 18.0)
		strike(_bolt_target())


## Meist trifft es einen Gegner, seltener das höchste von ein paar Bauwerken, sonst freies Feld.
func _bolt_target() -> Vector3:
	var foes := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.hp > 0 and not e.guard and Vector2(e.global_position.x, e.global_position.z).length() < 75.0)
	if not foes.is_empty() and randf() < 0.75:
		return foes.pick_random().global_position
	var homes := get_tree().get_nodes_in_group("structures").filter(func(s): return s.hp > 0 and not s.has_meta("rival"))
	if not homes.is_empty() and randf() < 0.2:
		var best: Node3D = homes.pick_random()
		for i in 4:
			var o: Node3D = homes.pick_random()
			if o.global_position.y > best.global_position.y:
				best = o
		return best.global_position
	var a := randf() * TAU
	var r := randf_range(18.0, 60.0)
	return Vector3(cos(a) * r, world.ground_y(cos(a) * r, sin(a) * r), sin(a) * r)


## Einschlag (Host): Gegner nehmen vollen Schaden, Bauwerke verlieren ein Fünftel, stürzen davon aber nie ein.
func strike(at: Vector3) -> void:
	world.lightning_bolt(at)
	world.net_send("bolt", [at])
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and e.global_position.distance_to(at) < 3.5:
			e.take_damage(80.0, true)
	for s in get_tree().get_nodes_in_group("structures"):
		if s.hp > 1.0 and not s.has_meta("rival") and s.global_position.distance_to(at) < 1.0:
			s.take_damage(minf(s.max_hp * 0.2, s.hp - 1.0))


# ---------------------------------------------------------------- Anführer
## Führt heute jemand mit Namen die Welle an? kinds: Gegnerarten der Nacht.
func maybe_leader(angle: float, kinds: Array) -> void:
	if world.wave < FROM or not get_tree().get_nodes_in_group("leaders").is_empty():
		return
	if world.day_count >= nemesis.get("back", 0) if not nemesis.is_empty() else randf() < 0.45:
		spawn_leader(angle, kinds)


func spawn_leader(angle: float, kinds: Array) -> Node:
	var again := not nemesis.is_empty()
	if not again:
		var fit := kinds.filter(func(k): return k in LEADER_KINDS)
		nemesis = {"name": NAMES.pick_random(), "trait": TRAITS.keys().pick_random(), "kind": fit.pick_random() if not fit.is_empty() else "orc", "rank": 0}
	var e = world._wave_spawn(nemesis.kind, world._edge_pos(angle))
	e.make_leader({"name": nemesis.name, "trait": nemesis.trait, "rank": nemesis.rank})
	e.killed.connect(_leader_down)
	if again:
		e.provoked = 60.0   # er hat nichts vergessen: geht zuerst auf den Spieler los
	var who: String = e.get_meta("boss_name")
	var tw: Tween = e.create_tween()   # hängt am Gegner: ist er vorher weg, kommt auch keine Ansage
	tw.tween_interval(5.0)
	tw.tween_callback(func():
		if e.hp > 0:
			world.announce_all(who + (" is back.\nHe has not forgotten you." if again else " leads them tonight."), "roar", -2.0))
	return e


func _leader_down(e: Node) -> void:
	var who: String = e.get_meta("boss_name")
	if e.has_meta("escaped"):
		nemesis.rank = mini(nemesis.rank + 1, TOP_RANK)
		nemesis.back = world.day_count + BACK - (1 if world.hour < 12.0 and world.hour >= 6.0 else 0)
		world.announce_all("%s got away.\nHe will come back stronger." % who, "whisper", 0.0)
		return
	var gold := 20 + 15 * int(nemesis.get("rank", 0))
	world.drop_items(e.global_position + Vector3.UP * 0.8, {"gold": gold})
	if nemesis.get("rank", 0) >= 2:
		Game.unlock_achievement("nemesis")
		world.net_send("ach", ["nemesis"])
	if nemesis.get("rank", 0) > 0:
		e._drop_ring(["ring_strength", "ring_guard", "ring_life"].pick_random())
	nemesis = {}
	world.announce_all("%s is slain!\n%d gold for his head." % [who, gold], "victory", -4.0)
