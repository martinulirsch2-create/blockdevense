extends Area3D
## Lavagraben: wer hineinfällt, verbrennt schnell (Spieler und Gegner). Glüht und blubbert.

const DPS := 18.0
var _t := 0.0


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	for b in get_overlapping_bodies():
		if not b.has_method("take_damage"):
			continue
		if b == get_parent().get("player"):   # nur der eigene Spieler (Mitspieler brennen bei sich)
			b.take_damage(DPS * 0.25)
		elif b.is_in_group("enemies"):
			b.take_damage(DPS * 0.25, true)
