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
var hop := 0.0


func setup(k: String) -> void:
	kind = k
	hp = KINDS[k].hp


func _ready() -> void:
	add_to_group("animals")
	collision_layer = 4      # Pfeile und Schläge treffen es
	collision_mask = 1
	body = Node3D.new()
	add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if kind == "deer":
		var fur := Color(0.55, 0.38, 0.22)
		body.add_child(_box(Vector3(0.38, 0.4, 0.9), fur, Vector3(0, 0.85, 0)))
		body.add_child(_box(Vector3(0.2, 0.42, 0.2), fur, Vector3(0, 1.15, 0.45)))   # Hals
		body.add_child(_box(Vector3(0.2, 0.2, 0.32), fur.lightened(0.05), Vector3(0, 1.38, 0.58)))   # Kopf
		body.add_child(_box(Vector3(0.12, 0.08, 0.1), Color(0.12, 0.08, 0.05), Vector3(0, 1.36, 0.76)))   # Nase
		body.add_child(_box(Vector3(0.16, 0.12, 0.08), Color(0.95, 0.92, 0.85), Vector3(0, 0.95, -0.47)))   # Spiegel
		for sx in [-0.1, 0.1]:   # Geweih
			body.add_child(_box(Vector3(0.03, 0.3, 0.03), Color(0.85, 0.8, 0.65), Vector3(sx, 1.62, 0.52)))
			body.add_child(_box(Vector3(0.03, 0.03, 0.14), Color(0.85, 0.8, 0.65), Vector3(sx * 1.3, 1.7, 0.56)))
		for lx in [-0.13, 0.13]:
			for lz in [-0.33, 0.33]:
				var leg := _box(Vector3(0.08, 0.65, 0.08), fur.darkened(0.2), Vector3(lx, 0.33, lz))
				leg.name = "Leg"
				body.add_child(leg)
		box.size = Vector3(0.45, 1.4, 1.0)
	else:
		var fur := Color(0.6, 0.55, 0.48)
		body.add_child(_box(Vector3(0.26, 0.24, 0.4), fur, Vector3(0, 0.18, 0)))
		body.add_child(_box(Vector3(0.18, 0.18, 0.18), fur, Vector3(0, 0.3, 0.22)))
		for sx in [-0.05, 0.05]:
			body.add_child(_box(Vector3(0.05, 0.22, 0.04), fur.lightened(0.1), Vector3(sx, 0.48, 0.2)))
		body.add_child(_box(Vector3(0.1, 0.1, 0.08), Color(0.95, 0.95, 0.95), Vector3(0, 0.22, -0.22)))
		box.size = Vector3(0.3, 0.45, 0.5)
	cs.shape = box
	cs.position.y = box.size.y / 2
	add_child(cs)
	goal = global_position


func _box(size: Vector3, col: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	return mi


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
		if is_on_floor() and (is_on_wall() or kind == "rabbit"):
			velocity.y = 6.0 if kind == "rabbit" else 7.5   # Hase hoppelt, Reh springt über Stufen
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
	hop += delta * spd * 3.0
	if kind == "deer":
		for c in body.get_children():
			if c.name.begins_with("Leg"):
				c.rotation.x = sin(hop + c.position.z * 5.0) * 0.4 * minf(1.0, Vector2(velocity.x, velocity.z).length())
	if global_position.y < -30:
		queue_free()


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
	var tw := create_tween()
	tw.tween_property(self, "rotation:z", PI / 2, 0.35)
	tw.tween_interval(1.5)
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(queue_free)
