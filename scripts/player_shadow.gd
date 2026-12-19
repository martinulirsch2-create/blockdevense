extends "res://scripts/remote_player.gd"
## Schatten des eigenen Spielers: dieselbe Figur, die die Mitspieler sehen, aber nur als Schattenwerfer.

var player: CharacterBody3D


func setup_shadow(p: CharacterBody3D) -> void:
	player = p
	name = "Schatten"
	rotation.y = PI   # Modell schaut nach +Z, der Spieler nach -Z
	_make_figure()
	_shadow_only(model)


func _shadow_only(n: Node) -> void:
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _process(delta: float) -> void:
	var held := Game.selected_item() if Game.count(Game.selected_item()) > 0 else ""
	if held != item:
		item = held
		_show_item()
		_shadow_only(hand)
		_shadow_only(bow_hand)
	if player.swing_n != swing_n:
		swing_n = player.swing_n
		_swing()
	var lies: bool = player.hp <= 0 or player.downed > 0.0
	if lies != down:
		down = lies
		model.rotation.x = -PI / 2 if down else 0.0
		model.position.y = 0.25 if down else 0.0
	var flat := Vector2(player.velocity.x, player.velocity.z).length() if player.is_on_floor() else 0.0
	speed = lerpf(speed, flat, minf(1.0, delta * 8.0))
	_walk_anim()
