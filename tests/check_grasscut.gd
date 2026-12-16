extends Node
## Prüft: ein Schlag aufs Gras mäht nur wenige Büschel.
func _count(main: Node, p: Vector3, r: float) -> int:
	var n := 0
	var seen := {}
	for c in main.grass_at:
		for g in main.grass_at[c]:
			seen[g[0]] = true
	for mmi in seen:
		var mm: MultiMesh = mmi.multimesh
		for i in mm.instance_count:
			var o: Vector3 = mmi.global_transform * mm.get_instance_transform(i).origin
			if mm.get_instance_transform(i).basis.x.length() > 0.01 and Vector2(o.x - p.x, o.z - p.z).length() < r:
				n += 1
	return n
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var keys: Array = main.grass_at.keys()
	for k in [10, 200, 900]:
		var c: Vector2i = keys[k % keys.size()]
		var g: Array = main.grass_at[c][0]
		var p: Vector3 = g[0].global_transform * g[0].multimesh.get_instance_transform(g[1]).origin
		var a := _count(main, p, 4.0)
		main.cut_grass(p)
		print("TEST cut at ", p, " vorher ", a, " nachher ", _count(main, p, 4.0))
	print("TEST DONE")
	get_tree().quit()
