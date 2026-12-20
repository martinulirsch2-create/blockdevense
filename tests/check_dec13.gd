extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	for n in range(1, 15):
		var k: Array = main._wave_troops(n).reduce(func(a, t): return a + t[1], [])
		var c := {}
		for x in k:
			c[x] = c.get(x, 0) + 1
		print("TEST wave %d %s: %d %s" % [n, main.wave_themes(n), k.size(), c])
	for i in 6:
		var t = main.spawn_tree(40 + i * 3, 40, -1, -1.0 if i < 3 else 0.0)
		if t:
			print("TEST tree %d hp %d bonus %d scale %.2f" % [i, t.hp_max if i < 3 else t._full.hp, t.bonus if i < 3 else t._full.bonus, t.get_child(t.get_child_count() - 1).scale.x])
	Game.xp_unlocked = false
	main.player.hud.toggle_book()
	print("TEST book before intro visible=", main.player.hud.book_panel != null and main.player.hud.book_panel.visible)
	print("TEST day length ", main.DAY_LENGTH)
	print("TEST DONE")
	get_tree().quit()
