extends Node
## Mausrad und Esc im Buch, kein Trinken beim Angeln, Rehe am Steilhang, alter Spielstand (OLD_SAVE, wird nur gelesen).
var m: Node3D
var bad := 0


func check(what: String, ok: bool, more = "") -> void:
	if not ok:
		bad += 1
	print("TEST ", "ok   " if ok else "FALSCH ", what, " ", more)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func wheel(b: int) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = true
	get_viewport().push_input(e)
	await get_tree().process_frame


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await wait(3.0)
	m.autosave_t = -1e9
	m.hour = 11.0
	Game.give_axe()
	Game.xp_unlocked = true
	Game.player_class = "krieger"
	Game.has_book = true
	var p: Node3D = m.player
	var book = p.hud.book
	Game.select_slot(2)
	var slot: int = Game.selected
	Game.book_at = 0
	book.open()
	await wait(2.5)
	var sp: int = book.spread
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await wait(1.5)
	var now: int = Game.selected
	check("Mausrad blättert", book.spread != sp, [sp, book.spread])
	check("Hotbar bleibt", now == slot, [slot, now])
	var k := InputEventKey.new()
	k.physical_keycode = KEY_ESCAPE
	k.pressed = true
	get_viewport().push_input(k)
	await wait(1.8)
	check("Esc schließt Buch", not book.is_open() and not m.pause_menu.is_open())
	# Angeln
	Game.thirst = 40.0
	p.fishing = {"phase": "charge", "k": 0.0, "from": p.global_position}
	var t0: float = Game.thirst
	var act := InputEventAction.new()
	act.action = "interact"
	act.pressed = true
	p._unhandled_input(act)
	check("kein Trinken beim Angeln", p.busy == "", [p.busy, t0, Game.thirst])
	p.fishing = {}
	# Rehe: am steilsten Hang der Umgebung, dagegen gelockt
	var spot := Vector2i.ZERO
	var most := 0
	for x in range(-140, 140, 3):
		for z in range(-140, 140, 3):
			var d: int = m.h_at(x + 2, z) - m.h_at(x, z)
			if d > most and m.terrain_locked(x, z) == "" and m.water_level(x + 0.5, z + 0.5) == -INF:
				most = d
				spot = Vector2i(x, z)
	p.global_position = Vector3(spot.x - 25, m.ground_y(spot.x - 25, spot.y) + 1.0, spot.y)
	p.set_physics_process(false)
	var deer := []
	for i in 4:
		var a := CharacterBody3D.new()
		a.set_script(load("res://scripts/animal.gd"))
		a.setup("deer")
		a.position = Vector3(spot.x - 1.0, m.ground_y(spot.x - 1.0, spot.y + i) + 0.3, spot.y + i)
		m.add_child(a)
		a.goal = Vector3(spot.x + 6, 0, spot.y + i)
		deer.append([a, 0, a.position, false])
	for f in 60 * 25:
		await get_tree().physics_frame
		for d in deer:
			if is_instance_valid(d[0]):
				var up: bool = d[0].velocity.y > 5.0
				if up and not d[3]:
					d[1] += 1
				d[3] = up
	check("Rehe springen nicht dauernd", deer.all(func(d): return not is_instance_valid(d[0]) or d[1] < 10), [most, spot, deer.map(func(d): return [d[1], snappedf(d[0].global_position.distance_to(d[2]), 0.1)])])
	m.queue_free()
	await wait(1.0)
	# alter Spielstand
	for path in OS.get_environment("OLD_SAVE").split(";", false):
		Game.reset()
		Game.load_data = Game.read_save(path)
		var n: int = Game.load_data.get("structures", []).size()
		Game.load_pending = true
		m = load("res://main.tscn").instantiate()
		add_child(m)
		m.autosave_t = -1e9
		await wait(5.0)
		check("Spielstand " + path.get_file(), m.player != null and m.structures.size() > 0 and m.save_data().size() > 10, [n, m.structures.size(), "Tag", m.day_count])
		m.queue_free()
		await wait(1.0)
	print("TEST Fehler: ", bad)
	print("TEST DONE")
	get_tree().quit()
