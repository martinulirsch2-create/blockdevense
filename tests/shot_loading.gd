extends Node
## Ladebildschirm: Bilder während des Ladens und danach. Der Prüfer hängt an der Wurzel,
## weil diese Szene beim Wechsel verschwindet.
func _ready() -> void:
	var probe := Node.new()
	probe.set_script(load("res://tests/shot_loading_probe.gd"))
	get_tree().root.add_child.call_deferred(probe)
