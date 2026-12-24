extends Node
## Mitspieler: siehe tests/mp_menus_host.gd.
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
	for i in 300:
		await get_tree().create_timer(0.3).timeout
		if get_tree().get_nodes_in_group("workers").size() >= 4:
			break
	await get_tree().create_timer(9.0).timeout
	await preload("res://tests/menu_text.gd").dump(w, "gast")
	print("TEST DONE")
	get_tree().quit()
