extends StaticBody3D
## Reitpferd: gehört zu einem Stall (Kind des Stalls, geht mit ihm verloren). E am Pferd: aufsitzen, E im Sattel: absitzen.
## Mehrspieler: wer aufsitzt, meldet es ("horse"), danach folgt das Abbild der Figur des Reiters.

const AnimUtil := preload("res://scripts/anim_util.gd")
const SEAT := 0.84       # so viel höher sitzt der Reiter
const BACK := 0.1        # Sattel liegt so weit hinter der Mitte

var rider: Node3D        # player oder remote_player, null = steht herum
var peer := 0
var anim: AnimationPlayer
var shape: CollisionShape3D
var _last := Vector3.ZERO
var _v := 0.0
var _tell_t := 3.0


func _ready() -> void:
	top_level = true
	add_to_group("horses")
	var m: Node3D = load("res://assets/models/horse.glb").instantiate()
	add_child(m)
	anim = m.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ["walk", "idle"]:
		anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	anim.play("idle")
	shape = CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.75, 1.6, 2.2)
	shape.shape = b
	shape.position.y = 0.8
	add_child(shape)
	_last = global_position


func get_prompt() -> String:
	return "[E] Ride" if rider == null else ""


func interact(p: Node) -> void:
	if rider == null and p.has_method("mount"):
		p.mount(self)


## Vor dem Stall, zur Not auf dem Platz des Stalls.
func home() -> void:
	var s: Node3D = get_parent()
	var at: Vector3 = s.global_position + s.global_transform.basis.z.normalized() * 3.6
	at.y = s.get_parent().ground_y(at.x, at.z)
	place(at, s.rotation.y + PI / 2)


func place(at: Vector3, yaw: float) -> void:
	global_position = at
	rotation = Vector3(0, yaw, 0)
	_last = at


## Reiter wechseln (id 0 = abgesessen). Der eigene Spieler hängt sich selbst an (player.gd mount).
func set_rider(id: int, at: Vector3, yaw: float) -> void:
	if rider and is_instance_valid(rider) and "riding" in rider:
		rider.riding = false
	peer = id
	rider = null
	if id == 0:
		place(at, yaw)
	elif id == multiplayer.get_unique_id():
		rider = get_parent().get_parent().player
	else:
		rider = Net.remotes.get(id)
		if rider:
			rider.riding = true


func tell() -> void:
	Net.world_event("horse", [get_parent().cells[0], peer, global_position, rotation.y])


func _physics_process(delta: float) -> void:
	if peer != 0 and not is_instance_valid(rider):   # Reiter hat das Spiel verlassen
		rider = Net.remotes.get(peer)   # neue Kleidung: seine Figur wurde neu gebaut
		if rider:
			rider.riding = true
		elif not (Net.active and Net.names.has(peer)):
			peer = 0
	_tell_t -= delta
	if _tell_t <= 0.0 and rider and rider.is_in_group("player"):   # wer später dazukommt, sieht den Reiter auch
		_tell_t = 3.0
		tell()
	shape.disabled = rider != null or _in_me()
	if rider:
		var yaw: float = rider.rotation.y + (PI if rider.is_in_group("player") else 0.0)
		global_position = rider.global_position + Vector3(sin(yaw), 0, cos(yaw)) * BACK
		rotation = Vector3(0, yaw, 0)
	var d := global_position - _last
	d.y = 0.0
	_last = global_position
	_v = lerpf(_v, d.length() / delta, minf(1.0, delta * 8.0))
	var a := "walk" if _v > 0.4 else "idle"
	if anim.current_animation != a:
		anim.play(a, 0.2)
	anim.speed_scale = clampf(_v / 1.7, 0.7, 3.2) if a == "walk" else 1.0


## Steht der Spieler noch im Pferd (gerade abgesessen)? Dann hält es ihn nicht fest.
func _in_me() -> bool:
	var p: Node3D = get_parent().get_parent().player
	if p == null:
		return false
	var l := to_local(p.global_position)
	return absf(l.x) < 0.8 and absf(l.z) < 1.5 and l.y > -1.0 and l.y < 1.5
