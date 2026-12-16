extends Node
## Mitspieler zum Test mp_code_host: wartet JOIN_DELAY s, liest den Code und tritt bei.
var checker := false
func _ready() -> void:
	if checker:
		var t := 0.0
		while t < 150.0:
			await get_tree().create_timer(1.0).timeout
			t += 1.0
			var w := get_tree().current_scene
			if w and w.has_method("save_data") and w.player:
				await get_tree().create_timer(4.0).timeout
				print("TEST join world loaded, remotes=", Net.remotes.size())
				get_tree().quit()
				return
		print("TEST join no world")
		get_tree().quit()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(float(OS.get_environment("JOIN_DELAY"))).timeout
	var code := FileAccess.get_file_as_string(OS.get_environment("MP_CODE_FILE")).strip_edges()
	print("TEST join code=", code)
	Net.my_name = "Gast"
	Net.status.connect(func(s): print("TEST join status: ", s))
	Net.join(code)
