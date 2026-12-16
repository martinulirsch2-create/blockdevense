extends Node
## Bachenden: liegt jedes Ende im See, und auf welcher Höhe im Vergleich zum Seespiegel?
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var sc: Dictionary = main.stream_cells
	print("TEST bachzellen ", sc.size(), " seen ", main.lakes.size())
	for c: Vector2i in sc:
		var nn := 0
		for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if sc.has(c + nb):
				nn += 1
		if nn > 2:
			continue
		# Ende: nächster See
		var best: Dictionary = {}
		var bd := 1e9
		for l in main.lakes:
			var d: float = Vector2(c.x + 0.5 - l.center.x, c.y + 0.5 - l.center.y).length() - l.r
			if d < bd:
				bd = d
				best = l
		var line := ""
		var dir := (Vector2(best.center) - Vector2(c)).normalized()
		for k in 6:
			var q := Vector2i((Vector2(c) + dir * k).round())
			line += "%d%s " % [main.h_at(q.x, q.y), "w" if sc.has(q) else ("L" if main._in_lake(q, 0.0) else "")]
		print("TEST ende ", c, " s=", sc[c], " see.h=", best.h, " abstand_rand=", snappedf(bd, 0.1), " weg: ", line)
	get_tree().quit()
