extends StaticBody3D
## Mehrspieler (nur beim Host): Körper eines Mitspielers. Gegner zielen darauf,
## Treffer gehen per Netz an den Mitspieler (der rechnet sein Leben selbst).

var peer_id := 0
# Felder, die Gegnerangriffe beim Spieler anfassen (hier ohne Wirkung)
var knock := Vector3.ZERO
var shake := 0.0
var regen_wait := 0.0
var hp := 100.0


func _ready() -> void:
	add_to_group("player")
	add_to_group("remote_players")
	collision_layer = 1
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)


func take_damage(amount: float, from := Vector3.INF) -> void:
	if Net.hosting and peer_id != 0:
		Net.hurt.rpc_id(peer_id, amount, from)


func _use_stamina(_amount: float) -> void:
	pass


func chill() -> void:   # Kälte des Schattengeists: wirkt beim Mitspieler selbst
	if Net.hosting and peer_id != 0:
		Net.chill.rpc_id(peer_id)


func poison() -> void:   # Spinnengift: wirkt beim Mitspieler selbst
	if Net.hosting and peer_id != 0:
		Net.poison.rpc_id(peer_id)


func is_alive() -> bool:
	return true
