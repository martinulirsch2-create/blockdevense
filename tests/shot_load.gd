extends Node
## Lasten auf dem Rücken und Handwerkszeug aus der Nähe: s_load_0/1.jpg, Pechgrube s_load_2/3/4.jpg
var main: Node3D


func _snap(k: int) -> void:
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_load_%d.jpg" % k)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	main.hour = 11.0
	main.player.set_physics_process(false)
	main.player.visible = false
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 40
	main.add_child(cam)
	cam.current = true
	var y: float = main.ground_y(12, 10)
	var ws := []
	for e in [["wood", {"wood": 8}], ["saw", {"plank": 6}], ["stone", {"stone": 9}], ["farm", {"potato": 8}], ["mason", {"iron_ore": 5}], ["cook", {}], ["craft", {}]]:
		var w = main.spawn_worker("T" + e[0], {}, true)
		w.set_job(e[0], true)
		w.set_physics_process(false)
		w.label.visible = false
		w._show_craft_tool(true)
		w.carry = e[1]
		w._refresh_bundle()
		w.global_position = Vector3(9 + ws.size() * 1.05, main.ground_y(9 + ws.size() * 1.05, 10), 10)
		ws.append(w)
	main.player.global_position = Vector3(12, y + 1, 16)
	cam.global_position = Vector3(12, y + 1.9, 15.4)
	cam.look_at(Vector3(12.1, y + 1.0, 10))
	for i in 2:
		for w in ws:
			w.rotation.y = 0.45 if i == 0 else PI + 0.45
		await _snap(i)
	var ps = main.pitch_spots[0]
	main.player.global_position = Vector3(ps.center.x, ps.h + 20, ps.center.y)
	await get_tree().create_timer(2.5).timeout
	var c := Vector3(ps.center.x + 0.5, ps.h, ps.center.y + 0.5)
	var deco: Node3D = main.get_node("PitchDeco")
	var spots := []
	var mats: Dictionary = preload("res://scripts/pitch_deco.gd")._mats
	for m in deco.get_children():   # dorthin schauen, wo Knochen und Rinde liegen
		if m is MeshInstance3D and m.material_override in [mats.bone, mats.bark]:
			var v: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			spots.append(m.to_global(v[0]))
			spots.append(m.to_global(v[v.size() / 2]))
	for i in mini(3, spots.size()):
		var at: Vector3 = spots[i]
		cam.global_position = at + Vector3(1.4, 1.3, 1.8)
		cam.look_at(at)
		await _snap(2 + i)
	print("TEST fertig")
	get_tree().quit()
