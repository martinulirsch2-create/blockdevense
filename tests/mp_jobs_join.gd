extends Node
## Gast: sieht die Arbeiter des Hosts als Abbild; gleiche Messung und Bilder wie dort.
const Watch := preload("res://tests/jobs_watch.gd")
var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(2.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	var w
	while true:
		await get_tree().create_timer(0.5).timeout
		w = get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			break
	w.player.set_physics_process(false)
	await get_tree().create_timer(5.0).timeout
	for n in w.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 50.0
	w.add_child(cam)
	cam.current = true
	print("TEST j connected ", Net.active, " workers=", get_tree().get_nodes_in_group("workers").map(func(x): return [x.worker_name, x.puppet, x.net_id, x._p_pos != Vector3.ZERO]))
	for e in Watch.LIST:
		await Watch.watch(w, cam, e[0], e[1], "j")
	print("TEST DONE")
	get_tree().quit()
