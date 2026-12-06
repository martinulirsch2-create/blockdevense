extends StaticBody3D
## Gepflanzter Setzling: wächst in zwei Stufen und wird nach GROW Sekunden
## zu einem fällbaren Baum.

const GROW := 300.0

var cell := Vector2i.ZERO
var age := 0.0
var leaves: MeshInstance3D


func _ready() -> void:
	add_to_group("saplings")
	collision_layer = 2   # nicht im Weg, aber anvisierbar
	collision_mask = 0
	var trunk := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.08, 0.5, 0.08)
	tb.material = _mat(Color(0.42, 0.28, 0.14))
	trunk.mesh = tb
	trunk.position.y = 0.25
	add_child(trunk)
	leaves = MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.35, 0.3, 0.35)
	lb.material = _mat(Color(0.25, 0.5, 0.2))
	leaves.mesh = lb
	leaves.position.y = 0.55
	add_child(leaves)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.8, 0.5)
	cs.shape = box
	cs.position.y = 0.4
	add_child(cs)
	scale = Vector3.ONE * 0.7


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _process(delta: float) -> void:
	age += delta * Game.PLANT_SPEED * Game.rule("grow")
	scale = Vector3.ONE * lerpf(0.7, 1.8, clampf(age / GROW, 0.0, 1.0))
	if age >= GROW:
		set_process(false)
		get_parent().spawn_tree(cell.x, cell.y)
		queue_free()


func get_prompt() -> String:
	return "Setzling – wird in %d s ein Baum" % int((GROW - age) / (Game.PLANT_SPEED * Game.rule("grow")))


func interact(_p: Node) -> void:
	pass
