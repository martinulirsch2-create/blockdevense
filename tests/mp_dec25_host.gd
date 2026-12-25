extends Node
## Zu zweit: der Mitspieler ebnet ein Beet des Hosts ein (X halten); Pfeil des Hosts zeigt beim Gast dorthin, wohin der Host schaut.
var m


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await wait(3.0)
	m.autosave_t = -1e9
	m.hour = 11.0
	m.player.hp = 1.0e6
	m.player.global_position = Vector3(12, m.ground_y(12, 6) + 0.2, 6)
	m.player.rotation.y = 0.0   # blickt nach Norden (-Z)
	print("TEST host ready")
	while Net.remotes.is_empty():
		await wait(0.5)
	var at := Vector2i.ZERO
	for r in range(14, 90):
		for k in 24:
			var q := Vector2i((Vector2.from_angle(TAU * k / 24.0) * r).round())
			if at == Vector2i.ZERO and range(-2, 3).all(func(d): return m.can_till(q.x + d, q.y) and m.h_at(q.x + d, q.y + 2) == m.h_at(q.x, q.y)):
				at = q
	for x in range(at.x - 1, at.x + 2):
		var p := Vector3(x + 0.5, m.h_at(x, at.y), at.y + 0.5)
		m.till(p)
	print("TEST h beete ", m.farmland.keys())
	for i in 24:
		await wait(1.0)
		if m.farmland.size() < 3:
			break
	print("TEST h beete nachher ", m.farmland.keys())
	await wait(8.0)
	get_tree().quit()
