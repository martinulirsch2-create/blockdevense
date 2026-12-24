extends Node
## Wie viele Physikkörper hat eine Welt? (Grenze: physics/jolt_physics_3d/limits/max_bodies)
func _count(n: Node, by: Dictionary) -> void:
	if n is CollisionObject3D:
		var k: String = n.get_class() + ":" + (n.get_script().resource_path.get_file() if n.get_script() else str(n.get_parent().name).rstrip("0123456789@"))
		by[k] = by.get(k, 0) + 1
	for c in n.get_children(true):
		_count(c, by)


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	var sv := OS.get_environment("SAVE")
	await get_tree().create_timer(4.0).timeout
	var by := {}
	_count(main, by)
	var sum := 0
	for k in by:
		sum += by[k]
	var ks := by.keys()
	ks.sort_custom(func(a, b): return by[a] > by[b])
	print("TEST Koerper ", sum, " Grenze ", ProjectSettings.get_setting("physics/jolt_physics_3d/limits/max_bodies"))
	for k in ks.slice(0, 14):
		print("TEST   ", by[k], " ", k)
	get_tree().quit()
