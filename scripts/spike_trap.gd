extends Node3D
## Spitzpfähle vor einer feindlichen Burg: verletzen und bremsen den Spieler
## (und seine Arbeiter), brechen nach ein paar Durchgängen zusammen.

const Spikes := preload("res://scripts/spikes.gd")
const USES := 3

var uses := USES
var inside := {}
var area: Area3D


func _ready() -> void:
	area = Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 0xFFFF
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.1, 1.0, 1.1)
	cs.shape = box
	cs.position.y = 0.5
	area.add_child(cs)
	add_child(area)


func _physics_process(delta: float) -> void:
	var now := {}
	for b in area.get_overlapping_bodies():
		if not (b.is_in_group("player") or b.is_in_group("workers")):
			continue
		var k := b.get_instance_id()
		now[k] = true
		if "tar_slow" in b:
			b.tar_slow = maxf(b.tar_slow, 0.3)
		if not inside.has(k):
			Spikes.strike(self, b)
			uses -= 1
			Spikes.update_phase(self, float(uses) / USES)
			if uses <= 0:
				Spikes.shatter(self)
				queue_free()
				return
	inside = now
