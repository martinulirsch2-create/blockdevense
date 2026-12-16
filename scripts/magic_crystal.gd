extends Node3D
## Kristall über dem Magietisch: schwebt auf und ab, dreht sich langsam, Licht und Schein pulsieren.

var mat: StandardMaterial3D
var halo: StandardMaterial3D
var light: OmniLight3D
var t := randf() * 10.0
var base_y := 0.0


func _ready() -> void:
	base_y = position.y


func _process(delta: float) -> void:
	t += delta
	position.y = base_y + sin(t * 1.3) * 0.035
	rotation.y += delta * 0.5
	var k := 0.5 + 0.5 * sin(t * 2.1)
	if mat:
		mat.emission_energy_multiplier = 0.9 + 0.7 * k
	if halo:
		halo.albedo_color.a = 0.4 + 0.25 * k
	if light:
		light.light_energy = 1.0 + 0.6 * k
