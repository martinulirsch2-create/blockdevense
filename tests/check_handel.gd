extends Node
## Händler: einzeln verkaufen bringt genauso viel wie alles auf einmal; der gedrückte Preis erholt sich über Tage.
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.set_process(false)
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	var bad := 0
	for script in ["res://scripts/trader.gd", "res://scripts/arms_trader.gd"]:
		var id := "pebble" if script.ends_with("/trader.gd") else "copper_boots"
		var got := []
		for step in [1, 40]:
			var t = load(script).new()
			t.stall = true
			m.add_child(t)
			m.trade_sold = {}
			Game.inventory[id] = 40
			var g: int = Game.money
			for i in 40 / step:
				t.sell(id, step)
			got.append(Game.money - g)
			t.queue_free()
		bad += int(got[0] != got[1] or got[0] <= 0)
		print("TEST ", id, " einzeln / zusammen ", got)
	m.trade_sold = {"wood": 100, "egg": 1}
	m.hour = 5.999
	m._advance_time(1.0)
	bad += int(m.trade_sold != {"wood": 80, "egg": 0})
	print("TEST Markt am Morgen ", m.trade_sold)
	print("TEST Fehler ", bad)
	print("TEST DONE")
	get_tree().quit()
