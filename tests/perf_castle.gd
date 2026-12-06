extends Node
## Woran liegt es, dass der Blick auf eine Burg langsam ist? Misst FPS mit verschiedenen Dingen ausgeblendet.
var main: Node3D


func _fps(label: String) -> void:
	await get_tree().create_timer(0.8).timeout
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_msec()
	await get_tree().create_timer(2.5).timeout
	var fps := (Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0)
	print("TEST castle %s fps=%d draws=%d prims=%dk" % [label, fps, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.hour = 12.0
	var p = main.player
	p.set_physics_process(false)
	var c: Dictionary = main.caves[0]
	var cc := Vector2(c.center)
	var dir := (-cc).normalized()   # vom Lager her
	var at := cc + dir * 45.0
	p.global_position = Vector3(at.x, main.h_at(floori(at.x), floori(at.y)) + 1.0, at.y)
	p.look_at(Vector3(cc.x, c.h + 6, cc.y), Vector3.UP)
	p.rotation.x = 0
	p.rotation.z = 0
	p.cam.rotation.x = atan2(c.h + 6 - p.global_position.y, 45.0)
	await _fps("base")
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/perf_castle.png")
	var lights := main.find_children("*", "OmniLight3D", true, false)
	for l in lights: l.visible = false
	await _fps("no_omni(%d)" % lights.size())
	for l in lights: l.visible = true
	var foes := get_tree().get_nodes_in_group("enemies")
	for e in foes: e.visible = false
	await _fps("no_enemies(%d)" % foes.size())
	for e in foes: e.visible = true
	var sun := main.find_children("*", "DirectionalLight3D", true, false)
	for s in sun: s.shadow_enabled = false
	await _fps("no_sun_shadow")
	for s in sun: s.shadow_enabled = true
	var terr := main.get_node_or_null("Terrain")
	if terr:
		terr.visible = false
		await _fps("no_terrain")
		terr.visible = true
	var traps := []
	for n in main.get_children():
		if n.get_script() == main.SpikeTrapScript:
			traps.append(n)
			n.visible = false
	await _fps("no_spike_traps(%d)" % traps.size())
	get_tree().quit()
