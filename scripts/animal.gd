extends CharacterBody3D
## Jagdbares Tier (Reh, Hase, Schaf, Huhn): grast herum, flieht vor dem Spieler,
## gibt erlegt Fleisch (Rehe und Schafe auch Felle).

const KINDS := {
	"deer": {"hp": 30.0, "walk": 1.4, "run": 6.5, "shy": 9.0, "name": "Reh", "loot": {"meat": 3, "hide": 1}},
	"rabbit": {"hp": 8.0, "walk": 1.2, "run": 7.0, "shy": 5.0, "name": "Hare", "loot": {"meat": 1}},
	"sheep": {"hp": 24.0, "walk": 1.0, "run": 4.6, "shy": 6.0, "name": "Sheep", "loot": {"meat": 2, "hide": 1}},
	"chicken": {"hp": 5.0, "walk": 0.8, "run": 4.2, "shy": 4.0, "name": "Chicken", "loot": {"meat": 1, "feather": 3}},
}
const CATCH := ["sheep", "chicken"]   # diese fängt das Wurfnetz
const GRAZERS := ["deer", "sheep", "chicken"]   # stehen beim Warten oft grasend/pickend da

var kind := "deer"
var hp := 30.0
var gravity := 25.0
var goal := Vector3.ZERO
var wait := 0.0
var flee_t := 0.0
var hops := 0              # vergebliche Sprünge an derselben Stelle
var hop_at := Vector3.INF
var wall_t := 0.0   # wie lange es schon gegen ein Hindernis läuft
var flee_from := Vector3.ZERO
var flee_way: Array = []      # Wegpunkte der Flucht (world.flee_path)
var flee_plan := 0.0          # Sekunden bis zum nächsten Planen
var calm_t := 0.0             # nach der Flucht: so lange nur weiter weg wandern (nicht gleich zurück zum Spieler)
var calm_dir := Vector3.ZERO  # Fluchtrichtung
var body: Node3D
var anim: AnimationPlayer
var grazing := false
var alert_t := 0.0   # hat jemanden bemerkt: Kopf hoch, hinschauen (danach wieder ruhig oder Flucht)
var calm_down := 0.0   # so lange nicht noch einmal aufmerken
var _far_t := randf()   # Leistung: weit weg von allen Spielern ruht das Tier
var _asleep := false
var caught := false      # liegt unter dem Wurfnetz
var _net: Node3D
var _net_wear := 0.0
var _net_torn := false
var _net_t := 0.0        # Sekunden, bis es sich befreit

const AnimUtil := preload("res://scripts/anim_util.gd")
const RABBIT_SCALE := 1.6
const MODELS := {"deer": "res://assets/models/deer.glb", "rabbit": "res://assets/models/hare.glb",
	"sheep": "res://assets/models/sheep.glb", "chicken": "res://assets/models/chicken.glb"}
const BOXES := {"deer": Vector3(0.45, 1.4, 1.0), "rabbit": Vector3(0.22, 0.4, 0.45) * RABBIT_SCALE,
	"sheep": Vector3(0.5, 0.9, 1.0), "chicken": Vector3(0.25, 0.4, 0.4)}


func setup(k: String) -> void:
	kind = k
	hp = KINDS[k].hp


func _ready() -> void:
	floor_max_angle = deg_to_rad(56.0)   # glattes Gelände: Rampen bis ~55° begehbar
	add_to_group("animals")
	collision_layer = 4      # Pfeile und Schläge treffen es
	collision_mask = 1 | 64   # 64 = Tierzäune
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	body = load(MODELS[kind]).instantiate()   # Modell schaut nach +Z, wie die Gegner
	add_child(body)
	anim = AnimUtil.setup(body, "" if kind == "rabbit" else "animal")   # neu berechnete Gangarten
	if kind == "rabbit":
		body.scale = Vector3.ONE * RABBIT_SCALE
	body.scale *= randf_range(0.84, 1.06)   # junge und alte in einer Herde
	box.size = BOXES[kind]
	cs.shape = box
	cs.position.y = box.size.y / 2
	add_child(cs)
	preload("res://scripts/hit_body.gd").add(self, body, MODELS[kind])
	goal = global_position


func _physics_process(delta: float) -> void:
	_far_t -= delta
	if _far_t <= 0.0:
		_far_t = 0.7
		var sleep := _far_from_players(55.0)   # Leistung: weiter weg ruhen (vorher 75 m)
		if sleep != _asleep and anim:
			if sleep:
				anim.pause()
			else:
				anim.play()
		_asleep = sleep
	if caught:
		_struggle(delta)
		return
	if _asleep:
		return
	if not is_on_floor():
		velocity.y -= gravity * delta
	var k: Dictionary = KINDS[kind]
	var player := _nearest_player()
	if player and player.global_position.distance_to(global_position) < k.shy:
		if flee_t <= 0.0:
			flee_plan = 0.0   # frisch erschreckt: gleich einen Weg suchen
			_warn_herd(player.global_position)
		flee_t = 3.0
		flee_from = player.global_position
	elif player and flee_t > 0.0 and player.global_position.distance_to(global_position) < k.shy * 1.8:
		flee_from = player.global_position   # verfolgt ihn noch: vor der jetzigen Stelle fliehen, nicht vor der alten
	elif player and flee_t <= 0.0 and calm_down <= 0.0 and alert_t <= 0.0 and kind != "chicken" and player.global_position.distance_to(global_position) < k.shy * 2.0:
		alert_t = randf_range(1.5, 3.5)
		calm_down = alert_t + randf_range(4.0, 10.0)
	flee_t -= delta
	alert_t -= delta
	calm_down -= delta
	var dir := Vector3.ZERO
	var spd: float = k.walk
	if flee_t > 0.0:
		dir = _flee_dir(delta)
		spd = k.run
		if kind == "rabbit":   # schlägt Haken
			dir = dir.rotated(Vector3.UP, 0.75 * signf(sin(flee_t * 4.5 + get_instance_id() % 7)) * smoothstep(0.2, 0.7, absf(sin(flee_t * 4.5 + get_instance_id() % 7))))
		calm_dir = Vector3(dir.x, 0, dir.z).normalized()
		if flee_t <= delta * 1.5:   # Flucht endet: noch ein Stück weiter weg trotten, dann in Ruhe grasen
			calm_t = 25.0
			goal = global_position + calm_dir * randf_range(5.0, 9.0)
			wait = 0.0
	elif alert_t > 0.0 and player:   # steht still und schaut
		var to := player.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 3.0 * delta)
		grazing = false
	else:
		calm_t -= delta
		wait -= delta
		if wait <= 0.0 and Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 0.5:
			wait = randf_range(2.0, 6.0)
			grazing = kind in GRAZERS and randf() < 0.6   # Rehe/Schafe grasen, Hühner picken
			if kind in ["sheep", "chicken"] and randf() < 0.35:
				Sfx.play("baa" if kind == "sheep" else "cluck", global_position + Vector3.UP * 0.5, -6.0, 0.12, 0.0)
			var a := randf() * TAU
			if calm_t > 0.0 and calm_dir != Vector3.ZERO:   # nach der Flucht: nur Ziele vom Spieler weg
				a = atan2(calm_dir.z, calm_dir.x) + randf_range(-1.1, 1.1)
			goal = global_position + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 8.0)
			if calm_t <= 0.0:
				_stay_together()
		if wait <= 0.0:
			dir = goal - global_position
	dir.y = 0
	if dir.length() > 0.1:
		dir = dir.normalized()
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 8 * delta)
		if is_on_floor() and is_on_wall() and not _wet(dir):   # nie über einen Zaun springen
			hops = hops + 1 if hop_at.distance_squared_to(global_position) < 0.5 else 0
			hop_at = global_position
			var ahead := global_position + dir * 0.9
			var steep: bool = get_parent().has_method("ground_y") and get_parent().ground_y(ahead.x, ahead.z) - global_position.y > 1.2
			if steep or hops >= 2:   # zu hoch: umkehren statt immer wieder dagegen zu springen
				hops = 0
				wall_t = 0.0
				var back := -dir.rotated(Vector3.UP, randf_range(-1.0, 1.0))
				calm_dir = back
				if flee_t > 0.0:
					flee_way = [global_position + back * 3.0]
					flee_plan = 1.2
				else:
					calm_t = maxf(calm_t, 12.0)   # eine Weile woandershin, nicht gleich wieder der Herde nach
					goal = global_position + back * randf_range(5.0, 9.0)
			else:
				velocity.y = 8.2 if kind == "rabbit" else 7.5   # über Stufen springen (Hase: einen ganzen Block)
		# hängt es an einem Baum oder einer Mauer fest: andere Richtung nehmen
		wall_t = wall_t + delta if is_on_wall() else 0.0
		if wall_t > 0.5:
			wall_t = 0.0
			var turn := randf_range(1.4, 2.4) * (1.0 if randf() < 0.5 else -1.0)
			if flee_t > 0.0:
				flee_way = [global_position + dir.rotated(Vector3.UP, turn * 0.6) * 1.5]   # kurz zur Seite, dann neu planen
				flee_plan = 0.4
			else:
				goal = global_position + dir.rotated(Vector3.UP, turn) * randf_range(3.0, 6.0)
	else:
		velocity.x = 0
		velocity.z = 0
	# Wasser voraus: am Ufer entlang ausweichen statt hin und her zu zappeln
	if dir.length() > 0.1 and _wet(dir):
		var best := Vector3.ZERO
		for a in [0.6, -0.6, 1.2, -1.2, 1.8, -1.8, PI]:
			var d2 := dir.rotated(Vector3.UP, a)
			if not _wet(d2):
				best = d2
				break
		velocity.x = best.x * spd
		velocity.z = best.z * spd
		if best != Vector3.ZERO:
			rotation.y = lerp_angle(rotation.y, atan2(best.x, best.z), 8 * delta)
		if flee_t <= 0.0:
			goal = global_position + best * 3.0
	move_and_slide()
	if is_on_floor() and get_parent().has_method("track"):
		get_parent().track(self, 0.55, 0.45)   # Hufspuren im Schnee
	_animate()
	if global_position.y < -30:
		queue_free()


## Rehe, Schafe und Hühner bleiben beieinander: ist die Herde weiter weg, führt der nächste Gang zu ihr zurück.
func _stay_together() -> void:
	if not kind in GRAZERS or has_meta("owner"):   # Stallvieh lebt nach livestock.gd
		return
	var mid := Vector3.ZERO
	var n := 0
	for o in get_tree().get_nodes_in_group("animals"):
		if o != self and not o.has_meta("owner") and o.get("kind") == kind and o.global_position.distance_squared_to(global_position) < 900.0:
			mid += o.global_position
			n += 1
	if n == 0:
		return
	mid /= n
	var far := Vector2(mid.x - global_position.x, mid.z - global_position.z)
	if far.length() > 6.0:
		var step := far.normalized() * minf(far.length() - 3.0, 9.0)
		goal = global_position + Vector3(step.x + randf_range(-2.5, 2.5), 0, step.y + randf_range(-2.5, 2.5))


## Eines erschrickt, die Artgenossen daneben laufen mit (jedes einen Augenblick später).
func _warn_herd(from: Vector3) -> void:
	for o in get_tree().get_nodes_in_group("animals"):
		if o != self and not o.has_meta("owner") and o.get("kind") == kind and kind in GRAZERS and o.flee_t <= 0.0 and o.global_position.distance_squared_to(global_position) < 144.0:
			get_tree().create_timer(randf_range(0.05, 0.45), false).timeout.connect(func():
				if is_instance_valid(o) and o.hp > 0 and o.flee_t <= 0.0:
					o.flee_from = from
					o.flee_plan = 0.0
					o.flee_t = randf_range(2.0, 3.2))


## Laufrichtung der Flucht: den geplanten Weg entlang; ohne Weg geradewegs weg vom Verfolger.
func _flee_dir(delta: float) -> Vector3:
	flee_plan -= delta
	var w := get_parent()
	if flee_plan <= 0.0 and w.has_method("flee_path") and w.flee_frame != Engine.get_physics_frames():
		flee_plan = randf_range(0.5, 0.8)   # versetzt: nicht alle Tiere im selben Bild
		flee_way = w.flee_path(global_position, flee_from, Vector2(velocity.x, velocity.z).normalized())
	while not flee_way.is_empty() and Vector2(flee_way[0].x - global_position.x, flee_way[0].z - global_position.z).length() < 0.45:
		flee_way.pop_front()
	if flee_way.is_empty():
		return global_position - flee_from
	return flee_way[0] - global_position


func _nearest_player() -> Node3D:
	var best: Node3D = null
	var bd := INF
	for p in get_tree().get_nodes_in_group("player"):
		var d: float = p.global_position.distance_squared_to(global_position)
		if d < bd:
			bd = d
			best = p
	return best


## Liegt in Richtung dir (etwa 1,2 m voraus) Wasser?
func _wet(dir: Vector3) -> bool:
	var world := get_parent()
	if not world.has_method("water_level"):
		return false
	var p := global_position + dir * 1.2
	if world.has_method("fence_at"):   # Zaun voraus: genauso ausweichen wie am Wasser (nicht drüberspringen)
		var q := global_position + dir * 0.7
		if world.fence_at(floori(q.x), floori(q.z)) or world.fence_at(floori(p.x), floori(p.z)):
			return true
	return world.water_level(p.x, p.z) > -INF


## Passende Animation zur Bewegung: Stehen/Grasen, Gehen, Rennen (Hase: hoppeln).
func _animate() -> void:
	var v := Vector2(velocity.x, velocity.z).length()
	if kind == "rabbit":
		if v > 0.2:
			AnimUtil.loop(anim, "hop", clampf(v / 4.0, 0.7, 1.9))
		else:
			AnimUtil.loop(anim, "idle")
	elif v > KINDS[kind].walk * 2.0:
		AnimUtil.loop(anim, "run", v / KINDS[kind].run)
	elif v > 0.2:
		AnimUtil.loop(anim, "walk", v / KINDS[kind].walk)
	else:
		AnimUtil.loop(anim, "graze" if grazing else "idle")


## Das Wurfnetz (throw_net.gd) legt sich darüber: das Tier zappelt an Ort und Stelle, bis es jemand auf den Arm nimmt.
func snare(wear: float, torn := false) -> void:
	caught = true
	_net_torn = torn
	_net_wear = wear
	_net_t = 60.0
	_net = preload("res://scripts/throw_net.gd").sheet(1.0)
	var s: Vector3 = BOXES[kind]
	_net.scale = Vector3(s.z * 0.62, s.y * 1.05, s.z * 0.8)
	_net.position.y = 0.02
	add_child(_net)
	Sfx.play("baa" if kind == "sheep" else "cluck", global_position + Vector3.UP * 0.5, -3.0, 0.1, 0.0)


func _struggle(delta: float) -> void:
	velocity = Vector3(0, velocity.y - gravity * delta if not is_on_floor() else 0.0, 0)
	move_and_slide()
	_net_t -= delta
	var k := 1.0 if fposmod(_net_t, 2.6) < 1.1 else 0.15   # Zappeln in Schüben
	body.rotation.z = sin(_net_t * 13.0) * 0.07 * k
	_net.rotation = Vector3(sin(_net_t * 11.0) * 0.04, 0.0, cos(_net_t * 13.0) * 0.05) * k
	AnimUtil.loop(anim, "walk" if k > 0.5 else "idle", 1.6)
	if _net_t <= 0.0:
		drop_net()
		flee_t = 3.0
		var p := _nearest_player()
		flee_from = p.global_position if p else global_position + Vector3.BACK


## Netz ab: es fällt daneben auf den Boden, nur beim Fänger selbst (jeder rechnet seine Tiere).
func drop_net() -> void:
	if not caught:
		return
	caught = false
	body.rotation.z = 0.0
	_net.queue_free()
	if not _net_torn:
		Net.world().drop_items(global_position + Vector3.UP * 0.5, {"throw_net": 1}, false, _net_wear)


func get_prompt() -> String:
	return ("[E] Pick up the sheep" if kind == "sheep" else "[E] Pick up the chicken") if caught else ""


func interact(player: Node) -> void:
	if caught and player.carry_animal(kind):
		if not _net_torn and Game.has_room("throw_net") and Game.count("throw_net") == 0:   # Netz gleich wieder in die Tasche, samt Abnutzung
			Game.add_item("throw_net")
			Game.wear["throw_net"] = _net_wear
		else:
			drop_net()
		queue_free()


var loot_left := {}   # erlegt vom Jäger: Beute bleibt am Tier liegen, bis er sie einsammelt (collect)


func take_damage(amount: float, _from := Vector3.INF, hold := false) -> void:   # hold: Jäger holt die Beute selbst ab
	if hp <= 0:
		return
	hp -= amount
	flee_t = 4.0
	flee_plan = 0.0
	var player := _nearest_player()
	if _from != Vector3.INF:
		flee_from = _from   # flieht vor dem Schützen
	elif player:
		flee_from = player.global_position
	_warn_herd(flee_from)
	preload("res://scripts/fx.gd").burst(get_parent(), global_position + Vector3.UP * 0.6, Color(0.55, 0.05, 0.05), 10, 2.5, 0.05)
	if hp > 0:
		return
	drop_net()
	var loot: Dictionary = KINDS[kind].loot
	set_physics_process(false)
	collision_layer = 0
	remove_from_group("animals")
	AnimUtil.once(anim, "dead")
	if hold:
		loot_left = loot.duplicate()
		var tw := create_tween()   # holt ihn keiner ab: Beute fällt nach 2 Minuten doch auf den Boden
		tw.tween_interval(120.0)
		tw.tween_callback(func():
			if not loot_left.is_empty():
				Net.world().drop_items(global_position + Vector3.UP * 0.5, collect()))
		return
	Net.world().drop_items(global_position + Vector3.UP * 0.5, loot)
	_fade()


## Beute abholen (Jäger): gibt sie zurück, das Tier verschwindet.
func collect() -> Dictionary:
	var l := loot_left
	loot_left = {}
	_fade(0.2)
	return l


func _fade(wait := 3.0) -> void:
	var tw := create_tween()
	tw.tween_interval(wait)
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(queue_free)


## Kein Spieler im Umkreis? (Im Mehrspieler zählen alle Mitspieler.)
func _far_from_players(dist: float) -> bool:
	var w := get_parent()
	var ps: Array = w.players() if w and w.has_method("players") else get_tree().get_nodes_in_group("player")
	for p in ps:
		if is_instance_valid(p) and p.global_position.distance_squared_to(global_position) < dist * dist:
			return false
	return true
