extends Node
## Mehrspieler über noray (Mitspieler): liest den Code des Hosts und tritt nur damit bei.

var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	get_tree().create_timer(280.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)   # überlebt den Szenenwechsel
	var f := OS.get_environment("SHOT_DIR") + "/noray_code.txt"
	var t := 0.0
	while (not FileAccess.file_exists(f) or FileAccess.get_file_as_string(f) == "") and t < 150.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	var code := FileAccess.get_file_as_string(f)
	Net.my_name = "Gast"
	Net.status.connect(func(s): print("TEST njoin status: ", s))
	print("TEST njoin code_len=", code.length())
	Net.join(code)


func _check() -> void:
	var t := 0.0
	while t < 200.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		var w := get_tree().current_scene
		if w and w.has_method("save_data") and w.player and not Net.remotes.is_empty():
			await get_tree().create_timer(3.0).timeout
			print("TEST njoin in_world=true client=", Net.is_client(), " remotes=", Net.remotes.size(), " seed=", w.world_seed)
			break
	await get_tree().create_timer(2.0).timeout
	print("TEST DONE")
	get_tree().quit()
