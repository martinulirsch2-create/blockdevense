extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var out := []
	for n in range(1, 21):
		var k: Array = main._theme_wave(n, main._wave_kinds(n))
		out.append("%d:%d(%s)" % [n, k.size(), "+".join(main.wave_themes(n))])
	print("TEST ", " ".join(out))
	print("TEST DONE")
	get_tree().quit()
