extends Node
## Burggeschütze: wie viele Geschosse bleiben gleich an den eigenen Zinnen hängen (< 4 m vom Abschuss)?
var near := 0
var far := 0
var hits := 0


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var c: Dictionary = main.caves[0]
	var R: int = main.castle_style(c).r
	var out := Vector3(-c.center.x, 0, -c.center.y).normalized()
	var p := Vector3(c.center.x, 0, c.center.y) + out * (R + 14)
	main.player.global_position = Vector3(p.x, main.h_at(int(p.x), int(p.z)) + 1.0, p.z)
	main.player.set_physics_process(false)
	Game.player_hit.connect(func(_a): hits += 1)
	get_tree().node_added.connect(_on_added)
	await get_tree().create_timer(25.0).timeout
	print("TEST castle_fire near=", near, " far=", far, " player_hits=", hits)
	print("TEST DONE")
	get_tree().quit()


func _on_added(n: Node) -> void:
	if n is Area3D and n.get_script() == preload("res://scripts/projectile.gd"):
		n.tree_exiting.connect(func():
			if n.global_position.distance_to(n.start) < 4.0 and n.life > 0.0:
				near += 1
			else:
				far += 1)
