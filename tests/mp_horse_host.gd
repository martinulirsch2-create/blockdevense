extends Node
## Pferde zu zweit: Host reitet, Mitspieler sieht es; danach füttert, zähmt und reitet der Mitspieler.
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
	var p = m.player
	p.hp = 1.0e6
	var hs = m.herds
	var herd: Array = hs.all.values().filter(func(h): return h.herd == 0)
	var a: Node3D = herd[0]
	p.set_physics_process(false)
	p.global_position = a.global_position + Vector3(0, 0.3, 14)
	print("TEST host ready Pferde ", hs.all.size())
	for i in 600:
		if not Net.remotes.is_empty():
			break
		await wait(0.1)
	await wait(9.0)
	print("TEST h Stand ", herd.map(func(h): return [h.id, Vector3i(h.global_position), h.mood]))
	p.set_physics_process(true)
	hs.tamed(a)
	p.global_position = a.global_position
	a.interact(p)
	print("TEST h reitet ", p.horse == a)
	await wait(2.5)
	Input.action_press("move_forward")
	await wait(4.0)
	print("TEST h Ort ", a.global_position.snappedf(0.1), " Tempo ", snappedf(a.v, 0.1))
	Input.action_release("move_forward")
	await wait(3.0)
	var e = m._spawn_enemy("orc", p.global_position + Vector3(12, 0.5, 4))
	e.set_mount(3)
	e.provoked = 60.0
	e.provoker = p
	for i in 8:
		get_tree().create_timer(0.25 + i * 0.5).timeout.connect(func(): print("TEST h Ork ", e.mount != null, " ", e.global_position.snappedf(0.1), " Abstand ", snappedf(e.global_position.distance_to(p.global_position), 0.1), " Weg ", e.path_found, " Block ", e.blocker, " Ziel ", e._tgt))
	p.dismount()
	get_tree().create_timer(15.0).timeout.connect(func(): e.take_damage(30.0, true); print("TEST h Reiter abgeworfen ", e.mount == null, " Anritte"))
	get_tree().create_timer(26.0).timeout.connect(e.queue_free)
	var b: Node3D = herd[1]
	for i in 300:
		await wait(0.1)
		if b.rider != null and b.tame and b.v > 3.0:
			break
	print("TEST h sieht Mitspieler reiten ", b.rider != null, " zahm ", b.tame, " Vertrauen ", b.trust, " Tempo ", snappedf(b.v, 0.1), " Abstand ", snappedf(b.global_position.distance_to(b.rider.global_position), 0.1) if b.rider else -1)
	await wait(6.0)
	print("TEST h abgesessen ", b.rider == null, " Zeile ", hs.row(b))
	print("TEST DONE")
	get_tree().quit()
