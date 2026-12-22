extends Node
## Alle Arbeiterfiguren auf einer leeren Fläche: stehend mit Werkzeug, gehend von der Seite, in Rüstung mit Schwert,
## liegend (Schlaf), dazu die Arbeiter und Kämpfer der Rivalen. Bilder nw_*.png in SHOT_DIR.
const JOBS := ["", "wood", "stone", "farm", "hunt", "fish", "cook", "ballista", "warrior", "saw", "mason", "fletch", "coal"]
var main: Node3D
var cam: Camera3D
const Y := 60.0


func _shot(name: String, ws: Array) -> void:
	for i in ws.size():
		ws[i].global_position = Vector3((i % 7) * 1.5, Y, -3.4 * (i / 7))
	await get_tree().create_timer(0.35).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/nw_%s.png" % name)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.hour = 11.0
	main.player.set_physics_process(false)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	fl.mesh.size = Vector2(60, 60)
	fl.material_override = StandardMaterial3D.new()
	fl.material_override.albedo_color = Color(0.3, 0.4, 0.25)
	main.add_child(fl)
	fl.global_position = Vector3(0, Y, 0)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.2
	main.add_child(cam)
	cam.global_position = Vector3(4.5, Y + 5.0, 10)
	cam.look_at(Vector3(4.5, Y + 0.6, -1.0))
	cam.current = true
	var ws := []
	for j in JOBS:
		var w = main.spawn_worker("T" + j, {}, true)
		w.set_job(j, true)
		w.set_physics_process(false)
		w.label.visible = false
		w.rotation.y = 0.35
		w._show_craft_tool(true)
		ws.append(w)
	print("TEST models=", ws.map(func(w): return w.model_key))
	await _shot("idle", ws)
	for i in ws.size():
		ws[i].rotation.y = PI / 2 - 0.3
		ws[i].anim.play("walk")
		ws[i].anim.seek(i * 0.11, true)
		ws[i].anim.speed_scale = 0.0
	await _shot("walk", ws)
	for w in ws:
		w.rotation.y = 0.35
		w.anim.play("idle")
		w.gear = {"head": "iron_helmet", "chest": "iron_armor", "legs": "copper_legs", "feet": "iron_boots", "tool": "", "weapon": "iron_sword"}
		w._refresh_gear()
	await _shot("armor", ws)
	for w in ws:
		w.gear = {"head": "", "chest": "", "legs": "", "feet": "", "tool": "", "weapon": ""}
		w._refresh_gear()
		w.model.rotation.x = -PI / 2
		w.model.position.y = 0.25
	await _shot("sleep", ws)
	for w in ws:
		w.visible = false
		w.position.y = 0
	var es := []
	for k in ["r0_worker", "r0_miner", "r0_scout", "r0_warrior", "r0_archer", "r0_xbow", "r1_worker"]:
		var e = main._spawn_enemy(k, Vector3(0, Y, 0))
		e.set_physics_process(false)
		e.rotation.y = 0.35
		es.append(e)
	await _shot("rival", es)
	print("TEST DONE")
	get_tree().quit()
