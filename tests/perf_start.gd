extends Node
## Spielstart wie ein Spieler (über den Ladebildschirm): wie viele Hänger sieht man, nachdem das Bild frei ist?


func _ready() -> void:
	var w := Watch.new()
	get_tree().root.add_child.call_deferred(w)
	preload("res://scripts/loading_screen.gd").warm()   # wie im Hauptmenü: Modelle vorladen, während der Spieler sich umsieht
	await get_tree().create_timer(12.0).timeout
	preload("res://scripts/loading_screen.gd").go(get_tree())


class Watch extends Node:
	var last := 0
	var seen := false
	var gone_at := 0
	var slow := []
	var under := []
	var n := 0

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_d: float) -> void:
		var now := Time.get_ticks_msec()
		var ms := now - last
		last = now
		var ls := get_tree().root.get_children().filter(func(c): return c.get_script() == preload("res://scripts/loading_screen.gd"))
		if not ls.is_empty():
			seen = true
			if ls[0]._phase >= 1 and ms > 40:
				under.append([ls[0]._phase, ms])
			return
		if not seen:
			return
		if gone_at == 0:
			gone_at = now
			print("TEST unter dem Ladebild [Phase, ms] ", under)
			return
		n += 1
		if ms > 30:
			slow.append([now - gone_at, ms])
		if now - gone_at > 15000:
			print("TEST danach Hänger [nach ms, Dauer ms] ", slow, "  Bilder ", n)
			print("TEST DONE")
			get_tree().quit()
