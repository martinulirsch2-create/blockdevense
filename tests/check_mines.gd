extends Node
## Höhlen: Eingangshöhe und höchstes Gelände rundum (max ~ CAMP_H + 2 erwartet).
func _ready() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	for m in main.mines:
		var top := -99.0
		for q in m.zone:
			top = maxf(top, main.heights[(q.x + main.HALF) + (q.y + main.HALF) * main.SIZE])
		print("TEST mine %s start=%s h0=%d rand_max=%d" % [m.ore, m.start, m.h0, top])
	print("TEST DONE")
	get_tree().quit()
