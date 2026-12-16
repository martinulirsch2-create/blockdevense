extends Node
## Mitspieler: Ruckler je Aktion: längster Frame in der Sekunde nach Zuschlagen, Trinken, Essen, Rucksack-Änderung.
var worst := 0.0
var last := 0
var frames := []
func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if last > 0:
		worst = maxf(worst, (now - last) / 1000.0)
	last = now
func _measure(name: String, f: Callable) -> void:
	await get_tree().create_timer(1.0).timeout
	worst = 0.0
	var t0 := Time.get_ticks_usec()
	f.call()
	var cpu := (Time.get_ticks_usec() - t0) / 1000.0
	await get_tree().create_timer(1.0).timeout
	print("TEST ", name, " cpu=", snappedf(cpu, 0.01), "ms worst_frame=", snappedf(worst, 0.1))
var checker := false
func _ready() -> void:
	if not checker:
		var c := Node.new()
		c.set_script(get_script())
		c.checker = true
		get_tree().root.add_child.call_deferred(c)
		await get_tree().create_timer(20.0).timeout
		Net.my_name = "Gast"
		Net.join("127.0.0.1")
		return
	var main = null
	while main == null or main.player == null:
		await get_tree().create_timer(1.0).timeout
		var w := get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			main = w
	await get_tree().create_timer(5.0).timeout
	var p = main.player
	Game.give_axe()
	Game.add_item("bread", 5)
	Game.add_item("water_bucket", 1)
	await _measure("baseline", func(): pass)
	for i in 3:
		await _measure("attack", func(): p._attack())
	await _measure("inv_emit", func(): Game.inventory_changed.emit())
	await _measure("hotbar_emit", func(): Game.hotbar_changed.emit())
	await _measure("eat", func(): p._eat("bread"))
	await _measure("add_xp", func(): Game.add_xp("woodcutting", 1.0))
	await _measure("notify", func(): Game.notify("Test"))
	get_tree().quit()
