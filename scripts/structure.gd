extends StaticBody3D
## Gebautes Bauwerk (Block, Palisade, Spitzpfähle, Fackel).
## Gegner können es zerschlagen, der Spieler kann es mit Rechtsklick abreißen.

signal destroyed(s: Node)

var id := ""
var hp := 50.0
var max_hp := 50.0
var cells: Array[Vector3i] = []
var spike_area: Area3D


func _ready() -> void:
	add_to_group("structures")


func _physics_process(delta: float) -> void:
	if spike_area == null:
		return
	for b in spike_area.get_overlapping_bodies():
		if b.is_in_group("enemies"):
			b.take_damage(15.0 * delta)
			take_damage(2.0 * delta)


func take_damage(amount: float) -> void:
	if hp <= 0:
		return
	hp -= amount
	# Beschädigt: dunkler werden (Material gehört nur diesem Bauwerk)
	var k := clampf(hp / max_hp, 0.35, 1.0)
	for c in get_children():
		if c is MeshInstance3D and c.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = c.material_override
			var base: Color = c.get_meta("base", Color.WHITE)
			m.albedo_color = Color(base.r * k, base.g * k, base.b * k)
	if hp <= 0:
		destroyed.emit(self)
		queue_free()


func get_demolish_refund() -> Dictionary:
	var cost: Dictionary = Game.BLUEPRINTS[id].cost
	var refund := {}
	for k in cost:
		var n := int(cost[k] / 2)
		if n > 0:
			refund[k] = n
	return refund
