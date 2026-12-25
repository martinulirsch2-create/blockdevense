extends Node
## Mitspieler: schreibt auf Zuruf seine Welt weg, siehe tests/mp_gleich_host.gd.
const Host := preload("res://tests/mp_gleich_host.gd")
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
	get_tree().create_timer(160.0).timeout.connect(get_tree().quit)
	while not FileAccess.file_exists(Host.GO):
		await get_tree().create_timer(0.1).timeout
	while Game.load_pending or Net._waiting or not Net._late.is_empty():   # lädt noch: die Meldungen warten
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(3.0).timeout
	var f := FileAccess.open(Host.FILE + "x", FileAccess.WRITE)
	f.store_var(get_tree().current_scene.save_data())
	f.close()
	DirAccess.rename_absolute(Host.FILE + "x", Host.FILE)
	print("TEST join DONE")
	await get_tree().create_timer(2.0).timeout
	get_tree().quit()
