extends CharacterBody3D
## Gekaufter Arbeiter. Werte 1-10: Genauigkeit (Geschütz), Geschwindigkeit
## (Laufen), Holz, Stein, Anbau (Arbeitstempo im jeweiligen Beruf).
## Neue Arbeiter warten ohne Beruf an ihrem eigenen Platz am Lagerfeuer.
## E am Arbeiter (oder Klick in der Arbeiterübersicht G): Beruf, Ausrüstung und Tasche.
## Ausrüstung: Kopf, Brust, Beine, Füße (Rüstung), Werkzeug und Waffe.
## Tasche: Samen, Setzlinge, Pfeile usw. – Bauern säen nur mit Samen aus der Tasche
## und holen sich welche aus dem Werkstofflager.
## Ertrag tragen sie ins Werkstofflager (ohne Lager: zum Lagerfeuer).
## Schützen füllen in Ruhepausen die Munitionskiste ihres Geschützes aus dem großen
## Munitionslager auf. Wege werden geplant (A*), Mauern über Leitern erklommen.

const AnimUtil := preload("res://scripts/anim_util.gd")
const FxLib := preload("res://scripts/fx.gd")
const Inv := preload("res://scripts/inv.gd")
const JOBS := ["", "wood", "stone", "farm", "fish", "cook", "ballista", "pitch", "warrior"]
const JOB_NAMES := {"": "ohne Arbeit", "wood": "Holzfäller", "stone": "Steinhauer", "farm": "Bauer", "fish": "Angler", "cook": "Koch", "ballista": "Schütze", "pitch": "Pechsammler", "warrior": "Krieger"}
const WARRIOR_AGGRO := 13.0   # so weit sieht ein Krieger Gegner (um sich und um den Spieler)
const WORK_RADIUS := {"wood": 60.0, "stone": 70.0, "farm": 200.0, "ballista": 120.0, "fish": 200.0, "cook": 60.0, "pitch": 260.0}
const PITCH_CARRY := 4   # so viel Pech passt in einen Eimer-Gang
## Werkzeuge, die zum Beruf passen (nur dann gibt es einen Werkzeugplatz)
const JOB_TOOLS := {"wood": ["axe", "iron_axe"], "stone": ["pickaxe", "iron_pickaxe"], "farm": ["hoe"], "fish": ["fishing_rod"], "pitch": ["bucket"]}
const ARMOR_SLOTS := ["head", "chest", "legs", "feet"]
const GROUPS := {"wood": "harvest_wood", "stone": "harvest_stone", "farm": "crops", "ballista": "ballistas"}
const CARRY_MAX := 6     # so viel trägt ein Arbeiter, dann geht er zum Lager
const SEEDS := ["seed_wheat", "seed_potato", "seed_carrot"]
const WorkPose := preload("res://scripts/work_pose.gd")

var worker_name := "Arbeiter"
var stats := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5, "fight": 5}
var job := ""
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
var bow_string: Node3D
var bow_arrow: Node3D
var work_t := 0.0
var stuck_t := 0.0
var unstick := Vector3.ZERO   # kurzer Schritt zur Seite, wenn er festhängt
var unstick_t := 0.0
var ignore := {}        # Ziele, an die er nicht herankam: id -> Zeit bis wieder erlaubt
var gravity := 25.0
var model: Node3D
var anim: AnimationPlayer
var label: Label3D
var clock := 0.0
const MAX_HP := 60.0
var hp := MAX_HP
var last_alert := -10000   # ms, Drosselung der Angriffswarnung
var carry := {}            # getragener Ertrag: Gegenstand -> Anzahl
var delivering := false
var store_full := false    # Werkstofflager voll: wartet mit seiner Last
var pose: Node             # Arbeitsbewegung (SkeletonModifier3D)
var tool_holder: Node3D    # Werkzeug in der rechten Hand
var tools := {}            # Beruf -> Werkzeugmodell
var bundle: Node3D         # Bündel auf dem Rücken beim Tragen
var skel: Skeleton3D
## Einsatzgebiet (Karte, M): {} = frei um das Lager, {"circle": Vector2, "r": float}
## = nur in diesem Kreis, {"mine": Index} = Steinquelle dieser Höhle.
var area := {}
# Wegfindung
var path: Array = []
var path_goal := Vector3(1e9, 0, 0)
var path_t := 0.0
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
const HUNGER_RATE := 100.0 / 1200.0   # in 20 Minuten hungrig
const THIRST_RATE := 100.0 / 900.0    # in 15 Minuten durstig
var bought := 0   # gekauft als Nummer n (0 = nicht gekauft, z. B. geschenkt)
const DEFENDER_JOBS := ["ballista", "warrior"]   # schlafen tagsüber, wachen nachts
const MOOD_W := {"Behausung": 0.3, "Essen": 0.25, "Wasser": 0.25, "Wetter": 0.2}
var thirst := 100.0      # 100 = kein Durst
var water_q := 1.0       # Güte des letzten Wassers: Brunnen/Fass 1.0, See 0.7
var recent_food: Array = []   # die letzten Mahlzeiten (Abwechslung macht froh)
var _extras := {}
var _extras_t := 0.0
var drink_check := 0.0
var mood := 70.0         # Zufriedenheit 0..100 (Behausung, Essen, Wasser, Wetter)
var _mood_t := 0.0
var home: Node = null    # Hütte mit Schlafplatz
var _home_t := 0.0
var sleeping := 0        # 0 wach, 1 schläft in der Hütte, 2 schläft draußen
var _sleep_walk := 0.0
var _wake_t := 0.0
var unhappy_t := 0.0     # so lange schon sehr unzufrieden (ab LEAVE_AFTER geht er)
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
		Game.notify("%s wird besser: %s %d" % [worker_name, {"accuracy": "Genauigkeit", "speed": "Tempo", "wood": "Holz", "stone": "Stein", "farm": "Anbau", "fish": "Angeln", "cook": "Kochen", "fight": "Kampf"}.get(stat, stat), stats[stat]])


## Hungrig? Essen holen: aus dem Lebensmittellager (das Nahrhafteste zuerst), sonst aus dem Vorrat am Feuer.
func _want_food() -> bool:
	if hunger >= 35.0 or not errand.is_empty() or clock < eat_check:
		return false
	eat_check = clock + 5.0
	var foods: Array = Game.EDIBLE.keys()
	foods.sort_custom(func(a, b): return Game.NUTRITION.get(a, 0.0) > Game.NUTRITION.get(b, 0.0))
	var fs := _food_store()
	for f in foods:
		if fs and fs.inv.count(f) > 0:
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
	if not _go(spot, 1.9 if from is String else 1.7, delta):
		return
	var id: String = errand.id
	var ok := false
	if from is String:
		if Game.count(id) > 0:
			Game.remove_items({id: 1})
			ok = true
	else:
		ok = from.inv.take(id, 1) == 1
	if ok:
		recent_food.append(id)
		if recent_food.size() > 5:
			recent_food.pop_front()
		hunger = minf(100.0, hunger + Game.NUTRITION.get(id, 10.0) * 1.3)
		hp = minf(MAX_HP, hp + Game.EDIBLE.get(id, 5.0))
		_update_label()
	errand = {}


func _ready() -> void:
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
	label.position.y = 2.1
	add_child(label)
	if idle_spot == Vector3.ZERO:
		idle_spot = global_position
	_refresh_gear()
	_update_label()


func _update_label() -> void:
	_build_model()
	label.text = "%s · %s" % [worker_name, JOB_NAMES[job]]
	if tool_holder:
		for k in tools:
			tools[k].visible = k == job
	var extra := []
	if hp < MAX_HP:
		extra.append("♥ %d" % maxi(0, ceili(hp)))
	if mood < 40.0:
		extra.append("☹ unzufrieden")
	if sleeping == 2:
		extra.append("Zzz")
	if not extra.is_empty():
		label.text += "\n" + "  ".join(PackedStringArray(extra))


func is_alive() -> bool:
	return hp > 0


## Schutz der Rüstung (0..1): Summe aller angelegten Teile.
func armor_value() -> float:
	var a := 0.0
	for slot in ["head", "chest", "legs", "feet"]:
		a += Game.ARMOR_VALUE.get(gear[slot], 0.0)
	return a


## Gegner greifen Arbeiter an (Schützen auf Geschützen besonders oft).
var fleeing := false
var fighting := false
var threat_t := 0.0   # > 0: kurz nach einem Treffer, achtet weiter auf Gegner


## Gegner in der Nähe: mit Waffe stellt er sich zum Kampf, ohne Waffe rennt er weg.
## Gibt true zurück, solange er damit beschäftigt ist.
func _defend(delta: float) -> bool:
	threat_t -= delta
	var r := 11.0 if threat_t > 0.0 else 6.0
	var foe: Node3D = null
	var fd := r
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp <= 0 or absf(e.global_position.y - global_position.y) > 4.0:
			continue
		var d := global_position.distance_to(e.global_position)
		if d < fd:
			fd = d
			foe = e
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
		Game.notify("%s hat keine Waffe und flieht!" % worker_name)
	var world := get_parent()
	var camp := Vector3(0, world.CAMP_H, 0)
	var away: Vector3 = global_position - foe.global_position
	away.y = 0.0
	var goal: Vector3
	if camp.distance_to(foe.global_position) > camp.distance_to(global_position) + 2.0 and _flat(camp) > 4.0:
		goal = camp   # Gegner steht nicht zwischen ihm und dem Lager: heim
	else:
		goal = global_position + away.normalized() * 9.0
	_go(goal, 1.0, delta, 3.0)
	return true


func take_damage(amount: float) -> void:
	if hp <= 0 or puppet:
		return
	threat_t = 5.0
	amount *= 1.0 - armor_value()   # Rüstung schützt
	hp -= amount
	_update_label()
	FxLib.burst(self, global_position + Vector3.UP * 1.1, Color(0.8, 0.1, 0.1), 5, 1.5, 0.05)
	if hp > 0:
		var now := Time.get_ticks_msec()
		if now - last_alert > 5000:
			last_alert = now
			Game.alert("⚠ %s (%s) wird angegriffen!" % [worker_name, JOB_NAMES[job]])
		return
	# tot: Ausrüstung und Tasche fallen zu Boden
	var left := bag.contents()
	for slot in gear:
		if gear[slot] != "":
			left[gear[slot]] = left.get(gear[slot], 0) + 1
			gear[slot] = ""
	get_parent().drop_items(global_position + Vector3.UP * 0.6, left)
	_release()
	_drop_target()
	target = null
	remove_from_group("workers")
	collision_layer = 0
	set_physics_process(false)
	if Net.active and net_id != 0:
		Net.send("wdie", [net_id])
	Game.announce("%s ist gefallen! Seine Sachen liegen am Boden." % worker_name)
	if anim:
		anim.stop()
	var tw := create_tween()
	tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
	tw.tween_interval(20.0)
	tw.tween_callback(queue_free)


func get_prompt() -> String:
	if job == "warrior":
		return "[E] %s (Krieger) · [F] %s" % [worker_name, "folgen" if hold else "hier bleiben"]
	return "[E] %s (%s): Inventar & Beruf" % [worker_name, JOB_NAMES[job]]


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
	if p.get("hud"):
		p.hud.open_worker(self)


## Was der Arbeiter gerade tut (kurz, für Übersicht und Detailansicht).
func activity() -> String:
	if hp <= 0:
		return "gefallen"
	if sleeping == 1:
		return "schläft in der Hütte"
	if sleeping == 2:
		return "schläft draußen am Feuer (keine Hütte)"
	if _sleep_time():
		return "geht schlafen"
	if fleeing:
		return "flieht vor Gegnern!"
	if fighting:
		return "kämpft!"
	if job == "warrior" and errand.is_empty():
		return "hält Stellung" if hold else "folgt dir"
	if not errand.is_empty():
		if errand.get("kind") == "eat":
			return "geht essen"
		if errand.get("kind") == "drink":
			return "geht trinken" + (" (Brunnen)" if errand.to is Node else " (See)")
		if errand.get("kind") == "ammo":
			return "füllt Munitionskiste auf"
		return "holt %s" % Game.item_name(errand.id)
	if manning and is_instance_valid(manning):
		return "bedient %s" % manning.w.name
	if delivering:
		if store_full:
			return "Lager voll – wartet"
		return "bringt %s weg" % _carry_text()
	if job == "":
		return "wartet am Lagerfeuer"
	var why := _missing()
	if why != "":
		return why
	if target == null:
		return "sucht Arbeit" if job != "ballista" else "wartet auf ein Geschütz"
	if job == "farm" and target.is_in_group("till_marks"):
		return "legt ein Feld an"
	var t := {"wood": "fällt Bäume", "stone": "haut Stein", "farm": "bestellt die Felder", "ballista": "geht zum Geschütz",
		"fish": "angelt", "cook": "kocht am Ofen" if _at_work else "geht zum Ofen",
		"pitch": "schöpft Pech" if _at_work else "geht zur Pechquelle"}
	var s: String = t[job]
	if job == "fish" and not _at_work:
		s = "geht zum Ufer"
	if not carry.is_empty():
		s += " (trägt %s)" % _carry_text()
	return s


## Was fehlt, damit er arbeiten kann (kurz), sonst "".
func _missing() -> String:
	var world := get_parent()
	match job:
		"wood":
			if _job_tool() == "":
				return "braucht eine Axt"
			if not area.has("circle"):
				return "braucht Arbeitsbereich (Karte M)"
		"stone":
			if not area.has("circle") and not area.has("mine"):
				return "braucht Arbeitsbereich (Karte M)"
		"farm":
			if target == null and not _can_sow() and _seed_source() == null:
				return "braucht Samen"
			if target == null and farm_lake() < 0:
				return "kein Teich erkundet"
		"fish":
			if gear.tool != "fishing_rod":
				return "braucht eine Angel"
			if fish_lake() < 0:
				return "kein Teich erkundet"
		"pitch":
			if gear.tool != "bucket":
				return "braucht einen Eimer"
			if _known_pits().is_empty():
				return "keine Pechquelle entdeckt"
			if target == null and _known_pits().filter(func(p): return p.charges > 0).is_empty():
				return "Pechquellen leer – wartet"
		"cook":
			if get_tree().get_nodes_in_group("ovens").is_empty():
				return "braucht einen Ofen"
			if _food_store() == null:
				return "braucht Lebensmittellager"
			if target == null and _raw_in_bag() == "" and _raw_in_store() == "":
				return "nichts zu kochen"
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
	area = a
	if a.has("mine") and job != "stone":
		set_job("stone", true)
	elif a.has("lake") and job not in ["farm", "fish"]:
		set_job("farm", true)
	_drop_target()
	target = null


## Beruf setzen (Inventarfenster oder Arbeiterübersicht). quiet: ohne Sprechblase.
func set_job(j: String, quiet := false) -> void:
	if _forward("set_job", [j, true]):
		job = j
		_update_label()
		if not quiet:
			Game.say("%s: %s" % [worker_name, JOB_NAMES[job]])
		return
	_release()
	_drop_target()
	errand = {}
	if (area.has("mine") and j != "stone") or (area.has("lake") and j not in ["farm", "fish"]) or (area.has("circle") and j not in ["wood", "stone"]):
		area = {}
	job = j
	target = null
	_at_work = false
	if gear.tool != "" and gear.tool not in JOB_TOOLS.get(job, []):
		unequip("tool")   # Werkzeug passt nicht zum neuen Beruf: zurück in den Vorrat
	if gear.weapon != "" and job != "warrior":
		unequip("weapon")
	_update_label()
	if quiet:
		return
	if job == "":
		Game.say("%s: ohne Arbeit" % worker_name)
		return
	Game.say("%s: %s" % [worker_name, JOB_NAMES[job]])


func _release() -> void:
	if manning and is_instance_valid(manning) and manning.operator == self:
		manning.operator = null
	manning = null


func _physics_process(delta: float) -> void:
	_talk_tick(delta)
	_torch_tick()
	_greet_tick(delta)
	if puppet:
		_puppet(delta)
		return
	if leaving > 0.0:
		_walk_away(delta)
		return
	clock += delta
	if hp < MAX_HP:   # heilt langsam (1 Leben alle 4 s)
		var before := ceili(hp)
		hp = minf(MAX_HP, hp + delta / 4.0 * (2.0 if Game.has_research("medicine") else 1.0))
		if ceili(hp) != before:
			_update_label()
	if not is_on_floor():
		velocity.y -= gravity * delta
	var slow := 0.4 if sleeping > 0 else 1.0   # im Schlaf kaum Hunger und Durst
	hunger = maxf(0.0, hunger - HUNGER_RATE * delta * slow)
	thirst = maxf(0.0, thirst - THIRST_RATE * delta * slow)
	_mood_t -= delta
	if _mood_t <= 0.0:
		_mood_t = 1.0
		mood = move_toward(mood, mood_target(), 1.5)   # ändert sich langsam
		_find_home()
		_check_leave()
	if _sleep(delta):
		return
	if sleeping == 0:
		_fight(delta)
	if manning:
		if not is_instance_valid(manning) or manning.operator != self:
			manning = null
		elif manning._nearest_enemy() == null and ((hunger < 25.0 and _want_food()) or (thirst < 25.0 and _want_water())):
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
	if bow_node.visible:
		bow_node.visible = false
		pose.aim = 0.0
	var world := get_parent()
	moving = false
	if job == "warrior":
		if errand.is_empty() and hunger < 30.0 and not fighting:
			_want_food()
		if errand.is_empty() and thirst < 30.0 and not fighting:
			_want_water()
		if errand.is_empty():
			_warrior(delta)
			move_and_slide()
			AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * (1.25 if fighting else 1.0))
			_update_pose(delta, moving)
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
	if errand.get("kind") == "eat":
		_eat_errand(delta)
	elif errand.get("kind") == "drink":
		_drink_errand(delta)
	elif not errand.is_empty():
		_do_errand(delta)
	elif delivering:
		var store := _drop_store()
		var spot: Vector3 = store.global_position if store else Vector3(0, world.CAMP_H, 0)
		if _go(spot, 1.7 if store else 1.9, delta):
			_deliver()
	elif job == "":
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
			var reach: float = {"ballista": 1.3, "fish": 0.35, "cook": 1.3, "pitch": 3.3}.get(job, 1.5)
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
	if moving and Vector2(get_real_velocity().x, get_real_velocity().z).length() < 0.4 and absf(get_real_velocity().y) < 0.5:
		stuck_t += delta
		if stuck_t > 0.8 and unstick_t <= 0.0:   # seitlich ausweichen
			unstick = global_transform.basis.x * (1.0 if randf() < 0.5 else -1.0)
			unstick_t = 0.6
		if stuck_t > 1.5 and path_t > clock + 0.5:
			path_t = clock   # neu planen
		if stuck_t > 6.0:
			stuck_t = 0.0
			if target and not delivering:
				ignore[target.get_instance_id()] = clock + 60.0
				_drop_target()
			elif delivering and _drop_store():   # Ablage unerreichbar: eine Weile meiden
				ignore[_drop_store().get_instance_id()] = clock + 120.0
			elif not errand.is_empty():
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
	if not world.in_mine(global_position).is_empty() or not world.in_mine(goal).is_empty():
		wp = world.route(global_position, goal)   # Höhlengänge: fester Weg mit Stufen
		if is_on_wall() and is_on_floor():
			velocity.y = 8.2
	else:
		if path_goal.distance_to(goal) > 1.0 or clock > path_t:
			path = world.find_path(global_position, goal, maxf(reach - 0.2, 0.9))
			path_goal = goal
			path_t = clock + 5.0 + randf() * 2.0
		while not path.is_empty() and _flat(path[0]) < 0.4 and global_position.y > path[0].y - 0.6:
			path.pop_front()
		wp = path[0] if not path.is_empty() else goal
	_steer(wp, delta)
	return false


func _steer(wp: Vector3, delta: float) -> void:
	var to := wp - global_position
	to.y = 0
	var d := to.length()
	var spd: float = (2.2 + stats.speed * 0.25) * 0.8 * hunger_mult()   # 0.8: alle etwas langsamer
	_train("speed", delta * 0.04)
	var climbing := false
	var lad: Node = get_parent().ladder_at(global_position)
	if lad and wp.y > lad.cells[0].y + 0.5 and wp.y > global_position.y - 0.4:
		velocity.y = 3.2   # Leiter hinauf, bis über die Mauerkante
		climbing = true
	elif wp.y > global_position.y + 0.45 and is_on_floor() and d < 1.4 and wp.y < global_position.y + 1.6:
		velocity.y = 8.2   # eine Stufe hinauf springen
	if d > 0.05:
		var dir := to / d
		var k := 0.4 if climbing else 1.0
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
	var all := get_tree().get_nodes_in_group("storages")
	return all[0] if not all.is_empty() else null


## Lebensmittellager (gebautes Bauwerk), oder null.
func _food_store() -> Node3D:
	var all := get_tree().get_nodes_in_group("food_storages")
	return all[0] if not all.is_empty() else null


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
	var fs := _food_store()
	if fs and job in ["fish", "cook", "farm"] and carry.keys().all(func(k): return fs.inv.accepts(k)):
		return fs   # Essen ins Lebensmittellager
	return _storage()


## Rohes Essen in der Tasche, das reicht, um eine Portion zu kochen ("" = nichts).
func _raw_in_bag() -> String:
	for k in Game.COOK:
		if bag.count(k) >= Game.COOK[k][1]:
			return k
	return ""


func _raw_in_store() -> String:
	var fs := _food_store()
	if fs == null:
		return ""
	for k in Game.COOK:
		if fs.inv.count(k) >= Game.COOK[k][1]:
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
		var parts := []
		for k in brought:
			parts.append("%d %s" % [brought[k], Game.item_name(k)])
		Game.notify("%s bringt %s" % [worker_name, ", ".join(PackedStringArray(parts))])
	store_full = not carry.is_empty()
	if store_full:
		var now := Time.get_ticks_msec()
		if now - last_alert > 15000:
			last_alert = now
			Game.alert("%s voll! %s wartet – Lager leeren oder ausbauen (E am Lager)." % [Game.BLUEPRINTS[store.id].name.get_slice(" (", 0) if store else "Lager", worker_name])
		return
	delivering = false
	_refresh_bundle()


func _carried() -> int:
	var n := 0
	for k in carry:
		n += carry[k]
	return n


## Woher Samen kommen: Werkstofflager mit Samen (oder ohne Lager der Vorrat am Feuer).
func _seed_source() -> Variant:
	var store := _storage()
	if store:
		for sid in SEEDS:
			if store.inv.count(sid) > 0:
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
	var want := []
	if job == "farm" and not _can_sow():
		want = SEEDS
	elif job == "wood" and bag.count("sapling") == 0:
		want = ["sapling"]
	if want.is_empty():
		return
	var store := _storage()
	for id in want:
		if store and store.inv.count(id) > 0:
			errand = {"kind": "fetch", "from": store, "to": null, "id": id, "n": 8, "stage": 0}
			return
		if not store and Game.count(id) > 0:
			errand = {"kind": "fetch", "from": "camp", "to": null, "id": id, "n": 8, "stage": 0}
			return


## Schütze in einer Ruhepause: Munitionskiste unter 40 %? Dann aus dem großen Lager auffüllen.
func _check_ammo(delta: float) -> void:
	ammo_check_t -= delta
	if ammo_check_t > 0.0:
		return
	ammo_check_t = 2.0
	var box: Node = manning._box()
	if box == null or box.inv.fill() >= 0.4 or manning._nearest_enemy() != null:
		return
	var aid: String = manning.ammo_id()
	var n: int = box.inv.room(aid)
	if bag.count(aid) > 0:
		errand = {"kind": "ammo", "from": null, "to": box, "id": aid, "n": n, "stage": 1}
	else:
		var depot = _depot_with(aid)
		if depot == null:
			if Game.count(aid) <= 0:
				return
			depot = "camp"   # sonst aus dem Vorrat am Lagerfeuer
		errand = {"kind": "ammo", "from": depot, "to": box, "id": aid, "n": n, "stage": 0}
	var t := manning
	_release()
	global_position = t.exit_pos()
	target = null


func _depot_with(aid: String) -> Node:
	for d in get_tree().get_nodes_in_group("ammo_depots"):
		if d.inv.count(aid) > 0:
			return d
	return null


func _do_errand(delta: float) -> void:
	var e := errand
	if e.stage == 0:
		var from = e.from
		if from is String:   # Vorrat am Lagerfeuer
			if _go(Vector3(0, get_parent().CAMP_H, 0), 1.9, delta):
				var got := mini(Game.count(e.id), mini(e.n, bag.room(e.id)))
				Game.remove_items({e.id: got})
				bag.add(e.id, got)
				_errand_next()
			return
		if from == null or not is_instance_valid(from):
			errand = {}
			return
		if _go(from.global_position, 1.7, delta):
			var got: int = from.inv.take(e.id, mini(e.n, bag.room(e.id)))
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
			if n - left > 0:
				Game.notify("%s füllt die Munitionskiste auf (+%d %s)" % [worker_name, n - left, Game.item_name(e.id)])
			errand = {}


func _errand_next() -> void:
	if errand.to == null:
		errand = {}
	else:
		errand.stage = 1


# ---------------------------------------------------------------- Aussehen
## Eigene Figuren für einige Berufe, sonst der Junge mit Mütze.
const JOB_MODELS := {"wood": "worker_lumber", "stone": "worker_stone", "cook": "worker_chef", "fish": "worker_fisher", "warrior": "worker_warrior"}
var model_key := ""


## Lädt die Figur passend zum Beruf (beim Berufswechsel neu, samt Werkzeug und Rüstung).
func _build_model() -> void:
	var key: String = JOB_MODELS.get(job, "boy")
	if model and key == model_key:
		return
	model_key = key
	if model:
		remove_child(model)
		model.queue_free()   # nimmt Werkzeug, Bogen und Rüstungsteile an den Knochen mit
	tools.clear()
	_armor_parts.clear()
	model = load("res://assets/models/%s.glb" % key).instantiate()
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
	var att := BoneAttachment3D.new()
	att.bone_name = "wrist.R"
	sk.add_child(att)
	tool_holder = Node3D.new()
	tool_holder.position = Vector3(0, 0.08, 0.02)
	att.add_child(tool_holder)
	if model_key != "boy":   # Hand der neuen Figuren anders gedreht: Werkzeug wie beim Jungen halten
		tool_holder.basis = _hand_fix(sk, "wrist.R")
	var wood := Color(0.42, 0.28, 0.14)
	var stone := Color(0.5, 0.5, 0.52)
	tools["wood"] = _item_tool("axe", Vector3(0.06, 0.12, 0), 0.0, 0.62)
	tools["stone"] = _item_tool("pickaxe", Vector3(-0.38, 0.07, 0), 0.76, 0.6)
	tools["farm"] = _tool([[Vector3(0.035, 0.7, 0.035), wood, Vector3(0, 0.25, 0)], [Vector3(0.14, 0.1, 0.025), stone, Vector3(0, 0.57, 0.06)]])
	tools["ballista"] = Node3D.new()
	tool_holder.add_child(tools["ballista"])
	# Angel: langer Stock schräg nach vorn, Schnur hängt herab
	tools["fish"] = _tool([[Vector3(0.03, 1.5, 0.03), wood.lightened(0.1), Vector3(0, 0.6, 0.3)], [Vector3(0.006, 0.9, 0.006), Color(0.9, 0.9, 0.85), Vector3(0, 0.95, 0.95)]])
	tools["fish"].get_child(0).rotation.x = 0.55
	tools["fish"].get_child(1).rotation.x = -0.2
	# Pechsammler: Holzeimer mit Henkel, innen schwarz
	tools["pitch"] = _tool([[Vector3(0.2, 0.22, 0.2), wood, Vector3(0, -0.12, 0.05)], [Vector3(0.21, 0.025, 0.21), Color(0.25, 0.25, 0.27), Vector3(0, -0.06, 0.05)], [Vector3(0.17, 0.01, 0.17), Color(0.03, 0.025, 0.02), Vector3(0, -0.005, 0.05)], [Vector3(0.015, 0.16, 0.015), Color(0.25, 0.25, 0.27), Vector3(0, 0.06, 0.05)]])
	# Koch: Kochlöffel
	tools["cook"] = _tool([[Vector3(0.03, 0.45, 0.03), wood, Vector3(0, 0.15, 0)], [Vector3(0.09, 0.03, 0.12), wood.lightened(0.1), Vector3(0, 0.38, 0.03)]])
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
	var bow_parts := Node3D.new()
	bow_node.add_child(bow_parts)
	for i in 5:
		var a := (i - 2) * 0.32
		var seg := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.035, 0.2, 0.035)
		var m := StandardMaterial3D.new()
		m.albedo_color = wood.darkened(0.1)
		sm.material = m
		seg.mesh = sm
		seg.position = Vector3(0, sin(a) * 0.32, cos(a) * 0.12 - 0.12)
		seg.rotation.x = -a
		bow_parts.add_child(seg)
	bow_string = _part(Vector3(0.008, 0.62, 0.008), Color(0.9, 0.88, 0.8), Vector3(0, 0, -0.03))
	bow_node.add_child(bow_string)
	bow_arrow = _part(Vector3(0.015, 0.015, 0.5), Color(0.6, 0.45, 0.25), Vector3(0, 0, 0.1))
	bow_node.add_child(bow_arrow)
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
	n.add_child(AnimUtil.item_model(item, grip, tilt, -PI / 2 if item == "axe" else PI / 2, size))   # Axt: Schneide nach vorn
	tool_holder.add_child(n)
	return n


func _tool(parts: Array) -> Node3D:
	var n := Node3D.new()
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = p[1]
		bm.material = m
		mi.mesh = bm
		mi.position = p[2]
		n.add_child(mi)
	tool_holder.add_child(n)
	return n


## Bündel auf dem Rücken zeigt, was er trägt (Holzscheite oder Steine).
func _refresh_bundle() -> void:
	for c in bundle.get_children():
		c.queue_free()
	var n := mini(_carried(), CARRY_MAX)
	var stone := not carry.has("wood")   # Stein und Erz als Brocken, Holz als Scheite
	var tarry := carry.has("pitch")
	for i in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 0.12) if stone else Vector3(0.36, 0.08, 0.08)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.04, 0.035, 0.03) if tarry else (Color(0.5, 0.5, 0.52) if stone else Color(0.45, 0.3, 0.15))
		bm.material = m
		mi.mesh = bm
		mi.position = Vector3((i % 2) * 0.13 - 0.06, (i / 2) * 0.1, 0) if stone else Vector3(0, i * 0.085 - 0.2, 0)
		bundle.add_child(mi)
	bundle.visible = n > 0


## Passendes Werkzeug aus der Ausrüstung (Axt fürs Holz, Spitzhacke für Stein), sonst "".
func _job_tool() -> String:
	if job == "wood" and gear.tool in ["axe", "iron_axe"]:
		return gear.tool
	if job == "stone" and gear.tool in ["pickaxe", "iron_pickaxe"]:
		return gear.tool
	if job == "fish" and gear.tool == "fishing_rod":
		return gear.tool
	return ""


## Gegenstand aus dem Vorrat des Spielers anlegen (alter Gegenstand kommt zurück).
## Ausrüstungsplätze, die für seinen Beruf Sinn ergeben (Rüstung immer, Werkzeug nur wenn er eins braucht).
func gear_slots() -> Array:
	# Rüstung hat jeder; Werkzeug nur, wenn der Beruf eins braucht; Schwert nur der Krieger
	return ARMOR_SLOTS + (["tool"] if JOB_TOOLS.has(job) else []) + (["weapon"] if job == "warrior" else [])


func can_equip(id: String) -> bool:
	var slot := Game.gear_slot(id)
	if slot in ARMOR_SLOTS:
		return true
	if slot == "weapon":
		return job == "warrior"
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
		Game.add_item(gear[slot], 1)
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
	Game.add_item(gear[slot], 1)
	gear[slot] = ""
	_refresh_gear()
	_drop_target()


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


## Krieger: folgt dem Spieler; sieht er (oder der Spieler) einen Gegner, geht er drauf los.
func _warrior(delta: float) -> void:
	var pl: Node3D = get_parent().player
	var foe: Node3D = null
	var fd := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp <= 0 or absf(e.global_position.y - global_position.y) > 4.0:
			continue
		var d := global_position.distance_to(e.global_position)
		var dp: float = pl.global_position.distance_to(e.global_position) if pl else INF
		if hold:   # Stellung: nur Gegner nahe am Posten
			dp = INF
			if e.global_position.distance_to(hold_pos) > WARRIOR_AGGRO:
				continue
		if (d < WARRIOR_AGGRO or dp < WARRIOR_AGGRO * 0.8) and d < fd:
			fd = d
			foe = e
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
		global_position = pl.global_position + pl.global_transform.basis.z * 2.0 + Vector3.UP * 0.5
		velocity = Vector3.ZERO
		return
	# Mit Abstand nachlaufen wie eine Leibwache: erst losgehen, wenn der Spieler sich ein Stück entfernt hat,
	# dann bis auf etwa 3–5 m heran (jeder Krieger hält einen eigenen Abstand). Die Blickrichtung des
	# Spielers zählt nicht: Umschauen lässt die Krieger nicht um ihn herumlaufen.
	var n := 0
	var me := 0
	var push := Vector3.ZERO   # Abstand zu den anderen Kriegern halten
	for w in get_tree().get_nodes_in_group("workers"):
		if w.job != "warrior":
			continue
		if w == self:
			me = n
		else:
			var off: Vector3 = global_position - w.global_position
			off.y = 0
			if off.length() < 1.6:
				push += off.normalized() * (1.6 - off.length()) if off.length() > 0.05 else Vector3(randf() - 0.5, 0, randf() - 0.5)
		n += 1
	var follow_d := 3.2 + (me % 3) * 1.1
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


## Mit Waffe wehrt sich der Arbeiter gegen Gegner in Reichweite (Krieger auch mit Fäusten).
## Der Wert "Kampf" macht Schläge härter und schneller, er steigt mit jedem Treffer.
func _fight(delta: float) -> void:
	fight_cd -= delta
	if (gear.weapon == "" and job != "warrior") or fight_cd > 0.0:
		return
	var fight: int = stats.get("fight", 5)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and e.global_position.distance_to(global_position) < 2.0:
			fight_cd = 1.0 - fight * 0.04
			var base := 20.0 if gear.weapon == "iron_sword" else (11.0 if gear.weapon == "sword" else 5.0)
			e.take_damage(base * (0.7 + fight * 0.06) * (1.3 if Game.has_research("warcraft") else 1.0))
			_train("fight", 1.0)
			Sfx.play("hit", e.global_position + Vector3.UP, -6.0)
			FxLib.burst(e, e.global_position + Vector3.UP * 1.0, Color(0.9, 0.9, 0.85), 5, 1.5, 0.04)
			if tool_holder and tool_holder.get_node_or_null("Sword"):   # Hieb: Schwert schwingt nach vorn
				var sw: Node3D = tool_holder.get_node("Sword")
				var tw := create_tween()
				tw.tween_property(sw, "rotation:z", -1.3, 0.1)
				tw.tween_property(sw, "rotation:z", 0.0, 0.3)
			return


## Sichtbare Ausrüstung: Helm, Brustpanzer, Beinschienen, Stiefel (an den Knochen) und Schwert.
var _armor_parts: Array = []
const SWORD_GRIP := Vector3(-0.44, 0.08, 0)   # Griffstelle im Schwertmodell
const SWORD_TILT := 0.76                       # wie die Spitzhacke: Klinge schräg nach oben vorn


func _bone_part(bone: String, size: Vector3, col: Color, pos: Vector3) -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skel.add_child(att)
	var mi := _part(size, col, pos)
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
	var metal := func(id: String) -> Color: return Color(0.8, 0.48, 0.25) if id.begins_with("copper") else (Color(0.25, 0.24, 0.26) if id == "chief_helmet" else Color(0.7, 0.72, 0.76))
	if gear.head != "":
		var c: Color = metal.call(gear.head)
		_bone_part("head", Vector3(0.3, 0.16, 0.32), c, Vector3(0, 0.2, 0.0))
		_bone_part("head", Vector3(0.34, 0.03, 0.36), c.darkened(0.15), Vector3(0, 0.12, 0.0))
		if gear.head == "chief_helmet":   # Hörner
			for sx in [-1, 1]:
				_bone_part("head", Vector3(0.05, 0.18, 0.05), Color(0.9, 0.85, 0.7), Vector3(sx * 0.18, 0.3, 0.0))
	for n in get_children():
		if n.has_meta("hat"):
			n.visible = gear.head == "" and model_key == "boy"   # Helm statt Mütze; eigene Figuren ohne
	if gear.chest != "":
		var c: Color = metal.call(gear.chest)
		_bone_part("spine03", Vector3(0.36, 0.34, 0.26), c, Vector3(0, 0.08, 0.02))
		for sx in [-1, 1]:   # Schulterstücke
			_bone_part("spine03", Vector3(0.13, 0.07, 0.2), c.darkened(0.15), Vector3(sx * 0.2, 0.24, 0.0))
	if gear.legs != "":
		var c: Color = metal.call(gear.legs)
		for side in ["L", "R"]:
			_bone_part("upperleg01." + side, Vector3(0.15, 0.3, 0.16), c, Vector3(0, 0.15, 0))
	if gear.feet != "":
		var c: Color = metal.call(gear.feet).darkened(0.25)
		for side in ["L", "R"]:
			_bone_part("foot." + side, Vector3(0.12, 0.16, 0.13), c, Vector3(0, 0.03, 0))
	# Schwert in der rechten Hand (dasselbe Modell wie beim Spieler)
	if tool_holder:
		var old := tool_holder.get_node_or_null("Sword")
		if old:
			old.free()
	if gear.weapon != "" and tool_holder:
		var sw := Node3D.new()
		sw.name = "Sword"
		var tint := Color.WHITE if gear.weapon == "iron_sword" else Color(0.84, 0.62, 0.35)
		sw.add_child(AnimUtil.item_model("sword", SWORD_GRIP, SWORD_TILT, PI / 2, 0.6, tint))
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
		bow_string.position.z = -0.03 - pose.draw * 0.16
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
	return {"Behausung": 1.0 if housed else 0.0, "Essen": hunger / 100.0, "Wasser": thirst / 100.0 * water_q, "Wetter": wx}


func mood_target() -> float:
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
		if f in ["cooked_fish", "cooked_meat", "baked_potato", "bread"]:
			cooked += 1
	if kinds.size() >= 2:
		ex["Abwechslung"] = mini(6, (kinds.size() - 1) * 2)
	if cooked >= 2:
		ex["Warme Mahlzeiten"] = 3
	var w := get_parent()
	if w and "structures" in w:
		var torches := 0
		for c in w.structures:
			var st = w.structures[c]
			if is_instance_valid(st) and st.get("id") == "torch" and Vector2(c.x, c.z).length() < 22.0:
				torches += 1
		if torches > 0:
			ex["Gemütliches Licht"] = mini(5, torches)
	var mates := get_tree().get_nodes_in_group("workers").size() - 1
	if mates >= 2:
		ex["Gesellschaft"] = 3 if mates < 5 else 5
	if not get_tree().get_nodes_in_group("watchtowers").is_empty():
		ex["Sicherheit (Wachturm)"] = 4
	if w and w.get("weather") == "clear" and w.get("hour") != null and w.hour > 18.0 and w.hour < 21.5:
		ex["Feierabend"] = 2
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


func mood_text() -> String:
	var parts := mood_parts()
	var bits := []
	for k in MOOD_W:
		bits.append("%s %d %%" % [k, int(parts[k] * 100.0)])
	for k in mood_extras():
		bits.append("%s +%d" % [k, mood_extras()[k]])
	return "Zufriedenheit %d %%: %s" % [int(mood), ", ".join(PackedStringArray(bits))]


# ---------------------------------------------------------------- Lagerleben: Sprechblasen
var _talk_t := randf_range(15.0, 60.0)
const TALK := {
	"hungry": ["Mir knurrt der Magen...", "Gibt's heute noch was zu essen?", "Ich hab Hunger!"],
	"thirsty": ["Ich brauch Wasser.", "Meine Kehle ist staubtrocken.", "Ist der Brunnen weit?"],
	"sad": ["So kann's nicht weitergehen.", "Ich überleg mir, ob ich gehe...", "Kein Dach überm Kopf..."],
	"happy": ["Schöner Tag heute!", "Gutes Lager hier.", "Ich bin gern hier.", "Heute läuft's!"],
	"rain": ["Schon wieder Regen.", "Ich bin klatschnass.", "Hoffentlich hält das Dach."],
	"night": ["Ich hör Wölfe...", "Bleibt wachsam heute Nacht.", "Das Feuer wärmt gut."],
	"wood": ["Noch ein Baum...", "Holz gibt's hier genug.", "Achtung, der fällt gleich!"],
	"stone": ["Stein für Stein.", "Mein Rücken...", "Der Fels ist zäh."],
	"farm": ["Die Saat geht gut auf.", "Bald ist Ernte.", "Hier wächst was."],
	"fish": ["Beißt einer?", "Heute gibt's Fisch!", "Ganz ruhig..."],
	"cook": ["Riecht ihr das?", "Das Essen ist gleich fertig!", "Mehr Salz..."],
	"warrior": ["Die sollen nur kommen!", "Mein Schwert ist bereit.", "Ich halte Wache."],
	"ballista": ["Ich hab sie im Visier.", "Bolzen sind geladen."],
}


## Ab und zu sagt ein Arbeiter etwas (nur zu sehen, wenn man in der Nähe ist).
var _greet_cd := randf_range(5.0, 20.0)
var _wave_t := 0.0
const GREET := ["Hallo!", "Grüß dich!", "Na, alles gut?", "Schön, dich zu sehen!", "Moin!"]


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
	if pose.aim > 0.01 or absf(pose.swing) > 0.05 or manning:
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


## Krieger: nachts (wach, draußen) Fackel in der linken Hand, immer aufrecht gehalten.
func _torch_tick() -> void:
	if torch_node == null:
		return
	var w := get_parent()
	var on: bool = job == "warrior" and sleeping == 0 and is_alive() and visible and w != null and bool(w.get("is_night"))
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
		Game.alert("⚠ %s ist sehr unzufrieden und will das Lager verlassen!" % worker_name)
	if unhappy_t >= LEAVE_AFTER:
		leave_camp()


func leave_camp(why := "") -> void:
	if sleeping > 0:
		_wake()
	var left := bag.contents()   # Ausrüstung und Tasche lässt er am Lagerfeuer liegen
	for slot in gear:
		if gear[slot] != "":
			left[gear[slot]] = left.get(gear[slot], 0) + 1
			gear[slot] = ""
	_refresh_gear()
	get_parent().drop_items(global_position + Vector3.UP * 0.6, left)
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
	Game.announce(why if why != "" else "%s ist unzufrieden und verlässt das Lager!\nSeine Sachen liegen am Lagerfeuer." % worker_name)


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
		if n >= 1:
			continue
		var d: float = h.global_position.distance_to(idle_spot)
		if d < bd:
			bd = d
			best = h
	if best:
		home = best
		best.hut_refresh()


## Schlafenszeit? Arbeiter schlafen nachts, Schützen tagsüber; Krieger schlafen nie.
func _sleep_time() -> bool:
	var w := get_parent()
	if job == "warrior":
		return false
	if w == null or not "hour" in w or threat_t > 0.0 or _wake_t > clock:
		return false
	var h: float = w.hour
	if job in DEFENDER_JOBS:
		return h >= 9.0 and h < 17.0 and w.wave_alive <= 0
	return h >= 21.0 or h < 5.0


func _bed_spot() -> Vector3:
	if _has_home():
		return home.global_position + home.global_transform.basis.z * 1.9
	return idle_spot


## Schlafen gehen / schlafen / aufwachen. true = mehr ist gerade nicht zu tun.
func _sleep(delta: float) -> bool:
	var want := _sleep_time() and errand.is_empty() and not fighting and not fleeing and not delivering
	if sleeping > 0:
		if not want or _foe_near(7.0) or (sleeping == 1 and not _has_home()):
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
	moving = false
	_sleep_walk += delta
	if _go(_bed_spot(), 0.6, delta, 2.0) or _sleep_walk > 40.0:
		_lie_down()
	else:
		move_and_slide()
		AnimUtil.loop(anim, "walk" if moving else "idle", (1.0 + stats.speed * 0.05) * 0.8)
		_update_pose(delta, moving)
	return true


func _foe_near(r: float) -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and e.global_position.distance_squared_to(global_position) < r * r:
			threat_t = 5.0
			return true
	return false


func _lie_down() -> void:
	velocity = Vector3.ZERO
	_sleep_walk = 0.0
	if _has_home():
		sleeping = 1
		global_position = home.global_position + Vector3.UP * 0.1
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
	if sleeping == 1:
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


## Durstig? Zum Brunnen oder Wasserfass, sonst an den See.
func _want_water() -> bool:
	if thirst >= 35.0 or not errand.is_empty() or clock < drink_check:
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
	if best:
		errand = {"kind": "drink", "to": best, "id": "water", "n": 1, "stage": 0}
		return true
	var w := get_parent()
	var spot: Dictionary = w.fishing_spot(w.nearest_explored_lake(global_position), global_position, self)
	if spot.is_empty():
		return false
	errand = {"kind": "drink", "to": spot.pos, "id": "water", "n": 1, "stage": 0}
	return true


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
	if not _go(spot, 0.7 if to is Vector3 else 1.4, delta):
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
	_refresh_gear()
	_drop_target()
	Net.give_to(peer, old, 1)


func net_bag_put(id: String, n: int, peer: int) -> void:
	Net.give_to(peer, id, bag.add(id, n))


func net_bag_take(id: String, n: int, peer: int) -> void:
	Net.give_to(peer, id, bag.take(id, n))


## Zustand für Mitspieler.
func snap() -> Array:
	return [net_id, worker_name, global_position, rotation.y, job, hp, gear, carry, pose.swing if pose else 0.0,
		pose.bend if pose else 0.0, hat_hue, hold, area, stats, sleeping, mood, thirst, hunger, water_q,
		home.cells[0] if _has_home() and not home.cells.is_empty() else null, bag.slots]


func puppet_apply(s: Array) -> void:
	if _p_pos == Vector3.ZERO:
		global_position = s[2]
		rotation.y = s[3]
		collision_mask = 0
	_p_pos = s[2]
	_p_rot = s[3]
	worker_name = s[1]
	stats = s[13]
	area = s[12]
	hold = s[11]
	var relabel := false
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
	if not is_equal_approx(hat_hue, s[10]):
		hat_hue = s[10]
		for c in get_children():
			if c is MeshInstance3D and c.has_meta("hat"):
				var m := StandardMaterial3D.new()
				m.albedo_color = Color.from_hsv(hat_hue, 0.6, 0.7)
				c.material_override = m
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
			visible = sleeping != 1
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
	if sleeping == 0:
		AnimUtil.loop(anim, "walk" if _p_speed > 0.4 else "idle")


func remote_die() -> void:
	if hp <= 0 and not is_physics_processing():
		return
	hp = 0
	remove_from_group("workers")
	collision_layer = 0
	set_physics_process(false)
	Game.announce("%s ist gefallen!" % worker_name)
	if anim:
		anim.stop()
	var tw := create_tween()
	tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
	tw.tween_interval(20.0)
	tw.tween_callback(queue_free)


## Wo der Pfeil den Bogen verlässt (für den Bogenturm).
func bow_tip() -> Vector3:
	return bow_node.global_position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * 0.35 + Vector3.UP * 0.05


## Ausholen und Zuschlagen im Takt der Arbeit.
func _update_pose(delta: float, moving: bool) -> void:
	var working := target != null and not moving and not delivering and manning == null and job != "ballista" and velocity.length() < 0.1
	var want := 0.0
	var bend := 0.0
	if working and job == "fish":
		working = false
		want = 0.25   # Angel ruhig vor sich halten
	elif working:
		var t := work_t
		want = lerpf(0.0, 1.0, t / 0.75) if t < 0.75 else lerpf(1.0, -0.35, (t - 0.75) / 0.25)
		bend = 1.0 if job == "farm" else 0.3
	pose.swing = want if working else move_toward(pose.swing, 0.0, delta * 3.0)
	pose.bend = move_toward(pose.bend, bend, delta * 3.0)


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


## Neue Felder anlegen geht nur mit Hacke und Samen – und nur am Teich.
func _can_till() -> bool:
	return gear.tool == "hoe" and _can_sow()


## Teich, an dem dieser Bauer Felder anlegt: zugewiesen oder der nächste erkundete.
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
			if target.is_in_group("farmland"):
				return _can_sow() and not get_parent().planted.has(target.get_meta("cell"))
			return target.is_in_group("till_marks") and _can_till()
		"ballista":
			return target.is_in_group("ballistas") and (target.operator == null or target.operator == self)
		"fish":
			return target.is_in_group("fish_spots") and gear.tool == "fishing_rod"
		"pitch":
			return target.is_in_group("pitch_pits") and target.charges > 0 and gear.tool == "bucket"
		"cook":
			return target.is_in_group("ovens") and _raw_in_bag() != ""
		"":
			return false
		"stone":   # in Kupfer- und Eisenhöhlen geben die Quellen Erz statt Stein
			return (target.is_in_group(GROUPS[job]) or target.is_in_group("mine_veins")) and target.hp > 0
		_:
			return target.is_in_group(GROUPS[job]) and target.hp > 0


func _nearest(nodes: Array) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in nodes:
		if ignore.get(n.get_instance_id(), 0.0) > clock:
			continue
		var flat := Vector2(n.global_position.x, n.global_position.z)
		if area.has("circle") and job in ["wood", "stone"]:
			if flat.distance_to(area.circle) > area.r:
				continue   # nur im zugewiesenen Kreis
		elif area.has("mine") and job == "stone":
			if n.get_meta("mine", -1) != area.mine:
				continue   # nur die zugewiesene Höhle
		elif flat.length() > WORK_RADIUS[job]:
			continue   # nicht zu weit vom Lager weg
		var d := global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func _find_target() -> Node3D:
	var world := get_parent()
	match job:
		"":
			return null
		"farm":
			# 1. reife Pflanzen auf den Äckern, 2. freie Äcker besäen,
			# 3. neuen Acker anlegen, 4. wildes Gemüse ernten
			var ripe_plots: Array = world.planted.values().filter(func(c): return is_instance_valid(c) and c.ripe)
			var t := _nearest(ripe_plots)
			if t:
				return t
			if _can_sow():
				t = _nearest(world.empty_plots())
				if t:
					return t
			if _can_till():
				var cell: Vector2i = world.next_plot_cell(farm_lake())
				if cell.x != 99999:
					var mark := Node3D.new()
					mark.add_to_group("till_marks")
					mark.set_meta("cell", cell)
					mark.position = Vector3(cell.x + 0.5, world.h_at(cell.x, cell.y), cell.y + 0.5)
					world.add_child(mark)
					world.till_marks[cell] = mark
					return mark
			return _nearest(get_tree().get_nodes_in_group("crops").filter(func(c): return c.ripe))
		"ballista":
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
				errand = {"kind": "fetch", "from": _food_store(), "to": null, "id": raw, "n": 6 if raw == "wheat" else 4, "stage": 0}
			return null
		"wood":
			if not area.has("circle") or _job_tool() == "":
				return null   # Holzfäller arbeiten nur in ihrem Bereich und nur mit Axt
			return _nearest(get_tree().get_nodes_in_group(GROUPS[job]).filter(func(n): return n.hp > 0))
		"stone":
			if not area.has("circle") and not area.has("mine"):
				return null   # Steinhauer arbeiten nur in ihrem Bereich
			# Steinquellen bekannter Höhlen zuerst: die werden nie leer
			var known := get_tree().get_nodes_in_group("mine_veins").filter(func(n): return area.has("mine") or world.mines[n.get_meta("mine")].discovered)
			var vein := _nearest(known)
			if vein or area.has("mine"):
				return vein
			return _nearest(get_tree().get_nodes_in_group(GROUPS[job]).filter(func(n): return n.hp > 0))
		_:
			return _nearest(get_tree().get_nodes_in_group(GROUPS[job]).filter(func(n): return n.hp > 0))


## Pechquellen, die der Spieler schon entdeckt hat.
func _known_pits() -> Array:
	return get_tree().get_nodes_in_group("pitch_pits").filter(func(p): return p.spot.get("found", false))


func _work(delta: float) -> void:
	match job:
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
		"fish":
			work_t += delta * (0.1 + stats.fish * 0.025)
			if work_t >= 1.0:
				work_t = 0.0
				_train(job)
				var look: Vector3 = target.get_meta("look")
				FxLib.burst(get_parent(), look + Vector3.UP * 0.1, Color(0.7, 0.85, 1.0), 8, 1.5, 0.05)
				if randf() < 0.75:   # nicht jeder Biss hängt
					carry["fish"] = carry.get("fish", 0) + 1
					_refresh_bundle()
					if _carried() >= CARRY_MAX:
						delivering = true
						_drop_target()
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
				_train(job)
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
				if target.is_in_group("crops"):
					var got := {}
					target.harvest(true, 1 + (1 if stats.farm >= 7 else 0), got)
					for k in got:   # Samen gleich in die Tasche, den Rest tragen
						var left: int = bag.add(k, got[k]) if k in SEEDS else got[k]
						if left > 0:
							carry[k] = carry.get(k, 0) + left
					_refresh_bundle()
					if _carried() >= CARRY_MAX:
						delivering = true
				elif target.is_in_group("farmland"):
					var sid := _best_seed()
					if sid != "" and world.plant_crop(sid.trim_prefix("seed_"), target.global_position):
						bag.take(sid, 1)
				elif target.is_in_group("till_marks"):
					world.till_marks.erase(target.get_meta("cell"))
					world.till(target.global_position)
					target.queue_free()
				target = null
		_:
			var skill: int = stats[job]
			var tool := _job_tool()
			work_t += delta * (0.25 + skill * 0.08) * (1.0 if tool == "" else (1.8 if tool.begins_with("iron") else 1.4))
			if work_t >= 1.0:
				work_t = 0.0
				_train(job)
				target.chop(tool if tool != "" else ("axe" if job == "wood" else "pickaxe"), true, carry)
				# Setzlinge kommen in die Tasche, die braucht er zum Nachpflanzen
				if carry.has("sapling"):
					var left: int = bag.add("sapling", carry["sapling"])
					if left > 0:
						carry["sapling"] = left
					else:
						carry.erase("sapling")
				# gefällter Baum: Setzling nachpflanzen
				if job == "wood" and target.hp <= 0 and bag.count("sapling") > 0:
					if get_parent().plant_sapling(target.global_position):
						bag.take("sapling", 1)
				_refresh_bundle()
				if _carried() >= CARRY_MAX:
					delivering = true
					target = null
