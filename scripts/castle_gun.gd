extends StaticBody3D
## Verteidigungsgeschütz einer feindlichen Burg (Armbrustgeschütz, Kanone oder Katapult).
## Steht auf Türmen und Mauern, zielt selbst auf Spieler in Reichweite und schießt.
## Man kann es mit Waffen, Pfeilen und eigenen Geschützen zerstören.
## Mehrspieler: nur der Host zielt und schießt; Leben und Zerstörung gehen an alle.

const FxLib := preload("res://scripts/fx.gd")

## range, cd (Nachladen), damage, speed, gravity (Bogen), splash, radius, hp, color
const KINDS := {
	"ballista": {"range": 30.0, "cd": 2.2, "damage": 16.0, "speed": 46.0, "gravity": 0.0, "splash": 0.0, "radius": 0.1, "hp": 300.0,
		"color": Color(0.35, 0.25, 0.15), "name": "Castle Crossbow Turret"},
	"cannon": {"range": 36.0, "cd": 4.5, "damage": 30.0, "speed": 55.0, "gravity": 6.0, "splash": 2.4, "radius": 0.18, "hp": 520.0,
		"color": Color(0.12, 0.12, 0.13), "name": "Castle Cannon"},
	"catapult": {"range": 44.0, "cd": 6.0, "damage": 34.0, "speed": 30.0, "gravity": 20.0, "splash": 3.2, "radius": 0.32, "hp": 450.0,
		"color": Color(0.5, 0.48, 0.45), "name": "Castle Catapult"},
	# nur in den fremden Lagern (rival.gd)
	"crossbow_tower": {"range": 27.0, "cd": 1.9, "damage": 9.0, "speed": 46.0, "gravity": 0.0, "splash": 0.0, "radius": 0.07, "hp": 220.0,
		"color": Color(0.35, 0.25, 0.15), "name": "Crossbow Tower"},
	"archer_tower": {"range": 25.0, "cd": 2.4, "damage": 7.0, "speed": 40.0, "gravity": 0.0, "splash": 0.0, "radius": 0.06, "hp": 200.0,
		"color": Color(0.35, 0.25, 0.15), "name": "Bow Tower"},
	"wall_crossbow": {"range": 26.0, "cd": 2.0, "damage": 9.0, "speed": 46.0, "gravity": 0.0, "splash": 0.0, "radius": 0.07, "hp": 150.0,
		"color": Color(0.35, 0.25, 0.15), "name": "Crossbow Station"},
}

var kind := "ballista"
var idx := -1          # Nummer in world.castle_guns (Mehrspieler, Spielstand)
var castle := -1       # zu welcher Burg es gehört (-1: steht in einem Feindlager)
var display_name := ""  # eigener Name (Lagergeschütz), sonst der aus KINDS
var hp := 300.0
var max_hp := 300.0
var head: Node3D
var cd := 1.0
var scan := 0.0
var target: Node3D = null
var k: Dictionary
var crew: Node = null   # Ork, der das Geschütz bedient: fällt er, schießt es nicht mehr
var manned := true


func setup(visual: Node3D) -> void:
	k = KINDS[kind]
	max_hp = k.hp
	hp = max_hp
	for c in visual.get_children():
		visual.remove_child(c)
		add_child(c)
	visual.free()
	head = get_node_or_null("Head")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 2.28 if kind.ends_with("_tower") else 1.1, 1.0)
	cs.shape = box
	cs.position.y = box.size.y / 2.0
	add_child(cs)
	add_to_group("foe_guns")
	cd = randf_range(0.5, k.cd)
	if not Net.is_client() and not has_meta("rival"):
		_spawn_crew.call_deferred()


## Bedienmannschaft: ein Ork stellt sich hinter (oder neben) das Geschütz auf festen Boden.
func _spawn_crew() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var w := get_parent()
	if w == null or not w.has_method("_guard_at") or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var back := global_basis.z
	back.y = 0
	back = back.normalized()
	var side := Vector3(-back.z, 0, back.x)
	var spot := Vector3.INF
	for off: Vector3 in [back, back + side * 0.6, back - side * 0.6, side, -side, back * 1.6, -back]:
		var p := global_position + off * 0.95
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, p + Vector3.DOWN * 1.2, 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and absf(hit.position.y - global_position.y) < 0.7:
			spot = hit.position
			break
	if spot == Vector3.INF:
		spot = global_position + back * 0.9
	crew = w._guard_at("orc", spot + Vector3.UP * 0.2, true)
	if crew:
		crew.set_meta("gun_crew", true)


func _crew_alive() -> bool:
	if crew == null:
		return true   # (noch) keine Mannschaft gesetzt – z. B. gerade erst entstanden
	return is_instance_valid(crew) and crew.hp > 0


func _physics_process(delta: float) -> void:
	if hp <= 0 or Net.is_client():
		return
	if manned and not _crew_alive():   # Bedienung gefallen: Geschütz verstummt
		manned = false
		target = null
	if not manned:
		return
	cd -= delta
	scan -= delta
	if scan <= 0.0:
		scan = 0.4
		target = _find_target()
	if target == null or not is_instance_valid(target):
		return
	var aim_at := target.global_position + Vector3.UP * 1.0
	var dir := _launch_dir(aim_at)
	_aim(dir)
	if cd <= 0.0:
		cd = k.cd * randf_range(0.9, 1.15)
		_fire(dir)


## Nächster Spieler in Reichweite, den das Geschütz sieht.
func _find_target() -> Node3D:
	var best: Node3D = null
	var bd: float = k.range
	for p in get_tree().get_nodes_in_group("player"):
		if not p is Node3D or p.get("hp") != null and p.hp <= 0:
			continue
		var d := global_position.distance_to(p.global_position)
		if d < bd and _can_see(p):
			bd = d
			best = p
	return best


func _can_see(p: Node3D) -> bool:
	var from := _muzzle()
	var to := p.global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == p


func _muzzle() -> Vector3:
	if head == null:
		return global_position + Vector3.UP * 1.0
	if kind == "catapult":
		var r: Vector3 = preload("res://scripts/ballista.gd").catapult_release(head)
		if r != Vector3.INF:
			return r
	return head.global_position + Vector3.UP * 0.3 - head.global_transform.basis.z * 0.8


## Abschussrichtung für die Flugbahn (wie bei den eigenen Geschützen).
func _launch_dir(t: Vector3) -> Vector3:
	var from := _muzzle()
	var to := t - from
	var g: float = k.gravity
	if g <= 0.01:
		return to.normalized()
	var flat := Vector3(to.x, 0, to.z)
	var x := flat.length()
	var s: float = k.speed
	var disc := s * s * s * s - g * (g * x * x + 2.0 * to.y * s * s)
	var ang := PI / 4.0
	if disc >= 0.0 and x > 0.01:
		ang = atan2(s * s - sqrt(disc), g * x)
	return (flat.normalized() * cos(ang) + Vector3.UP * sin(ang)).normalized()


func _aim(dir: Vector3) -> void:
	if head == null or dir.length() < 0.01:
		return
	var flat := Vector2(dir.x, dir.z)
	if flat.length() < 0.01:
		return
	if kind == "cannon":
		rotation.y = atan2(-dir.x, -dir.z)
		head.rotation = Vector3(atan2(dir.y, flat.length()), 0, 0)
	elif kind == "catapult":
		head.global_basis = Basis.looking_at(Vector3(dir.x, 0, dir.z).normalized(), Vector3.UP)
	else:
		head.global_basis = Basis.looking_at(dir.normalized(), Vector3.UP)


func _fire(dir: Vector3) -> void:
	var sp := deg_to_rad(2.5)
	dir = dir.rotated(Vector3.UP, randf_range(-sp, sp))
	var from := _muzzle()
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = false
	p.source = self
	p.fall = k.gravity
	p.splash = k.splash
	p.life = 8.0 if k.gravity > 10.0 else k.range * 1.3 / k.speed
	get_tree().current_scene.add_child(p)
	p.setup(from, from + dir * 60.0, k.speed, k.damage * (0.5 if has_meta("rival") else 1.0), k.color, k.radius, false, k.splash > 0.0)
	Sfx.play(kind if kind in ["cannon", "catapult"] else "ballista", global_position + Vector3.UP, 0.0, 0.06, 0.0)
	if kind == "cannon" and head:
		var m := head.global_position - head.global_transform.basis.z * 1.0
		FxLib.muzzle_smoke(self, m, -head.global_transform.basis.z)
	elif kind == "catapult" and head:
		var arm := head.get_node_or_null("Arm")
		if arm:
			var tw := create_tween()
			tw.tween_property(arm, "rotation:x", -1.6, 0.12)
			tw.tween_property(arm, "rotation:x", 0.0, 1.8)


func get_prompt() -> String:
	return ("%s  ♥ %d/%d%s" % [gun_name(), ceili(hp), int(max_hp), "" if manned else "  (unmanned)"]) if hp > 0 else ""


func gun_name() -> String:
	return display_name if display_name != "" else k.name


func take_damage(amount: float, _from := Vector3.INF) -> void:
	if hp <= 0:
		return
	hp -= amount
	FxLib.burst(self, global_position + Vector3.UP * 0.7, Color(0.5, 0.4, 0.3), 6, 2.0, 0.05)
	var w := get_parent()
	if has_meta("rival"):
		w.rivals.hit(self, amount)
	elif w and w.has_method("net_send"):
		w.net_send("cgun_hp", [idx, hp])
	if hp <= 0:
		destroyed(true)


## Zerstört: zerfällt in Trümmer, bringt etwas Gold und Eisen.
func destroyed(reward: bool) -> void:
	hp = 0
	Sfx.play("explosion", global_position, -2.0, 0.1, 0.05)
	FxLib.burst(self, global_position + Vector3.UP * 0.6, Color(0.4, 0.32, 0.22), 30, 5.0, 0.1)
	if reward:
		get_parent().drop_items(global_position + Vector3.UP * 0.8, {"gold": 25, "iron": 2})
		Game.notify("%s destroyed!" % gun_name())
	queue_free()
