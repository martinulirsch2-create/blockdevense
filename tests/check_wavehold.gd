extends Node
## Welle hält die Uhr auf 5:59: nach WAVE_HOLD_MAX Sekunden wird es trotzdem Tag, vorher nicht; Welle besiegt: sofort weiter.
func _ready() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.set_process(false)
	for dead_at in [-1.0, 20.0]:
		main.hour = 5.95
		main.wave_alive = 5
		main.wave_peak = 5
		main._wave_hold_t = 0.0
		var day: int = main.day_count
		var t := 0.0
		var held := -1.0
		while main.day_count == day and t < 1200.0:
			main._advance_time(0.05)
			t += 0.05
			if held < 0.0 and main._wave_hold_t > 0.0:
				held = t
				print("TEST hält ab ", snappedf(t, 0.1), " s: ", Game.clock_text)
			if dead_at >= 0.0 and held >= 0.0 and t > held + dead_at:
				main.wave_alive = 0
		print("TEST besiegt=", dead_at, " Tag nach ", snappedf(t - held, 0.1), " s Halten, hour=", main.hour, " alive=", main.wave_alive)
	get_tree().quit()
