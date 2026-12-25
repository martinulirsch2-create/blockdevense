extends StaticBody3D
## Gebautes Bauwerk (Block, Mauer, Palisade, Tor, Fallen, Fackel).
## Gegner können es zerschlagen, der Spieler kann es abreißen (X gedrückt halten)
## und beschädigte Bauwerke mit E reparieren.

signal destroyed(s: Node)

const Spikes := preload("res://scripts/spikes.gd")
const WorkerScript := preload("res://scripts/worker.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")

var id := ""
var hp := 50.0
var max_hp := 50.0
var cells: Array[Vector3i] = []
var spike_area: Area3D
var spike_inside := {}   # Gegner, die gerade in den Spitzpfählen stecken
var door: Node3D   # Torflügel (nur beim Tor)
var door2: Node3D  # zweiter Flügel (Steintor)
var door_open := 0.0
var inv = null        # Lager: Inventar mit Plätzen (inv.gd)
var level := 1        # Werkstofflager: Ausbaustufe 1-3
var ammo_box: Node = null   # Geschütz: angedockte Munitionskiste


const ARROW_KIND_NAMES := {"auto": "Automatic (feather arrows when you have feathers)", "arrow": "Pebble Arrows", "feather_arrow": "Feather Arrows"}

func _ready() -> void:
	add_to_group("structures")
	door = get_node_or_null("Door")
	door2 = get_node_or_null("Door2")


func _physics_process(delta: float) -> void:
	if id == "altar":
		_altar_tick(delta)
	if id == "oven":   # Feuer glimmt aus, wenn der Koch nicht nachlegt
		var fire := get_node_or_null("OvenFire")
		if fire and fire.light_energy > 0.0:
			fire.light_energy = maxf(0.0, fire.light_energy - delta * 0.8)
	if door:
		_update_door(delta)
	if id == "pitch_nose":
		_update_pitch_nose(delta)
	if id == "brazier":
		_update_brazier(delta)
	if id in FIRES:
		_update_fire(delta)
	if spike_area == null:
		return
	if id == "spikes":
		_stab_player()
	if has_meta("rival"):   # Spieße eines fremden Lagers stechen nicht die eigenen Leute
		return
	var now := {}
	for b in spike_area.get_overlapping_bodies():
		if b.is_in_group("enemies") and b.hp > 0:
			if b.kind != "":
				# Spitzpfähle: Stich beim Hineinlaufen, drinnen bluten und kaum vorwärts.
				# Jeder neue Gegner bricht Pfähle ab; nach USES Gegnern sind sie hin.
				var k: int = b.get_instance_id()
				now[k] = true
				b.slowed = maxf(b.slowed, 0.3)
				b.take_damage(Spikes.BLEED * delta, true)
				if not spike_inside.has(k):
					Spikes.strike(self, b)
					take_damage(max_hp / Spikes.USES)
					if hp <= 0:
						return
	spike_inside = now


## Spitzpfähle stechen auch den Spieler, eigene wie fremde (Arbeiter und Bewohner nicht).
func _stab_player() -> void:
	var w := get_parent()
	if w.t < get_meta("stab", 0.0) or not is_instance_valid(w.player) or w.player.hp <= 0:
		return
	var d: Vector3 = w.player.global_position - global_position
	if absf(d.x) < 0.8 and absf(d.z) < 0.8 and d.y > -1.0 and d.y < 0.9:
		set_meta("stab", w.t + 0.8)
		w.player.take_damage(6.0, global_position)


## Tor schwingt auf, wenn Spieler, Arbeiter oder Bewohner davorstehen.
func _update_door(delta: float) -> void:
	var want := 0.0
	var foreign := has_meta("rival")   # Tor eines fremden Lagers: nur für dessen Leute, sonst zu
	var guest: bool = foreign and get_parent().diplo.peace(get_meta("rival"))   # im Frieden auch für die Spieler
	for g in (["enemies", "player"] if guest else ["enemies"]) if foreign else ["player", "workers", "inhabitants"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and (not foreign or n.has_meta("rival") or guest and g == "player") and n.global_position.distance_to(global_position) < (3.0 if door2 else 2.2):
				want = 1.0
	door_open = move_toward(door_open, want, delta * 3.0)
	door.rotation.y = -door_open * 1.7
	if door2:   # Steintor: zweiter Flügel schwingt spiegelbildlich
		door2.rotation.y = door_open * 1.7
	if foreign:
		collision_layer = 2 if door_open > 0.35 else 1


## Reparieren geht erst, wenn das Bauwerk so lange keinen Schaden mehr genommen hat (Spielzeit der Welt, in der Pause steht sie).
const REPAIR_WAIT := 180.0
var hurt_t := -INF


func repair_wait() -> float:
	return maxf(0.0, REPAIR_WAIT - (get_parent().t - hurt_t))


func _repair_line() -> String:
	var pc := int(hp / max_hp * 100.0)
	var w := ceili(repair_wait())
	if w > 0:
		return "Damaged (%d %%) – can be repaired in %d:%02d" % [pc, w / 60, w % 60]
	return "[E] Repair (%d %%) – %s\nHold E: repair everything nearby" % [pc, Game.cost_text(repair_cost())]


## Reparieren mit E: kostet ein Viertel der Baukosten, macht das Bauwerk wieder heil.
func repair_cost() -> Dictionary:
	var cost: Dictionary = Game.BLUEPRINTS[id].cost
	var out := {}
	for k in cost:
		out[k] = maxi(1, int(ceil(cost[k] / 4.0)))
	return out


## Am Brunnen: mit leerem Eimer und ohne Durst schöpft man Wasser statt zu trinken.
func _fill_bucket_wanted() -> bool:
	return Game.count("bucket") > 0 and Game.thirst >= 90.0


## So viel dürfen Arbeiter und Heizung nehmen: alles über dem Mindestbestand. Werkzeuge im Munitionslager sind
## nie gesperrt, dort heißt der Mindestbestand: ein Handwerker stellt nach.
func spare(k: String) -> int:
	if id == "ammo_depot" and k in Game.GEAR.tool:
		return inv.count(k)
	return maxi(0, inv.count(k) - int(get_meta("want", {}).get(k, 0)))


func get_prompt() -> String:
	if has_meta("rival") and id in ["storage", "food_storage", "ammo_depot"]:
		return get_parent().rivals.loot_prompt(self)
	if has_meta("rival"):
		return "%s  ♥ %d/%d" % [Game.BLUEPRINTS[id].name.get_slice(" (", 0), ceili(hp), int(max_hp)] if hp < max_hp or id in ["gate", "stone_gate"] else ""
	if id == "personal_chest":
		return "[E] Open your personal chest  (%d %% full)" % int(Game.chest_inv().fill() * 100.0)
	if inv != null and not (id == "brazier" or id in FIRES or has_node("Works") or id in WorkerScript.RECIPES):
		return "[E] Open %s  (%d %% full)" % [Game.BLUEPRINTS[id].name.get_slice(" (", 0), int(inv.fill() * 100.0)]
	if id == "oven":
		return "[E] Cook / smelt at the oven"
	if has_node("Works") and hp >= max_hp - 0.5:
		return get_node("Works").prompt()
	if has_node("Trap"):
		return get_node("Trap").prompt()
	if id == "drawbridge" and (hp >= max_hp - 0.5 or repair_wait() > 0.0):   # im Kampf geht vor: hochziehen, nicht flicken
		return "[E] Lower the drawbridge" if get_meta("up", false) else "[E] Raise the drawbridge"
	if id in get_parent().STALLS and hp >= max_hp - 0.5:
		var tr: Node = get_parent().stall_trader(self)
		if tr:
			return tr.get_prompt()
		return "The trader is on the way"
	if id == get_parent().MARKET and hp >= max_hp - 0.5:
		return "[E] Show the border of the market square" if get_meta("noline", false) else "[E] Hide the border of the market square"
	if id == "stable" and hp >= max_hp - 0.5:
		var h: Node3D = get_parent().herds.of(self)
		if h == null:
			return "Stable – empty: tame a wild horse"
		return "[E] Call the horse" if h.rider == null and h.global_position.distance_to(global_position) > 9.0 else "Stable"
	if id == "well":
		return "[E] Fill bucket with water" if _fill_bucket_wanted() else "[E] Drink water"
	if id in Game.HOUSE_BEDS:
		var who := hut_residents().map(func(w): return w.worker_name + (" (sleeping)" if w.sleeping == 1 else (" (at the window)" if w.sleeping == 3 else "")))
		var t := "%s (%d/%d): %s%s" % [Game.BLUEPRINTS[id].name.get_slice(" (", 0), who.size(), Game.HOUSE_BEDS[id], "occupied" if who.size() > 0 else "empty", (" – " + ", ".join(PackedStringArray(who))) if not who.is_empty() else ""]
		if hp < max_hp - 0.5:
			t += "\n" + _repair_line()
		else:
			t += "\n[E] Go inside" if _by_door() else "\n[E] Furnish and upgrade"
		return t
	if id == "water_barrel":
		if Game.count("water_bucket") > 0 and get_meta("water", 0) <= BARREL_MAX - 4:
			return "[E] Pour water bucket into the barrel (barrel: %d/%d)" % [get_meta("water", 0), BARREL_MAX]
		return "[E] Drink (barrel: %d/%d)" % [get_meta("water", 0), BARREL_MAX]
	if id == "pitch_nose":
		var b := _pitch_bucket()
		if get_meta("pitch", 0) == 0 and Game.count("pitch") == 0 and b == null:
			return "Pitch nose – empty. Scoop pitch with a bucket at a pitch spring."
		return "[E] Fill in pitch  (pitch nose: %d/%d%s)" % [get_meta("pitch", 0), NOSE_MAX, ("  · bucket: %d" % b.inv.count("pitch")) if b else ""]
	if id == "brazier":
		if is_lit():
			return "Hold a drawn bow into the flame to light the arrow\n[E] Pitch, put out"
		return "[E] Light the brazier" if inv.total() > 0 else "[E] Put in pitch  (out)"
	if id in FIRES and not has_meta("rival"):
		var low: bool = inv.total() == 0
		return "[E] Wood, coal, put out  (%s)" % ("almost burnt down" if low else "burning") if is_lit() else ("[E] Light the fire" if can_burn() else "[E] Put in wood or coal  (out)")
	if id == "forge":
		return "[E] Use forge" + ("  (damaged %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else "")
	if id == "anvil":
		return "[E] Forge at the anvil" + ("  (damaged %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else "")
	if id == "farmhouse":
		var st: Node = get_node("Stock")
		var dmg := "  (damaged %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else ""
		if st.count("chicken") + st.count("sheep") == 0:
			return "[E] Farmhouse: keep chickens and sheep" + dmg
		return "[E] Farmhouse: %d chickens, %d sheep%s%s" % [st.count("chicken"), st.count("sheep"), "" if st.feed() > 0.0 else " · no feed!", dmg]
	if id in WorkerScript.RECIPES:
		return "[E] %s: %s · production and inventory" % [Game.BLUEPRINTS[id].name, WorkerScript.recipe_of(self)[1]] + ("  (damaged %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else "")
	if id == "altar":
		var it := Game.selected_item()
		var n := Game.count(it) if it != "" else 0
		return "[E] Sacrificial altar  ·  mana %d/%d  ·  staffs %d/%d" % [altar_mana(), altar_cap(), altar_wands().size(), ALTAR_SLOTS]
		# Elemente sieht man erst, wenn man so etwas schon einmal geopfert hat
		var what := "? (never sacrificed)"
		if Game.sacrificed.has(it):
			what = Game.elements_text(Game.item_elements(it, n))
		return "[E] Sacrifice: %d× %s → %s\nYou have: %s" % [n, Game.item_name(it), what, Game.elements_text(Game.elements, false)]
	if id == "magic_table":
		return "[E] Magic table: research magic" + ("  (damaged %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else "")
	if id == "research_table":
		return "[E] Research" + ("  (damaged %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else "")
	if id == "workbench":
		return "[E] Use workbench" + ("  (damaged %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else "")
	if id == "stone_pile":
		var n := int(get_meta("stones", 0))
		if n > 0 and Game.count("cobble") < High.STONES_TAKE:
			return "[E] Take throwing stones  (%d/%d)" % [n, High.STONES_MAX]
		return "[E] Refill – %s  (%d/%d)" % [Game.cost_text(STONE_FILL), n, High.STONES_MAX] if n < High.STONES_MAX else "Throwing stones  (%d/%d)" % [n, n]
	if hp >= max_hp - 0.5:
		return ""
	return _repair_line()


## Opfer am Altar: je Element ein eigener Effekt, umso größer, je mehr davon das Opfer gebracht hat.
## Feuer: Flammensäule, Wasser: Fontäne, die herabregnet, Luft: weiter Wirbel nach oben, Erde: Brocken, die zur Seite fallen.
func _element_fx(got: Dictionary) -> void:
	var top := global_position + Vector3.UP * 0.95
	var best := ""
	for e in Game.ELEMENTS:
		var n := int(got.get(e, 0))
		if n <= 0:
			continue
		if best == "" or n > int(got[best]):
			best = e
		var k := clampf(log(1.0 + n) / log(60.0), 0.15, 1.0)   # 1 Punkt klein, ab ~60 volle Größe
		var col: Color = Game.ELEMENT_COLORS[e]
		var p2 := preload("res://scripts/fireball.gd")._particles(int(15 + 80 * k), 1.0 + 0.8 * k, 0.14 + 0.2 * k, [Color(col, 0.75), Color(col.darkened(0.3), 0.45), Color(col.r, col.g, col.b, 0.0)], e in ["fire", "air"])   # nur Feuer/Luft leuchten
		p2.one_shot = true
		p2.explosiveness = 0.7
		match e:
			"fire":
				p2.direction = Vector3.UP
				p2.spread = 12.0
				p2.initial_velocity_min = 2.0 + 3.0 * k
				p2.initial_velocity_max = 4.0 + 5.0 * k
				p2.gravity = Vector3.UP * 1.5
			"water":
				p2.direction = Vector3.UP
				p2.spread = 20.0
				p2.initial_velocity_min = 3.0 + 3.0 * k
				p2.initial_velocity_max = 5.0 + 4.0 * k
				p2.gravity = Vector3.DOWN * 9.0
			"air":
				p2.direction = Vector3.UP
				p2.spread = 70.0
				p2.initial_velocity_min = 1.0 + 1.5 * k
				p2.initial_velocity_max = 2.0 + 3.0 * k
				p2.gravity = Vector3.UP * 0.8
				p2.tangential_accel_min = 4.0   # Wirbel
				p2.tangential_accel_max = 8.0
			"earth":
				p2.direction = Vector3.UP
				p2.spread = 60.0
				p2.initial_velocity_min = 2.0 + 2.0 * k
				p2.initial_velocity_max = 3.0 + 3.0 * k
				p2.gravity = Vector3.DOWN * 12.0
		get_tree().current_scene.add_child(p2)
		p2.global_position = top
		p2.emitting = true
		get_tree().create_timer(3.0, false).timeout.connect(p2.queue_free)
	# Licht in der Farbe des stärksten Elements, heller bei großen Opfern
	if best != "":
		var l := OmniLight3D.new()
		l.light_color = Game.ELEMENT_COLORS[best]
		l.omni_range = 4.0 + 4.0 * clampf(log(1.0 + int(got[best])) / log(60.0), 0.0, 1.0)
		l.light_energy = 3.0
		get_tree().current_scene.add_child(l)
		l.global_position = top + Vector3.UP * 0.5
		var tw := l.create_tween()
		tw.tween_property(l, "light_energy", 0.0, 1.2)
		tw.tween_callback(l.queue_free)
		Sfx.play({"fire": "explosion", "water": "splash", "air": "magic", "earth": "mine"}[best], top, -8.0, 0.1, 0.05)


## Produktionsart einstellen (aus dem Gebäudefenster); Meta "akind" für alle Wirtschaftsgebäude.
func set_mode(k: String) -> void:
	if get_meta("akind", "") == k:
		return
	set_meta("akind", k)
	Net.send("akind", [cells[0], k])
	Game.say("%s: %s" % [Game.BLUEPRINTS[id].name, Game.item_name(k)])
	Sfx.ui("ui_click")


const High := preload("res://scripts/high_build.gd")
const STONE_FILL := {"stone": 5}


## Wurfsteinhaufen: Steine in die Hand nehmen; wer schon genug hat, füllt ihn mit Stein auf.
func _use_stones() -> void:
	var n := int(get_meta("stones", 0))
	var have := Game.count("cobble")
	if n > 0 and have < High.STONES_TAKE:
		var k := mini(n, High.STONES_TAKE - have)
		Game.add_item("cobble", k)
		Game.put_in_hotbar("cobble")
		n -= k
	elif n < High.STONES_MAX:
		if not Game.has_items(STONE_FILL):
			Game.notify("Missing: " + Game.cost_text(STONE_FILL))
			return
		Game.remove_items(STONE_FILL)
		n = mini(High.STONES_MAX, n + 10)
	else:
		return
	Sfx.play("step_stone", global_position, -2.0)
	set_meta("stones", n)
	get_parent().high.show_stones(self)
	Net.send("meta", [cells[0], "stones", n])


func interact(p: Node) -> void:
	if has_meta("rival"):
		if id in ["storage", "food_storage", "ammo_depot"]:
			get_parent().rivals.plunder(self)
		return
	if inv != null and (not has_node("Works") or hp >= max_hp - 0.5) or id == "personal_chest":
		if p.get("hud"):
			p.hud.open_store(self)
		return
	if id == get_parent().MARKET and hp >= max_hp - 0.5:   # Rand des Marktplatzes an oder aus (gilt für alle)
		set_meta("noline", not get_meta("noline", false))
		Net.send("meta", [cells[0], "noline", get_meta("noline")])
		Sfx.ui("ui_click")
		get_parent()._market_tick()
		return
	if id == "stone_pile":
		_use_stones()
		return
	if has_node("Trap"):
		get_node("Trap").use()
		return
	if id == "drawbridge" and (hp >= max_hp - 0.5 or repair_wait() > 0.0):
		if get_node("Draw").busy():
			Game.notify("Someone is standing on the drawbridge")
			return
		set_meta("up", not get_meta("up", false))
		Net.send("meta", [cells[0], "up", get_meta("up")])
		return
	if id == "workbench":
		if p.get("hud"):
			p.hud.open_workbench()
		return
	if id == "oven":
		if p.get("hud"):
			p.hud.open_oven()
		return
	if id == "forge":
		if p.get("hud"):
			p.hud.open_forge()
		return
	if id == "anvil":
		if p.get("hud"):
			p.hud.open_anvil()
		return
	if id == "research_table":
		if p.get("hud"):
			p.hud.open_research(self)
		return
	if id == "magic_table":   # öffnet das Buch beim Reiter Magie
		if p.get("hud"):
			p.hud.open_book("magic")
		return
	if id == "altar":   # Opfer: der ganze Stapel in der Hand wird zu Forschungspunkten
		if p.get("hud"):   # E öffnet immer das Altar-Menü: Stäbe laden, opfern, Magie-Forschung
			p.hud.open_altar(self)
		return   # früher: Stapel in der Hand direkt mit E opfern – jetzt im Altar-Menü (altar_sacrifice)
	if id in WorkerScript.RECIPES or id == "farmhouse":   # Fenster: Produktionsart und Inventar, beim Bauernhof das Vieh
		if p.get("hud"):
			p.hud.open_building(self)
		return
	if id in get_parent().STALLS and hp >= max_hp - 0.5:
		var tr: Node = get_parent().stall_trader(self)
		if tr:
			tr.interact(p)
		return
	if id == "well":
		if _fill_bucket_wanted():
			p._bucket_fill("water_bucket", "splash")   # gleicher Hotbarplatz, das Symbol wird zum vollen Eimer
			return
		p._drink()
		return
	if id == "pitch_nose" and (hp >= max_hp - 0.5 or get_meta("pitch", 0) < NOSE_MAX and Game.count("pitch") > 0):
		var n := mini(NOSE_MAX - int(get_meta("pitch", 0)), Game.count("pitch"))
		if n <= 0:
			Game.notify("The pitch nose is full." if get_meta("pitch", 0) >= NOSE_MAX else "No pitch with you. Scoop some with a bucket at a pitch spring.")
			return
		Game.remove_items({"pitch": n})
		set_meta("pitch", get_meta("pitch", 0) + n)
		Net.send("meta", [cells[0], "pitch", get_meta("pitch")])
		Sfx.play("pitch_pour", global_position, -6.0)
		Game.notify("%d pitch filled in (%d/%d)" % [n, get_meta("pitch"), NOSE_MAX])
		return
	if id == "water_barrel":
		if Game.count("water_bucket") > 0 and get_meta("water", 0) <= BARREL_MAX - 4:   # Wassereimer dabei: auffüllen
			set_barrel(get_meta("water", 0) + 4)
			Net.send("meta", [cells[0], "water", get_meta("water")])
			p._bucket_done("water_bucket", "Water poured into the barrel (%d/%d)" % [get_meta("water"), BARREL_MAX], "splash")
			return
		if get_meta("water", 0) <= 0:
			Game.notify("Barrel empty")
		elif p._drink():
			set_barrel(get_meta("water", 0) - 1)
			Net.send("meta", [cells[0], "water", get_meta("water")])
		return
	if hp >= max_hp - 0.5:
		if id == "stable" and get_parent().herds.of(self) and get_prompt().begins_with("[E]"):
			get_parent().herds.call_home(self)
			Sfx.play("hit_wood", global_position, -8.0)
		if id in Game.HOUSE_BEDS and _by_door():
			get_parent().room.enter(self)
			return
		if id in Game.HOUSE_BEDS and p.get("hud"):
			p.hud.open_building(self)
		return
	p.start_repair_row()   # E gehalten: danach alles Beschädigte ringsum
	if repair_wait() > 0.0:
		Game.notify(_repair_line())
		return
	var cost := repair_cost()
	if not repair():
		Game.notify("Missing for the repair: " + Game.cost_text(cost))
		return


## Wieder heil machen (Material aus dem eigenen Vorrat). false = es fehlt etwas.
func repair() -> bool:
	var cost := repair_cost()
	if not Game.has_items(cost):
		return false
	Game.remove_items(cost)
	mend()
	return true


func mend() -> void:
	hp = max_hp
	_shade()
	Net.send("hp", [cells[0], hp])


## Opferaltar: Manavorrat (Kapazität), der sich langsam wieder füllt, und Fächer für Zauberstäbe, die daraus geladen werden.
const ALTAR_MANA_MAX := 100.0
const ALTAR_REGEN := 0.08      # Mana je Sekunde (leer -> voll in gut 20 Minuten)
const ALTAR_CHARGE := 1.5      # so viel Mana je Sekunde fließt in einen eingelegten Stab
const CHARGES_PER_MANA := 4.0  # 1 Mana lädt 4 Ladungspunkte
const ALTAR_SLOTS := 1   # ein Fach zum Aufladen (früher 3)
var _altar_vis := 0.0


func altar_mana() -> float:
	return float(get_meta("amana", altar_cap() * 0.5))


## Kapazität des Altars (Talentbaum: "sacrificial altar capacity").
func altar_cap() -> float:
	return ALTAR_MANA_MAX * (1.0 + Game.ts("altar_cap"))


## Eingelegte Stäbe: [[id, Abnutzung], ...] (ältere Stände: ein Stab in "wand"/"wand_wear").
func altar_wands() -> Array:
	if not has_meta("wands"):
		var w: String = get_meta("wand", "")
		set_meta("wands", [[w, float(get_meta("wand_wear", 0.0))]] if w != "" else [])
	return get_meta("wands")


## Ladung eines eingelegten Stabs 0..1.
func slot_charge(i: int) -> float:
	var s: Array = altar_wands()[i]
	return 1.0 - float(s[1]) / Game.max_wear(s[0])


func _altar_tick(delta: float) -> void:
	var k := (1.0 + Game.ts("altar_charge")) * (1.3 if Game.player_class == "magier" else 1.0)   # Talentbaum / Magier: lädt schneller
	var m := minf(altar_cap(), altar_mana() + ALTAR_REGEN * k * delta)
	for s in altar_wands():   # der Reihe nach laden
		var wear := float(s[1])
		if wear > 0.0 and m > 0.0:
			var t := minf(ALTAR_CHARGE * k * delta, minf(m, wear / CHARGES_PER_MANA))
			m -= t
			s[1] = maxf(0.0, wear - t * CHARGES_PER_MANA)
			break
	set_meta("amana", m)
	_altar_vis -= delta
	if _altar_vis <= 0.0:
		_altar_vis = 0.3
		_altar_visual()


## Schild über dem Altar (Manaleiste) und der erste eingelegte Stab.
func _altar_visual() -> void:
	var lbl := get_node_or_null("AltarMana") as Label3D
	if lbl == null:
		lbl = Label3D.new()
		lbl.name = "AltarMana"
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 40
		lbl.pixel_size = 0.004
		lbl.outline_size = 10
		lbl.modulate = Color(0.6, 0.8, 1.0)
		lbl.position = Vector3(0, 2.1, 0)
		lbl.no_depth_test = false
		lbl.visible = false   # Schild über dem Altar ausgeblendet (Mana steht im Altar-Menü)
		add_child(lbl)
	var f := altar_mana() / altar_cap()
	var bars := roundi(f * 16.0)
	var ws := altar_wands()
	var t := "Mana [%s%s] %d" % ["|".repeat(bars), ".".repeat(16 - bars), altar_mana()]
	for i in ws.size():
		t += "\n%s %d %%" % [Game.item_name(ws[i][0]), roundi(slot_charge(i) * 100.0)]
	lbl.text = t
	var w: String = ws[0][0] if ws.size() > 0 else ""
	var model := get_node_or_null("AltarWand") as Node3D
	if model and model.get_meta("wid", "") != w:
		model.queue_free()
		model = null
	if model == null and w != "":
		model = AnimUtil.wand_model({"wand_arcane": 1, "wand_frost": 2, "wand_fire": 3}.get(w, 1))
		model.name = "AltarWand"
		model.set_meta("wid", w)
		model.scale *= 0.7
		model.rotation = Vector3(0, 0.4, PI / 2)   # liegt quer auf der Opferplatte
		model.position = Vector3(0, 1.08, 0)
		add_child(model)


## Stab aus dem Inventar in ein freies Fach legen.
func altar_put(it: String) -> bool:
	if altar_wands().size() >= ALTAR_SLOTS or Game.count(it) <= 0:
		return false
	if not Game.magic_unlocked():   # der Magier zaubert schon früher, aufladen lernt er erst
		Game.notify("You learn to recharge staffs at level %d" % Game.magic_level())
		return false
	altar_wands().append([it, float(Game.wear.get(it, 0)), int(Game.wand_wear.get(it, 0))])
	Game.remove_items({it: 1})
	if Game.count(it) <= 0:
		Game.wear.erase(it)
		Game.wand_wear.erase(it)
	_altar_sync()
	Sfx.play("magic", global_position + Vector3.UP, -6.0)
	return true


## Stab aus Fach i herausnehmen.
func altar_take(i: int) -> void:
	var ws := altar_wands()
	if i < 0 or i >= ws.size():
		return
	var w: String = ws[i][0]
	var ch := slot_charge(i)
	if Game.count(w) <= 0:
		Game.wear[w] = float(ws[i][1])
		Game.wand_wear[w] = int(ws[i][2]) if ws[i].size() > 2 else 0
	Game.add_item(w, 1)
	Game.quick_to_hotbar(w)
	ws.remove_at(i)
	_altar_sync()
	Game.hotbar_changed.emit()


## Ganzen Stapel opfern (Altar-Menü): Elemente, dazu ein wenig Altar-Mana.
func altar_sacrifice(id: String, n := -1) -> Dictionary:
	var got := Game.sacrifice(id, Game.count(id) if n < 0 else mini(n, Game.count(id)))
	if got.is_empty():
		return got
	var sum := 0
	for e in got:
		sum += int(got[e])
	var plus := minf(sum * 0.04, 6.0)
	set_meta("amana", minf(altar_cap(), altar_mana() + plus))
	_altar_sync()
	Game.notify("+%s  ·  +%.2f altar mana" % [Game.elements_text(got), plus])
	Sfx.play("magic", global_position + Vector3.UP, -2.0)
	_element_fx(got)
	return got


func _altar_sync() -> void:
	Net.send("meta", [cells[0], "amana", altar_mana()])
	Net.send("meta", [cells[0], "wands", altar_wands()])
	_altar_visual()


const BARREL_MAX := 10
const BRAZIER_MAX := 8      # Feuerschale: ab so viel Pech sieht sie voll aus
const BRAZIER_BURN := 180.0 # Sekunden, die ein Pech brennt
var burn_t := 0.0


## Brennt die Feuerschale gerade?
func is_lit() -> bool:
	if id in FIRES:
		return has_meta("rival") or get_meta("burn", 0.0) > 0.0 and not get_meta("out", false)
	return id == "brazier" and inv != null and inv.count("pitch") > 0 and not get_meta("out", false)


## Ist etwas zum Brennen da (egal ob gerade gelöscht)?
func can_burn() -> bool:
	return inv != null and inv.total() > 0 or id in FIRES and get_meta("burn", 0.0) > 0.0


## Feuer löschen oder wieder anzünden (Knopf im Fenster).
func set_out(on: bool) -> void:
	set_meta("out", on)
	Net.send("meta", [cells[0], "out", on])
	if on:
		Sfx.play("splash", global_position + Vector3.UP * 0.4, -14.0)


## Fackel und Lagerfeuer: Sekunden je Stück (Kohle hält viermal so lange) und Wärme bis so viele Meter.
const FIRES := {"torch": {"burn": 300.0, "warm": 3.0}, "campfire": {"burn": 150.0, "warm": 5.5}}


## Gibt es hier gerade Wärme? Reichweite in Metern, 0 = kalt.
func warm_dist() -> float:
	if id in ["oven", "forge"]:
		return 5.0
	if id == "brazier" or id in FIRES:
		return (FIRES[id].warm if id in FIRES else 5.0) if is_lit() else 0.0
	return 0.0


## Das Brennende wird weniger, dann kommt das nächste Stück dran (das rechnet der Host). Leer = aus.
func _update_fire(delta: float) -> void:
	if not Net.is_client() and not has_meta("rival") and not get_meta("out", false):
		var left: float = get_meta("burn", 0.0) - delta
		if left <= 0.0:
			left = 0.0
			for k in ["coal", "wood"]:
				if inv.take(k, 1) > 0:
					left = FIRES[id].burn * (4.0 if k == "coal" else 1.0)
					break
			if left > 0.0 or get_meta("burn", 0.0) > 0.0:
				Net.send("meta", [cells[0], "burn", left])
		set_meta("burn", left)
	var lit := is_lit()
	if has_meta("shown") and get_meta("shown") == lit:
		return
	var first := not has_meta("shown")
	set_meta("shown", lit)
	var fl := find_child("Flame", true, false) as Node3D
	if fl:
		fl.visible = lit
		fl.process_mode = Node.PROCESS_MODE_INHERIT if lit else Node.PROCESS_MODE_DISABLED
		if fl.light:
			fl.light.visible = lit
	if lit and not first:
		Sfx.play("ignite", global_position + Vector3.UP * 0.5, -8.0)


func flame_pos() -> Vector3:
	return global_position + Vector3.UP * 1.05


## Pech verbrennt (das rechnet der Host), Flamme und Füllstand folgen den Werten.
func _update_brazier(delta: float) -> void:
	var lit := is_lit()
	if lit and not Net.is_client():
		burn_t += delta
		if burn_t >= BRAZIER_BURN:
			burn_t = 0.0
			inv.take("pitch", 1)
	var key := [lit, mini(inv.count("pitch"), BRAZIER_MAX)]
	if key == get_meta("shown", []):
		return
	var was: Array = get_meta("shown", [])
	set_meta("shown", key)
	var fl := find_child("Flame", true, false) as Node3D
	if fl:
		fl.visible = lit
		fl.process_mode = Node.PROCESS_MODE_INHERIT if lit else Node.PROCESS_MODE_DISABLED
	var pi := find_child("Pitch", true, false) as Node3D
	if pi:
		pi.visible = key[1] > 0
		pi.position.y = 0.7 + 0.09 * key[1] / BRAZIER_MAX
	if lit and not (not was.is_empty() and was[0]):
		Sfx.play("ignite", flame_pos(), -6.0)


const NOSE_MAX := 6         # Pechnase: so viele Güsse passen hinein
const NOSE_REACH := 3.5     # so weit (waagerecht) reicht der Guss
var pour_cd := 0.0


## Pechnase: steht ein Gegner darunter oder nah davor, wird brennendes Pech gegossen.
func _update_pitch_nose(delta: float) -> void:
	pour_cd -= delta
	if get_meta("pitch", 0) <= 0:   # leer: aus dem angedockten Pecheimer nachfüllen
		var b := _pitch_bucket()
		if b and b.inv.take("pitch", 1) > 0:
			set_meta("pitch", 1)
	if pour_cd > 0.0 or get_meta("pitch", 0) <= 0:
		return
	pour_cd = 0.3
	var best: Node3D = null
	var bd := NOSE_REACH
	for e in preload("res://scripts/foes.gd").awake(get_tree()):
		if e.hp <= 0:
			continue
		var d: Vector3 = e.global_position - global_position
		var flat := Vector2(d.x, d.z).length()
		if flat < bd and d.y < 1.0 and d.y > -9.0:
			bd = flat
			best = e
	if best:
		_pour(best)


## Angedockter Pecheimer (steht direkt daneben), sonst null.
func _pitch_bucket() -> Node:
	for b in get_tree().get_nodes_in_group("pitch_buckets"):
		if b.global_position.distance_to(global_position) < 1.6 and b.inv:
			return b
	return null


func _pour(e: Node3D) -> void:
	pour_cd = 6.0
	set_meta("pitch", get_meta("pitch") - 1)
	var from := global_position + Vector3.UP * 0.7
	var to := e.global_position
	Sfx.play("pitch_pour", from, 0.0, 0.05, 0.0)
	# Pechstrahl: dunkle Tropfen fallen vom Kessel zum Ziel
	var fx := preload("res://scripts/fireball.gd")._particles(50, 0.5, 0.18, [Color(0.08, 0.06, 0.04, 1), Color(0.6, 0.2, 0.05, 0.9), Color(0.05, 0.04, 0.03, 0)], false)
	fx.one_shot = true
	fx.explosiveness = 0.2
	fx.gravity = Vector3(0, -14.0, 0)
	var v := to - from
	fx.direction = Vector3(v.x, 0.5, v.z).normalized()
	fx.spread = 12.0
	fx.initial_velocity_min = Vector2(v.x, v.z).length() * 1.2
	fx.initial_velocity_max = Vector2(v.x, v.z).length() * 1.6 + 0.5
	get_parent().add_child(fx)
	fx.global_position = from
	fx.emitting = true
	get_tree().create_timer(1.5, false).timeout.connect(fx.queue_free)
	await get_tree().create_timer(0.35, false).timeout
	if not is_inside_tree():
		return
	var Pitch := preload("res://scripts/pitch.gd")
	Pitch.puddle(get_parent(), to)
	Sfx.play("ignite", to, 0.0)
	for n in preload("res://scripts/foes.gd").awake(get_tree()):
		if n.hp > 0 and n.global_position.distance_to(to) < 2.0:
			n.take_damage(22.0)
			Pitch.ignite(n, 6.0, 5.0)


## Wasserfass: Füllstand setzen (Wasseroberfläche wandert mit).
## Hütte: wer hier wohnt.
func hut_residents() -> Array:
	return get_tree().get_nodes_in_group("workers").filter(func(w): return w.get("home") == self and w.is_alive())


## Hütte: "Zzz" zeigen, solange jemand drin schläft.
## Tagsüber flicken die Bewohner ihr Haus selbst (alle 4 s ein Stück), sobald eine Weile Ruhe ist. Nur der Host.
func _home_repair(res: Array) -> void:
	var w := get_parent()
	if hp <= 0 or hp >= max_hp or res.is_empty() or Net.is_client() or has_meta("rival") or w.hour < 7.0 or w.hour > 18.5 or repair_wait() > 0.0 or w.wave_near \
			or w.t - get_meta("mended", -9.0) < 3.5:
		return
	set_meta("mended", w.t)
	hp = minf(max_hp, hp + max_hp * 0.012)
	Net.send("hp", [cells[0], hp])
	_shade()
	Sfx.play("hit_wood", global_position + Vector3.UP * 2.0, -14.0, 0.2)


var _shot_t := 0.0
const WINDOW_RANGE := 24.0


## Zuflucht im Stadthaus: wer sich hineingerettet hat, schießt aus den Fenstern (nur Host, worker.gd _take_shelter).
func window_shots(delta: float) -> void:
	_shot_t -= delta
	if _shot_t > 0.0:
		return
	var n := hut_residents().filter(func(w): return w.sleeping == 3).size()
	if n == 0:
		return
	_shot_t = 3.2 / n * randf_range(0.8, 1.2)
	var foe: Node3D = null
	var bd := WINDOW_RANGE
	for e in preload("res://scripts/foes.gd").awake(get_tree()):
		if e.hp > 0 and e.global_position.distance_to(global_position) < bd:
			bd = e.global_position.distance_to(global_position)
			foe = e
	if foe == null:
		return
	var from := Vector3.INF   # Fenster, das am besten zum Gegner zeigt
	var bk := -INF
	for win in get_parent().HouseYard.WINDOWS[id]:
		var out := Basis(Vector3.UP, win[1]) * Vector3(0, 0, 1)
		var p: Vector3 = global_transform * (get_parent().HouseYard.xf(id, has_meta("small")) * win[0] + out * 0.35)
		var k := (global_basis * out).dot((foe.global_position - p).normalized()) + p.y * 0.02 + randf() * 0.15
		if k > bk:
			bk = k
			from = p
	var to := foe.global_position + Vector3.UP
	if foe is CharacterBody3D:
		to += Vector3(foe.velocity.x, 0, foe.velocity.z) * from.distance_to(to) / 45.0
	var pr := Area3D.new()
	pr.set_script(preload("res://scripts/projectile.gd"))
	pr.hit_enemies = true
	pr.source = self
	pr.life = 0.8
	get_parent().add_child(pr)
	pr.setup(from, from + (to - from).normalized().rotated(Vector3.UP, randf_range(-0.03, 0.03)) * 40.0, 45.0, 12.0, Color(0.45, 0.3, 0.15), 0.06, false)
	Sfx.play("bow", from, -4.0, 0.06, 0.0)


func hut_refresh() -> void:
	var zz := get_node_or_null("Zzz")
	var res := hut_residents()
	_home_repair(res)
	if zz:
		zz.visible = res.any(func(w): return w.sleeping == 1)
	var home := res.any(func(w): return w.sleeping in [1, 3] or w.global_position.distance_to(global_position) < 6.0)
	var h: float = get_parent().hour
	if h >= 18.3 and not res.is_empty():   # abends brennt schon Licht, bevor die Leute von der Arbeit kommen
		home = true
	var smoke := get_node_or_null("Smoke")
	if smoke:
		smoke.emitting = home
	var win := get_node_or_null("WinLight")
	if win:
		win.visible = home and (h >= 18.3 or h < 6.5)
		for c in win.get_children():
			if c is OmniLight3D:
				c.light_energy = 1.3 if h >= 18.3 else 0.7   # nach Mitternacht nur noch Glut im Herd


func set_barrel(n: int) -> void:
	set_meta("water", clampi(n, 0, BARREL_MAX))
	var w := get_node_or_null("Water")
	if w:
		w.visible = n > 0
		w.position.y = 0.1 + 0.74 * get_meta("water") / float(BARREL_MAX)


func take_damage(amount: float) -> void:
	if hp <= 0 or has_meta("rival") and get_parent().diplo.peace(get_meta("rival")):
		return
	if has_meta("rival") and not get_parent().net_quiet:
		get_parent().rivals.hit(self, amount)
	hp -= amount
	hurt_t = get_parent().t
	_shade()
	if amount >= 1.0:
		Sfx.play("hit_wood", global_position + Vector3.UP * 0.8, -6.0, 0.12, 0.2)
	if hp <= 0:
		Sfx.play("break", global_position + Vector3.UP * 0.8, 0.0)
		if id == "spikes":
			Spikes.shatter(self)
		else:
			preload("res://scripts/collapse.gd").crumble(get_parent(), self)
		if not Net.is_client():
			spill()
		destroyed.emit(self)
		queue_free()


## Höhe des Bauwerks aus seiner Hitbox (für den Rauch).
func _fx_height() -> float:
	for c in get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			return c.position.y + c.shape.size.y * 0.5
	return 2.0


## Beschädigt: dunkler werden (Material gehört nur diesem Bauwerk)
func _shade() -> void:
	if id == "spikes":
		Spikes.update_phase(self, hp / max_hp)
	if id in Game.HOUSE_BEDS and is_inside_tree():
		preload("res://scripts/house_damage.gd").update(self)
	if id not in ["spikes", "path", "torch", "fence", "bridge", "rope_bridge", "beam", "railing"] and is_inside_tree():   # ab der Hälfte raucht es, darunter glüht Holz
		Fx.damage_smoke(self, clampf(1.0 - hp / max_hp * 2.0, 0.0, 1.0) if hp > 0.0 else 0.0, _fx_height(), not id.begins_with("stone") and id not in ["rampart", "dirt_block", "well"])
	var k := clampf(hp / max_hp, 0.6 if id in Game.HOUSE_BEDS else 0.35, 1.0)
	for c in find_children("*", "MeshInstance3D", true, false):
		if c.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = c.material_override
			var base: Color = c.get_meta("base", Color.WHITE)
			var kk := 1.0 if hp <= 0.0 and c.has_meta("cap") else k   # Trümmer der Krone so hell wie die der Fassade
			m.albedo_color = Color(base.r * kk, base.g * kk, base.b * kk)
		elif c.has_meta("wall"):
			c.set_instance_shader_parameter("worn", pow(k, 2.2))
		elif c.material_override is ShaderMaterial and c.material_override.shader == preload("res://shaders/block.gdshader"):
			var base: Color = c.get_meta("base", Color.WHITE)
			c.material_override.set_shader_parameter("albedo_color", Color(base.r * k, base.g * k, base.b * k))


## Schaut der Spieler die Haustür dieses Hauses an? Dann führt E hinein statt ins Hausfenster.
func _by_door() -> bool:
	var w := get_parent()
	return not has_meta("rival") and w.player != null and w.room.at_door(self, w.player)


## Eingerichtete Möbel: Art -> Gegenstand (game.gd FURNITURE).
func furn() -> Dictionary:
	return get_meta("furn", {})


func furn_points() -> int:
	return furn().values().reduce(func(n, it): return n + Game.furn_tier(it), 0)


## Zufriedenheit durch die Einrichtung: unter der Hälfte des Möglichen ein Abzug, je größer das Haus, desto mehr erwarten die Bewohner.
func furn_mood() -> int:
	var short: int = Game.FURN_TIER.get(id, 0) * Game.FURNITURE.size() / 2 - furn_points()
	return -2 * short if short > 0 else furn_points()


## Möbel aufstellen ("" = herausnehmen); das alte Stück kommt zurück ins Inventar.
func set_furn(kind: String, item: String) -> void:
	var f := furn().duplicate()
	if f.has(kind):
		Game.add_item(f[kind], 1)
	f.erase(kind)
	if item != "":
		Game.remove_items({item: 1})
		f[kind] = item
	set_meta("furn", f)
	Net.send("meta", [cells[0], "furn", f])


## Inhalt fällt heraus und bleibt liegen (zerstört, eingestürzt oder abgerissen); Stäbe vom Altar mit ihrer Abnutzung.
func spill() -> void:
	var at := global_position + Vector3.UP * 0.6
	if has_meta("rival"):   # im Lager eines Königs liegt nur Schaubestand (rival.gd _stock): es gibt, was beim Plündern herauskäme
		var rv: Node = get_parent().rivals
		get_parent().drop_items(at, rv.loot(get_meta("rival"), get_meta("piece")))
		rv.took(get_meta("rival"), get_meta("piece"), rv._now())
		return
	if inv != null:
		get_parent().drop_items(at, inv.contents())
	if id == "farmhouse":
		var st := get_node("Stock")
		get_parent().drop_items(at, st.collect())
		for k in st.KINDS:   # ohne Hof keine Tiere: ihr Fleisch bleibt
			var meat: Dictionary = st.KINDS[k].meat.duplicate()
			for it in meat:
				meat[it] *= st.count(k)
			get_parent().drop_items(at, meat)
	if id == "altar":
		for s in altar_wands():
			get_parent().drop_items(at, {s[0]: 1}, false, float(s[1]) + 1000.0 * (int(s[2]) if s.size() > 2 else 0))


func get_demolish_refund() -> Dictionary:
	if id == "beam":
		return {"beam": maxi(1, get_parent().beam_cost(cells.size()).beam / 2)}
	var cost: Dictionary = Game.BLUEPRINTS[id].cost if id != "rope_bridge" else get_parent().high.rope_cost(cells.size())
	var refund := {}
	for k in cost:
		var n := int(cost[k] / 2)
		if n > 0:
			refund[k] = n
	for it in furn().values():
		refund[it] = 1
	for it in get_meta("work", {}).get("out", {}):   # fertige Ware in Mühle, Räucherei, Bienenstock
		refund[it] = refund.get(it, 0) + get_meta("work").out[it]
	return refund
