extends StaticBody3D
## Mehrspieler: liegt ein Mitspieler niedergeschlagen am Boden, hilft man ihm hier mit E auf.

var rp: Node3D   # die Mitspieler-Figur (remote_player.gd)


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.7
	cs.shape = cap
	cs.rotation.x = PI / 2   # liegt flach am Boden
	cs.position = Vector3(0, 0.35, -0.5)
	add_child(cs)


func set_down(on: bool) -> void:
	collision_layer = 2 if on else 0


func get_prompt() -> String:
	if rp and rp.hp <= 0:
		return "[E] %s aufhelfen" % Net.names.get(rp.peer_id, "Mitspieler")
	return ""


func interact(_p: Node) -> void:
	if rp and rp.hp <= 0:
		Net.revive.rpc_id(rp.peer_id)
		Game.notify("Du hilfst %s auf." % Net.names.get(rp.peer_id, "Mitspieler"))
