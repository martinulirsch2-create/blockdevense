extends Node
## Morgenbericht: was Arbeiter am Vortag abgeliefert haben.
var got := []

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Game.notified.connect(func(t): got.append(t))
	main.count_yield({"wood": 5, "stone": 3})
	main.count_yield({"wood": 7, "fish": 2})
	main.hour = 5.999
	await get_tree().create_timer(1.0).timeout
	var rep := got.filter(func(t): return t.begins_with("Bericht"))
	print("TEST report=", rep, " cleared=", main.day_yield.is_empty())
	print("TEST DONE")
	get_tree().quit()
