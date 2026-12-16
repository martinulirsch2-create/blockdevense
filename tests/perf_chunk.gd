extends Node
## Gelände-Neubau im Spiel: längster Frame (vorher ~170 ms Ruckler je Geländestück).
var worst := 0.0
var rec := false
var ft := []
var last := 0
func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if last > 0:
		worst = maxf(worst, (now - last) / 1000.0)
		if rec:
			ft.append([snappedf((now - last) / 1000.0, 0.1), snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1)])
	last = now
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	worst = 0.0
	await get_tree().create_timer(1.0).timeout
	print("TEST baseline_worst=", snappedf(worst, 0.1))
	var key := Vector2i(floori(float(16 + main.HALF) / main.CHUNK) * main.CHUNK - main.HALF, floori(float(3 + main.HALF) / main.CHUNK) * main.CHUNK - main.HALF)
	var before = main.chunks[key]
	worst = 0.0
	main.place_structure("stone_wall", Vector3i(16, main.h_at(16, 3), 3), 0)
	await get_tree().create_timer(1.5).timeout
	print("TEST place_wall_worst=", snappedf(worst, 0.1), " chunk_replaced=", main.chunks[key] != before, " old_freed=", not is_instance_valid(before))
	worst = 0.0
	rec = true
	ft.clear()
	var t0 := Time.get_ticks_usec()
	main.dig(16, 5)
	print("TEST dig_call_ms=", (Time.get_ticks_usec() - t0) / 1000.0)
	var t5 := Time.get_ticks_usec()
	main._flush_terrain()
	print("TEST flush_now_ms=", (Time.get_ticks_usec() - t5) / 1000.0)
	await get_tree().create_timer(1.5).timeout
	rec = false
	print("TEST frames=", ft)
	print("TEST dig_worst=", snappedf(worst, 0.1), " busy=", main._chunk_busy.size())
	get_tree().quit()
