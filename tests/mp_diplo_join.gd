extends Node
## Mitspieler: siehe tests/mp_diplo_host.gd.
var checker := false

func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(1.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	get_tree().create_timer(180.0).timeout.connect(get_tree().quit)
	var w = null
	while w == null or not w.has_method("save_data") or not w.player:
		await get_tree().create_timer(0.3).timeout
		w = get_tree().current_scene
	var dp = w.diplo
	for i in 200:
		await get_tree().create_timer(0.2).timeout
		if dp.d.met and dp.d.rep[0] > 0.0:
			break
	var heard := []
	dp.changed.connect(func(s, _g): if s != "": heard.append(s))
	print("TEST join getroffen=", dp.d.met, " ruf=", dp.d.rep, " liebling=", dp.loved(), " briefe=", Game.letters.map(func(l): return l.title))
	print("TEST join plan=", w.raid.shown.map(func(t): return t.name), " spaeter")
	dp.choose(0, "gift1")
	await get_tree().create_timer(1.5).timeout
	dp.choose(0, "sign")
	await get_tree().create_timer(2.0).timeout
	print("TEST join vertrag=", dp.d.pact, " antworten=", heard)
	dp.choose(0, "war")
	await get_tree().create_timer(1.5).timeout
	print("TEST join krieg=", dp.d.pact, " antwort=", heard[-1] if not heard.is_empty() else "-")
	print("TEST DONE")
	get_tree().quit()
