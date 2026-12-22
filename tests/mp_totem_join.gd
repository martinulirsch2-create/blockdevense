extends Node
## Mitspieler: siehe tests/mp_totem_host.gd.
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
	get_tree().create_timer(150.0).timeout.connect(get_tree().quit)
	var w = null
	while w == null or not w.has_method("save_data") or not w.player:
		await get_tree().create_timer(0.3).timeout
		w = get_tree().current_scene
	print("TEST join stand=", w.stall("worker_stall") != null, " wartet=", w.stall_wait(w.stall("worker_stall")) if w.stall("worker_stall") else -1.0)
	var tot = w.get_node("Camp/Totem")
	var seen := false
	for i in 200:
		await get_tree().create_timer(0.2).timeout
		seen = seen or tot.vision_t > 0.0
		if w.game_over:
			break
	print("TEST join vision=", seen, " stage=", tot.stage, " brot=", "bread" in Game.blueprints, " haendler=", w.has_node("Haendler"), " hp=", tot.hp, " verloren=", w.game_over)
	print("TEST DONE")
	get_tree().quit()
