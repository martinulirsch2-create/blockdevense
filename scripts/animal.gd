extends CharacterBody3D
## Jagdbares Tier (Reh oder Hase): grast herum, flieht vor dem Spieler,
## gibt erlegt Fleisch (und Rehe Felle).

const KINDS := {
	"deer": {"hp": 30.0, "walk": 1.4, "run": 6.5, "shy": 9.0, "name": "Reh", "loot": {"meat": 3, "hide": 1}},
	"rabbit": {"hp": 8.0, "walk": 1.2, "run": 7.0, "shy": 5.0, "name": "Hase", "loot": {"meat": 1}},
}

var kind := "deer"
var hp := 30.0
var gravity := 25.0
var goal := Vector3.ZERO
var wait := 0.0
var flee_t := 0.0
var flee_from := Vector3.ZERO
var body: Node3D
var anim: AnimationPlayer
var grazing := false

const AnimUtil := preload("res://scripts/anim_util.gd")
const MODELS := {"deer": "res://assets/models/deer.glb", "rabbit": "res://assets/models/hare.glb"}


func setup(k: String) -> void:
	kind = k
	hp = KINDS[k].hp


func _ready() -> void:
	add_to_group("animals")
	collision_layer = 4      # Pfeile und Schläge treffen es
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	body = load(MODELS[kind]).instantiate()   # Modell schaut nach +Z, wie die Gegner
	add_child(body)
	anim = AnimUtil.setup(body)
	box.size = Vector3(0.45, 1.4, 1.0) if kind == "deer" else Vector3(0.22, 0.4, 0.45)
	cs.shape = box
	cs.position.y = box.size.y / 2
	add_child(cs)
	goal = global_position


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	var k: Dictionary = KINDS[kind]
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player and player.global_position.distance_to(global_position) < k.shy:
		flee_t = 3.0
		flee_from = player.global_position
	flee_t -= delta
	var dir := Vector3.ZERO
	var spd: float = k.walk
	if flee_t > 0.0:
		dir = global_position - flee_from
		spd = k.run
	else:
		wait -= delta
		if wait <= 0.0 and Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 0.5:
			wait = randf_range(2.0, 6.0)
			grazing = kind == "deer" and randf() < 0.6   # Rehe grasen beim Warten oft
			var a := randf() * TAU
			goal = global_position + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 8.0)
		if wait <= 0.0:
			dir = goal - global_position
	dir.y = 0
	if dir.length() > 0.1:
		dir = dir.normalized()
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 8 * delta)
		if is_on_floor() and is_on_wall():
			velocity.y = 6.0 if kind == "rabbit" else 7.5   # über Stufen springen
	else:
		velocity.x = 0
		velocity.z = 0
	# im Wasser umdrehen
	var world := get_parent()
	if world.has_method("water_level") and world.water_level(global_position.x + velocity.x * 0.3, global_position.z + velocity.z * 0.3) > -INF:
		velocity.x = -velocity.x
		velocity.z = -velocity.z
		goal = global_position
	move_and_slide()
	_animate()
	if global_position.y < -30:
		queue_free()


## Passende Animation zur Bewegung: Stehen/Grasen, Gehen, Rennen (Hase: hoppeln).
func _animate() -> void:
	var v := Vector2(velocity.x, velocity.z).length()
	if kind == "rabbit":
		if v > 0.2:
			AnimUtil.loop(anim, "hop", clampf(v / 4.0, 0.7, 1.9))
		else:
			AnimUtil.loop(anim, "idle")
	elif v > 3.0:
		AnimUtil.loop(anim, "run", v / 6.5)
	elif v > 0.2:
		AnimUtil.loop(anim, "walk", v / 1.4)
	else:
		AnimUtil.loop(anim, "graze" if grazing else "idle")


func take_damage(amount: float, _from := Vector3.INF) -> void:
	if hp <= 0:
		return
	hp -= amount
	flee_t = 4.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		flee_from = player.global_position
	preload("res://scripts/fx.gd").burst(get_parent(), global_position + Vector3.UP * 0.6, Color(0.55, 0.05, 0.05), 10, 2.5, 0.05)
	if hp > 0:
		return
	var loot: Dictionary = KINDS[kind].loot
	var parts := []
	for id in loot:
		Game.add_item(id, loot[id])
		parts.append("+%d %s" % [loot[id], Game.item_name(id)])
	Game.notify("%s erlegt: %s" % [KINDS[kind].name, ", ".join(PackedStringArray(parts))])
	set_physics_process(false)
	collision_layer = 0
	remove_from_group("animals")
	AnimUtil.once(anim, "death")
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(queue_free)
